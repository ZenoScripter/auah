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

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue, FirebaseFirestore, SetOptions;
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/services/account_service.dart';
import 'package:musify/utilities/skyfy_text.dart';

class ChatThread {
  const ChatThread({
    required this.uid,
    required this.name,
    required this.username,
    required this.lastText,
    required this.lastKind,
    required this.lastAt,
    required this.unread,
  });

  final String uid;
  final String name;
  final String username;
  final String lastText;
  final String lastKind;
  final DateTime? lastAt;
  final int unread;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromUid,
    required this.text,
    required this.kind,
    required this.roomCode,
    required this.createdAt,
  });

  final String id;
  final String fromUid;
  final String text;
  final String kind;
  final String roomCode;
  final DateTime? createdAt;
}

/// Private chat between friends. Every message is written into both people's
/// copy of the conversation, so each side reads only its own data.
class ChatService {
  ChatService._();

  static final ChatService instance = ChatService._();

  static const int maxLength = 500;

  final ValueNotifier<List<ChatThread>> threads = ValueNotifier<List<ChatThread>>(const []);
  final ValueNotifier<int> unreadTotal = ValueNotifier<int>(0);

  StreamSubscription<dynamic>? _sub;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String _me() {
    final uid = AccountService.instance.uid;
    if (uid == null || !AccountService.instance.available.value) {
      throw AccountException(tt('Masuk ke akunmu dulu', 'Sign in to your account first'));
    }
    return uid;
  }

  /// Live list of conversations (also drives the unread badge).
  void start() {
    final uid = AccountService.instance.uid;
    if (uid == null || _sub != null) return;
    _sub = _db.collection('chats').doc(uid).collection('with').snapshots().listen(
      (snap) {
        final list = [
          for (final d in snap.docs)
            ChatThread(
              uid: d.id,
              name: (d.data()['withName'] ?? '').toString(),
              username: (d.data()['withUsername'] ?? '').toString(),
              lastText: (d.data()['lastText'] ?? '').toString(),
              lastKind: (d.data()['lastKind'] ?? 'text').toString(),
              lastAt: (d.data()['lastAt'] as dynamic)?.toDate(),
              unread: (d.data()['unread'] as num?)?.toInt() ?? 0,
            ),
        ]..sort((a, b) => (b.lastAt ?? DateTime(1970)).compareTo(a.lastAt ?? DateTime(1970)));
        threads.value = list;
        unreadTotal.value = list.fold<int>(0, (sum, t) => sum + t.unread);
      },
      onError: (Object e, StackTrace s) => logger.log('Chat list listener', error: e, stackTrace: s),
    );
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    threads.value = const [];
    unreadTotal.value = 0;
  }

  Stream<List<ChatMessage>> messages(String other) {
    final me = _me();
    return _db
        .collection('chats')
        .doc(me)
        .collection('with')
        .doc(other)
        .collection('messages')
        .orderBy('createdAt')
        .snapshots()
        .map((snap) => [
              for (final d in snap.docs)
                ChatMessage(
                  id: d.id,
                  fromUid: (d.data()['fromUid'] ?? '').toString(),
                  text: (d.data()['text'] ?? '').toString(),
                  kind: (d.data()['kind'] ?? 'text').toString(),
                  roomCode: (d.data()['roomCode'] ?? '').toString(),
                  createdAt: (d.data()['createdAt'] as dynamic)?.toDate(),
                ),
            ]);
  }

  Future<void> send({
    required String to,
    required String toName,
    required String toUsername,
    required String text,
    String kind = 'text',
    String? roomCode,
  }) async {
    final me = _me();
    final body = text.trim();
    if (body.isEmpty) return;
    if (body.length > maxLength) {
      throw AccountException(tt('Pesan terlalu panjang', 'The message is too long'));
    }

    final my = AccountService.instance.profile.value;
    final myName = my?.displayName ?? '';
    final myUsername = my?.username ?? '';

    final messageId = _db.collection('chats').doc(me).collection('with').doc(to).collection('messages').doc().id;
    final message = <String, dynamic>{
      'fromUid': me,
      'text': body,
      'kind': kind,
      'createdAt': FieldValue.serverTimestamp(),
      if (kind == 'room' && roomCode != null) 'roomCode': roomCode,
    };
    final preview = kind == 'room' ? tt('Undangan ruang dengar bareng', 'Listen-together invite') : body;

    final batch = _db.batch()
      ..set(_db.collection('chats').doc(me).collection('with').doc(to).collection('messages').doc(messageId), message)
      ..set(_db.collection('chats').doc(to).collection('with').doc(me).collection('messages').doc(messageId), message)
      ..set(
        _db.collection('chats').doc(me).collection('with').doc(to),
        {
          'lastText': preview,
          'lastKind': kind,
          'lastAt': FieldValue.serverTimestamp(),
          'unread': 0,
          'withName': toName,
          'withUsername': toUsername,
        },
        SetOptions(merge: true),
      )
      ..set(
        _db.collection('chats').doc(to).collection('with').doc(me),
        {
          'lastText': preview,
          'lastKind': kind,
          'lastAt': FieldValue.serverTimestamp(),
          'unread': FieldValue.increment(1),
          'withName': myName,
          'withUsername': myUsername,
        },
        SetOptions(merge: true),
      );
    await batch.commit();
  }

  /// Clears the unread badge of one conversation.
  Future<void> markRead(String other) async {
    final me = _me();
    await _db
        .collection('chats')
        .doc(me)
        .collection('with')
        .doc(other)
        .set({'unread': 0}, SetOptions(merge: true));
  }
}
