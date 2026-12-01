import 'package:flutter/material.dart';

import '../core/providers/settings_provider.dart';

enum ChatBubbleStyleTarget { user, assistant, thinkingToolCard }

enum ChatBubbleBackgroundKind { defaultStyle, frosted, solid, gradient, image }

enum ChatBubbleGradientDirection { horizontal, vertical, diagonal }

enum ChatBubbleTexture { smooth, satin, paper, glass }

class ChatBubbleBackground {
  const ChatBubbleBackground(
    this.kind, {
    this.colorArgb,
    this.endArgb,
    this.direction = ChatBubbleGradientDirection.diagonal,
    this.imagePath,
  });

  final ChatBubbleBackgroundKind kind;
  final int? colorArgb;
  final int? endArgb;
  final ChatBubbleGradientDirection direction;
  final String? imagePath;

  ChatMessageBackgroundStyle get style => switch (kind) {
    ChatBubbleBackgroundKind.defaultStyle =>
      ChatMessageBackgroundStyle.defaultStyle,
    ChatBubbleBackgroundKind.frosted => ChatMessageBackgroundStyle.frosted,
    _ => ChatMessageBackgroundStyle.solid,
  };

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    if (colorArgb != null) 'color': colorArgb,
    if (endArgb != null) 'end': endArgb,
    if (kind == ChatBubbleBackgroundKind.gradient) 'direction': direction.name,
    if (imagePath != null) 'imagePath': imagePath,
  };

  static ChatBubbleBackground? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = ChatBubbleBackgroundKind.values
        .where((kind) => kind.name == raw['kind'])
        .firstOrNull;
    if (kind == null) return null;
    final imagePath = raw['imagePath'];
    if (kind == ChatBubbleBackgroundKind.image &&
        (imagePath is! String || imagePath.isEmpty)) {
      return null;
    }
    return ChatBubbleBackground(
      kind,
      colorArgb: _asInt(raw['color']),
      endArgb: _asInt(raw['end']),
      direction:
          ChatBubbleGradientDirection.values
              .where((direction) => direction.name == raw['direction'])
              .firstOrNull ??
          ChatBubbleGradientDirection.diagonal,
      imagePath: kind == ChatBubbleBackgroundKind.image
          ? imagePath as String
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatBubbleBackground &&
      kind == other.kind &&
      colorArgb == other.colorArgb &&
      endArgb == other.endArgb &&
      direction == other.direction &&
      imagePath == other.imagePath;

  @override
  int get hashCode =>
      Object.hash(kind, colorArgb, endArgb, direction, imagePath);
}

/// Optional overrides for frosted/solid chat bubbles.
///
/// Every field is nullable. `null` means keep today's hardcoded default
/// (theme-following colors, 0.8pt border, 16pt corners, sigma 14, etc.).
class ChatBubbleStyleOverrides {
  const ChatBubbleStyleOverrides({
    this.customBackground,
    this.backgroundArgbLight,
    this.backgroundArgbDark,
    this.borderArgbLight,
    this.borderArgbDark,
    this.textArgbLight,
    this.textArgbDark,
    this.borderWidth,
    this.borderOpacity,
    this.cornerRadius,
    this.blurSigma,
    this.frostedOpacity,
    this.solidOpacity,
    this.texture = ChatBubbleTexture.smooth,
    this.surfaceOpacity,
  });

  static const assistantPreferenceKey = 'chat_bubble_style_overrides_v1';
  static const userPreferenceKey = 'chat_bubble_style_overrides_user_v1';

  final ChatBubbleBackground? customBackground;

  // Shared colors (RGB; alpha comes from the opacity fields).
  final int? backgroundArgbLight;
  final int? backgroundArgbDark;
  final int? borderArgbLight;
  final int? borderArgbDark;
  final int? textArgbLight;
  final int? textArgbDark;

  // Shared geometry.
  final double? borderWidth; // null -> 0.8
  final double? borderOpacity; // null -> frosted 0.14 / solid 0.16
  final double? cornerRadius; // null -> 16

