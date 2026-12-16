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

import 'package:material_ui/material_ui.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/lyrics/lyrics_source_settings.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';

/// Order and on/off switch of every lyrics source.
class LyricsSourcesPage extends StatelessWidget {
  const LyricsSourcesPage({super.key});

  Future<void> _save(List<LyricsSourceSetting> list) async {
    await saveLyricsSourceSettings(list);
    resetLyricsCache();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tt('Sumber lirik', 'Lyrics sources'))),
      body: ValueListenableBuilder<List<LyricsSourceSetting>>(
        valueListenable: lyricsSourceSettings,
        builder: (context, items, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        tt(
                          'Ditanya dari atas ke bawah. Lirik tersinkron dari sumber mana pun mengalahkan teks biasa dari sumber di atasnya, dan sumber yang dimatikan tidak pernah ditanya.',
                          'Asked from the top down. Synced lyrics from any source beat plain text from one above it, and a source that is turned off is never asked.',
                        ),
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () async {
                        await resetLyricsSourceSettings();
                        resetLyricsCache();
                      },
                      child: Text(tt('Atur ulang', 'Reset order')),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  itemCount: items.length,
                  footer: const MiniPlayerBottomSpace(),
                  onReorderItem: (oldIndex, newIndex) {
                    final list = [...items];
                    final item = list.removeAt(oldIndex);
                    var insertIndex = newIndex;
                    if (insertIndex < 0) insertIndex = 0;
                    if (insertIndex > list.length) insertIndex = list.length;
                    list.insert(insertIndex, item);
                    _save(list);
                  },
                  itemBuilder: (context, index) {
                    final setting = items[index];
                    return _SourceTile(
                      key: ValueKey(setting.id),
                      index: index,
                      setting: setting,
                      onChanged: (enabled) {
                        final list = [...items];
                        list[index] = LyricsSourceSetting(setting.id, enabled);
                        _save(list);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    super.key,
    required this.index,
    required this.setting,
    required this.onChanged,
  });

  final int index;
  final LyricsSourceSetting setting;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final info = lyricsSourceInfo(setting.id);
    if (info == null) return const SizedBox.shrink();

    final (label, strong) = switch (info.kind) {
      LyricsKind.wordByWord => (tt('PER KATA', 'WORD BY WORD'), true),
      LyricsKind.synced => (tt('SINKRON', 'SYNCED'), false),
      LyricsKind.plain => (tt('TEKS', 'PLAIN'), false),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 12, 12, 12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 2; i++) ...[
                      Container(
                        width: 18,
                        height: 2.5,
                        decoration: BoxDecoration(
                          color: colorScheme.onSurfaceVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      if (i == 0) const SizedBox(height: 5),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: colorScheme.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: setting.enabled ? 1 : 0.5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          info.name,
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: strong
                                ? colorScheme.primary.withValues(alpha: 0.18)
                                : colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: strong
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tt(info.descriptionId, info.descriptionEn),
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Switch(value: setting.enabled, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
