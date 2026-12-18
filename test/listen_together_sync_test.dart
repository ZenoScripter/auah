import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/listen_together_sync.dart';

void main() {
  test('room codes are 6 characters from the readable alphabet', () {
    final code = generateRoomCode(Random(1));
    expect(code, hasLength(roomCodeLength));
    expect(roomCodePattern.hasMatch(code), isTrue);
    expect(code.contains(RegExp('[01IO]')), isFalse);
  });

  test('a playing host moves forward since the last publish', () {
    expect(
      expectedPositionMs(
        playing: true,
        positionMs: 10000,
        publishedAtMs: 1000,
        nowMs: 4000,
      ),
      13000,
    );
  });

  test('a paused host stays where it was published', () {
    expect(
      expectedPositionMs(
        playing: false,
        positionMs: 10000,
        publishedAtMs: 1000,
        nowMs: 4000,
      ),
      10000,
    );
  });

  test('expected position never passes the song length', () {
    expect(
      expectedPositionMs(
        playing: true,
        positionMs: 200000,
        publishedAtMs: 0,
        nowMs: 999999,
        durationMs: 210000,
      ),
      210000,
    );
  });

  test('a guest seeks only when drift is above the tolerance', () {
    expect(needsSeek(10000, 10500), isFalse);
    expect(needsSeek(10000, 12000), isTrue);
    expect(needsSeek(12000, 10000), isTrue);
  });

  test('only light song fields are shared', () {
    final light = lightSong({
      'ytid': 'abc',
      'title': 'T',
      'artist': 'A',
      'duration': 180.7,
      'extras': {'secret': 1},
      'lowResImage': 'x',
    });
    expect(light.keys.toSet(), {'ytid', 'title', 'artist', 'duration', 'lowResImage'});
    expect(light['duration'], 180);
  });
}
