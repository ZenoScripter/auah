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
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:musify/services/lyrics/lyrics_models.dart';
import 'package:musify/services/lyrics/lyrics_parsers.dart';
import 'package:musify/services/lyrics/lyrics_query.dart';

typedef LyricsGet =
    Future<http.Response> Function(Uri uri, {Map<String, String>? headers});
typedef LyricsPostForm =
    Future<http.Response> Function(
      Uri uri, {
      Map<String, String>? headers,
      Map<String, String>? body,
    });

/// The synced-lyrics sources (everything except LRCLIB and the plain text
/// sites, which live in the lyrics manager). Every method returns null when
/// the song is not found, so the manager just moves on to the next source.
class LyricsProviders {
  LyricsProviders({required this.get, required this.postForm});

  final LyricsGet get;
  final LyricsPostForm postForm;

  /// A hit is only trusted when its length is close to the playing song.
  static const double _toleranceSeconds = 8;

  Future<Lyrics?> fetch(String id, TrackInfo track) async {
    try {
      switch (id) {
        case 'boidu':
          return await _boidu(track);
        case 'unison':
          return await _unison(track);
        case 'lyricsplus':
          return await _lyricsPlus(track);
        case 'netease':
          return await _netease(track);
        case 'qqmusic':
          return await _qqMusic(track);
        case 'kugou':
          return await _kugou(track);
      }
    } catch (_) {
      // A failing source must never break the others.
    }
    return null;
  }

  // ---------------------------------------------------------------- helpers

  String _query(TrackInfo t) =>
      '${cleanTitle(t.title)} ${cleanArtist(t.artist)}'.trim();

  Object? _json(http.Response response) {
    if (response.statusCode != 200) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  T? _bestByDuration<T>(
    Duration? want,
    List<T> items,
    double? Function(T item) seconds,
  ) {
    if (items.isEmpty) return null;
    if (want == null || want.inSeconds <= 0) return items.first;
    T? best;
    var bestDiff = double.infinity;
    for (final item in items) {
      final s = seconds(item);
      if (s == null) continue;
      final diff = (s - want.inMilliseconds / 1000).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = item;
      }
    }
    return bestDiff <= _toleranceSeconds ? best : null;
  }

  Lyrics? _build(
    String name,
    String id,
    List<LyricLine> lines, {
    Duration? trackDuration,
  }) {
    if (lines.isEmpty) return null;
    return Lyrics(
      source: name,
      sourceId: id,
      synced: lines,
      trackDuration: trackDuration,
    );
  }

