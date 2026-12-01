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

class ChatWallpaperSettings {
  const ChatWallpaperSettings({
    this.style = ChatWallpaperStyle.automatic,
    this.direction = ChatWallpaperGradientDirection.vertical,
    this.startColor,
    this.endColor,
    this.fadePhoto = false,
  });

  final ChatWallpaperStyle style;
  final ChatWallpaperGradientDirection direction;
  final int? startColor;
  final int? endColor;
  final bool fadePhoto;

  bool get themed =>
      style == ChatWallpaperStyle.solid ||
      (style == ChatWallpaperStyle.gradient && !fadePhoto);

  ChatWallpaperSettings copyWith({
    ChatWallpaperStyle? style,
    ChatWallpaperGradientDirection? direction,
    int? startColor,
    int? endColor,
    bool? fadePhoto,
  }) => ChatWallpaperSettings(
    style: style ?? this.style,
    direction: direction ?? this.direction,
    startColor: startColor ?? this.startColor,
    endColor: endColor ?? this.endColor,
    fadePhoto: fadePhoto ?? this.fadePhoto,
  );

  Map<String, Object?> toJson() => {
    'style': style.name,
    'direction': direction.name,
    if (startColor != null) 'start': startColor,
    if (endColor != null) 'end': endColor,
    if (fadePhoto) 'fadePhoto': true,
  };

  factory ChatWallpaperSettings.fromJson(Object? value) {
    if (value is! Map) return const ChatWallpaperSettings();
    int? color(Object? value) =>
        value is int && value >= 0 && value <= 0xffffffff ? value : null;
    return ChatWallpaperSettings(
      style:
          ChatWallpaperStyle.values
              .where((item) => item.name == value['style'])
              .firstOrNull ??
          ChatWallpaperStyle.automatic,
      direction:
          ChatWallpaperGradientDirection.values
              .where((item) => item.name == value['direction'])
              .firstOrNull ??
          ChatWallpaperGradientDirection.vertical,
      startColor: color(value['start']),
      endColor: color(value['end']),
      fadePhoto: value['fadePhoto'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatWallpaperSettings &&
      style == other.style &&
      direction == other.direction &&
      startColor == other.startColor &&
      endColor == other.endColor &&
      fadePhoto == other.fadePhoto;

  @override
  int get hashCode =>
      Object.hash(style, direction, startColor, endColor, fadePhoto);
}