  // Per-style.
  final double? blurSigma; // frosted only, null -> 14
  final double? frostedOpacity; // null -> 0.66
  final double? solidOpacity; // null -> 1.0

  final ChatBubbleTexture texture;
  final double? surfaceOpacity;

  bool get hasCustomSurface =>
      texture != ChatBubbleTexture.smooth || surfaceOpacity != null;

  double surfaceOpacityFor(double fallback) =>
      (surfaceOpacity ?? (texture == ChatBubbleTexture.glass ? 0.52 : fallback))
          .clamp(0.0, 1.0);

  bool get isDefault =>
      customBackground == null &&
      backgroundArgbLight == null &&
      backgroundArgbDark == null &&
      borderArgbLight == null &&
      borderArgbDark == null &&
      textArgbLight == null &&
      textArgbDark == null &&
      borderWidth == null &&
      borderOpacity == null &&
      cornerRadius == null &&
      blurSigma == null &&
      frostedOpacity == null &&
      solidOpacity == null &&
      !hasCustomSurface;

  bool hasTextOverride(Brightness brightness) => brightness == Brightness.dark
      ? textArgbDark != null
      : textArgbLight != null;

  ChatBubbleStyleOverrides copyWith({
    ChatBubbleBackground? Function()? customBackground,
    int? Function()? backgroundArgbLight,
    int? Function()? backgroundArgbDark,
    int? Function()? borderArgbLight,
    int? Function()? borderArgbDark,
    int? Function()? textArgbLight,
    int? Function()? textArgbDark,
    double? Function()? borderWidth,
    double? Function()? borderOpacity,
    double? Function()? cornerRadius,
    double? Function()? blurSigma,
    double? Function()? frostedOpacity,
    double? Function()? solidOpacity,
    ChatBubbleTexture? texture,
    double? Function()? surfaceOpacity,
  }) {
    return ChatBubbleStyleOverrides(
      customBackground: customBackground == null
          ? this.customBackground
          : customBackground(),
      backgroundArgbLight: backgroundArgbLight != null
          ? backgroundArgbLight()
          : this.backgroundArgbLight,
      backgroundArgbDark: backgroundArgbDark != null
          ? backgroundArgbDark()
          : this.backgroundArgbDark,
      borderArgbLight: borderArgbLight != null
          ? borderArgbLight()
          : this.borderArgbLight,
      borderArgbDark: borderArgbDark != null
          ? borderArgbDark()
          : this.borderArgbDark,
      textArgbLight: textArgbLight != null
          ? textArgbLight()
          : this.textArgbLight,
      textArgbDark: textArgbDark != null ? textArgbDark() : this.textArgbDark,
      borderWidth: borderWidth != null ? borderWidth() : this.borderWidth,
      borderOpacity: borderOpacity != null
          ? borderOpacity()
          : this.borderOpacity,
      cornerRadius: cornerRadius != null ? cornerRadius() : this.cornerRadius,
      blurSigma: blurSigma != null ? blurSigma() : this.blurSigma,
      frostedOpacity: frostedOpacity != null
          ? frostedOpacity()
          : this.frostedOpacity,
      solidOpacity: solidOpacity != null ? solidOpacity() : this.solidOpacity,
      texture: texture ?? this.texture,
      surfaceOpacity: surfaceOpacity != null
          ? surfaceOpacity()
          : this.surfaceOpacity,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (customBackground != null)
      'customBackground': customBackground!.toJson(),
    if (backgroundArgbLight != null) 'backgroundArgbLight': backgroundArgbLight,
    if (backgroundArgbDark != null) 'backgroundArgbDark': backgroundArgbDark,
    if (borderArgbLight != null) 'borderArgbLight': borderArgbLight,
    if (borderArgbDark != null) 'borderArgbDark': borderArgbDark,
    if (textArgbLight != null) 'textArgbLight': textArgbLight,
    if (textArgbDark != null) 'textArgbDark': textArgbDark,
    if (borderWidth != null) 'borderWidth': borderWidth,
    if (borderOpacity != null) 'borderOpacity': borderOpacity,
    if (cornerRadius != null) 'cornerRadius': cornerRadius,
    if (blurSigma != null) 'blurSigma': blurSigma,
    if (frostedOpacity != null) 'frostedOpacity': frostedOpacity,
    if (solidOpacity != null) 'solidOpacity': solidOpacity,
    if (texture != ChatBubbleTexture.smooth) 'texture': texture.name,
    if (surfaceOpacity != null) 'surfaceOpacity': surfaceOpacity,
  };

  factory ChatBubbleStyleOverrides.fromJson(Map<String, dynamic> json) {
    return ChatBubbleStyleOverrides(
      customBackground: ChatBubbleBackground.fromJson(json['customBackground']),
      backgroundArgbLight: _asInt(json['backgroundArgbLight']),
      backgroundArgbDark: _asInt(json['backgroundArgbDark']),
      borderArgbLight: _asInt(json['borderArgbLight']),
      borderArgbDark: _asInt(json['borderArgbDark']),
      textArgbLight: _asInt(json['textArgbLight']),
      textArgbDark: _asInt(json['textArgbDark']),
      borderWidth: _asDouble(json['borderWidth']),
      borderOpacity: _asDouble(json['borderOpacity']),
      cornerRadius: _asDouble(json['cornerRadius']),
      blurSigma: _asDouble(json['blurSigma']),
      frostedOpacity: _asDouble(json['frostedOpacity']),
      solidOpacity: _asDouble(json['solidOpacity']),
      texture:
          ChatBubbleTexture.values
              .where((texture) => texture.name == json['texture'])
              .firstOrNull ??
          ChatBubbleTexture.smooth,
      surfaceOpacity: _asDouble(json['surfaceOpacity'])?.clamp(0.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatBubbleStyleOverrides &&
      other.customBackground == customBackground &&
      other.backgroundArgbLight == backgroundArgbLight &&
      other.backgroundArgbDark == backgroundArgbDark &&
      other.borderArgbLight == borderArgbLight &&
      other.borderArgbDark == borderArgbDark &&
      other.textArgbLight == textArgbLight &&
      other.textArgbDark == textArgbDark &&
      other.borderWidth == borderWidth &&
      other.borderOpacity == borderOpacity &&
      other.cornerRadius == cornerRadius &&
      other.blurSigma == blurSigma &&
      other.frostedOpacity == frostedOpacity &&
      other.solidOpacity == solidOpacity &&
      other.texture == texture &&
      other.surfaceOpacity == surfaceOpacity;

  @override
  int get hashCode => Object.hash(
    customBackground,
    backgroundArgbLight,
    backgroundArgbDark,
    borderArgbLight,
    borderArgbDark,
    textArgbLight,
    textArgbDark,
    borderWidth,
    borderOpacity,
    cornerRadius,
    blurSigma,
    frostedOpacity,
    solidOpacity,
    texture,
    surfaceOpacity,
  );
}

class ResolvedBubbleStyle {
  const ResolvedBubbleStyle({
    required this.background,
    required this.border,
    required this.text,
    required this.borderWidth,
    required this.radius,
    required this.blurSigma,
    this.gradient,
    this.imagePath,
  });

  final Color background;
  final Color border;
  final Color text;
  final double borderWidth;
  final double radius;
  final double blurSigma;
  final LinearGradient? gradient;
  final String? imagePath;
}

/// Resolve overrides + theme + style into the values the chat surface paints.
///
/// Fallbacks match the previous hardcoded frosted/solid branch so leaving
/// every field `null` preserves current pixels.
ResolvedBubbleStyle resolveBubbleStyle(
  ColorScheme cs,
  Brightness brightness,
  ChatMessageBackgroundStyle style,
  ChatBubbleStyleOverrides overrides,
) {
  final isDark = brightness == Brightness.dark;
  final custom = overrides.customBackground;
  final bgArgb = custom == null
      ? (isDark ? overrides.backgroundArgbDark : overrides.backgroundArgbLight)
      : custom.colorArgb;
  final borderArgb = isDark
      ? overrides.borderArgbDark
      : overrides.borderArgbLight;
  final textArgb = isDark ? overrides.textArgbDark : overrides.textArgbLight;

  final opacity = overrides.surfaceOpacityFor(switch (style) {
    ChatMessageBackgroundStyle.frosted => overrides.frostedOpacity ?? 0.66,
    ChatMessageBackgroundStyle.solid => overrides.solidOpacity ?? 1.0,
    ChatMessageBackgroundStyle.defaultStyle => overrides.solidOpacity ?? 1.0,
  });
  final borderOpacity =
      overrides.borderOpacity ??
      (style == ChatMessageBackgroundStyle.frosted ? 0.14 : 0.16);

  var background = (bgArgb != null ? Color(bgArgb) : cs.surfaceContainerHigh)
      .withValues(alpha: opacity);
  Color text = textArgb != null ? Color(textArgb) : cs.onSurface;
  LinearGradient? gradient;
  final imagePath = custom?.imagePath;
  if (imagePath != null) {
    background = const Color(0xff303239).withValues(alpha: opacity);
    text = opacity < .55 ? cs.onSurface : Colors.white;
  } else if (custom?.kind == ChatBubbleBackgroundKind.gradient) {
    var start = Color(custom?.colorArgb ?? cs.primaryContainer.toARGB32());
    var end = Color(custom?.endArgb ?? cs.tertiaryContainer.toARGB32());
    final lighter = start.computeLuminance() > end.computeLuminance()
        ? start
        : end;
    final darker = lighter == start ? end : start;
    if (darker.computeLuminance() >= 0.175) {
      text = Colors.black;
    } else {
      text = Colors.white;
      if (lighter.computeLuminance() > 0.183) {
        final scrim = Colors.black.withValues(alpha: 0.54);
        start = Color.alphaBlend(scrim, start);
        end = Color.alphaBlend(scrim, end);
      }
    }
    final (begin, finish) = switch (custom!.direction) {
      ChatBubbleGradientDirection.horizontal => (
        Alignment.centerLeft,
        Alignment.centerRight,
      ),
      ChatBubbleGradientDirection.vertical => (
        Alignment.topCenter,
        Alignment.bottomCenter,
      ),
      ChatBubbleGradientDirection.diagonal => (
        Alignment.topLeft,
        Alignment.bottomRight,
      ),
    };
    if (opacity < 1) {
      start = start.withValues(alpha: opacity);
      end = end.withValues(alpha: opacity);
      final blended = Color.alphaBlend(Color.lerp(start, end, .5)!, cs.surface);
      text = blended.computeLuminance() >= 0.175 ? Colors.black : Colors.white;
    }
    gradient = LinearGradient(begin: begin, end: finish, colors: [start, end]);
    background = Color.lerp(start, end, 0.5)!;
  } else if ((custom != null || overrides.hasCustomSurface) && bgArgb != null) {
    text = Color.alphaBlend(background, cs.surface).computeLuminance() >= 0.175
        ? Colors.black
        : Colors.white;
  }

  return ResolvedBubbleStyle(
    background: background,
    border: (borderArgb != null ? Color(borderArgb) : cs.outlineVariant)
        .withValues(
          alpha: overrides.hasCustomSurface
              ? borderOpacity * opacity
              : borderOpacity,
        ),
    text: text,
    borderWidth: overrides.borderWidth ?? 0.8,
    radius: overrides.cornerRadius ?? 16,
    blurSigma: opacity == 0 && overrides.hasCustomSurface
        ? 0
        : overrides.blurSigma ?? 14,
    gradient: gradient,
    imagePath: imagePath,
  );
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return null;
}
