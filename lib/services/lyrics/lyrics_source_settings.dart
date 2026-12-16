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

import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// How precisely a source times its lyrics.
enum LyricsKind { wordByWord, synced, plain }

class LyricsSourceInfo {
  const LyricsSourceInfo({
    required this.id,
    required this.name,
    required this.kind,
    required this.descriptionId,
    required this.descriptionEn,
  });

  final String id;
  final String name;
  final LyricsKind kind;
  final String descriptionId;
  final String descriptionEn;
}

/// Every lyrics source Skyfy can ask, in the default order.
const List<LyricsSourceInfo> lyricsSourceCatalog = [
  LyricsSourceInfo(
    id: 'boidu',
    name: 'Boidu',
    kind: LyricsKind.wordByWord,
    descriptionId: 'Database Better Lyrics. Per kata, untuk lagu yang pernah dicari.',
    descriptionEn: 'The Better Lyrics database. Word by word, for songs looked up before.',
  ),
  LyricsSourceInfo(
    id: 'unison',
    name: 'Unison',
    kind: LyricsKind.wordByWord,
    descriptionId: 'Lirik komunitas Better Lyrics, pas dengan video yang diputar.',
    descriptionEn: "Better Lyrics' community lyrics, timed to the exact video.",
  ),
  LyricsSourceInfo(
    id: 'lyricsplus',
    name: 'LyricsPlus',
    kind: LyricsKind.wordByWord,
    descriptionId: 'Lirik gaya Apple Music, per kata.',
    descriptionEn: 'Apple Music style lyrics, word by word.',
  ),
  LyricsSourceInfo(
    id: 'lrclib',
    name: 'LRCLIB',
    kind: LyricsKind.synced,
    descriptionId: 'Pustaka terbuka lirik tersinkron. Cakupan terluas.',
    descriptionEn: 'Open library of synced lyrics. The widest coverage.',
  ),
  LyricsSourceInfo(
    id: 'netease',
    name: 'Netease',
    kind: LyricsKind.synced,
    descriptionId: 'Katalog besar lagu Mandarin.',
    descriptionEn: 'Large Chinese catalogue.',
  ),
  LyricsSourceInfo(
    id: 'qqmusic',
    name: 'QQ Music',
    kind: LyricsKind.synced,
    descriptionId: 'Katalog Mandarin, kuat di Mandopop dan Cantopop.',
    descriptionEn: 'Chinese catalogue, strong on Mandopop and Cantopop.',
  ),
  LyricsSourceInfo(
    id: 'kugou',
    name: 'Kugou',
    kind: LyricsKind.synced,
    descriptionId: 'Katalog Mandarin lain untuk lagu yang tidak ada di tempat lain.',
    descriptionEn: 'Another Chinese catalogue for songs found nowhere else.',
  ),
  LyricsSourceInfo(
    id: 'plain',
    name: 'Situs lirik / Lyric sites',
    kind: LyricsKind.plain,
    descriptionId: 'lyrics.ovh, paroles.net, lyricsmania. Teks biasa tanpa waktu.',
    descriptionEn: 'lyrics.ovh, paroles.net, lyricsmania. Plain text without timing.',
  ),
];

LyricsSourceInfo? lyricsSourceInfo(String id) {
  for (final info in lyricsSourceCatalog) {
    if (info.id == id) return info;
  }
  return null;
}

class LyricsSourceSetting {
  const LyricsSourceSetting(this.id, this.enabled);

  final String id;
  final bool enabled;
}

const String _storageKey = 'lyricsSources';

List<LyricsSourceSetting> _defaults() => [
  for (final info in lyricsSourceCatalog) LyricsSourceSetting(info.id, true),
];

List<LyricsSourceSetting> _load() {
  try {
    final raw = Hive.box('settings').get(_storageKey);
    if (raw is List) {
      final seen = <String>{};
      final result = <LyricsSourceSetting>[];
      for (final entry in raw) {
        final parts = entry.toString().split(':');
        if (parts.length != 2) continue;
        final id = parts[0];
        if (lyricsSourceInfo(id) == null || !seen.add(id)) continue;
        result.add(LyricsSourceSetting(id, parts[1] == '1'));
      }
      // Sources added in a newer version go to the end, enabled.
      for (final info in lyricsSourceCatalog) {
        if (!seen.contains(info.id)) result.add(LyricsSourceSetting(info.id, true));
      }
      if (result.isNotEmpty) return result;
    }
  } catch (_) {}
  return _defaults();
}

/// The user's order and on/off choice for the lyrics sources.
final ValueNotifier<List<LyricsSourceSetting>> lyricsSourceSettings =
    ValueNotifier<List<LyricsSourceSetting>>(_load());

/// Enabled source ids, in the order they are asked.
List<String> activeLyricsSourceIds() => [
  for (final s in lyricsSourceSettings.value)
    if (s.enabled) s.id,
];

Future<void> saveLyricsSourceSettings(List<LyricsSourceSetting> value) async {
  lyricsSourceSettings.value = List.unmodifiable(value);
  try {
    await Hive.box('settings').put(_storageKey, [
      for (final s in value) '${s.id}:${s.enabled ? 1 : 0}',
    ]);
  } catch (_) {}
}

Future<void> resetLyricsSourceSettings() => saveLyricsSourceSettings(_defaults());

const String _choiceKey = 'lyricsSourceChoices';

/// The source the user picked for this song on the player, or null (automatic).
String? readLyricsSourceChoice(String songId) {
  if (songId.isEmpty) return null;
  try {
    final raw = Hive.box('settings').get(_choiceKey);
    if (raw is Map) {
      final value = raw[songId];
      if (value is String && lyricsSourceInfo(value) != null) return value;
    }
  } catch (_) {}
  return null;
}

Future<void> writeLyricsSourceChoice(String songId, String? sourceId) async {
  if (songId.isEmpty) return;
  try {
    final box = Hive.box('settings');
    final raw = box.get(_choiceKey);
    final map = Map<String, dynamic>.from(
      raw is Map ? raw : const <String, dynamic>{},
    )..remove(songId);
    if (sourceId != null) map[songId] = sourceId;
    while (map.length > 500) {
      map.remove(map.keys.first);
    }
    await box.put(_choiceKey, map);
  } catch (_) {}
}
