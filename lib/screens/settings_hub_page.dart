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
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/chat_service.dart';
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/lyrics/lyrics_source_settings.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/platform_utils.dart';
import 'package:musify/utilities/skyfy_text.dart';
import 'package:musify/widgets/mini_player_bottom_space.dart';
import 'package:musify/widgets/skyfy_widgets.dart';

/// Settings home: a few clear categories instead of one long list.
class SettingsHubPage extends StatelessWidget {
  const SettingsHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tt('Pengaturan', 'Settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        children: [
          SkyfyMenuTile(
            icon: FluentIcons.color_24_regular,
            title: tt('Tampilan', 'Appearance'),
            subtitle: tt(
              'Tema, warna aksen, latar belakang',
              'Theme, accent color, background',
            ),
            onTap: () => context.push('/settings/theme'),
          ),
          ValueListenableBuilder<List<LyricsSourceSetting>>(
            valueListenable: lyricsSourceSettings,
            builder: (context, sources, _) {
              final active = sources.where((s) => s.enabled).length;
              return SkyfyMenuTile(
                icon: FluentIcons.text_quote_24_regular,
                title: tt('Lirik', 'Lyrics'),
                subtitle: tt(
                  '$active dari ${sources.length} sumber aktif',
                  '$active of ${sources.length} sources on',
                ),
                onTap: () => context.push('/settings/lyrics-sources'),
              );
            },
          ),
          if (isAndroidPlatform)
            SkyfyMenuTile(
              icon: FluentIcons.data_histogram_24_regular,
              title: 'Equalizer',
              subtitle: tt(
                'Atur suara sesuai seleramu',
                'Shape the sound your way',
              ),
              onTap: () => context.push('/settings/equalizer'),
            ),
          ValueListenableBuilder<int>(
            valueListenable: ChatService.instance.unreadTotal,
            builder: (context, unread, _) => SkyfyMenuTile(
              icon: FluentIcons.person_24_filled,
              title: tt('Obrolan', 'Chats'),
              subtitle: unread > 0
                  ? tt('$unread pesan belum dibaca', '$unread unread messages')
                  : tt('Pesan dengan teman', 'Messages with friends'),
              onTap: () => context.push('/settings/chats'),
            ),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.person_24_filled,
            title: tt('Teman', 'Friends'),
            subtitle: tt('Cari, tambah, dan kelola teman', 'Find, add and manage friends'),
            onTap: () => context.push('/settings/friends'),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.person_24_filled,
            title: tt('Dengar bareng', 'Listen together'),
            subtitle: tt(
              'Buat atau ikut ruang dengar bareng',
              'Create or join a listening room',
            ),
            onTap: () => context.push('/settings/listen-together'),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.info_20_regular,
            title: tt('Mode ambient', 'Ambient mode'),
            subtitle: tt(
              'Jam besar dan lagu sekarang, untuk HP yang sedang dicas',
              'Big clock and the song now, for a phone on a charger',
            ),
            onTap: () => context.push('/settings/ambient'),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.info_20_regular,
            title: tt('Ambient saat dicas', 'Ambient while charging'),
            subtitle: tt(
              'Buka mode ambient otomatis saat HP mulai dicas',
              'Open ambient mode automatically when the phone starts charging',
            ),
            trailing: ValueListenableBuilder<bool>(
              valueListenable: ambientAutoCharging,
              builder: (context, on, _) => Switch(
                value: on,
                onChanged: (value) {
                  addOrUpdateData<bool>('settings', 'ambientAutoCharging', value);
                  ambientAutoCharging.value = value;
                },
              ),
            ),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.info_20_regular,
            title: tt('Layar malam', 'Night screen'),
            subtitle: tt(
              'Jam redup untuk menemani tidur',
              'A dim clock to keep you company while you sleep',
            ),
            onTap: () => context.push('/settings/night'),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.settings_24_regular,
            title: tt('Pemutaran dan lainnya', 'Playback and more'),
            subtitle: tt(
              'Kualitas audio, unduhan, data, cadangan',
              'Audio quality, downloads, data, backup',
            ),
            onTap: () => context.push('/settings/preferences'),
          ),
          SkyfyMenuTile(
            icon: FluentIcons.info_20_regular,
            title: tt('Tentang Skyfy', 'About Skyfy'),
            subtitle: tt(
              'Informasi aplikasi dan developer',
              'App information and developer',
            ),
            onTap: () => context.push('/settings/about'),
          ),
          const MiniPlayerBottomSpace(),
        ],
      ),
    );
  }
}
