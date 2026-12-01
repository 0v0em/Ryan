import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/conversation_appearance.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/theme/chat_bubble_style.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import 'frosted/chat_frosted_backdrop.dart';
import 'frosted/frosted_surface.dart';
import 'package:Kelivo/shared/markdown/markdown_surface_scope.dart';

const _bubbleImageScrim = Color(0x8F000000);

Color chatUserDefaultBubbleFill(ColorScheme scheme) => scheme.primary
    .withValues(alpha: scheme.brightness == Brightness.dark ? 0.15 : 0.08);

bool chatMessageShowsBubble(BuildContext context, {required bool isUser}) =>
    isUser ||
    context.watch<ConversationAppearance?>()?.assistantBubble != null ||
    context.select<SettingsProvider, bool>(
      (settings) =>
          settings.assistantBodyBubbleVisible ||
          (settings.ryanBubbleChat &&
              settings.assistantChatBubbleStyleOverrides.customBackground ==
                  null),
    );

/// Apply a separate foreground choice to message bodies. The saved color
/// stays intact when the current bubble needs a lighter or darker rendition.
TextStyle? chatPersonalizedTextStyle(
  BuildContext context, {
  required bool isUser,
}) {
  final localColor = context.select<ConversationAppearance?, int?>(
    (appearance) => appearance?.textColor,
  );
  final color =
      localColor ??
      context.select<SettingsProvider?, int?>(
        (settings) => settings?.ryanChatTextColor,
      );
  if (color == null) return null;

  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final selection = _chatSurfaceStyleSelection(
    context,
    isUser ? ChatBubbleStyleTarget.user : ChatBubbleStyleTarget.assistant,
  );
  final showsBubble = chatMessageShowsBubble(context, isUser: isUser);
  final wallpaper =
      ChatFrostedBackdropScope.maybeOf(context)?.backgroundActive ?? false;
  final resolved = resolveBubbleStyle(
    scheme,
    theme.brightness,
    selection.style,
    selection.overrides,
  );
  final fill = !showsBubble
      ? Colors.transparent
      : selection.style == ChatMessageBackgroundStyle.defaultStyle
      ? _defaultBubbleFill(
              scheme,
              selection.overrides,
              isUser ? chatUserDefaultBubbleFill(scheme) : null,
            ) ??
            Colors.transparent
      : resolved.background;
  final gradient = showsBubble ? resolved.gradient : null;
  final hasImage = showsBubble && resolved.imagePath != null;
  final surfaces = [
    if (hasImage) ...[
      Color.alphaBlend(Colors.black.withValues(alpha: fill.a), scheme.surface),
      Color.alphaBlend(
        Color.alphaBlend(
          _bubbleImageScrim,
          Colors.white,
        ).withValues(alpha: fill.a),
        scheme.surface,
      ),
    ] else if (gradient != null) ...[
      for (var step = 0; step <= 8; step++)
        Color.alphaBlend(
          Color.lerp(gradient.colors.first, gradient.colors.last, step / 8)!,
          scheme.surface,
        ),
    ] else if (wallpaper && fill.a < 1) ...[
      Color.alphaBlend(fill, Colors.black),
      Color.alphaBlend(fill, Colors.white),
    ] else
      Color.alphaBlend(fill, scheme.surface),
  ];
  return _readableTextStyle(Color(color).withValues(alpha: 1), surfaces);
}

TextStyle _readableTextStyle(Color color, List<Color> surfaces) {
  final luminances = surfaces.map((surface) => surface.computeLuminance());
  final darkest = luminances.reduce(math.min);
  final lightest = luminances.reduce(math.max);

  double contrast(Color text) {
    final luminance = text.computeLuminance();
    if (luminance <= darkest) return (darkest + .05) / (luminance + .05);
    if (luminance >= lightest) return (luminance + .05) / (lightest + .05);
    return 1;
  }

  const minimumRatio = 4.5;
  if (contrast(color) >= minimumRatio) return TextStyle(color: color);

  final edge = contrast(Colors.black) >= contrast(Colors.white)
      ? Colors.black
      : Colors.white;
  if (contrast(edge) < minimumRatio) {
    // Translucent bubbles over artwork can span both light and dark pixels.
    // Give the glyphs an edge without painting another layer over the image.
    final halo = color.computeLuminance() < .18 ? Colors.white : Colors.black;
    return TextStyle(
      color: color,
      shadows: [
        Shadow(color: halo, blurRadius: 3),
        Shadow(color: halo, blurRadius: 1),
      ],
    );
  }

  var low = 0.0;
  var high = 1.0;
  for (var step = 0; step < 8; step++) {
    final midpoint = (low + high) / 2;
    if (contrast(Color.lerp(color, edge, midpoint)!) >= minimumRatio) {
      high = midpoint;
    } else {
      low = midpoint;
    }
  }
  return TextStyle(color: Color.lerp(color, edge, high));
}

