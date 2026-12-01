import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/option_sheet.dart';

String themeModeLabel(AppLocalizations l10n, ThemeMode mode) => switch (mode) {
  ThemeMode.system => l10n.settingsPageSystemMode,
  ThemeMode.light => l10n.settingsPageLightMode,
  ThemeMode.dark => l10n.settingsPageDarkMode,
};

Future<void> showThemeModePicker(BuildContext context) async {
  final settings = context.read<SettingsProvider>();
  final l10n = AppLocalizations.of(context)!;
  final mode = await showOptionSheet(
    context,
    title: l10n.settingsPageColorMode,
    selected: settings.themeMode,
    items: [
      for (final (mode, icon) in [
        (ThemeMode.system, Lucide.Monitor),
        (ThemeMode.light, Lucide.Sun),
        (ThemeMode.dark, Lucide.Moon),
      ])
        OptionSheetItem(
          value: mode,
          icon: icon,
          label: themeModeLabel(l10n, mode),
        ),
    ],
  );
  if (mode != null && context.mounted) await settings.setThemeMode(mode);
}