  String? _decodeBase64Text(String value) {
    try {
      return utf8.decode(base64Decode(value.trim()));
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ Boidu

  Future<Lyrics?> _boidu(TrackInfo t) async {
    final seconds = t.duration?.inSeconds ?? 0;
    if (seconds <= 0) return null;
    final uri = Uri.https('lyrics-api.boidu.dev', '/getLyrics', {
      's': cleanTitle(t.title),
      'a': cleanArtist(t.artist),
      'd': '$seconds',
      if (t.album != null && t.album!.isNotEmpty) 'al': t.album!,
    });
    final data = _json(await get(uri));
    if (data is! Map) return null;
    final ttml = data['ttml'] ?? data['syncedLyrics'] ?? data['lrc'];
    if (ttml is! String || ttml.trim().isEmpty) return null;
    return _build('Boidu', 'boidu', parseLyricsPayload(ttml));
  }

  // ----------------------------------------------------------------- Unison

  Future<Lyrics?> _unison(TrackInfo t) async {
    final params = (t.videoId != null && t.videoId!.isNotEmpty)
        ? {'v': t.videoId!}
        : {
            'song': cleanTitle(t.title),
            'artist': cleanArtist(t.artist),
            if (t.duration != null) 'duration': '${t.duration!.inSeconds}',
          };
    final data = _json(await get(Uri.https('unison.betterlyrics.org', '/lyrics', params)));
    if (data is! Map) return null;
    final inner = data['data'];
    final payload = inner is Map ? inner : data;
    final text = (payload['lyrics'] ?? '').toString();
    if (text.trim().isEmpty) return null;
    if ((payload['format'] ?? '').toString() == 'plain') {
      return Lyrics(source: 'Unison', sourceId: 'unison', plain: text);
    }
    return _build('Unison', 'unison', parseLyricsPayload(text));
  }

  // -------------------------------------------------------------- LyricsPlus

  Future<Lyrics?> _lyricsPlus(TrackInfo t) async {
    final uri = Uri.https('lyricsplus.binimum.org', '/v2/lyrics/get', {
      'title': cleanTitle(t.title),
      'artist': cleanArtist(t.artist),
      if (t.album != null && t.album!.isNotEmpty) 'album': t.album!,
      if (t.duration != null && t.duration!.inSeconds > 0)
        'duration': '${t.duration!.inSeconds}',
    });
    final data = _json(await get(uri));
    if (data is! Map<String, dynamic>) return null;

    final meta = data['metadata'];
    final theirs = meta is Map
        ? parseTtmlTime((meta['totalDuration'] ?? '').toString())
        : null;
    final ours = t.duration;
    if (theirs != null &&
        ours != null &&
        ours.inSeconds > 0 &&
        (theirs - ours).inMilliseconds.abs() > 5000) {
      return null;
    }
    return _build('LyricsPlus', 'lyricsplus', parseKpoe(data), trackDuration: theirs);
  }

  // ---------------------------------------------------------------- Netease

  static const Map<String, String> _neteaseHeaders = {
    'Referer': 'https://music.163.com/',
  };

  Future<Lyrics?> _netease(TrackInfo t) async {
    final search = _json(
      await postForm(
        Uri.parse('https://music.163.com/api/search/get'),
        headers: _neteaseHeaders,
        body: {'s': _query(t), 'type': '1', 'limit': '5', 'offset': '0'},
      ),
    );
    if (search is! Map) return null;
    final result = search['result'];
    final songs = result is Map && result['songs'] is List
        ? (result['songs'] as List).whereType<Map>().toList()
        : <Map>[];
    final hit = _bestByDuration<Map>(t.duration, songs, (s) {
      final d = s['duration'];
      return d is num ? d / 1000 : null;
    });
    final id = hit?['id'];
    if (id == null) return null;

    final lyric = _json(
      await get(
        Uri.parse('https://music.163.com/api/song/lyric?id=$id&lv=1&kv=1&tv=-1'),
        headers: _neteaseHeaders,
      ),
    );
    if (lyric is! Map) return null;
    final lrc = lyric['lrc'];
    final text = lrc is Map ? lrc['lyric']?.toString() : null;
    if (text == null || text.trim().isEmpty) return null;

    final d = hit?['duration'];
    return _build(
      'Netease',
      'netease',
      parseLyricsPayload(text),
      trackDuration: d is num ? Duration(milliseconds: d.round()) : null,
    );
  }

  // --------------------------------------------------------------- QQ Music

  static const Map<String, String> _qqHeaders = {'Referer': 'https://y.qq.com/'};

  Future<Lyrics?> _qqMusic(TrackInfo t) async {
    final found = _json(
      await get(
        Uri.https('c.y.qq.com', '/splcloud/fcgi-bin/smartbox_new.fcg', {
          'format': 'json',
          'key': _query(t),
        }),
        headers: _qqHeaders,
      ),
    );
    if (found is! Map) return null;
    final data = found['data'];
    final song = data is Map ? data['song'] : null;
    final items = song is Map && song['itemlist'] is List
        ? (song['itemlist'] as List).whereType<Map>().toList()
        : <Map>[];
    final mids = [
      for (final s in items)
        if (s['mid'] is String) s['mid'] as String,
    ];
    if (mids.isEmpty) return null;

    final detail = _json(
      await get(
        Uri.https('c.y.qq.com', '/v8/fcg-bin/fcg_play_single_song.fcg', {
          'format': 'json',
          'songmid': mids.join(','),
        }),
        headers: _qqHeaders,
      ),
    );
    if (detail is! Map || detail['data'] is! List) return null;
    final songs = (detail['data'] as List).whereType<Map>().toList();
    final hit = _bestByDuration<Map>(t.duration, songs, (s) {
      final d = s['interval'];
      return d is num ? d.toDouble() : null;
    });
    final mid = hit?['mid'];
    if (mid is! String) return null;

    final lyric = _json(
      await get(
        Uri.https('c.y.qq.com', '/lyric/fcgi-bin/fcg_query_lyric_new.fcg', {
          'songmid': mid,
          'format': 'json',
          'nobase64': '1',
        }),
        headers: _qqHeaders,
      ),
    );
    if (lyric is! Map) return null;
    var raw = (lyric['lyric'] ?? '').toString();
    raw = _decodeBase64Text(raw) ?? raw;
    final d = hit?['interval'];
    return _build(
      'QQ Music',
      'qqmusic',
      parseLyricsPayload(raw),
      trackDuration: d is num ? Duration(seconds: d.round()) : null,
    );
  }

  // ----------------------------------------------------------------- Kugou

  Future<Lyrics?> _kugou(TrackInfo t) async {
    final search = _json(
      await get(
        Uri.https('songsearch.kugou.com', '/song_search_v2', {
          'keyword': _query(t),
          'page': '1',
          'pagesize': '5',
        }),
      ),
    );
    if (search is! Map) return null;
    final data = search['data'];
    final lists = data is Map && data['lists'] is List
        ? (data['lists'] as List).whereType<Map>().toList()
        : <Map>[];
    final hit = _bestByDuration<Map>(t.duration, lists, (s) {
      final d = s['Duration'];
      return d is num ? d.toDouble() : null;
    });
    final hash = hit?['FileHash'];
    if (hash is! String || hash.isEmpty) return null;

    final krc = _json(
      await get(
        Uri.https('krcs.kugou.com', '/search', {
          'ver': '1',
          'man': 'yes',
          'client': 'mobi',
          'hash': hash,
        }),
      ),
    );
    if (krc is! Map || krc['candidates'] is! List) return null;
    final candidates = krc['candidates'] as List;
    if (candidates.isEmpty || candidates.first is! Map) return null;
    final candidate = candidates.first as Map;
    final id = candidate['id']?.toString();
    final accessKey = candidate['accesskey']?.toString();
    if (id == null || accessKey == null) return null;

    final download = _json(
      await get(
        Uri.https('lyrics.kugou.com', '/download', {
          'ver': '1',
          'client': 'pc',
          'id': id,
          'accesskey': accessKey,
          'fmt': 'lrc',
        }),
      ),
    );
    if (download is! Map) return null;
    final text = _decodeBase64Text((download['content'] ?? '').toString());
    if (text == null) return null;
    final d = hit?['Duration'];
    return _build(
      'Kugou',
      'kugou',
      parseLyricsPayload(text.replaceAll('\uFEFF', '')),
      trackDuration: d is num ? Duration(seconds: d.round()) : null,
    );
  }
}
