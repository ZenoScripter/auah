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

import 'package:cloud_firestore/cloud_firestore.dart'
    show FieldValue, FirebaseException, FirebaseFirestore;
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/services/account_service.dart';
import 'package:musify/services/friends_logic.dart';
import 'package:musify/utilities/skyfy_text.dart';

class FriendEntry {
  const FriendEntry({required this.uid, required this.username, required this.name});

  final String uid;
  final String username;
  final String name;
}

class FriendRequestEntry {
  const FriendRequestEntry({
    required this.uid,
    required this.username,
    required this.name,
    required this.incoming,
  });

  /// The other person.
  final String uid;
  final String username;
  final String name;
  final bool incoming;
}

class PublicProfile {
  const PublicProfile({required this.uid, required this.username, required this.name, required this.bio});

  final String uid;
  final String username;
  final String name;
  final String bio;
}

/// Friends: search by username, two-way requests the receiver must accept,
/// friends list, remove, block. Everything that changes two documents at once
/// uses a batch, and the security rules check the other side too.
class FriendsService {
  FriendsService._();

  static final FriendsService instance = FriendsService._();

  final ValueNotifier<List<FriendEntry>> friends = ValueNotifier<List<FriendEntry>>(const []);
  final ValueNotifier<List<FriendRequestEntry>> requests =
      ValueNotifier<List<FriendRequestEntry>>(const []);

  final Map<String, Future<String?>> _photoCache = {};

  /// Profile photo (data URL) of a user, fetched once per session.
  Future<String?> photoFor(String uid) {
    if (uid.isEmpty) return Future<String?>.value();
    return _photoCache.putIfAbsent(uid, () async {
      try {
        final doc = await _db.collection('profiles').doc(uid).get();
        final photo = doc.data()?['photo'];
        return photo is String && photo.isNotEmpty ? photo : null;
      } catch (_) {
        return null;
      }
    });
  }

  StreamSubscription<dynamic>? _friendsSub;
  StreamSubscription<dynamic>? _incomingSub;
  StreamSubscription<dynamic>? _outgoingSub;
  final Map<String, FriendEntry> _friendMap = {};
  final Map<String, FriendRequestEntry> _incomingMap = {};
  final Map<String, FriendRequestEntry> _outgoingMap = {};

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String _me() {
    final uid = AccountService.instance.uid;
    if (uid == null || !AccountService.instance.available.value) {
      throw AccountException(tt('Masuk ke akunmu dulu', 'Sign in to your account first'));
    }
    return uid;
  }

  /// Starts the live lists for the signed in user. Safe to call twice.
  void start() {
    final uid = AccountService.instance.uid;
    if (uid == null || _friendsSub != null) return;

    _friendsSub = _db.collection('friends').doc(uid).collection('list').snapshots().listen(
      (snap) {
        _friendMap
          ..clear()
          ..addEntries(snap.docs.map((d) {
            final data = d.data();
            return MapEntry(
              d.id,
              FriendEntry(
                uid: d.id,
                username: (data['username'] ?? '').toString(),
                name: (data['name'] ?? '').toString(),
              ),
            );
          }));
        friends.value = _friendMap.values.toList()..sort((a, b) => a.name.compareTo(b.name));
      },
      onError: (Object e, StackTrace s) => logger.log('Friends listener', error: e, stackTrace: s),
    );

    _incomingSub = _db
        .collection('friendRequests')
        .doc(uid)
        .collection('from')
        .snapshots()
        .listen(
      (snap) {
        _incomingMap
          ..clear()
          ..addEntries(snap.docs.map((d) {
            final data = d.data();
            final from = (data['fromUid'] ?? d.id).toString();
            return MapEntry(
              from,
              FriendRequestEntry(
                uid: from,
                username: (data['fromUsername'] ?? '').toString(),
                name: (data['fromName'] ?? '').toString(),
                incoming: true,
              ),
            );
          }));
        _publishRequests();
      },
      onError: (Object e, StackTrace s) => logger.log('Incoming requests listener', error: e, stackTrace: s),
    );

    _outgoingSub = _db
        .collectionGroup('from')
        .where('fromUid', isEqualTo: uid)
        .snapshots()
        .listen(
      (snap) {
        _outgoingMap
          ..clear()
          ..addEntries(snap.docs.map((d) {
            final data = d.data();
            final to = (data['toUid'] ?? '').toString();
            return MapEntry(
              to,
              FriendRequestEntry(
                uid: to,
                username: (data['toUsername'] ?? '').toString(),
                name: (data['toName'] ?? '').toString(),
                incoming: false,
              ),
            );
          }));
        _publishRequests();
      },
      onError: (Object e, StackTrace s) => logger.log('Outgoing requests listener', error: e, stackTrace: s),
    );
  }

