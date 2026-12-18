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

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:musify/services/lyrics/lrc_parser.dart';
import 'package:musify/services/lyrics/lyrics_models.dart';

/// Parses a TTML time such as `1:23.456`, `00:01:23.456`, `83.456s` or
/// `83456ms`. Returns null when it is not a time.
Duration? parseTtmlTime(String input) {
  final value = input.trim();
  if (value.isEmpty) return null;

  if (value.endsWith('ms')) {
    final ms = double.tryParse(value.substring(0, value.length - 2));
    return ms == null ? null : Duration(microseconds: (ms * 1000).round());
  }
  if (value.endsWith('s') && !value.contains(':')) {
    final s = double.tryParse(value.substring(0, value.length - 1));
    return s == null ? null : Duration(microseconds: (s * 1000000).round());
  }

  final parts = value.split(':');
  if (parts.length > 3) return null;
  final seconds = double.tryParse(parts.last);
  if (seconds == null) return null;
  var total = seconds;
  if (parts.length >= 2) {
    final minutes = int.tryParse(parts[parts.length - 2]);
    if (minutes == null) return null;
    total += minutes * 60;
  }
  if (parts.length == 3) {
    final hours = int.tryParse(parts[0]);
    if (hours == null) return null;
    total += hours * 3600;
  }
  return Duration(microseconds: (total * 1000000).round());
}

/// Parses Apple-style TTML (Better Lyrics, Unison, YouTube) into lines, with
/// per-word timing when the `<span begin end>` elements carry it.
List<LyricLine> parseTtml(String xml) {
  final document = html_parser.parse(xml);
  final lines = <LyricLine>[];

  for (final p in document.querySelectorAll('p')) {
    final begin = parseTtmlTime(p.attributes['begin'] ?? '');
    if (begin == null) continue;
    final end = parseTtmlTime(p.attributes['end'] ?? '');

    final words = <LyricWord>[];
    final text = StringBuffer();

    void addSpace() {
      if (words.isNotEmpty && !words.last.text.endsWith(' ')) {
        final last = words.removeLast();
        words.add(LyricWord(last.start, last.end, '${last.text} '));
      }
      if (text.isNotEmpty && !text.toString().endsWith(' ')) text.write(' ');
    }

    void walk(dom.Node node) {
      if (node is dom.Element && node.localName == 'span') {
        final start = parseTtmlTime(node.attributes['begin'] ?? '');
        final stop = parseTtmlTime(node.attributes['end'] ?? '');
        final hasChildSpans = node.children.any((c) => c.localName == 'span');
        if (start != null && stop != null && !hasChildSpans) {
          final word = node.text.replaceAll(RegExp(r'\s+'), ' ');
          if (word.trim().isNotEmpty) {
            words.add(LyricWord(start, stop, word.trim()));
            text.write(word.trim());
          }
          return;
        }
        node.nodes.forEach(walk);
      } else if (node is dom.Text) {
        final value = node.text;
        if (value.trim().isEmpty) {
          addSpace();
        } else if (words.isEmpty) {
          text.write(value.replaceAll(RegExp(r'\s+'), ' '));
        }
      } else if (node is dom.Element) {
        node.nodes.forEach(walk);
      }
    }

    p.nodes.forEach(walk);

    final line = text.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isEmpty) continue;
    lines.add(
      LyricLine(
        begin,
        line,
        end: end,
        words: words.isEmpty ? null : List.unmodifiable(words),
      ),
    );
  }

  lines.sort((a, b) => a.start.compareTo(b.start));
  return lines;
}

final RegExp _lineTag = RegExp(r'^\s*\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final RegExp _wordTagWithText = RegExp(
  r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>([^<]*)',
);

Duration _lrcTime(String min, String sec, String? fraction) {
  var millis = 0;
  if (fraction != null) {
    final padded = fraction.padRight(3, '0').substring(0, 3);
    millis = int.parse(padded);
  }
  return Duration(
    minutes: int.parse(min),
    seconds: int.parse(sec),
    milliseconds: millis,
  );
}

