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

import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:musify/services/settings_manager.dart';

/// Liquid glass look for bars: the content behind them is blurred and tinted.
/// Off by default; the user switches it in Settings, Appearance.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: liquidGlassEnabled,
      builder: (context, on, _) {
        if (!on) return child;
        final theme = Theme.of(context);
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.5),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                ),
              ),
              // The navigation bar must not paint its own solid background.
              child: Theme(
                data: theme.copyWith(
                  navigationBarTheme: theme.navigationBarTheme.copyWith(
                    backgroundColor: Colors.transparent,
                  ),
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Rounded glass surface (mini player). Off: just the child.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.borderRadius, required this.child});

  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: liquidGlassEnabled,
      builder: (context, on, _) {
        if (!on) return child;
        return ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: child,
          ),
        );
      },
    );
  }
}
