import 'package:flutter/material.dart';

import '../core/models/chat_wallpaper_settings.dart';

Alignment wallpaperGradientStart(ChatWallpaperSettings settings) {
  if (settings.gradientOrigin case final origin?) {
    return Alignment(origin.x, origin.y);
  }
  final start = switch (settings.solidDirection) {
    ChatWallpaperGradientDirection.vertical => Alignment.topCenter,
    ChatWallpaperGradientDirection.edges => Alignment.center,
    ChatWallpaperGradientDirection.diagonal => Alignment.topLeft,
  };
  return start + Alignment(settings.solidGradientX, settings.solidGradientY);
}

Gradient wallpaperPaintGradient(
  ChatWallpaperSettings settings, {
  required Color start,
  required Color end,
}) {
  final begin = wallpaperGradientStart(settings);
  final colors = [start, end];
  final direction = settings.solidDirection;
  if (direction == ChatWallpaperGradientDirection.edges) {
    return RadialGradient(center: begin, radius: .9, colors: colors);
  }
  final finish = direction == ChatWallpaperGradientDirection.diagonal
      ? Alignment.bottomRight
      : Alignment.bottomCenter;
  final Alignment destination;
  if (settings.gradientOrigin == null) {
    destination =
        finish + Alignment(settings.solidGradientX, settings.solidGradientY);
  } else if (direction == ChatWallpaperGradientDirection.vertical) {
    destination = Alignment(begin.x, begin.y <= 0 ? 1 : -1);
  } else {
    destination = begin.x + begin.y > 0 ? Alignment.topLeft : finish;
  }
  return LinearGradient(begin: begin, end: destination, colors: colors);
}