/// Parses enhanced LRC (`[mm:ss.xx]<mm:ss.xx>word <mm:ss.xx>word`). Lines
/// without word tags become plain synced lines.
List<LyricLine> parseEnhancedLrc(String input) {
  final lines = <LyricLine>[];

  for (final raw in input.split(RegExp(r'\r?\n'))) {
    final head = _lineTag.firstMatch(raw);
    if (head == null) continue;
    final start = _lrcTime(head.group(1)!, head.group(2)!, head.group(3));
    final rest = raw.substring(head.end);

    final tokens = _wordTagWithText.allMatches(rest).toList();
    if (tokens.isEmpty) {
      final text = rest.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty) lines.add(LyricLine(start, text));
      continue;
    }

    final words = <LyricWord>[];
    Duration? lineEnd;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final wordStart = _lrcTime(t.group(1)!, t.group(2)!, t.group(3));
      final wordText = t.group(4) ?? '';
      if (wordText.trim().isEmpty) {
        // A tag without text marks the end of the previous word.
        lineEnd = wordStart;
        continue;
      }
      final next = i + 1 < tokens.length
          ? _lrcTime(
              tokens[i + 1].group(1)!,
              tokens[i + 1].group(2)!,
              tokens[i + 1].group(3),
            )
          : wordStart + const Duration(milliseconds: 500);
      words.add(LyricWord(wordStart, next, wordText.replaceAll(RegExp(r'\s+'), ' ')));
    }

    final text = words.map((w) => w.text).join().trim();
    if (text.isEmpty) continue;
    lines.add(
      LyricLine(
        start,
        text,
        end: lineEnd ?? words.last.end,
        words: words.isEmpty ? null : List.unmodifiable(words),
      ),
    );
  }

  lines.sort((a, b) => a.start.compareTo(b.start));
  return lines;
}

/// Parses the KPOE JSON of LyricsPlus (`type` is `Word` or `Line`, times are
/// milliseconds).
List<LyricLine> parseKpoe(Map<String, dynamic> json) {
  final raw = json['lyrics'];
  if (raw is! List) return const <LyricLine>[];
  final wordTimed = json['type']?.toString() == 'Word';
  final lines = <LyricLine>[];

  Duration ms(Object? value) {
    final n = value is num ? value : num.tryParse('$value') ?? 0;
    return Duration(milliseconds: n.round());
  }

  for (final item in raw) {
    if (item is! Map) continue;
    final text = (item['text'] ?? '').toString().trim();
    if (text.isEmpty) continue;
    final start = ms(item['time']);
    final end = start + ms(item['duration']);

    List<LyricWord>? words;
    final syllabus = item['syllabus'];
    if (wordTimed && syllabus is List && syllabus.isNotEmpty) {
      words = [
        for (final s in syllabus)
          if (s is Map && (s['text'] ?? '').toString().isNotEmpty)
            LyricWord(
              ms(s['time']),
              ms(s['time']) + ms(s['duration']),
              s['text'].toString(),
            ),
      ];
      if (words.isEmpty) words = null;
    }
    lines.add(LyricLine(start, text, end: end, words: words));
  }

  lines.sort((a, b) => a.start.compareTo(b.start));
  return lines;
}

/// Detects the format of [raw] (TTML, KPOE JSON, enhanced LRC or LRC) and
/// parses it. Returns an empty list when nothing usable was found.
List<LyricLine> parseLyricsPayload(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return const <LyricLine>[];

  if (value.startsWith('<')) return parseTtml(value);

  if (value.startsWith('{')) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, dynamic>) return parseKpoe(decoded);
    } catch (_) {}
    return const <LyricLine>[];
  }

  if (_wordTagWithText.hasMatch(value)) {
    final enhanced = parseEnhancedLrc(value);
    if (enhanced.isNotEmpty) return enhanced;
  }
  return parseLrc(value);
}