({ChatMessageBackgroundStyle style, ChatBubbleStyleOverrides overrides})
_chatSurfaceStyleSelection(BuildContext context, ChatBubbleStyleTarget target) {
  final appearance = context.watch<ConversationAppearance?>();
  final bubble = switch (target) {
    ChatBubbleStyleTarget.user => appearance?.userBubble,
    ChatBubbleStyleTarget.assistant => appearance?.assistantBubble,
    ChatBubbleStyleTarget.thinkingToolCard => null,
  };
  if (bubble != null) {
    final surface = context
        .select<SettingsProvider?, (ChatBubbleTexture, double?)>((s) {
          final overrides = s?.chatBubbleStyleOverridesFor(target);
          return (
            overrides?.texture ?? ChatBubbleTexture.smooth,
            overrides?.surfaceOpacity,
          );
        });
    final background = Color(bubble);
    final foreground =
        ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return (
      style: ChatMessageBackgroundStyle.solid,
      overrides: ChatBubbleStyleOverrides(
        backgroundArgbLight: bubble,
        backgroundArgbDark: bubble,
        textArgbLight: foreground.toARGB32(),
        textArgbDark: foreground.toARGB32(),
        texture: surface.$1,
        surfaceOpacity: surface.$2,
      ),
    );
  }
  try {
    return context.select<
      SettingsProvider,
      ({ChatMessageBackgroundStyle style, ChatBubbleStyleOverrides overrides})
    >((s) {
      final overrides = s.chatBubbleStyleOverridesFor(target);
      if (target == ChatBubbleStyleTarget.thinkingToolCard) {
        return (
          style: s.chatMessageBackgroundStyle,
          overrides: overrides.copyWith(
            customBackground: () => null,
            texture: ChatBubbleTexture.smooth,
            surfaceOpacity: () => null,
          ),
        );
      }
      if (s.ryanBubbleChat && overrides.customBackground == null) {
        return (
          style: ChatMessageBackgroundStyle.solid,
          overrides: ChatBubbleStyleOverrides(
            texture: overrides.texture,
            surfaceOpacity: overrides.surfaceOpacity,
          ),
        );
      }
      return (
        style: s.chatMessageBackgroundStyleFor(target),
        overrides: overrides,
      );
    });
  } on ProviderNotFoundException {
    return (
      style: ChatMessageBackgroundStyle.defaultStyle,
      overrides: const ChatBubbleStyleOverrides(),
    );
  }
}

Color chatSurfacePlainTextColor(BuildContext context, {bool isUser = false}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final selection = _chatSurfaceStyleSelection(
    context,
    isUser ? ChatBubbleStyleTarget.user : ChatBubbleStyleTarget.assistant,
  );
  if (selection.style == ChatMessageBackgroundStyle.defaultStyle) {
    return cs.onSurface;
  }
  if (!isUser &&
      selection.overrides.customBackground != null &&
      !context.select<SettingsProvider, bool>(
        (s) => s.assistantBodyBubbleVisible,
      )) {
    return cs.onSurface;
  }
  return resolveBubbleStyle(
    cs,
    theme.brightness,
    selection.style,
    selection.overrides,
  ).text;
}

