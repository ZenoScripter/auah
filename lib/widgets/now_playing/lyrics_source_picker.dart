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

import 'package:audio_service/audio_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/lyrics/lyrics_models.dart';
import 'package:musify/services/lyrics/lyrics_source_settings.dart';
import 'package:musify/utilities/skyfy_text.dart';

/// What the user chose in the lyrics source picker.
class LyricsPickResult {
  const LyricsPickResult.automatic()
    : automatic = true,
      sourceId = null,
      lyrics = null;

  const LyricsPickResult.source(String this.sourceId, Lyrics this.lyrics)
    : automatic = false;

  /// Go back to the order set in Settings.
  final bool automatic;
  final String? sourceId;
  final Lyrics? lyrics;
}

/// Bottom sheet that asks every enabled source for this song and lets the
/// user pick the one that fits (or go back to automatic).
Future<LyricsPickResult?> showLyricsSourcePicker(
  BuildContext context, {
  required MediaItem metadata,
  String? currentSourceId,
}) {
  return showModalBottomSheet<LyricsPickResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (context) =>
        _PickerSheet(metadata: metadata, currentSourceId: currentSourceId),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.metadata, required this.currentSourceId});

  final MediaItem metadata;
  final String? currentSourceId;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late final List<String> _ids = activeLyricsSourceIds();
  late final Map<String, Future<Lyrics?>> _futures = {
    for (final id in _ids)
      id: getLyricsFromSource(
        id,
        widget.metadata.artist,
        widget.metadata.title,
        duration: widget.metadata.duration,
        album: widget.metadata.album,
        videoId: widget.metadata.id,
      ),
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              tt('Sumber lirik', 'Lyrics source'),
              style: TextStyle(
                color: colorScheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tt(
                'Pilih penyedia yang liriknya paling pas. Pilihanmu diingat untuk lagu ini.',
                'Pick the provider whose lyrics fit best. Your choice is remembered for this song.',
              ),
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            _OptionTile(
              title: tt('Otomatis', 'Automatic'),
              subtitle: tt(
                'Ikuti urutan di Pengaturan, sumber terbaik menang',
                'Follow the order in Settings, the best source wins',
              ),
              selected: false,
              onTap: () => Navigator.of(context).pop(
                const LyricsPickResult.automatic(),
              ),
            ),
            for (final id in _ids) _sourceTile(context, id),
            if (_ids.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  tt(
                    'Semua sumber dimatikan. Aktifkan di Pengaturan, Lirik.',
                    'Every source is off. Turn some on in Settings, Lyrics.',
                  ),
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sourceTile(BuildContext context, String id) {
    final info = lyricsSourceInfo(id);
    if (info == null) return const SizedBox.shrink();

    return FutureBuilder<Lyrics?>(
      future: _futures[id],
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final data = snapshot.data;
        final usable = data != null && !data.isEmpty ? data : null;

        String subtitle;
        String? badge;
        if (loading) {
          subtitle = tt('Mencari...', 'Looking...');
        } else if (usable == null) {
          subtitle = tt(
            'Tidak tersedia untuk lagu ini',
            'Not available for this song',
          );
        } else if (usable.isSynced) {
          final lines = usable.synced!.length;
          badge = usable.isWordSynced
              ? tt('PER KATA', 'WORD BY WORD')
              : tt('SINKRON', 'SYNCED');
          subtitle = tt('$lines baris', '$lines lines');
        } else {
          badge = tt('TEKS', 'PLAIN');
          subtitle = tt('Tanpa timestamp', 'No timestamps');
        }

        return _OptionTile(
          title: info.name,
          subtitle: subtitle,
          badge: badge,
          loading: loading,
          enabled: usable != null,
          selected: widget.currentSourceId == id,
          onTap: usable == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(LyricsPickResult.source(id, usable)),
        );
      },
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.badge,
    this.loading = false,
    this.enabled = true,
  });

  final String title;
  final String subtitle;
  final String? badge;
  final bool loading;
  final bool enabled;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? colorScheme.primary.withValues(alpha: 0.14)
            : colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? colorScheme.primary : colorScheme.outlineVariant,
              ),
            ),
            child: Opacity(
              opacity: enabled ? 1 : 0.5,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: colorScheme.onSurface,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (badge != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badge!,
                                  style: TextStyle(
                                    color: colorScheme.primary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (loading)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (selected)
                    Icon(
                      FluentIcons.checkmark_20_filled,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
