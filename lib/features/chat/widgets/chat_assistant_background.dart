import 'dart:io' show File;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/conversation_appearance.dart';
import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../theme/wallpaper_gradient.dart';
import '../../../utils/sandbox_path_resolver.dart';
import 'chat_gradient_background.dart';
import 'chat_wallpaper_image.dart';
import 'frosted/chat_frosted_backdrop.dart';

/// Shared assistant wallpaper + surface-mask gradient for chat surfaces.
///
/// Mobile uses a 0.20→0.50 mask; desktop/tablet uses a lighter 0.08→0.36 mask.
/// All image tinting scales with [SettingsProvider.chatBackgroundMaskStrength]
/// so zero shows the unmodified wallpaper in either layout.
class ChatAssistantBackground extends StatelessWidget {
  const ChatAssistantBackground({
    super.key,
    this.desktop = false,
    this.pinnedToBackdrop = false,
    this.includeSurfaceFill = false,
    this.expand = true,
    this.preview,
  });

  /// Desktop chat uses a lighter mask so the wallpaper stays more visible.
  final bool desktop;

  /// Overlay copies use the full backdrop's size and composited origin.
  final bool pinnedToBackdrop;

  /// Desktop layout paints [ColorScheme.surface] under the wallpaper.
  final bool includeSurfaceFill;

  /// When false, an empty background is [SizedBox.shrink] (home mobile body).
  final bool expand;
  final ChatWallpaperAppearance? preview;

