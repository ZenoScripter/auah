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

/// Document id of a friend request from [fromUid] to [toUid]. One id per
/// direction, so the same request can not be stored twice.
String friendRequestId(String fromUid, String toUid) => '${fromUid}_$toUid';

/// Why a friend request can not be sent, or null when it can.
String? friendRequestBlocker({
  required String me,
  required String target,
  required bool alreadyFriends,
  required bool requestAlreadySent,
  required bool requestAlreadyReceived,
  required bool blockedByTarget,
}) {
  if (target.isEmpty) return 'empty';
  if (target == me) return 'self';
  if (alreadyFriends) return 'friends';
  if (requestAlreadySent) return 'sent';
  if (requestAlreadyReceived) return 'received';
  if (blockedByTarget) return 'blocked';
  return null;
}

final RegExp usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');
