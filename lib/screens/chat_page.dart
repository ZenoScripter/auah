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

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/account_service.dart';
import 'package:musify/services/chat_service.dart';
import 'package:musify/services/friends_service.dart';
import 'package:musify/services/listen_together_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/user_avatar.dart';

/// All conversations, newest first, with unread counts.
class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  @override
  void initState() {
    super.initState();
    ChatService.instance.start();
    FriendsService.instance.start();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tt('Obrolan', 'Chats'))),
      body: ValueListenableBuilder<List<ChatThread>>(
        valueListenable: ChatService.instance.threads,
        builder: (context, list, _) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  tt(
                    'Belum ada obrolan. Buka profil temanmu lalu tekan Kirim pesan.',
                    'No chats yet. Open a friend\'s profile and tap Send message.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.onSurfaceVariant, height: 1.5),
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            itemCount: list.length + 1,
            itemBuilder: (context, i) {
              if (i == list.length) return const MiniPlayerBottomSpace();
              final t = list[i];
              final title = t.name.isEmpty ? '@${t.username}' : t.name;
              final preview = t.lastKind == 'room'
                  ? tt('Undangan ruang dengar bareng', 'Listen-together invite')
                  : t.lastText;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: UserAvatar(uid: t.uid, name: t.name),
                title: Text(
                  title,
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontWeight: t.unread > 0 ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: t.unread > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${t.unread}',
                          style: TextStyle(color: colorScheme.onPrimary, fontWeight: FontWeight.w700),
                        ),
                      )
                    : null,
                onTap: () => context.push('/settings/chat/${t.uid}'),
              );
            },
          );
        },
      ),
    );
  }
}

/// One conversation with a friend. Invites to Listen Together show as a card
/// with a join button.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.uid});

  final String uid;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  PublicProfile? _profile;

  @override
  void initState() {
    super.initState();
    ChatService.instance.start();
    FriendsService.instance.profileOf(widget.uid).then((p) {
      if (mounted) setState(() => _profile = p);
    }).catchError((_) {});
    ChatService.instance.markRead(widget.uid).catchError((_) {});
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text;
    final profile = _profile;
    if (profile == null || text.trim().isEmpty) return;
    try {
      await ChatService.instance.send(
        to: widget.uid,
        toName: profile.name,
        toUsername: profile.username,
        text: text,
      );
      _input.clear();
    } catch (e) {
      if (mounted) showToast(context, describeAccountError(e));
    }
  }

  Future<void> _join(String code) async {
    try {
      await ListenTogetherService.instance.joinRoom(code);
      if (mounted) context.push('/settings/listen-together');
    } catch (e) {
      if (mounted) showToast(context, describeAccountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final me = AccountService.instance.uid;
    final profile = _profile;
    final title = profile == null
        ? ''
        : (profile.name.isEmpty ? '@${profile.username}' : profile.name);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: ChatService.instance.messages(widget.uid),
              builder: (context, snapshot) {
                final messages = snapshot.data ?? const <ChatMessage>[];
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      tt('Mulai percakapan', 'Start the conversation'),
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    final mine = m.fromUid == me;
                    if (m.kind == 'room') {
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: colorScheme.primary),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tt('Ajakan dengar bareng', 'Listen together invite'),
                                style: TextStyle(color: colorScheme.primary, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(m.text, style: TextStyle(color: colorScheme.onSurface)),
                              const SizedBox(height: 8),
                              Text(
                                tt('Kode ruang: ${m.roomCode}', 'Room code: ${m.roomCode}'),
                                style: TextStyle(color: colorScheme.onSurfaceVariant),
                              ),
                              if (!mine && m.roomCode.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                FilledButton(
                                  onPressed: () => _join(m.roomCode),
                                  child: Text(tt('Ikut', 'Join')),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        constraints: const BoxConstraints(maxWidth: 280),
                        decoration: BoxDecoration(
                          color: mine ? colorScheme.primary : colorScheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          m.text,
                          style: TextStyle(color: mine ? colorScheme.onPrimary : colorScheme.onSurface),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: ChatService.maxLength,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: tt('Tulis pesan', 'Write a message'),
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(FluentIcons.chevron_right_24_regular),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
