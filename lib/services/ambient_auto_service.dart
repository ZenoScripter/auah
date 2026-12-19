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

import 'package:battery_plus/battery_plus.dart';
import 'package:musify/services/router_service.dart';
import 'package:musify/services/settings_manager.dart';

/// Opens the ambient clock by itself when the phone starts charging, if the
/// user switched that on in Settings.
class AmbientAutoService {
  AmbientAutoService._();

  static StreamSubscription<BatteryState>? _sub;
  static bool _opening = false;

  static void start() {
    if (_sub != null) return;
    try {
      _sub = Battery().onBatteryStateChanged.listen((state) {
        if (state != BatteryState.charging) return;
        if (!ambientAutoCharging.value || _opening) return;
        _opening = true;
        try {
          NavigationManager.router.push('/settings/ambient');
        } finally {
          Future<void>.delayed(const Duration(seconds: 2), () => _opening = false);
        }
      });
    } catch (_) {
      // No battery information on this platform.
    }
  }
}
