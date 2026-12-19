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
import 'dart:ui' show FontFeature;

import 'package:audio_service/audio_service.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/main.dart' show audioHandler;
import 'package:musify/utilities/skyfy_text.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Full-screen clock that keeps the screen on.
///
/// - Layar malam: a dim, warm clock for going to sleep (tap to show/hide info).
/// - Mode ambient: a bigger clock with the song playing now and the battery,
///   meant for a phone on a charger or a desk.
class NightClockPage extends StatefulWidget {
  const NightClockPage({super.key, required this.ambient});

  final bool ambient;

  @override
  State<NightClockPage> createState() => _NightClockPageState();
}

class _NightClockPageState extends State<NightClockPage> {
  Timer? _ticker;
  DateTime _now = DateTime.now();
  bool _chromeVisible = false;
  BatteryState _battery = BatteryState.unknown;
  int _level = -1;
  StreamSubscription<BatteryState>? _batterySub;
  final Battery _batteryApi = Battery();

  static const List<String> _daysId = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  static const List<String> _daysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const List<String> _monthsId = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli',
    'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];
  static const List<String> _monthsEn = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _loadBattery();
  }

  Future<void> _loadBattery() async {
    try {
      final state = await _batteryApi.batteryState;
      final level = await _batteryApi.batteryLevel;
      if (!mounted) return;
      setState(() {
        _battery = state;
        _level = level;
      });
      _batterySub = _batteryApi.onBatteryStateChanged.listen((s) async {
        final newLevel = await _batteryApi.batteryLevel;
        if (mounted) setState(() {
          _battery = s;
          _level = newLevel;
        });
      });
    } catch (_) {
      // Battery info is optional; the clock works without it.
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _batterySub?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final isId = tt('id', 'en') == 'id';
    final day = (isId ? _daysId : _daysEn)[_now.weekday - 1];
    final month = (isId ? _monthsId : _monthsEn)[_now.month - 1];
    final time = '${_two(_now.hour)}:${_two(_now.minute)}';
    final warm = const Color(0xFFB98A6E);
    final dim = widget.ambient ? const Color(0xFFEDE7F6) : warm.withValues(alpha: 0.75);

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _chromeVisible = !_chromeVisible),
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$day, ${_now.day} $month',
                      style: TextStyle(color: dim.withValues(alpha: 0.7), fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      time,
                      style: TextStyle(
                        color: dim,
                        fontSize: widget.ambient ? 120 : 110,
                        fontWeight: FontWeight.w300,
                        letterSpacing: -4,
                        height: 1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (widget.ambient) ...[
                      const SizedBox(height: 28),
                      StreamBuilder<MediaItem?>(
                        stream: audioHandler.mediaItem,
                        builder: (context, snapshot) {
                          final item = snapshot.data;
                          if (item == null) return const SizedBox.shrink();
                          return Column(
                            children: [
                              Text(item.title, style: TextStyle(color: dim, fontSize: 18, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text(item.artist ?? '', style: TextStyle(color: dim.withValues(alpha: 0.7))),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              if (_chromeVisible)
                Positioned(
                  top: 8,
                  left: 8,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(FluentIcons.dismiss_24_regular, color: dim),
                  ),
                ),
              if (_chromeVisible && _level >= 0)
                Positioned(
                  bottom: 24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Text(
                      tt(
                        _battery == BatteryState.charging ? 'Sedang dicas · $_level%' : 'Baterai $_level%',
                        _battery == BatteryState.charging ? 'Charging · $_level%' : 'Battery $_level%',
                      ),
                      style: TextStyle(color: dim.withValues(alpha: 0.7)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