Widget buildSharedChatSurface(
  BuildContext context, {
  required Widget child,
  required BorderRadius borderRadius,
  required EdgeInsetsGeometry padding,
  Color? defaultColor,
  bool bare = false,
  ChatBubbleStyleTarget target = ChatBubbleStyleTarget.assistant,
  double? previewOpacity,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final selection = _chatSurfaceStyleSelection(context, target);
  final style = selection.style;
  final overrides = previewOpacity == null
      ? selection.overrides
      : selection.overrides.copyWith(surfaceOpacity: () => previewOpacity);
  final resolved = resolveBubbleStyle(cs, theme.brightness, style, overrides);
  Widget content = bare ? child : Padding(padding: padding, child: child);
  if (style != ChatMessageBackgroundStyle.defaultStyle &&
      (overrides.hasTextOverride(theme.brightness) ||
          (!bare && overrides.customBackground != null))) {
    content = DefaultTextStyle.merge(
      style: TextStyle(color: resolved.text),
      child: content,
    );
  }
  if (bare) return content;

  Widget withTexture(BorderRadius radius) {
    final strength = overrides.surfaceOpacityFor(1);
    if (overrides.texture == ChatBubbleTexture.smooth || strength == 0) {
      return content;
    }
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              key: const ValueKey('chat-bubble-texture'),
              painter: _BubbleTexturePainter(
                overrides.texture,
                radius,
                strength,
              ),
            ),
          ),
        ),
        content,
      ],
    );
  }

  final hasCustomBackground =
      overrides.customBackground != null ||
      (theme.brightness == Brightness.dark
              ? overrides.backgroundArgbDark
              : overrides.backgroundArgbLight) !=
          null;
  // A lightly tinted bubble does not provide the .66 veil assumed by the
  // frosted block tokens. A translucent solid bubble needs the same treatment.
  final surfaceKind = resolved.background.a < .66
      ? MarkdownSurfaceKind.tinted
      : style == ChatMessageBackgroundStyle.solid && resolved.background.a == 1
      ? MarkdownSurfaceKind.solid
      : MarkdownSurfaceKind.frosted;
  switch (style) {
    case ChatMessageBackgroundStyle.frosted:
      final radius = BorderRadius.circular(resolved.radius);
      return FrostedSurface(
        style: resolved,
        borderRadius: radius,
        isUser: target == ChatBubbleStyleTarget.user,
        child: MarkdownSurfaceScope(
          kind: surfaceKind,
          backgroundColor: resolved.background,
          hasCustomBackground: hasCustomBackground,
          child: withTexture(radius),
        ),
      );
    case ChatMessageBackgroundStyle.solid:
      final radius = BorderRadius.circular(resolved.radius);
      final imagePath = resolved.imagePath;
      final localPath = imagePath == null
          ? null
          : SandboxPathResolver.resolveForIo(imagePath);
      return DecoratedBox(
        decoration: BoxDecoration(
          color:
              resolved.gradient != null ||
                  (localPath != null && resolved.background.a < 1)
              ? null
              : resolved.background,
          gradient: resolved.gradient,
          image: localPath == null
              ? null
              : DecorationImage(
                  image: FileImage(File(localPath)),
                  fit: BoxFit.cover,
                  opacity: resolved.background.a,
                  colorFilter: ColorFilter.mode(
                    _bubbleImageScrim,
                    BlendMode.srcATop,
                  ),
                  onError: (_, _) {},
                ),
          borderRadius: radius,
          border: Border.all(
            color: resolved.border,
            width: resolved.borderWidth,
          ),
        ),
        child: MarkdownSurfaceScope(
          kind: surfaceKind,
          backgroundColor: resolved.background,
          hasCustomBackground: hasCustomBackground,
          child: withTexture(radius),
        ),
      );
    case ChatMessageBackgroundStyle.defaultStyle:
      final fill = _defaultBubbleFill(cs, overrides, defaultColor);
      if (fill == null) {
        return content;
      }
      return DecoratedBox(
        decoration: BoxDecoration(color: fill, borderRadius: borderRadius),
        child: MarkdownSurfaceScope(
          kind: MarkdownSurfaceKind.tinted,
          backgroundColor: fill,
          child: withTexture(borderRadius),
        ),
      );
  }
}

Color? _defaultBubbleFill(
  ColorScheme scheme,
  ChatBubbleStyleOverrides overrides,
  Color? defaultColor,
) {
  final base =
      defaultColor ??
      (overrides.hasCustomSurface ? scheme.surfaceContainerHigh : null);
  return base?.withValues(alpha: overrides.surfaceOpacityFor(base.a));
}

class _BubbleTexturePainter extends CustomPainter {
  const _BubbleTexturePainter(this.texture, this.radius, this.strength);

