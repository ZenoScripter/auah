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

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/lyrics/lyrics_parsers.dart';

void main() {
  test('parses TTML times', () {
    expect(
      parseTtmlTime('1:23.456'),
      const Duration(minutes: 1, seconds: 23, milliseconds: 456),
    );
    expect(
      parseTtmlTime('83.5s'),
      const Duration(seconds: 83, milliseconds: 500),
    );
    expect(parseTtmlTime('abc'), isNull);
  });

  test('parses word-by-word TTML', () {
    const ttml =
        '<tt><body><div><p begin="0:01.000" end="0:03.000">'
        '<span begin="0:01.000" end="0:01.500">Hello</span> '
        '<span begin="0:01.500" end="0:02.000">world</span>'
        '</p></div></body></tt>';
    final lines = parseTtml(ttml);

    expect(lines, hasLength(1));
    expect(lines.first.text, 'Hello world');
    expect(lines.first.words, hasLength(2));
    expect(lines.first.words!.first.start, const Duration(seconds: 1));
    expect(lines.first.end, const Duration(seconds: 3));
  });

  test('parses enhanced LRC with word tags', () {
    final lines = parseEnhancedLrc(
      '[00:01.00]<00:01.00>Hel<00:01.50>lo <00:02.00>',
    );

    expect(lines, hasLength(1));
    expect(lines.first.text, 'Hello');
    expect(lines.first.words, hasLength(2));
    expect(lines.first.end, const Duration(seconds: 2));
  });

  test('parses KPOE JSON from LyricsPlus', () {
    final lines = parseKpoe({
      'type': 'Word',
      'lyrics': [
        {
          'time': 1000,
          'duration': 2000,
          'text': 'Hi there',
          'syllabus': [
            {'time': 1000, 'duration': 500, 'text': 'Hi '},
            {'time': 1500, 'duration': 500, 'text': 'there'},
          ],
        },
      ],
    });

    expect(lines, hasLength(1));
    expect(lines.first.start, const Duration(seconds: 1));
    expect(lines.first.words, hasLength(2));
  });

  test('detects the format of a payload', () {
    expect(parseLyricsPayload('[00:01.00]hi'), hasLength(1));
    expect(parseLyricsPayload(''), isEmpty);
    expect(parseLyricsPayload('{"lyrics": []}'), isEmpty);
  });
}
