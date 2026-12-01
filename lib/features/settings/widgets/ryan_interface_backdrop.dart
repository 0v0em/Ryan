import 'package:flutter/material.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../chat/widgets/chat_assistant_background.dart';

class RyanInterfaceBackdrop extends StatelessWidget {
  const RyanInterfaceBackdrop({
    super.key,
    required this.wallpaper,
    required this.child,
  });

  final ChatWallpaperAppearance wallpaper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ChatAssistantBackground(
                  preview: wallpaper,
                  includeSurfaceFill: true,
                ),
                ColoredBox(
                  color: colors.surface.withValues(
                    alpha: colors.brightness == Brightness.dark ? .76 : .45,
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}
