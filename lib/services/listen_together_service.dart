import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:musify/services/account_service.dart';
import 'package:musify/services/audio_service.dart';
import 'package:musify/utilities/mediaitem.dart';

class ListenTogetherService {
  ListenTogetherService._();

  static final ListenTogetherService instance = ListenTogetherService._();

  final ValueNotifier<String?> roomCode = ValueNotifier<String?>(null);
  final ValueNotifier<Map<String, dynamic>? room = ValueNotifier(null);
  final ValueNotifier<List<Map<String, dynamic>>> members =
      ValueNotifier(<Map<String, dynamic>>[]);
  final ValueNotifier<String?> error = ValueNotifier<String?>(null);

  MusifyAudioHandler? _handler;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roomSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _membersSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _commandsSubscription;
  Timer? _hostHeartbeat;
  String? _processingCommandId;
  bool _applyingRemoteState = false;

  bool get isActive => roomCode.value != null;
  bool get isHost {
    final data = room.value;
    return data != null && data['hostUid'] == AccountService.instance.uid;
  }

  bool get canControl {
    final data = room.value;
    if (data == null) return false;
    if (data['hostUid'] == AccountService.instance.uid) return true;
    return data['allowMemberControl'] == true;
  }

  void init(MusifyAudioHandler handler) {
    _handler = handler;
  }

  Future<void> createRoom({bool allowMemberControl = true}) async {
    final uid = AccountService.instance.uid;
    if (uid == null) throw StateError('Sign in required');

    final code = await _reserveRoomCode();
    final profile = AccountService.instance.profile.value;
    final now = FieldValue.serverTimestamp();
    await FirebaseFirestore.instance.collection('rooms').doc(code).set({
      'roomCode': code,
      'hostUid': uid,
      'hostName': profile?.displayName ?? 'Skyfy Host',
      'allowMemberControl': allowMemberControl,
      'createdAt': now,
      'updatedAt': now,
      'state': _buildState(),
    });
    await FirebaseFirestore.instance
        .collection('rooms')
        .doc(code)
        .collection('members')
        .doc(uid)
        .set({
      'uid': uid,
      'displayName': profile?.displayName ?? 'Skyfy Host',
      'photo': profile?.photo,
      'joinedAt': now,
    });
    await _subscribe(code);
  }

  Future<void> joinRoom(String code) async {
    final uid = AccountService.instance.uid;
    if (uid == null) throw StateError('Sign in required');
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(normalized)) {
      throw StateError('Room code must be 6 characters');
    }

