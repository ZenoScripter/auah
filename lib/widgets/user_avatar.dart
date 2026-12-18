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

import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:musify/services/friends_service.dart';

/// Round avatar of a user: their profile photo, or their initial when there is
/// none (or it can not be loaded).
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.uid, required this.name, this.size = 40});

  final String uid;
  final String name;
  final double size;

  Uint8List? _decode(String? dataUrl) {
    if (dataUrl == null || dataUrl.isEmpty) return null;
    try {
      final data = dataUrl.contains(',') ? dataUrl.split(',').last : dataUrl;
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final initial = (name.trim().isEmpty ? '?' : name.trim()[0]).toUpperCase();

    return FutureBuilder<String?>(
      future: FriendsService.instance.photoFor(uid),
      builder: (context, snapshot) {
        final bytes = _decode(snapshot.data);
        return CircleAvatar(
          radius: size / 2,
          backgroundColor: colorScheme.primary.withValues(alpha: 0.2),
          backgroundImage: bytes == null ? null : MemoryImage(bytes),
          child: bytes == null
              ? Text(
                  initial,
                  style: TextStyle(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: size * 0.4,
                  ),
                )
              : null,
        );
      },
    );
  }
}