  @override
  Widget build(BuildContext context) {
    final appearance =
        preview ??
        ConversationAppearance.resolveWallpaper(
          context.watch<AssistantProvider>().currentAssistant,
          context.watch<ConversationAppearance?>(),
          context.select<SettingsProvider, ChatWallpaperAppearance?>(
            (settings) => settings.ryanGlobalChatWallpaper,
          ),
        );
    if (appearance.animatedTheme) {
      return preview == null
          ? ChatGradientBackground(pinned: pinnedToBackdrop)
          : const ChatGradientBackgroundHost(
              enabled: false,
              child: ChatGradientBackground(),
            );
    }
    final wallpaper = _buildWallpaper(
      context,
      appearance.image,
      appearance.settings,
    );
    if (!pinnedToBackdrop) return wallpaper;

    final scope = ChatFrostedBackdropScope.maybeOf(context)!;
    return IgnorePointer(
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: scope.size.width,
          maxWidth: scope.size.width,
          minHeight: scope.size.height,
          maxHeight: scope.size.height,
          child: CompositedTransformFollower(
            link: scope.controller.link,
            showWhenUnlinked: false,
            child: RepaintBoundary(child: wallpaper),
          ),
        ),
      ),
    );
  }

  Widget _buildWallpaper(
    BuildContext context,
    String? bg,
    ChatWallpaperSettings settings,
  ) {
    final cs = Theme.of(context).colorScheme;
    final maskStrength = context
        .watch<SettingsProvider>()
        .chatBackgroundMaskStrength;
    final solid = settings.style == ChatWallpaperStyle.solid;
    final gradient = settings.style == ChatWallpaperStyle.gradient;
    Widget paint({bool overlay = false}) {
      Color paintColor(int value) {
        final color = Color(value);
        return overlay ? color.withValues(alpha: color.a * .68) : color;
      }

      final start = paintColor(
        settings.solidColor ?? cs.surfaceContainerHigh.toARGB32(),
      );
      if (!settings.solidGradient) {
        return ColoredBox(color: start, child: const SizedBox.expand());
      }
      final end = paintColor(settings.solidEndColor ?? cs.surface.toARGB32());
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: wallpaperPaintGradient(settings, start: start, end: end),
        ),
        child: const SizedBox.expand(),
      );
    }

    Widget themed({Widget? image}) {
      return _themedGradient(
        start: Color(settings.startColor ?? cs.primaryContainer.toARGB32()),
        end: Color(settings.endColor ?? cs.surface.toARGB32()),
        direction: settings.direction,
        image: image,
      );
    }

    Widget empty() => solid
        ? paint()
        : gradient
        ? themed()
        : includeSurfaceFill
        ? ColoredBox(color: cs.surface)
        : expand
        ? const SizedBox.expand()
        : const SizedBox.shrink();

    if (settings.hidesPhoto) return empty();

    if (bg == null || bg.trim().isEmpty) {
      return empty();
    }

    final ImageProvider source;
    if (bg.startsWith('http')) {
      source = NetworkImage(bg);
    } else {
      try {
        final localPath = SandboxPathResolver.fix(bg);
        final file = File(localPath);
        if (!file.existsSync()) {
          return empty();
        }
        source = FileImage(file);
      } catch (_) {
        return empty();
      }
    }

    if (solid) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ChatWallpaperImage(source: source),
          paint(overlay: true),
        ],
      );
    }
    if (settings.style == ChatWallpaperStyle.clear) {
      return ChatWallpaperImage(source: source);
    }
    if (settings.style == ChatWallpaperStyle.softFocus) {
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 8,
                sigmaY: 8,
                tileMode: TileMode.clamp,
              ),
              child: ChatWallpaperImage(source: source),
            ),
            ColoredBox(color: cs.surface.withValues(alpha: .34)),
          ],
        ),
      );
    }
    if (gradient) {
      return themed(image: ChatWallpaperImage(source: source));
    }

    final topAlpha = ((desktop ? 0.08 : 0.20) * maskStrength).clamp(0.0, 1.0);
    final bottomAlpha = ((desktop ? 0.36 : 0.50) * maskStrength).clamp(
      0.0,
      1.0,
    );
    final mask = IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              cs.surface.withValues(alpha: topAlpha),
              cs.surface.withValues(alpha: bottomAlpha),
            ],
          ),
        ),
      ),
    );

    if (includeSurfaceFill) {
      return IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: cs.surface),
            Opacity(
              opacity: (1.0 - 0.1 * maskStrength).clamp(0.0, 1.0),
              child: ChatWallpaperImage(source: source),
            ),
            mask,
          ],
        ),
      );
    }

    final wallpaper = ChatWallpaperImage(
      source: source,
      tint: cs.shadow.withValues(alpha: (0.04 * maskStrength).clamp(0.0, 1.0)),
    );

    if (expand) {
      return Stack(fit: StackFit.expand, children: [wallpaper, mask]);
    }

    return Stack(
      children: [
        Positioned.fill(child: wallpaper),
        Positioned.fill(child: mask),
      ],
    );
  }

  Widget _themedGradient({
    required Color start,
    required Color end,
    required ChatWallpaperGradientDirection direction,
    Widget? image,
  }) {
    final diagonal = direction == ChatWallpaperGradientDirection.diagonal;
    final begin = diagonal ? Alignment.topLeft : Alignment.topCenter;
    final finish = diagonal ? Alignment.bottomRight : Alignment.bottomCenter;
    if (image == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: direction == ChatWallpaperGradientDirection.edges
              ? RadialGradient(radius: .9, colors: [start, end])
              : LinearGradient(begin: begin, end: finish, colors: [start, end]),
        ),
        child: const SizedBox.expand(),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: begin,
              end: finish,
              colors: [
                start.withValues(alpha: .85),
                start.withValues(alpha: 0),
                end.withValues(alpha: 0),
                end.withValues(alpha: .85),
              ],
              stops: const [0, .29, .71, 1],
            ),
          ),
        ),
        if (direction == ChatWallpaperGradientDirection.edges)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  end.withValues(alpha: .8),
                  end.withValues(alpha: 0),
                  end.withValues(alpha: 0),
                  end.withValues(alpha: .8),
                ],
                stops: const [0, .2, .8, 1],
              ),
            ),
          ),
      ],
    );
  }
}
