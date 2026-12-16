import 'dart:async';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart';
import 'package:musify/services/account_service.dart';
import 'package:musify/services/listen_together_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/skyfy_backdrop.dart';

class ListenTogetherPage extends StatefulWidget {
  const ListenTogetherPage({super.key});

  @override
  State<ListenTogetherPage> createState() => _ListenTogetherPageState();
}

class _ListenTogetherPageState extends State<ListenTogetherPage> {
  final _joinController = TextEditingController();
  bool _allowMemberControl = true;
  bool _busy = false;

  @override
  void dispose() {
    _joinController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      await ListenTogetherService.instance
          .createRoom(allowMemberControl: _allowMemberControl);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      await ListenTogetherService.instance.joinRoom(_joinController.text);
      _joinController.clear();
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    await ListenTogetherService.instance.leaveRoom();
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showToast(context, tt('Kode ruang disalin', 'Room code copied'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('Listen Together', 'Listen Together')),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const SkyfyBackdrop(height: 340),
          ValueListenableBuilder<bool>(
            valueListenable: AccountService.instance.signedIn,
            builder: (context, signedIn, _) {
              if (!signedIn) {
                return _buildSignIn(context);
              }
              return ValueListenableBuilder<String?>(
                valueListenable: ListenTogetherService.instance.roomCode,
                builder: (context, code, _) {
                  if (code == null) return _buildCreateJoin(context);
                  return _buildActiveRoom(context, code, colorScheme);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSignIn(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.people_24_regular, size: 52),
            const SizedBox(height: 16),
            Text(
              tt('Masuk untuk mendengarkan bersama',
                  'Sign in to listen together'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push('/settings/auth'),
              child: Text(tt('Masuk atau daftar', 'Sign in or sign up')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateJoin(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tt('Buat ruang', 'Create a room'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tt('Kontrol untuk anggota',
                    'Member playback controls')),
                subtitle: Text(tt(
                  'Anggota boleh putar, jeda, lewati, dan geser lagu',
                  'Members can play, pause, skip and seek',
                )),
                value: _allowMemberControl,
                onChanged: (value) =>
                    setState(() => _allowMemberControl = value),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _create,
                  icon: const Icon(FluentIcons.people_add_24_regular),
                  label: Text(tt('Buat ruang', 'Create room')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tt('Gabung ruang', 'Join a room'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _joinController,
                textCapitalization: TextCapitalization.characters,
                maxLength: 6,
                onSubmitted: (_) {
                  if (!_busy) unawaited(_join());
                },
                decoration: InputDecoration(
                  hintText: tt('Kode 6 karakter', '6-character code'),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _join,
                  icon: const Icon(FluentIcons.sign_out_24_regular),
                  label: Text(tt('Gabung', 'Join')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveRoom(
    BuildContext context,
    String code,
    ColorScheme colorScheme,
  ) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              12,
            ),
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _copyCode(code),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 20,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(
                        tt('Kode ruang', 'Room code'),
                        style: TextStyle(
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        code,
                        style: TextStyle(
                          color: colorScheme.onPrimaryContainer,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tt('Ketuk untuk menyalin',
                            'Tap to copy'),
                        style: TextStyle(
                          color: colorScheme.onPrimaryContainer,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<Map<String, dynamic>?>(
                valueListenable: ListenTogetherService.instance.room,
                builder: (context, room, _) {
                  if (room == null) return const SizedBox.shrink();
                  final host = room['hostName']?.toString() ?? 'Host';
                  final allow = room['allowMemberControl'] == true;
                  final isHost =
                      ListenTogetherService.instance.isHost;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh
                          .withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tt('Dipandu oleh', 'Hosted by'),
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          host,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (isHost) ...[
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(tt('Kontrol untuk anggota',
                                'Member playback controls')),
                            value: allow,
                            onChanged: (value) async {
                              await ListenTogetherService.instance
                                  .setAllowMemberControl(value);
                            },
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(
                tt('Anggota', 'Members'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<List<Map<String, dynamic>>>(
                valueListenable: ListenTogetherService.instance.members,
                builder: (context, members, _) {
                  if (members.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    children: members
                        .map(
                          (member) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              child: Text(
                                () {
                                  final name =
                                      member['displayName']?.toString() ?? '';
                                  return name.isEmpty
                                      ? '?'
                                      : name.substring(0, 1).toUpperCase();
                                }(),
                              ),
                            ),
                            title: Text(
                              member['displayName']?.toString() ??
                                  'Skyfy User',
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
        _buildPlaybackBar(context, colorScheme),
      ],
    );
  }

  Widget _buildPlaybackBar(BuildContext context, ColorScheme colorScheme) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      color: colorScheme.surface,
      child: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: ListenTogetherService.instance.room,
        builder: (context, room, _) {
          final canControl = ListenTogetherService.instance.canControl;
          final state = room?['state'] as Map<String, dynamic>?;
          final playing = state?['isPlaying'] == true;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: tt('Lagu sebelumnya', 'Previous'),
                onPressed: canControl
                    ? () => ListenTogetherService.instance
                        .sendCommand('previous')
                    : null,
                icon: const Icon(FluentIcons.previous_24_regular),
              ),
              IconButton(
                tooltip: playing ? tt('Jeda', 'Pause') : tt('Putar', 'Play'),
                onPressed: canControl
                    ? () => ListenTogetherService.instance
                        .sendCommand(playing ? 'pause' : 'play')
                    : null,
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(
                  playing
                      ? FluentIcons.pause_24_regular
                      : FluentIcons.play_24_regular,
                ),
              ),
              IconButton(
                tooltip: tt('Lagu berikutnya', 'Next'),
                onPressed: canControl
                    ? () => ListenTogetherService.instance.sendCommand('next')
                    : null,
                icon: const Icon(FluentIcons.next_24_regular),
              ),
              TextButton.icon(
                onPressed: _leave,
                icon: const Icon(FluentIcons.sign_out_24_regular),
                label: Text(tt('Keluar', 'Leave')),
              ),
            ],
          );
        },
      ),
    );
  }
}
