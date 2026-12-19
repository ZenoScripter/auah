/*
 *     Copyright (C) 2026 Valeri Gokadze
 *
 *     Musify is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     Musify is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 *
 *     For more information about Musify, including how to contribute,
 *     please visit: https://github.com/gokadzev/Musify
 */

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart'
    show FieldValue, FirebaseFirestore, Timestamp;
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart' show audioHandler, logger;
import 'package:musify/services/account_service.dart';
import 'package:musify/services/listen_together_sync.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/profile_manager.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:rxdart/rxdart.dart';

enum ListenTogetherRole { none, host, guest }

class RoomMember {
  const RoomMember({required this.uid, required this.name, required this.isHost});

  final String uid;
  final String name;
  final bool isHost;
}

/// Listen Together: the host plays, every member hears the same song at the
/// same position. Only song information travels, never audio; each member
/// plays the song from their own source.
class RoomChatMessage {
  const RoomChatMessage({required this.fromUid, required this.fromName, required this.text});

  final String fromUid;
  final String fromName;
  final String text;
}

class SongRequest {
  const SongRequest({required this.id, required this.fromUid, required this.fromName, required this.title});

  final String id;
  final String fromUid;
  final String fromName;
  final String title;
}

class ListenTogetherService {
  ListenTogetherService._();

  static final ListenTogetherService instance = ListenTogetherService._();

  final ValueNotifier<ListenTogetherRole> role =
      ValueNotifier<ListenTogetherRole>(ListenTogetherRole.none);
  final ValueNotifier<String?> code = ValueNotifier<String?>(null);
  final ValueNotifier<List<RoomMember>> members =
      ValueNotifier<List<RoomMember>>(const []);
  final ValueNotifier<String?> hostName = ValueNotifier<String?>(null);
  final ValueNotifier<Map<String, dynamic>?> roomSong =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<bool> busy = ValueNotifier<bool>(false);
  final ValueNotifier<List<SongRequest>> requests = ValueNotifier<List<SongRequest>>(const []);
  StreamSubscription<dynamic>? _requestsSub;
  StreamSubscription<dynamic>? _chatSub;
  final ValueNotifier<List<RoomChatMessage>> roomChat =
      ValueNotifier<List<RoomChatMessage>>(const []);
  static const int roomChatMaxLength = 300;

  /// Something to tell the user, e.g. "the host closed the room".
  final ValueNotifier<String?> notice = ValueNotifier<String?>(null);

  StreamSubscription<dynamic>? _roomSub;
  StreamSubscription<dynamic>? _membersSub;
  StreamSubscription<void>? _hostSub;
  Timer? _heartbeat;

  /// Estimated (server clock - local clock) in milliseconds.
  int _serverOffsetMs = 0;
  bool _applying = false;
  bool _pendingApply = false;

  bool get isAvailable =>
      AccountService.instance.available.value &&
      AccountService.instance.signedIn.value;

  String get _myName {
    final name = AccountService.instance.profile.value?.displayName ??
        profileName.value;
    return name.trim().isEmpty ? 'Listener' : name.trim();
  }

  int get _serverNowMs => DateTime.now().millisecondsSinceEpoch + _serverOffsetMs;

  // ------------------------------------------------------------ create/join

  Future<void> createRoom() async {
    final uid = _requireIdle();
    busy.value = true;
    try {
      final db = FirebaseFirestore.instance;
      final random = Random.secure();
      String? created;

      for (var attempt = 0; attempt < 6 && created == null; attempt++) {
        final candidate = generateRoomCode(random);
        final ref = db.collection('rooms').doc(candidate);
        final free = await db.runTransaction<bool>((transaction) async {
          final existing = await transaction.get(ref);
          if (existing.exists) return false;
          transaction.set(ref, {
            'hostUid': uid,
            'hostName': _myName,
            'open': true,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            ..._hostPayload(),
          });
          return true;
        });
        if (free) created = candidate;
      }

      if (created == null) {
        throw AccountException(
          tt('Gagal membuat kode ruang, coba lagi', 'Could not create a room code, try again'),
        );
      }
      await _enter(created, host: true);
    } finally {
      busy.value = false;
    }
  }

