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

import 'package:flutter/services.dart';
import 'package:musify/main.dart' show audioHandler;

/// Sends what is playing to the Android home screen widget. On platforms
/// without the widget (desktop) the channel is missing and this does nothing.
class HomeWidgetBridge {
  HomeWidgetBridge._();

  static const MethodChannel _channel = MethodChannel('skyfy/widget');
  static bool _started = false;

  static void start() {
    if (_started) return;
    _started = true;
    // Lives for the whole app session, so the subscriptions are never cancelled.
    // ignore: cancel_subscriptions
    audioHandler.mediaItem.listen((_) => _push());
    // ignore: cancel_subscriptions
    audioHandler.playbackState.listen((_) => _push());
    unawaited(_push());
  }

  static Future<void> _push() async {
    final item = audioHandler.mediaItem.value;
    try {
      await _channel.invokeMethod<void>('update', {
        'title': item?.title ?? 'Skyfy',
        'artist': item?.artist ?? '',
        'playing': audioHandler.playbackState.value.playing,
      });
    } catch (_) {
      // Widget not available on this platform.
    }
  }
}
