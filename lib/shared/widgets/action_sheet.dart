import 'floating_panel.dart';
import 'package:ryan/icons/lucide_adapter.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import '../../theme/app_heading_style.dart';

import 'package:ryan/core/app_brand.dart';
import 'package:ryan/core/services/haptics.dart';
import 'package:ryan/desktop/desktop_context_menu.dart';
import 'package:ryan/shared/widgets/ios_tactile.dart';
import 'package:ryan/shared/widgets/section_card.dart';
import 'package:ryan/theme/app_font_weights.dart';
import 'package:ryan/theme/app_semantic_colors.dart';

import 'anchored_popover.dart';

/// One row in [showMobileActionSheet] / [showAdaptiveActionMenu].
///
/// Mirrors `message_more_sheet.dart` `_actionItem`.
class ActionSheetItem {
  const ActionSheetItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.checked = false,
    this.startsGroup = false,
    this.groupLabel,
    this.subtitle,
    this.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final bool checked;
  final bool startsGroup;
  final String? groupLabel;
  final String? subtitle;
  final Key? key;
}

class AnchoredActionMenu extends StatelessWidget {
  const AnchoredActionMenu({
    super.key,
    required this.anchorBuilder,
    required this.items,
    this.title,
    this.width = 240,
  });

  final Widget Function(BuildContext context, VoidCallback toggle)
  anchorBuilder;
  final List<ActionSheetItem> Function() items;
  final String? title;
  final double width;

  @override
  Widget build(BuildContext context) => AnchoredPopover(
    width: width,
    anchorBuilder: anchorBuilder,
    panelBuilder: (context, close) => _ActionPopoverContent(
      title: title,
      items: items(),
      onSelected: (item) {
        close();
        item.onTap();
      },
    ),
  );
}

class _ActionPopoverContent extends StatelessWidget {
  const _ActionPopoverContent({
    required this.title,
    required this.items,
    required this.onSelected,
  });

  final String? title;
  final List<ActionSheetItem> items;
  final ValueChanged<ActionSheetItem> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (title case final label?)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Text(label, style: Theme.of(context).textTheme.titleSmall),
        ),
      for (final item in items) ...[
        if (item.startsGroup) const Divider(height: 12),
        if (item.groupLabel case final label?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
        AnchoredPopoverAction(
          key: item.key,
          icon: item.icon,
          label: item.label,
          selected: item.checked,
          destructive: item.destructive,
          subtitle: item.subtitle,
          onTap: () => onSelected(item),
        ),
      ],
    ],
  );
}

bool _isDesktopPlatform() {
  return defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;
}

/// Shows a mobile action menu and closes it before running the chosen action.
/// On Ryan, [anchor] places the menu next to the trigger.
Future<void> showMobileActionSheet(
  BuildContext context, {
  String? title,
  Offset? anchor,
  required List<ActionSheetItem> items,
}) async {
  if (AppBrand.isVio && anchor != null) {
    final item = await showPositionedPopover<ActionSheetItem>(
      context,
      globalPosition: anchor,
      width: 256,
      builder: (menu) => _ActionPopoverContent(
        title: title,
        items: items,
        onSelected: (item) => Navigator.of(menu).pop(item),
      ),
    );
    if (context.mounted) item?.onTap();
    return;
  }
  await showFloatingPanel<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.overlaySurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _MobileActionSheet(title: title, items: items),
  );
}

/// Shows actions near the trigger using the current platform's menu style.
Future<void> showAdaptiveActionMenu(
  BuildContext context, {
  required Offset anchor,
  String? title,
  required List<ActionSheetItem> items,
}) {
  if (_isDesktopPlatform()) {
    return showDesktopContextMenuAt(
      context,
      globalPosition: anchor,
      items: [
        for (final item in items)
          DesktopContextMenuItem(
            icon: item.icon,
            label: item.label,
            subtitle: item.subtitle,
            groupLabel: item.groupLabel,
            danger: item.destructive,
            checked: item.checked,
            startsGroup: item.startsGroup,
            onTap: item.onTap,
          ),
      ],
    );
  }
  return showMobileActionSheet(
    context,
    anchor: anchor,
    title: title,
    items: items,
  );
}

class _MobileActionSheet extends StatelessWidget {
  const _MobileActionSheet({this.title, required this.items});

  final String? title;
  final List<ActionSheetItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null) ...[
                      Text(
                        title!,
                        style: appHeadingStyle(
                          TextStyle(
                            fontSize: 15,
                            fontWeight: AppFontWeights.semibold,
                            color: cs.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    for (final item in items) ...[
                      if (item.startsGroup) const Divider(height: 12),
                      if (item.groupLabel case final label?)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              label,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: AppFontWeights.semibold,
                              ),
                            ),
                          ),
                        ),
                      _ActionTile(item: item),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.item});

  final ActionSheetItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = item.destructive ? cs.error : cs.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: IosCardPress(
          key: item.key,
          borderRadius: BorderRadius.circular(14),
          baseColor: sheetTileColor(context),
          duration: const Duration(milliseconds: 260),
          onTap: () {
            Haptics.light();
            final action = item.onTap;
            Navigator.of(context).pop();
            action();
          },
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: item.subtitle == null ? 0 : 8,
          ),
          child: Row(
            children: [
              Icon(item.icon, size: 20, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: AppFontWeights.medium,
                        color: fg,
                      ),
                    ),
                    if (item.subtitle case final subtitle?)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (item.checked) Icon(Lucide.Check, size: 18, color: cs.primary),
            ],
          ),
        ),
      ),
    );
  }
}
