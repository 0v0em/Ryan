import 'package:flutter/material.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../chat/widgets/chat_assistant_background.dart';

// Flutter's Android route fade normally exposes a solid surface between
// pages. Let the persistent interface background fill that gap instead.
ThemeData keepRyanInterfaceBackdropDuringTransitions(ThemeData theme) {
  return theme.copyWith(
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        ...theme.pageTransitionsTheme.builders,
        TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(
          fallbackColor: Colors.transparent,
        ),
      },
    ),
  );
}

class RyanInterfaceBackdrop extends StatelessWidget {
  const RyanInterfaceBackdrop({
    super.key,
    required this.wallpaper,
    required this.child,
  });

  final ChatWallpaperAppearance? wallpaper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (wallpaper case final appearance?)
          IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ChatAssistantBackground(
                    preview: appearance,
                    includeSurfaceFill: true,
                  ),
                  if (appearance.image != null &&
                      !appearance.settings.hidesPhoto)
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
