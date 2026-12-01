import 'package:flutter/material.dart';

import '../../../core/services/mobile_background.dart';
import '../../../l10n/app_localizations.dart';

Future<void> openMobileAutostartSettings(
  BuildContext context,
  MobileBackgroundCoordinator coordinator,
) async {
  if (await coordinator.openAutostartSettings()) {
    await coordinator.refreshStatus();
    return;
  }
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.backgroundAutostart),
      content: Text(l10n.backgroundAutostartManual),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.settingsPageTitle),
        ),
      ],
    ),
  );
  if (context.mounted && openSettings == true) {
    await coordinator.openSettings('system');
    await coordinator.refreshStatus();
  }
}