    final roomRef =
        FirebaseFirestore.instance.collection('rooms').doc(normalized);
    final profile = AccountService.instance.profile.value;
    final memberRef = roomRef.collection('members').doc(uid);
    await memberRef.set({
      'uid': uid,
      'displayName': profile?.displayName ?? 'Skyfy User',
      'photo': profile?.photo,
      'joinedAt': FieldValue.serverTimestamp(),
    });
    final snapshot = await roomRef.get();
    if (!snapshot.exists) {
      await memberRef.delete();
      throw StateError('Room not found');
    }
    await _subscribe(normalized);
  }

  Future<String> _reserveRoomCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final db = FirebaseFirestore.instance;
    for (var attempt = 0; attempt < 12; attempt++) {
      final code = List.generate(6, (_) => chars[random.nextInt(chars.length)])
          .join();
      final ref = db.collection('rooms').doc(code);
      final snapshot = await ref.get();
      if (!snapshot.exists) return code;
    }
    throw StateError('Could not create a room code');
  }

  Future<void> _subscribe(String code) async {
    await leaveRoom(notifyOnly: true);
    roomCode.value = code;
    error.value = null;

    _roomSubscription = FirebaseFirestore.instance
        .collection('rooms')
        .doc(code)
        .snapshots()
        .listen(
          _onRoomChanged,
          onError: (Object e, StackTrace stackTrace) {
            error.value = e.toString();
          },
        );
    _membersSubscription = FirebaseFirestore.instance
        .collection('rooms')
        .doc(code)
        .collection('members')
        .orderBy('joinedAt')
        .snapshots()
        .listen(
          (snapshot) {
            members.value =
                snapshot.docs.map((doc) => doc.data()).toList(growable: false);
          },
          onError: (Object e, StackTrace stackTrace) {
            error.value = e.toString();
          },
        );
    _commandsSubscription = FirebaseFirestore.instance
        .collection('rooms')
        .doc(code)
        .collection('commands')
        .where('processed', isEqualTo: false)
        .snapshots()
        .listen(
          _onCommandsChanged,
          onError: (Object e, StackTrace stackTrace) {
            error.value = e.toString();
          },
        );
  }

  void _onRoomChanged(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    if (!snapshot.exists) {
      leaveRoom(notifyOnly: true);
      error.value = 'The room was closed';
      return;
    }
    final data = snapshot.data();
    if (data == null) return;
    room.value = data;

    if (isHost) {
      _startHostHeartbeat();
      return;
    }
    unawaited(_applyRemoteState(data['state'] as Map<String, dynamic>?));
  }

  void _startHostHeartbeat() {
    if (_hostHeartbeat != null) return;
    unawaited(_publishState());
    _hostHeartbeat = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_publishState()),
    );
  }

  Future<void> _publishState() async {
    final code = roomCode.value;
    final handler = _handler;
    if (code == null || handler == null || !isHost) return;
    final data = _buildState();
    await FirebaseFirestore.instance.collection('rooms').doc(code).set({
      'updatedAt': FieldValue.serverTimestamp(),
      'state': data,
    }, SetOptions(merge: true));
  }

  Map<String, dynamic> _buildState() {
    final handler = _handler;
    final mediaItem = handler?.mediaItem.value;
    return {
      'song': mediaItem == null ? null : mediaItemToMap(mediaItem),
      'isPlaying': handler?.audioPlayer.playing ?? false,
      'positionMs': handler?.audioPlayer.position.inMilliseconds ?? 0,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
      'stateVersion': DateTime.now().microsecondsSinceEpoch,
    };
  }

  Future<void> _applyRemoteState(Map<String, dynamic>? state) async {
    if (_applyingRemoteState || state == null) return;
    final handler = _handler;
    if (handler == null) return;

    _applyingRemoteState = true;
    try {
      final song = state['song'] is Map
          ? Map<String, dynamic>.from(state['song'] as Map)
          : null;
      final ytid = song?['ytid']?.toString();
      final current = handler.mediaItem.value;
      final currentYtid = current?.extras?['ytid']?.toString();
      if (ytid != null && ytid.isNotEmpty && ytid != currentYtid) {
        await handler.playPlaylistSong(
          playlist: {
            'title': 'Listen Together',
            'source': 'listen-together',
            'list': [song],
          },
          songIndex: 0,
        );
      }

      final updatedAtMs = (state['updatedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      final isPlaying = state['isPlaying'] == true;
      var positionMs = (state['positionMs'] as num?)?.toInt() ?? 0;
      if (isPlaying) {
        positionMs +=
            (DateTime.now().millisecondsSinceEpoch - updatedAtMs)
                .clamp(0, 30000)
                .toInt();
      }
      final target = Duration(milliseconds: positionMs);
      if ((handler.audioPlayer.position - target).abs() >
          const Duration(milliseconds: 1800)) {
        await handler.seek(target);
      }
      if (isPlaying && !handler.audioPlayer.playing) {
        await handler.play();
      } else if (!isPlaying && handler.audioPlayer.playing) {
        await handler.pause();
      }
    } finally {
      _applyingRemoteState = false;
    }
  }

  void _onCommandsChanged(QuerySnapshot<Map<String, dynamic>> snapshot) {
    if (!isHost) return;
    for (final change in snapshot.docChanges) {
      final data = change.doc.data();
      if (data == null || data['processed'] == true) continue;
      unawaited(_processCommand(change.doc.id, data));
    }
  }

  Future<void> _processCommand(
    String commandId,
    Map<String, dynamic> data,
  ) async {
    if (_processingCommandId == commandId) return;
    _processingCommandId = commandId;
    final code = roomCode.value;
    final handler = _handler;
    if (code == null || handler == null) {
      _processingCommandId = null;
      return;
    }
    try {
      switch (data['action']?.toString()) {
        case 'play':
          await handler.play();
          break;
        case 'pause':
          await handler.pause();
          break;
        case 'seek':
          await handler.seek(
            Duration(
              milliseconds: (data['positionMs'] as num?)?.toInt() ?? 0,
            ),
          );
          break;
        case 'next':
          await handler.skipToNext();
          break;
        case 'previous':
          await handler.skipToPrevious();
          break;
        case 'playSong':
          final song = data['song'];
          if (song is Map) {
            await handler.playPlaylistSong(
              playlist: {
                'title': 'Listen Together',
                'source': 'listen-together',
                'list': [Map<String, dynamic>.from(song)],
              },
              songIndex: 0,
            );
          }
          break;
      }
      await FirebaseFirestore.instance
          .collection('rooms')
          .doc(code)
          .collection('commands')
          .doc(commandId)
          .delete();
      await _publishState();
    } finally {
      _processingCommandId = null;
    }
  }

  Future<void> sendCommand(String action, {Duration? position}) async {
    if (!canControl) throw StateError('Playback controls are locked');
    final code = roomCode.value;
    final uid = AccountService.instance.uid;
    if (code == null || uid == null) throw StateError('No active room');
    await FirebaseFirestore.instance
        .collection('rooms')
        .doc(code)
        .collection('commands')
        .add({
      'action': action,
      'positionMs': position?.inMilliseconds,
      'requestedBy': uid,
      'processed': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> sendSeek(Duration position) =>
      sendCommand('seek', position: position);

  Future<void> setAllowMemberControl(bool value) async {
    if (!isHost) throw StateError('Only the host can change this');
    final code = roomCode.value;
    if (code == null) return;
    await FirebaseFirestore.instance.collection('rooms').doc(code).set({
      'allowMemberControl': value,
    }, SetOptions(merge: true));
  }

  Future<void> leaveRoom({bool notifyOnly = false}) async {
    await _roomSubscription?.cancel();
    await _membersSubscription?.cancel();
    await _commandsSubscription?.cancel();
    _roomSubscription = null;
    _membersSubscription = null;
    _commandsSubscription = null;
    _hostHeartbeat?.cancel();
    _hostHeartbeat = null;

    final code = roomCode.value;
    final uid = AccountService.instance.uid;
    final wasHost = isHost;
    if (!notifyOnly && code != null && uid != null) {
      final roomRef =
          FirebaseFirestore.instance.collection('rooms').doc(code);
      await roomRef.collection('members').doc(uid).delete();
      if (wasHost) await roomRef.delete();
    }
    roomCode.value = null;
    room.value = null;
    members.value = const [];
  }
}
