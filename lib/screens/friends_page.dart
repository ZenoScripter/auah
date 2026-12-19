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
import 'package:musify/services/friends_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/user_avatar.dart';

/// Friends: find someone by username, accept or decline requests, see and
/// remove friends, block people.
class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final TextEditingController _search = TextEditingController();
  final FriendsService _friends = FriendsService.instance;
  PublicProfile? _found;
  String? _searchError;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _friends.start();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    setState(() {
      _searching = true;
      _searchError = null;
      _found = null;
    });
    try {
      final profile = await _friends.findByUsername(_search.text);
      if (!mounted) return;
      setState(() {
        _found = profile;
        if (profile == null) {
          _searchError = tt('Username tidak ditemukan', 'No user with that username');
        }
      });
    } catch (e) {
      if (mounted) setState(() => _searchError = describeAccountError(e));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String doneText) async {
    try {
      await action();
      if (mounted) showToast(context, doneText);
    } catch (e) {
      if (mounted) showToast(context, describeAccountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tt('Teman', 'Friends'))),
      body: ValueListenableBuilder<bool>(
        valueListenable: AccountService.instance.signedIn,
        builder: (context, signedIn, _) {
          if (!signedIn) {
            return Center(
              child: FilledButton(
                onPressed: () => context.push('/settings/auth'),
                child: Text(tt('Masuk untuk menambah teman', 'Sign in to add friends')),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            children: [
              Text(
                tt('Cari dengan username', 'Find by username'),
                style: TextStyle(color: colorScheme.onSurface, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autocorrect: false,
                      maxLength: 21,
                      onSubmitted: (_) => _find(),
                      decoration: const InputDecoration(
                        prefixText: '@',
                        counterText: '',
                        hintText: 'username',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _searching ? null : _find,
                    child: Text(tt('Cari', 'Search')),
                  ),
                ],
              ),
              if (_searchError != null) ...[
                const SizedBox(height: 10),
                Text(_searchError!, style: TextStyle(color: colorScheme.error)),
              ],
              if (_found != null) ...[
                const SizedBox(height: 12),
                _SearchResult(
                  profile: _found!,
                  onAdd: () => _run(
                    () => _friends.sendRequest(_found!),
                    tt('Permintaan terkirim', 'Request sent'),
                  ),
                  onBlock: () => _run(
                    () => _friends.block(_found!.uid),
                    tt('Pengguna diblokir', 'User blocked'),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              ValueListenableBuilder<List<FriendRequestEntry>>(
                valueListenable: _friends.requests,
                builder: (context, list, _) {
                  final incoming = list.where((r) => r.incoming).toList();
                  final outgoing = list.where((r) => !r.incoming).toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (incoming.isNotEmpty) ...[
                        _Heading(tt('Permintaan masuk', 'Incoming requests')),
                        for (final r in incoming)
                          _Row(
                            leading: UserAvatar(uid: r.uid, name: r.name),
                            title: r.name.isEmpty ? '@${r.username}' : r.name,
                            subtitle: '@${r.username}',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () => _run(
                                    () => _friends.dismissRequest(r),
                                    tt('Permintaan ditolak', 'Request declined'),
                                  ),
                                  child: Text(tt('Tolak', 'Decline')),
                                ),
                                FilledButton(
                                  onPressed: () => _run(
                                    () => _friends.accept(r),
                                    tt('Kalian sekarang berteman', 'You are now friends'),
                                  ),
                                  child: Text(tt('Terima', 'Accept')),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (outgoing.isNotEmpty) ...[
                        _Heading(tt('Permintaan terkirim', 'Sent requests')),
                        for (final r in outgoing)
                          _Row(
                            leading: UserAvatar(uid: r.uid, name: r.name),
                            title: r.name.isEmpty ? '@${r.username}' : r.name,
                            subtitle: '@${r.username} · ${tt('menunggu', 'pending')}',
                            trailing: TextButton(
                              onPressed: () => _run(
                                () => _friends.dismissRequest(r),
                                tt('Permintaan dibatalkan', 'Request cancelled'),
                              ),
                              child: Text(tt('Batalkan', 'Cancel')),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
              _Heading(tt('Teman', 'Friends')),
              ValueListenableBuilder<List<FriendEntry>>(
                valueListenable: _friends.friends,
                builder: (context, list, _) {
                  if (list.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        tt('Belum ada teman. Cari username temanmu di atas.', 'No friends yet. Search a friend\'s username above.'),
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final f in list)
                        _Row(
                          onTap: () => context.push('/settings/user/${f.uid}'),
                          leading: UserAvatar(uid: f.uid, name: f.name),
                          title: f.name.isEmpty ? '@${f.username}' : f.name,
                          subtitle: '@${f.username}',
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'remove') {
                                _run(() => _friends.removeFriend(f.uid), tt('Teman dihapus', 'Friend removed'));
                              } else {
                                _run(() => _friends.block(f.uid), tt('Pengguna diblokir', 'User blocked'));
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'remove', child: Text(tt('Hapus teman', 'Remove friend'))),
                              PopupMenuItem(value: 'block', child: Text(tt('Blokir', 'Block'))),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              const MiniPlayerBottomSpace(),
            ],
          );
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Text(
        text,
        style: TextStyle(color: colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.leading,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget trailing;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final row = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: colorScheme.onSurface, fontWeight: FontWeight.w600)),
                Text(subtitle, style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12.5)),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: row,
    );
  }
}

class _SearchResult extends StatelessWidget {
  const _SearchResult({required this.profile, required this.onAdd, required this.onBlock});

  final PublicProfile profile;
  final VoidCallback onAdd;
  final VoidCallback onBlock;

  @override
  Widget build(BuildContext context) {
    return _Row(
      onTap: () => context.push('/settings/user/${profile.uid}'),
      leading: UserAvatar(uid: profile.uid, name: profile.name),
      title: profile.name.isEmpty ? '@${profile.username}' : profile.name,
      subtitle: profile.bio.isEmpty ? '@${profile.username}' : '@${profile.username} · ${profile.bio}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tt('Blokir', 'Block'),
            onPressed: onBlock,
            icon: const Icon(FluentIcons.dismiss_24_regular, size: 20),
          ),
          FilledButton(onPressed: onAdd, child: Text(tt('Tambah', 'Add'))),
        ],
      ),
    );
  }
}
