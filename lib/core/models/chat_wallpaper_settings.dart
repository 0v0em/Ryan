typedef ChatWallpaperAppearance = ({
  String? image,
  ChatWallpaperSettings settings,
  bool animatedTheme,
});

const ChatWallpaperAppearance defaultChatWallpaper = (
  image: null,
  settings: ChatWallpaperSettings(),
  animatedTheme: false,
);

enum ChatWallpaperStyle { automatic, clear, softFocus, solid, gradient }

enum ChatWallpaperGradientDirection { vertical, edges, diagonal }

typedef WallpaperGradientOrigin = ({double x, double y});

class ChatWallpaperSettings {
  const ChatWallpaperSettings({
    this.style = ChatWallpaperStyle.automatic,
    this.direction = ChatWallpaperGradientDirection.vertical,
    this.startColor,
    this.endColor,
    this.fadePhoto = false,
    this.solidColor,
    this.solidEndColor,
    this.solidGradient = false,
    this.solidDirection = ChatWallpaperGradientDirection.vertical,
    this.solidGradientX = 0,
    this.solidGradientY = 0,
    this.gradientOrigin,
    this.blendSolidPhoto = false,
  });

  final ChatWallpaperStyle style;
  final ChatWallpaperGradientDirection direction;
  final int? startColor;
  final int? endColor;
  final bool fadePhoto;
  final int? solidColor;
  final int? solidEndColor;
  final bool solidGradient;
  final ChatWallpaperGradientDirection solidDirection;
  final double solidGradientX;
  final double solidGradientY;
  final WallpaperGradientOrigin? gradientOrigin;
  final bool blendSolidPhoto;

  bool get hidesPhoto =>
      (style == ChatWallpaperStyle.solid && !blendSolidPhoto) ||
      (style == ChatWallpaperStyle.gradient && !fadePhoto);

  bool get themed => hidesPhoto;

  ChatWallpaperSettings copyWith({
    ChatWallpaperStyle? style,
    ChatWallpaperGradientDirection? direction,
    int? startColor,
    int? endColor,
    bool? fadePhoto,
    int? solidColor,
    int? solidEndColor,
    bool? solidGradient,
    ChatWallpaperGradientDirection? solidDirection,
    double? solidGradientX,
    double? solidGradientY,
    WallpaperGradientOrigin? gradientOrigin,
    bool? blendSolidPhoto,
  }) => ChatWallpaperSettings(
    style: style ?? this.style,
    direction: direction ?? this.direction,
    startColor: startColor ?? this.startColor,
    endColor: endColor ?? this.endColor,
    fadePhoto: fadePhoto ?? this.fadePhoto,
    solidColor: solidColor ?? this.solidColor,
    solidEndColor: solidEndColor ?? this.solidEndColor,
    solidGradient: solidGradient ?? this.solidGradient,
    solidDirection: solidDirection ?? this.solidDirection,
    solidGradientX: solidGradientX ?? this.solidGradientX,
    solidGradientY: solidGradientY ?? this.solidGradientY,
    gradientOrigin: gradientOrigin ?? this.gradientOrigin,
    blendSolidPhoto: blendSolidPhoto ?? this.blendSolidPhoto,
  );

  Map<String, Object?> toJson() => {
    'style': style.name,
    'direction': direction.name,
    if (startColor != null) 'start': startColor,
    if (endColor != null) 'end': endColor,
    if (fadePhoto) 'fadePhoto': true,
    if (solidColor != null) 'solidColor': solidColor,
    if (solidEndColor != null) 'solidEndColor': solidEndColor,
    if (solidGradient) 'solidGradient': true,
    if (solidDirection != ChatWallpaperGradientDirection.vertical)
      'solidDirection': solidDirection.name,
    if (solidGradientX != 0) 'solidGradientX': solidGradientX,
    if (solidGradientY != 0) 'solidGradientY': solidGradientY,
    if (gradientOrigin case final origin?)
      'gradientOrigin': [origin.x, origin.y],
    if (blendSolidPhoto) 'blendSolidPhoto': true,
  };

  factory ChatWallpaperSettings.fromJson(Object? value) {
    if (value is! Map) return const ChatWallpaperSettings();
    int? color(Object? value) =>
        value is int && value >= 0 && value <= 0xffffffff ? value : null;
    double position(Object? value) =>
        value is num && value.isFinite ? value.clamp(-1.0, 1.0).toDouble() : 0;
    ChatWallpaperGradientDirection direction(String key) =>
        ChatWallpaperGradientDirection.values
            .where((item) => item.name == value[key])
            .firstOrNull ??
        ChatWallpaperGradientDirection.vertical;
    final origin = value['gradientOrigin'];
    return ChatWallpaperSettings(
      style:
          ChatWallpaperStyle.values
              .where((item) => item.name == value['style'])
              .firstOrNull ??
          ChatWallpaperStyle.automatic,
      direction: direction('direction'),
      startColor: color(value['start']),
      endColor: color(value['end']),
      fadePhoto: value['fadePhoto'] == true,
      solidColor: color(value['solidColor']),
      solidEndColor: color(value['solidEndColor']),
      solidGradient: value['solidGradient'] == true,
      solidDirection: direction('solidDirection'),
      solidGradientX: position(value['solidGradientX']),
      solidGradientY: position(value['solidGradientY']),
      gradientOrigin: origin is List && origin.length == 2
          ? (x: position(origin[0]), y: position(origin[1]))
          : null,
      blendSolidPhoto: value['blendSolidPhoto'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatWallpaperSettings &&
      style == other.style &&
      direction == other.direction &&
      startColor == other.startColor &&
      endColor == other.endColor &&
      fadePhoto == other.fadePhoto &&
      solidColor == other.solidColor &&
      solidEndColor == other.solidEndColor &&
      solidGradient == other.solidGradient &&
      solidDirection == other.solidDirection &&
      solidGradientX == other.solidGradientX &&
      solidGradientY == other.solidGradientY &&
      gradientOrigin == other.gradientOrigin &&
      blendSolidPhoto == other.blendSolidPhoto;

  @override
  int get hashCode => Object.hash(
    style,
    direction,
    startColor,
    endColor,
    fadePhoto,
    solidColor,
    solidEndColor,
    solidGradient,
    solidDirection,
    solidGradientX,
    solidGradientY,
    gradientOrigin,
    blendSolidPhoto,
  );
}