  void _publishRequests() {
    requests.value = [..._incomingMap.values, ..._outgoingMap.values];
  }

  void stop() {
    _friendsSub?.cancel();
    _incomingSub?.cancel();
    _outgoingSub?.cancel();
    _friendsSub = _incomingSub = _outgoingSub = null;
    _friendMap.clear();
    _incomingMap.clear();
    _outgoingMap.clear();
    friends.value = const [];
    requests.value = const [];
  }

  // ----------------------------------------------------------------- search

  Future<PublicProfile?> findByUsername(String input) async {
    _me();
    final name = input.trim().toLowerCase().replaceFirst('@', '');
    if (!usernamePattern.hasMatch(name)) {
      throw AccountException(tt('Username tidak valid', 'Invalid username'));
    }
    final reserved = await _db.collection('usernames').doc(name).get();
    final uid = reserved.data()?['uid']?.toString();
    if (uid == null) return null;
    return _profile(uid);
  }

  Future<PublicProfile?> _profile(String uid) async {
    final doc = await _db.collection('profiles').doc(uid).get();
    final data = doc.data();
    if (data == null) return null;
    return PublicProfile(
      uid: uid,
      username: (data['username'] ?? '').toString(),
      name: (data['displayName'] ?? '').toString(),
      bio: (data['bio'] ?? '').toString(),
    );
  }

  // --------------------------------------------------------------- requests