  final ChatBubbleTexture texture;
  final BorderRadius radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = radius.toRRect(bounds);
    final light = Colors.white;
    final dark = Colors.black;
    switch (texture) {
      case ChatBubbleTexture.smooth:
        return;
      case ChatBubbleTexture.satin:
        canvas.drawRRect(
          shape,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                light.withValues(alpha: .23 * strength),
                Colors.transparent,
                dark.withValues(alpha: .13 * strength),
              ],
              stops: const [0, .45, 1],
            ).createShader(bounds),
        );
      case ChatBubbleTexture.paper:
        canvas.save();
        canvas.clipRRect(shape);
        final random = math.Random(27);
        final grain = Paint()..color = dark.withValues(alpha: .095 * strength);
        for (var y = 0.0; y < size.height; y += 5) {
          for (var x = 0.0; x < size.width; x += 5) {
            final offset = Offset(
              x + random.nextDouble() * 5,
              y + random.nextDouble() * 5,
            );
            canvas.drawCircle(offset, .4 + random.nextDouble() * .45, grain);
          }
        }
        canvas.restore();
      case ChatBubbleTexture.glass:
        canvas.drawRRect(
          shape,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                light.withValues(alpha: .36 * strength),
                Colors.transparent,
                light.withValues(alpha: .10 * strength),
              ],
              stops: const [0, .55, 1],
            ).createShader(bounds),
        );
        canvas.drawRRect(
          shape.deflate(.65),
          Paint()
            ..color = light.withValues(alpha: .55 * strength)
            ..strokeWidth = 1.3
            ..style = PaintingStyle.stroke,
        );
    }
  }

  @override
  bool shouldRepaint(_BubbleTexturePainter oldDelegate) =>
      texture != oldDelegate.texture ||
      radius != oldDelegate.radius ||
      strength != oldDelegate.strength;
}

/// Quiet fill used by compact cards and chips inside the chat timeline.
Color chatQuietFill(BuildContext context) {
  final theme = Theme.of(context);
  return theme.colorScheme.onSurface.withValues(
    alpha: theme.brightness == Brightness.dark ? 0.06 : 0.04,
  );
}

class ChatSurfaceForegroundPalette {
  const ChatSurfaceForegroundPalette({
    required this.strong,
    required this.medium,
    required this.muted,
    required this.body,
    required this.divider,
    required this.accent,
  });

  final Color strong;
  final Color medium;
  final Color muted;
  final Color body;
  final Color divider;
  final Color accent;

  @override
  bool operator ==(Object other) =>
      other is ChatSurfaceForegroundPalette &&
      other.strong == strong &&
      other.medium == medium &&
      other.muted == muted &&
      other.body == body &&
      other.divider == divider &&
      other.accent == accent;

  @override
  int get hashCode => Object.hash(strong, medium, muted, body, divider, accent);
}

class ChatSurfaceTheme extends InheritedWidget {
  const ChatSurfaceTheme({
    super.key,
    required this.palette,
    required super.child,
  });

  final ChatSurfaceForegroundPalette palette;

  static ChatSurfaceForegroundPalette? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ChatSurfaceTheme>()
        ?.palette;
  }

  @override
  bool updateShouldNotify(ChatSurfaceTheme oldWidget) =>
      palette != oldWidget.palette;
}

ChatSurfaceForegroundPalette chatSurfaceForegroundPalette(
  BuildContext context, {
  bool isUser = false,
}) {
  if (!isUser) {
    final inherited = ChatSurfaceTheme.maybeOf(context);
    if (inherited != null) return inherited;
  }
  return computeChatSurfaceForegroundPalette(
    context,
    target: isUser
        ? ChatBubbleStyleTarget.user
        : ChatBubbleStyleTarget.assistant,
  );
}

ChatSurfaceForegroundPalette computeChatSurfaceForegroundPalette(
  BuildContext context, {
  ChatBubbleStyleTarget target = ChatBubbleStyleTarget.assistant,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final selection = _chatSurfaceStyleSelection(context, target);
  if (selection.style == ChatMessageBackgroundStyle.defaultStyle) {
    return ChatSurfaceForegroundPalette(
      strong: cs.secondary,
      medium: cs.secondary.withValues(alpha: 0.9),
      muted: cs.onSurface.withValues(alpha: 0.5),
      body: cs.onSurface.withValues(alpha: 0.7),
      divider: theme.brightness == Brightness.dark
          ? cs.onSurface.withValues(alpha: 0.24)
          : cs.outline.withValues(alpha: 0.15),
      accent: cs.primary,
    );
  }

  final base = resolveBubbleStyle(
    cs,
    theme.brightness,
    selection.style,
    selection.overrides,
  ).text;
  final bool isDark = theme.brightness == Brightness.dark;
  return ChatSurfaceForegroundPalette(
    strong: base.withValues(alpha: isDark ? 0.88 : 0.78),
    medium: base.withValues(alpha: isDark ? 0.76 : 0.66),
    muted: base.withValues(alpha: isDark ? 0.56 : 0.46),
    body: base.withValues(alpha: isDark ? 0.72 : 0.6),
    divider: base.withValues(alpha: isDark ? 0.16 : 0.14),
    accent: base.withValues(alpha: isDark ? 0.84 : 0.74),
  );
}
