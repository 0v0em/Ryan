import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/settings_scaffold.dart';
import 'ryan_chat_background_page.dart';
import 'ryan_chat_fonts_page.dart';

class RyanSystemSettingsPage extends StatelessWidget {
  const RyanSystemSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final wallpaper = settings.ryanInterfaceWallpaper;
    final presets = [
      (l10n.ryanSystemStyleMist, 0xff91adce, 0xffeff5ff),
      (l10n.ryanSystemStyleSand, 0xffd5aa87, 0xfff5e6cd),
      (l10n.ryanSystemStyleForest, 0xff8eab98, 0xffe6f0e2),
      (l10n.ryanSystemStyleDusk, 0xffac98c8, 0xffeee5fb),
    ];

    void open(Widget page) => Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));

    return SettingsScaffold(
      appBar: settingsAppBar(title: Text(l10n.ryanSystemSettings)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SectionCard(
              children: [
                IosNavRow(
                  icon: Lucide.Type,
                  label: l10n.ryanInterfaceFonts,
                  onTap: () =>
                      open(const RyanChatFontsPage(appInterface: true)),
                ),
                const IosRowDivider(),
                IosNavRow(
                  icon: Lucide.Image,
                  label: l10n.ryanSystemWallpaper,
                  onTap: () => open(const RyanChatBackgroundPage.system()),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SectionCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.ryanSystemStylePresets,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (label, start, end) in presets)
                        ChoiceChip(
                          label: Text(label),
                          avatar: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [Color(start), Color(end)],
                              ),
                            ),
                            child: const SizedBox.square(dimension: 20),
                          ),
                          selected:
                              wallpaper?.settings.style ==
                                  ChatWallpaperStyle.gradient &&
                              wallpaper?.settings.startColor == start &&
                              wallpaper?.settings.endColor == end,
                          showCheckmark: false,
                          onSelected: (_) =>
                              settings.setRyanInterfaceWallpaper((
                                image: wallpaper?.image,
                                settings: ChatWallpaperSettings(
                                  style: ChatWallpaperStyle.gradient,
                                  direction:
                                      ChatWallpaperGradientDirection.diagonal,
                                  startColor: start,
                                  endColor: end,
                                  fadePhoto: wallpaper?.image != null,
                                ),
                                animatedTheme: false,
                              )),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