  Future<void> sendRequest(PublicProfile target) async {
    final me = _me();
    final myProfile = await _profile(me);
    final alreadyFriends = (await _db
            .collection('friends')
            .doc(me)
            .collection('list')
            .doc(target.uid)
            .get())
        .exists;

    final reason = friendRequestBlocker(
      me: me,
      target: target.uid,
      alreadyFriends: alreadyFriends,
      requestAlreadySent: false,
      requestAlreadyReceived: false,
      blockedByTarget: false,
    );
    if (reason != null) {
      throw AccountException(_reasonText(reason));
    }

    try {
      await _db
          .collection('friendRequests')
          .doc(target.uid)
          .collection('from')
          .doc(me)
          .set({
        'fromUid': me,
        'toUid': target.uid,
        'fromName': myProfile?.name ?? '',
        'fromUsername': myProfile?.username ?? '',
        'toName': target.name,
        'toUsername': target.username,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw AccountException(tt(
          'Permintaan tidak bisa dikirim: sudah ada, atau kamu diblokir',
          'The request cannot be sent: it already exists, or you are blocked',
        ));
      }
      rethrow;
    }
  }

  /// Receiver accepts: both friend documents and the request are changed in
  /// one batch, so a half-done friendship can not exist.
  Future<void> accept(FriendRequestEntry request) async {
    final me = _me();
    final mine = await _profile(me);
    final batch = _db.batch()
      ..set(_db.collection('friends').doc(me).collection('list').doc(request.uid), {
        'username': request.username,
        'name': request.name,
        'since': FieldValue.serverTimestamp(),
      })
      ..set(_db.collection('friends').doc(request.uid).collection('list').doc(me), {
        'username': mine?.username ?? '',
        'name': mine?.name ?? '',
        'since': FieldValue.serverTimestamp(),
      })
      ..delete(_db.collection('friendRequests').doc(me).collection('from').doc(request.uid));
    await batch.commit();
  }

  /// Receiver rejects, or sender cancels: the request simply goes away.
  Future<void> dismissRequest(FriendRequestEntry request) async {
    final me = _me();
    final ref = request.incoming
        ? _db.collection('friendRequests').doc(me).collection('from').doc(request.uid)
        : _db.collection('friendRequests').doc(request.uid).collection('from').doc(me);
    await ref.delete();
  }

  // ---------------------------------------------------------- friends/block

  Future<void> removeFriend(String friendUid) async {
    final me = _me();
    final batch = _db.batch()
      ..delete(_db.collection('friends').doc(me).collection('list').doc(friendUid))
      ..delete(_db.collection('friends').doc(friendUid).collection('list').doc(me));
    await batch.commit();
  }

  Future<void> block(String uid) async {
    final me = _me();
    final batch = _db.batch()
      ..set(_db.collection('blocks').doc(me).collection('list').doc(uid), {
        'since': FieldValue.serverTimestamp(),
      })
      ..delete(_db.collection('friends').doc(me).collection('list').doc(uid))
      ..delete(_db.collection('friends').doc(uid).collection('list').doc(me))
      ..delete(_db.collection('friendRequests').doc(me).collection('from').doc(uid))
      ..delete(_db.collection('friendRequests').doc(uid).collection('from').doc(me));
    await batch.commit();
  }

  /// Public profile of any user (for the profile page).
  Future<PublicProfile?> profileOf(String uid) async {
    _me();
    return _profile(uid);
  }

  Future<bool> isFollowing(String uid) async {
    final me = _me();
    return (await _db.collection('following').doc(me).collection('list').doc(uid).get()).exists;
  }

  Future<void> follow(String uid) async {
    final me = _me();
    if (uid == me) throw AccountException(tt('Kamu tidak bisa mengikuti dirimu sendiri', 'You cannot follow yourself'));
    final batch = _db.batch()
      ..set(_db.collection('following').doc(me).collection('list').doc(uid), {'since': FieldValue.serverTimestamp()})
      ..set(_db.collection('followers').doc(uid).collection('list').doc(me), {'since': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  Future<void> unfollow(String uid) async {
    final me = _me();
    final batch = _db.batch()
      ..delete(_db.collection('following').doc(me).collection('list').doc(uid))
      ..delete(_db.collection('followers').doc(uid).collection('list').doc(me));
    await batch.commit();
  }

  /// Number of followers and following of a user.
  Future<({int followers, int following})> followCounts(String uid) async {
    _me();
    final followers = await _db.collection('followers').doc(uid).collection('list').count().get();
    final following = await _db.collection('following').doc(uid).collection('list').count().get();
    return (followers: followers.count ?? 0, following: following.count ?? 0);
  }

  Future<void> unblock(String uid) async {
    final me = _me();
    await _db.collection('blocks').doc(me).collection('list').doc(uid).delete();
  }

  Future<Set<String>> blockedUids() async {
    final me = _me();
    final snap = await _db.collection('blocks').doc(me).collection('list').get();
    return snap.docs.map((d) => d.id).toSet();
  }

  String _reasonText(String reason) {
    switch (reason) {
      case 'self':
        return tt('Kamu tidak bisa menambahkan dirimu sendiri', 'You cannot add yourself');
      case 'friends':
        return tt('Kalian sudah berteman', 'You are already friends');
      case 'sent':
        return tt('Permintaanmu sudah terkirim', 'Your request was already sent');
      case 'received':
        return tt('Dia sudah mengirimimu permintaan, terima saja', 'They already sent you a request, accept it');
      case 'blocked':
        return tt('Permintaan tidak bisa dikirim', 'The request cannot be sent');
      default:
        return tt('Terjadi kesalahan', 'Something went wrong');
    }
  }
}