  Future<void> joinRoom(String rawCode) async {
    final uid = _requireIdle();
    final roomCode = rawCode.trim().toUpperCase();
    if (!roomCodePattern.hasMatch(roomCode)) {
      throw AccountException(
        tt('Kode ruang terdiri dari 6 karakter', 'A room code has 6 characters'),
      );
    }

    busy.value = true;
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomCode)
          .get();
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw AccountException(tt('Ruang tidak ditemukan', 'Room not found'));
      }
      if (data['open'] != true) {
        throw AccountException(tt('Ruang ini sudah ditutup', 'This room is closed'));
      }
      await _enter(roomCode, host: data['hostUid'] == uid);
    } finally {
      busy.value = false;
    }
  }

  /// Host only: removes a member from the room. The member is told and leaves.
  Future<void> kickMember(String uid) async {
    if (role.value != ListenTogetherRole.host || code.value == null) return;
    await FirebaseFirestore.instance
        .collection('rooms')
        .doc(code.value)
        .collection('members')
        .doc(uid)
        .delete();
  }

  /// Leaves the room. The host closing the room removes it for everybody.
  Future<void> leaveRoom() async {
    final roomCode = code.value;
    final uid = AccountService.instance.uid;
    final wasHost = role.value == ListenTogetherRole.host;
    await _stopListening();

    if (roomCode != null && uid != null) {
      try {
        final ref = FirebaseFirestore.instance.collection('rooms').doc(roomCode);
        if (wasHost) {
          await ref.update({'open': false, 'updatedAt': FieldValue.serverTimestamp()});
          await ref.delete();
        } else {
          await ref.collection('members').doc(uid).delete();
        }
      } catch (e, stackTrace) {
        logger.log('Leaving the room failed', error: e, stackTrace: stackTrace);
      }
    }
    _reset();
  }

  // ---------------------------------------------------------------- helpers

  String _requireIdle() {
    final uid = AccountService.instance.uid;
    if (!isAvailable || uid == null) {
      throw AccountException(tt('Masuk ke akunmu dulu', 'Sign in to your account first'));
    }
    if (role.value != ListenTogetherRole.none) {
      throw AccountException(tt('Kamu sudah ada di sebuah ruang', 'You are already in a room'));
    }
    return uid;
  }

  Map<String, dynamic> _hostPayload() {
    final song = audioHandler.currentSong;
    final index = audioHandler.currentQueueIndex;
    final queue = audioHandler.browserQueue;
    final window = index >= 0 && index < queue.length
        ? queue.skip(index).take(roomQueueLimit).map(lightSong).toList()
        : <Map<String, dynamic>>[];
    return {
      'song': song == null ? null : lightSong(song),
      'queue': window,
      'queueIndex': 0,
      'playing': audioHandler.audioPlayer.playing,
      'positionMs': audioHandler.audioPlayer.position.inMilliseconds,
    };
  }

  Future<void> _enter(String roomCode, {required bool host}) async {
    final uid = AccountService.instance.uid!;
    final ref = FirebaseFirestore.instance.collection('rooms').doc(roomCode);
    final memberRef = ref.collection('members').doc(uid);

    final before = DateTime.now().millisecondsSinceEpoch;
    await memberRef.set({
      'name': _myName,
      'isHost': host,
      'joinedAt': FieldValue.serverTimestamp(),
    });
    // Estimate how far this phone's clock is from the server's.
    try {
      final stored = await memberRef.get();
      final joined = stored.data()?['joinedAt'];
      if (joined is Timestamp) {
        final after = DateTime.now().millisecondsSinceEpoch;
        _serverOffsetMs = joined.millisecondsSinceEpoch - ((before + after) ~/ 2);
      }
    } catch (_) {
      _serverOffsetMs = 0;
    }

    code.value = roomCode;
    role.value = host ? ListenTogetherRole.host : ListenTogetherRole.guest;
    notice.value = null;

    _roomSub = ref.snapshots().listen(
      (snapshot) => _onRoomSnapshot(snapshot.exists, snapshot.data()),
      onError: (Object e, StackTrace s) =>
          logger.log('Room listener error', error: e, stackTrace: s),
    );
    _membersSub = ref.collection('members').snapshots().listen(
      (snapshot) {
        final list = [
          for (final doc in snapshot.docs)
            RoomMember(
              uid: doc.id,
              name: (doc.data()['name'] ?? '').toString(),
              isHost: doc.data()['isHost'] == true,
            ),
        ]..sort((a, b) => a.isHost == b.isHost ? a.name.compareTo(b.name) : (a.isHost ? -1 : 1));
        members.value = list;

        // A guest whose member document is gone was removed by the host.
        final me = AccountService.instance.uid;
        if (role.value == ListenTogetherRole.guest &&
            me != null &&
            !list.any((m) => m.uid == me)) {
          notice.value = tt('Kamu dikeluarkan dari ruang', 'You were removed from the room');
          unawaited(_stopListening().then((_) => _reset()));
        }
      },
      onError: (Object e, StackTrace s) =>
          logger.log('Members listener error', error: e, stackTrace: s),
    );

    _chatSub = FirebaseFirestore.instance
        .collection('roomChat')
        .doc(roomCode)
        .collection('items')
        .orderBy('createdAt')
        .limitToLast(100)
        .snapshots()
        .listen(
      (snap) {
        roomChat.value = [
          for (final d in snap.docs)
            RoomChatMessage(
              fromUid: (d.data()['fromUid'] ?? '').toString(),
              fromName: (d.data()['fromName'] ?? '').toString(),
              text: (d.data()['text'] ?? '').toString(),
            ),
        ];
      },
      onError: (Object e, StackTrace s) => logger.log('Room chat listener', error: e, stackTrace: s),
    );

    _requestsSub = FirebaseFirestore.instance
        .collection('roomRequests')
        .doc(roomCode)
        .collection('items')
        .orderBy('createdAt')
        .snapshots()
        .listen(
      (snap) {
        requests.value = [
          for (final d in snap.docs)
            SongRequest(
              id: d.id,
              fromUid: (d.data()['fromUid'] ?? '').toString(),
              fromName: (d.data()['fromName'] ?? '').toString(),
              title: (d.data()['title'] ?? '').toString(),
            ),
        ];
      },
      onError: (Object e, StackTrace s) => logger.log('Requests listener', error: e, stackTrace: s),
    );

    if (host) _startPublishing(ref);
  }

  /// Any member sends a message to the room chat.
  Future<void> sendRoomMessage(String text) async {
    final uid = AccountService.instance.uid;
    final body = text.trim();
    if (uid == null || code.value == null || body.isEmpty) return;
    if (body.length > roomChatMaxLength) {
      throw AccountException(tt('Pesan terlalu panjang', 'The message is too long'));
    }
    await FirebaseFirestore.instance
        .collection('roomChat')
        .doc(code.value)
        .collection('items')
        .add({
      'fromUid': uid,
      'fromName': _myName,
      'text': body,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Any member asks the host to play a song (title or artist and title).
  Future<void> requestSong(String title) async {
    final uid = AccountService.instance.uid;
    final text = title.trim();
    if (uid == null || code.value == null) return;
    if (text.isEmpty || text.length > 120) {
      throw AccountException(tt('Tulis judul lagu (maks. 120 karakter)', 'Write a song title (max 120 characters)'));
    }
    await FirebaseFirestore.instance
        .collection('roomRequests')
        .doc(code.value)
        .collection('items')
        .add({
      'fromUid': uid,
      'fromName': _myName,
      'title': text,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Host only: plays the first search result of a request, then clears it.
  Future<void> playRequest(SongRequest request) async {
    if (role.value != ListenTogetherRole.host || code.value == null) return;
    final results = await fetchSongsList(request.title);
    if (results.isNotEmpty && results.first is Map) {
      await audioHandler.playSong(Map<String, dynamic>.from(results.first as Map));
    }
    await dismissRequest(request);
  }

  Future<void> dismissRequest(SongRequest request) async {
    if (code.value == null) return;
    await FirebaseFirestore.instance
        .collection('roomRequests')
        .doc(code.value)
        .collection('items')
        .doc(request.id)
        .delete();
  }

  void _onRoomSnapshot(bool exists, Map<String, dynamic>? data) {
    if (!exists || data == null || data['open'] != true) {
      if (role.value == ListenTogetherRole.guest) {
        notice.value = tt('Host menutup ruang ini', 'The host closed this room');
      }
      unawaited(_stopListening().then((_) => _reset()));
      return;
    }
    hostName.value = (data['hostName'] ?? '').toString();
    final song = data['song'];
    roomSong.value = song is Map ? Map<String, dynamic>.from(song) : null;
    if (role.value == ListenTogetherRole.guest) unawaited(_follow(data));
  }

  // -------------------------------------------------------------------- host

  void _startPublishing(dynamic ref) {
    Future<void> publish() async {
      if (role.value != ListenTogetherRole.host) return;
      try {
        await ref.update({
          'updatedAt': FieldValue.serverTimestamp(),
          ..._hostPayload(),
        });
      } catch (e, s) {
        logger.log('Publishing the room failed', error: e, stackTrace: s);
      }
    }

    // Every change of song, queue or play state is published (debounced).
    _hostSub = Rx.merge<void>([
      audioHandler.playbackStateStream.map<void>((_) {}),
      audioHandler.queueAsMapStream.map<void>((_) {}),
    ]).debounceTime(const Duration(milliseconds: 400)).listen((_) => unawaited(publish()));

    // A fresh anchor every 15 s keeps late joiners and clock drift in check.
    _heartbeat = Timer.periodic(const Duration(seconds: 15), (_) {
      if (audioHandler.audioPlayer.playing) unawaited(publish());
    });
    unawaited(publish());
  }

  /// Host only: play/pause, seek and skip, mirrored to the room right away.
  Future<void> hostPlay() async => audioHandler.play();
  Future<void> hostPause() async => audioHandler.pause();
  Future<void> hostSeek(Duration position) async => audioHandler.seek(position);
  Future<void> hostNext() async => audioHandler.skipToNext();

  // ------------------------------------------------------------------- guest

  Future<void> _follow(Map<String, dynamic> data) async {
    if (_applying) {
      _pendingApply = true;
      return;
    }
    _applying = true;
    try {
      do {
        _pendingApply = false;
        await _applyOnce(data);
      } while (_pendingApply && role.value == ListenTogetherRole.guest);
    } catch (e, s) {
      logger.log('Following the host failed', error: e, stackTrace: s);
    } finally {
      _applying = false;
    }
  }

  Future<void> _applyOnce(Map<String, dynamic> data) async {
    final song = data['song'];
    if (song is! Map || song['ytid'] == null) {
      if (audioHandler.audioPlayer.playing) await audioHandler.pause();
      return;
    }
    final remoteId = song['ytid'].toString();
    var changedSong = false;

    if (audioHandler.currentSong?['ytid']?.toString() != remoteId) {
      changedSong = true;
      final queue = [
        for (final item in (data['queue'] as List? ?? const []))
          if (item is Map) Map<String, dynamic>.from(item),
      ];
      final index = queue.indexWhere((s) => s['ytid']?.toString() == remoteId);
      if (index >= 0) {
        await audioHandler.playPlaylistSong(
          playlist: {'title': hostName.value ?? '', 'list': queue},
          songIndex: index,
          shuffle: false,
        );
      } else {
        await audioHandler.playSong(Map<String, dynamic>.from(song));
      }
      await _waitUntilReady();
    }

    final publishedAt = data['updatedAt'];
    final durationSeconds = song['duration'];
    final expected = expectedPositionMs(
      playing: data['playing'] == true,
      positionMs: (data['positionMs'] as num?)?.toInt() ?? 0,
      publishedAtMs: publishedAt is Timestamp ? publishedAt.millisecondsSinceEpoch : null,
      nowMs: _serverNowMs,
      durationMs: durationSeconds is num ? durationSeconds.toInt() * 1000 : null,
    );
    final actual = audioHandler.audioPlayer.position.inMilliseconds;
    if (changedSong || needsSeek(actual, expected)) {
      await audioHandler.seek(Duration(milliseconds: expected));
    }

    final playingNow = audioHandler.audioPlayer.playing;
    final hostPlaying = data['playing'] == true;
    if (hostPlaying && !playingNow) {
      await audioHandler.play();
    } else if (!hostPlaying && playingNow) {
      await audioHandler.pause();
    }
  }

  Future<void> _waitUntilReady() async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      if (audioHandler.audioPlayer.processingState == ProcessingState.ready) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  // ----------------------------------------------------------------- cleanup

  Future<void> _stopListening() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    await _hostSub?.cancel();
    await _membersSub?.cancel();
    await _roomSub?.cancel();
    await _requestsSub?.cancel();
    _requestsSub = null;
    await _chatSub?.cancel();
    _chatSub = null;
    _hostSub = null;
    _membersSub = null;
    _roomSub = null;
  }

  void _reset() {
    role.value = ListenTogetherRole.none;
    code.value = null;
    members.value = const [];
    requests.value = const [];
    roomChat.value = const [];
    hostName.value = null;
    roomSong.value = null;
    _serverOffsetMs = 0;
    _applying = false;
    _pendingApply = false;
  }
}
