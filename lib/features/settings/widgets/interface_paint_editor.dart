import 'package:flutter/material.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../theme/wallpaper_gradient.dart';

class InterfacePaintPreview extends StatelessWidget {
  const InterfacePaintPreview({
    super.key,
    required this.child,
    this.gradient,
    this.onPosition,
    this.onColor,
  });

  final Widget child;
  final ChatWallpaperSettings? gradient;
  final ValueChanged<WallpaperGradientOrigin>? onPosition;
  final VoidCallback? onColor;

  @override
  Widget build(BuildContext context) {
    final paint = gradient;
    if (paint == null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onColor,
        child: child,
      );
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final start = wallpaperGradientStart(paint);
        const markerSize = 18.0;
        final point = start.alongSize(bounds.biggest);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onPosition == null
              ? null
              : (details) => onPosition!((
                  x: (2 * details.localPosition.dx / bounds.maxWidth - 1).clamp(
                    -1.0,
                    1.0,
                  ),
                  y: (2 * details.localPosition.dy / bounds.maxHeight - 1)
                      .clamp(-1.0, 1.0),
                )),
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              Positioned(
                left: (point.dx - markerSize / 2).clamp(
                  0.0,
                  (bounds.maxWidth - markerSize).clamp(0.0, double.infinity),
                ),
                top: (point.dy - markerSize / 2).clamp(
                  0.0,
                  (bounds.maxHeight - markerSize).clamp(0.0, double.infinity),
                ),
                width: markerSize,
                height: markerSize,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [
                        BoxShadow(color: Colors.black54, blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class InterfacePaintControls extends StatelessWidget {
  const InterfacePaintControls({
    super.key,
    required this.paint,
    required this.start,
    required this.end,
    required this.enabled,
    required this.onChanged,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final ChatWallpaperSettings paint;
  final Color start;
  final Color end;
  final bool enabled;
  final ValueChanged<ChatWallpaperSettings> onChanged;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget colorRow(String label, Color color, VoidCallback onTap) => IosNavRow(
      icon: Lucide.Palette,
      label: label,
      trailing: CircleAvatar(radius: 10, backgroundColor: color),
      onTap: enabled ? onTap : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosSwitchRow(
          icon: Lucide.Palette,
          label: l10n.ryanBubbleGradient,
          value: paint.solidGradient,
          onChanged: (value) {
            if (enabled) onChanged(paint.copyWith(solidGradient: value));
          },
        ),
        if (paint.solidGradient) ...[
          const IosRowDivider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final (direction, label) in [
                      (
                        ChatWallpaperGradientDirection.vertical,
                        l10n.ryanWallpaperVertical,
                      ),
                      (
                        ChatWallpaperGradientDirection.edges,
                        l10n.ryanWallpaperEdges,
                      ),
                      (
                        ChatWallpaperGradientDirection.diagonal,
                        l10n.ryanWallpaperDiagonal,
                      ),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: paint.solidDirection == direction,
                        showCheckmark: false,
                        onSelected: enabled
                            ? (selected) {
                                if (selected) {
                                  onChanged(
                                    paint.copyWith(solidDirection: direction),
                                  );
                                }
                              }
                            : null,
                      ),
                  ],
                ),
                Text(
                  l10n.ryanInterfaceGradientOriginHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        const IosRowDivider(),
        colorRow(
          paint.solidGradient
              ? l10n.ryanBubbleGradientStart
              : l10n.messageStyleSettingsPageBackgroundColor,
          start,
          onPickStart,
        ),
        if (paint.solidGradient) ...[
          const IosRowDivider(),
          colorRow(l10n.ryanBubbleGradientEnd, end, onPickEnd),
        ],
      ],
    );
  }
}
