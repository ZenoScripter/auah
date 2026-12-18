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
import 'package:musify/services/listen_together_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/skyfy_widgets.dart';

/// Create a room, join one with its code, see who is listening.
class ListenTogetherPage extends StatefulWidget {
  const ListenTogetherPage({super.key});

  @override
  State<ListenTogetherPage> createState() => _ListenTogetherPageState();
}

class _ListenTogetherPageState extends State<ListenTogetherPage> {
  final TextEditingController _code = TextEditingController();
  String? _error;

  ListenTogetherService get _service => ListenTogetherService.instance;

  @override
  void dispose() {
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
                  leading: CircleAvatar(
                    backgroundColor: colorScheme.primary.withValues(alpha: 0.2),
                    child: Text(
                      m.name.isEmpty ? '?' : m.name[0].toUpperCase(),
                      style: TextStyle(color: colorScheme.primary),
                    ),
                  ),
                  title: Text(m.name),
                  trailing: m.isHost
                      ? Text(tt('Host', 'Host'), style: TextStyle(color: colorScheme.primary))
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
