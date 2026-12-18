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

import 'dart:math';

/// Characters of a room code. No 0/O/1/I, so a code can be read out loud.
const String roomCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const int roomCodeLength = 6;

/// Most songs the host publishes at once (the rest of the queue is not shared).
const int roomQueueLimit = 30;

/// A guest re-seeks only when it is further than this from the host.
const int roomDriftToleranceMs = 1500;

final RegExp roomCodePattern = RegExp(r'^[A-Z0-9]{6}$');

String generateRoomCode(Random random) => List.generate(
  roomCodeLength,
  (_) => roomCodeAlphabet[random.nextInt(roomCodeAlphabet.length)],
).join();

/// Where the host's audio is now: the published position plus the time that
/// passed since it was published (only while the host was playing).
int expectedPositionMs({
  required bool playing,
  required int positionMs,
  required int? publishedAtMs,
  required int nowMs,
  int? durationMs,
}) {
  var value = positionMs;
  if (playing && publishedAtMs != null) {
    final elapsed = nowMs - publishedAtMs;
    if (elapsed > 0) value += elapsed;
  }
  if (durationMs != null && durationMs > 0 && value > durationMs) {
    value = durationMs;
  }
  return value < 0 ? 0 : value;
}

/// Whether the guest must seek to stay with the host.
bool needsSeek(int actualMs, int expectedMs) =>
    (actualMs - expectedMs).abs() > roomDriftToleranceMs;

/// Only the few song fields that travel through the room.
Map<String, dynamic> lightSong(Map song) {
  final out = <String, dynamic>{};
  for (final key in const ['ytid', 'title', 'artist', 'lowResImage', 'highResImage']) {
    final value = song[key];
    if (value != null) out[key] = value.toString();
  }
  final duration = song['duration'];
  if (duration is num) out['duration'] = duration.toInt();
  return out;
}
