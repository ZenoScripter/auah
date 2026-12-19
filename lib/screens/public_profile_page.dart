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

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/account_service.dart';
import 'package:musify/services/friends_service.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/user_avatar.dart';

/// Public profile of a user: photo, name, bio, followers and following, and
/// the buttons to follow and to add as a friend.
class PublicProfilePage extends StatefulWidget {
  const PublicProfilePage({super.key, required this.uid});

  final String uid;

  @override
  State<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends State<PublicProfilePage> {
  final FriendsService _friends = FriendsService.instance;
  PublicProfile? _profile;
  bool _loading = true;
  bool _following = false;
  int _followers = 0;
  int _followingCount = 0;
  String? _error;

  bool get _isMe => AccountService.instance.uid == widget.uid;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _friends.profileOf(widget.uid);
      final counts = await _friends.followCounts(widget.uid);
      final following = _isMe ? false : await _friends.isFollowing(widget.uid);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _followers = counts.followers;
        _followingCount = counts.following;
        _following = following;
        if (profile == null) _error = tt('Profil tidak ditemukan', 'Profile not found');
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeAccountError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleFollow() async {
    try {
      if (_following) {
        await _friends.unfollow(widget.uid);
      } else {
        await _friends.follow(widget.uid);
      }
      await _load();
    } catch (e) {
      if (mounted) showToast(context, describeAccountError(e));
    }
  }

  Future<void> _addFriend() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      await _friends.sendRequest(profile);
      if (mounted) showToast(context, tt('Permintaan terkirim', 'Request sent'));
    } catch (e) {
      if (mounted) showToast(context, describeAccountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = _profile;

    return Scaffold(
      appBar: AppBar(title: Text(tt('Profil', 'Profile'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: colorScheme.error)))
              : profile == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                      children: [
                        Center(
                          child: UserAvatar(
                            uid: profile.uid,
                            name: profile.name,
                            size: 104,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Text(
                            profile.name.isEmpty ? '@${profile.username}' : profile.name,
                            style: TextStyle(
                              color: colorScheme.onSurface,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Center(
                          child: Text(
                            '@${profile.username}',
                            style: TextStyle(color: colorScheme.onSurfaceVariant),
                          ),
                        ),
                        if (profile.bio.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            profile.bio,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colorScheme.onSurface, height: 1.5),
                          ),
                        ],
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Expanded(child: _Stat(label: tt('Pengikut', 'Followers'), value: _followers)),
                            Expanded(child: _Stat(label: tt('Mengikuti', 'Following'), value: _followingCount)),
                          ],
                        ),
                        const SizedBox(height: 24),
                        if (!_isMe) ...[
                          FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                            onPressed: _toggleFollow,
                            child: Text(_following ? tt('Berhenti mengikuti', 'Unfollow') : tt('Ikuti', 'Follow')),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                            onPressed: () => context.push('/settings/chat/${widget.uid}'),
                            child: Text(tt('Kirim pesan', 'Send message')),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                            onPressed: _addFriend,
                            child: Text(tt('Tambah teman', 'Add friend')),
                          ),
                        ] else
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                            onPressed: () => context.push('/settings/auth'),
                            child: Text(tt('Edit profil', 'Edit profile')),
                          ),
                      ],
                    ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(color: colorScheme.onSurface, fontSize: 20, fontWeight: FontWeight.w800),
        ),
        Text(label, style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13)),
      ],
    );
  }
}
