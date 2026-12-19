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
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/account_service.dart';
import 'package:musify/services/chat_service.dart';
import 'package:musify/services/friends_service.dart';
import 'package:musify/services/listen_together_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/skyfy_widgets.dart';
import 'package:musify/widgets/user_avatar.dart';

/// Create a room, join one with its code, see who is listening.
class ListenTogetherPage extends StatefulWidget {
  const ListenTogetherPage({super.key});

  @override
  State<ListenTogetherPage> createState() => _ListenTogetherPageState();
}

class _ListenTogetherPageState extends State<ListenTogetherPage> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _song = TextEditingController();
  final TextEditingController _chat = TextEditingController();
  String? _error;

  ListenTogetherService get _service => ListenTogetherService.instance;

  @override
  void dispose() {
    _chat.dispose();
    _song.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = describeAccountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tt('Dengar bareng', 'Listen together'))),
      body: ValueListenableBuilder<bool>(
        valueListenable: AccountService.instance.signedIn,
        builder: (context, signedIn, _) {
          if (!signedIn) {
            return _Message(
              icon: FluentIcons.person_24_filled,
              text: tt(
                'Masuk ke akunmu dulu untuk membuat atau ikut ruang dengar bareng.',
                'Sign in to your account to create or join a listening room.',
              ),
              action: tt('Masuk', 'Sign in'),
              onAction: () => context.push('/settings/auth'),
            );
          }
          return ValueListenableBuilder<ListenTogetherRole>(
            valueListenable: _service.role,
            builder: (context, role, _) {
              if (role == ListenTogetherRole.none) {
                return _lobby(colorScheme);
              }
              return _room(colorScheme, role);
            },
          );
        },
      ),
    );
  }

  /// Sends an invite card to a friend's chat with this room's code.
  Future<void> _invite() async {
    final code = _service.code.value;
    if (code == null) return;
    final friends = FriendsService.instance.friends.value;
    if (friends.isEmpty) {
      showToast(context, tt('Belum ada teman untuk diundang', 'No friends to invite yet'));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in friends)
              ListTile(
                title: Text(f.name.isEmpty ? '@${f.username}' : f.name),
                subtitle: Text('@${f.username}'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  try {
                    await ChatService.instance.send(
                      to: f.uid,
                      toName: f.name,
                      toUsername: f.username,
                      text: tt('Ayo dengar bareng di ruangku!', 'Join my listening room!'),
                      kind: 'room',
                      roomCode: code,
                    );
                    if (mounted) showToast(context, tt('Undangan terkirim', 'Invite sent'));
                  } catch (e) {
                    if (mounted) showToast(context, describeAccountError(e));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _lobby(ColorScheme colorScheme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      children: [
        Text(
          tt(
            'Satu orang memutar, semua anggota mendengar lagu yang sama di posisi yang sama. Audio tidak dikirim lewat server: setiap orang memutar dari sumbernya sendiri.',
            'One person plays, every member hears the same song at the same position. Audio never goes through the server: everybody plays from their own source.',
          ),
          style: TextStyle(color: colorScheme.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => _run(_service.createRoom),
          icon: const Icon(FluentIcons.add_24_regular),
          label: Text(tt('Buat ruang', 'Create a room')),
        ),
        const SizedBox(height: 28),
        Text(
          tt('Ikut ruang', 'Join a room'),
          style: TextStyle(
            color: colorScheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                maxLength: 6,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                ],
                decoration: InputDecoration(
                  labelText: tt('Kode ruang', 'Room code'),
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: () => _run(() => _service.joinRoom(_code.text)),
              child: Text(tt('Ikut', 'Join')),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: TextStyle(color: colorScheme.error)),
        ],
        const MiniPlayerBottomSpace(),
      ],
    );
  }

  Widget _room(ColorScheme colorScheme, ListenTogetherRole role) {
    final isHost = role == ListenTogetherRole.host;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      children: [
        SkyfyMenuTile(
          icon: FluentIcons.info_20_regular,
          title: tt('Kode ruang', 'Room code'),
          subtitle: _service.code.value ?? '',
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: _service.code.value ?? ''));
            if (mounted) showToast(context, tt('Kode disalin', 'Code copied'));
          },
        ),
        ValueListenableBuilder<String?>(
          valueListenable: _service.hostName,
          builder: (context, host, _) => SkyfyMenuTile(
            icon: FluentIcons.person_24_filled,
            title: tt('Host', 'Host'),
            subtitle: host ?? '',
          ),
        ),
        ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: _service.roomSong,
          builder: (context, song, _) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tt('Sedang diputar', 'Now playing'),
                  style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                Text(
                  song?['title']?.toString() ?? tt('Belum ada lagu', 'Nothing yet'),
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  song?['artist']?.toString() ?? '',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Text(
                  isHost
                      ? tt(
                          'Kamu host: putar, jeda, dan geser lagu dari pemutar seperti biasa. Semua anggota ikut.',
                          'You are the host: play, pause and seek from the player as usual. Everyone follows.',
                        )
                      : tt(
                          'Pemutaranmu mengikuti host. Kontrol dikunci untuk anggota.',
                          'Your playback follows the host whenever the host plays, pauses or moves. If you pause yourself, you rejoin the host at its next change.',
                        ),
                  style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        // Room chat: every member can read and write.
        Text(
          tt('Obrolan ruang', 'Room chat'),
          style: TextStyle(color: colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Container(
          height: 260,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: ValueListenableBuilder<List<RoomChatMessage>>(
            valueListenable: _service.roomChat,
            builder: (context, messages, _) {
              final me = AccountService.instance.uid;
              if (messages.isEmpty) {
                return Center(
                  child: Text(
                    tt('Belum ada pesan di ruang ini', 'No messages in this room yet'),
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                );
              }
              return ListView.builder(
                reverse: true,
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[messages.length - 1 - i];
                  final mine = m.fromUid == me;
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      constraints: const BoxConstraints(maxWidth: 260),
                      decoration: BoxDecoration(
                        color: mine ? colorScheme.primary : colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!mine)
                            Text(
                              m.fromName,
                              style: TextStyle(
                                color: colorScheme.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          Text(
                            m.text,
                            style: TextStyle(
                              color: mine ? colorScheme.onPrimary : colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _chat,
                maxLength: ListenTogetherService.roomChatMaxLength,
                decoration: InputDecoration(
                  hintText: tt('Tulis pesan untuk ruang', 'Write a message for the room'),
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () => _run(() async {
                await _service.sendRoomMessage(_chat.text);
                _chat.clear();
              }),
              child: Text(tt('Kirim', 'Send')),
            ),
          ],
        ),
        const SizedBox(height: 20),
        // Song requests: everybody asks, the host decides what plays.
        Text(
          tt('Request lagu', 'Song requests'),
          style: TextStyle(color: colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _song,
                maxLength: 120,
                decoration: InputDecoration(
                  hintText: tt('Judul lagu', 'Song title'),
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () => _run(() async {
                await _service.requestSong(_song.text);
                _song.clear();
              }),
              child: Text(tt('Kirim', 'Send')),
            ),
          ],
        ),
        ValueListenableBuilder<List<SongRequest>>(
          valueListenable: _service.requests,
          builder: (context, list, _) => Column(
            children: [
              for (final r in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.title),
                  subtitle: Text(r.fromName),
                  trailing: isHost
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tt('Putar', 'Play'),
                              icon: const Icon(FluentIcons.play_24_filled, size: 20),
                              onPressed: () => _run(() => _service.playRequest(r)),
                            ),
                            IconButton(
                              tooltip: tt('Hapus', 'Dismiss'),
                              icon: const Icon(FluentIcons.dismiss_24_regular, size: 20),
                              onPressed: () => _run(() => _service.dismissRequest(r)),
                            ),
                          ],
                        )
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: _invite,
          child: Text(tt('Undang teman lewat chat', 'Invite friends by chat')),
        ),
        const SizedBox(height: 20),
        Text(
          tt('Anggota', 'Members'),
          style: TextStyle(color: colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<List<RoomMember>>(
          valueListenable: _service.members,
          builder: (context, list, _) => Column(
            children: [
              for (final m in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(uid: m.uid, name: m.name),
                  title: Text(m.name),
                  trailing: m.isHost
                      ? Text(tt('Host', 'Host'), style: TextStyle(color: colorScheme.primary))
                      : isHost
                          ? IconButton(
                              tooltip: tt('Keluarkan', 'Remove'),
                              icon: const Icon(FluentIcons.dismiss_24_regular, size: 20),
                              onPressed: () => _run(
                                () => _service.kickMember(m.uid),
                              ),
                            )
                          : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ValueListenableBuilder<String?>(
          valueListenable: _service.notice,
          builder: (context, notice, _) => notice == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(notice, style: TextStyle(color: colorScheme.primary)),
                ),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: colorScheme.error,
          ),
          onPressed: () => _run(_service.leaveRoom),
          child: Text(
            isHost ? tt('Tutup ruang', 'Close room') : tt('Keluar dari ruang', 'Leave room'),
          ),
        ),
        const MiniPlayerBottomSpace(),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}
