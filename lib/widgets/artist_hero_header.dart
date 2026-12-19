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

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/utilities/artwork_provider.dart';

/// Artist header: a round portrait on a soft colour glow, the name, the
/// monthly listeners and a bio that can be opened in full.
class ArtistHeroHeader extends StatefulWidget {
  const ArtistHeroHeader({
    super.key,
    required this.name,
    this.image,
    this.monthlyListeners,
    this.description,
    this.listenersLabel = 'monthly listeners',
    this.artistLabel = 'Artist',
  });

  final String name;
  final String? image;
  final String? monthlyListeners;
  final String? description;
  final String listenersLabel;
  final String artistLabel;

  @override
  State<ArtistHeroHeader> createState() => _ArtistHeroHeaderState();
}

class _ArtistHeroHeaderState extends State<ArtistHeroHeader> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final image = widget.image;
    final bio = widget.description?.trim() ?? '';

    final portrait = Container(
      width: 168,
      height: 168,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.35),
            blurRadius: 32,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipOval(
        child: image == null || image.isEmpty
            ? ColoredBox(
                color: colorScheme.primaryContainer,
                child: Icon(FluentIcons.person_24_filled, size: 72, color: colorScheme.onPrimaryContainer),
              )
            : Image(
                image: ArtworkProvider.get(image),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => ColoredBox(
                  color: colorScheme.primaryContainer,
                  child: Icon(FluentIcons.person_24_filled, size: 72, color: colorScheme.onPrimaryContainer),
                ),
              ),
      ),
    );

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colorScheme.primary.withValues(alpha: 0.28),
                  colorScheme.surface,
                ],
                stops: const [0, 0.85],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            children: [
              portrait,
              const SizedBox(height: 18),
              Text(
                widget.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Chip(icon: FluentIcons.person_24_regular, text: widget.artistLabel),
                  if (widget.monthlyListeners != null && widget.monthlyListeners!.isNotEmpty)
                    _Chip(
                      icon: FluentIcons.music_note_2_24_regular,
                      text: '${widget.monthlyListeners} ${widget.listenersLabel}',
                    ),
                ],
              ),
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Text(
                      bio,
                      textAlign: TextAlign.center,
                      maxLines: _expanded ? null : 3,
                      overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.5,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colorScheme.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorScheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
