import '../../theme/chat_bubble_style.dart';
import 'assistant.dart';
import 'avatar_config.dart';
import 'chat_wallpaper_settings.dart';
import 'ryan_chat_fonts.dart';

class ConversationAppearance {
  const ConversationAppearance({
    this.wallpaper,
    this.wallpaperSettings,
    this.userBubble,
    this.assistantBubble,
    this.textColor,
    this.fonts = (chinese: null, english: null),
    this.userFontOverrides = (chinese: null, english: null),
    this.assistantFontOverrides = (chinese: null, english: null),
    this.userTextColorOverride,
    this.assistantTextColorOverride,
    this.showUserAvatar,
    this.userAvatar,
  });

  static const wallpaperKey = 'appearance.wallpaper';
  static const wallpaperSettingsKey = 'appearance.wallpaperSettings';
  static const userBubbleKey = 'appearance.userBubble';
  static const assistantBubbleKey = 'appearance.assistantBubble';
  static const textColorKey = 'appearance.textColor';
  static const aiNameKey = 'appearance.aiName';
  static const showAiModelKey = 'appearance.showAiModel';
  static const showUserAvatarKey = 'appearance.showUserAvatar';
  static const userAvatarKey = 'appearance.userAvatar';
  static const userAvatarHistoryKey = 'appearance.userAvatarHistory';

  static String bubbleKey(ChatBubbleStyleTarget target) =>
      target == ChatBubbleStyleTarget.user ? userBubbleKey : assistantBubbleKey;

  static String fontKey(RyanChatFontScript script, [RyanChatTextRole? role]) =>
      'appearance.font.${script.name}${role == null ? '' : '.${role.name}'}';

  static String textColorKeyFor(RyanChatTextRole role) =>
      '$textColorKey.${role.name}';

  final String? wallpaper;
  final ChatWallpaperSettings? wallpaperSettings;
  final ChatBubbleStyleOverrides? userBubble;
  final ChatBubbleStyleOverrides? assistantBubble;
  final int? textColor;
  final RyanChatTypeface fonts;
  final RyanChatTypeface userFontOverrides;
  final RyanChatTypeface assistantFontOverrides;
  final int? userTextColorOverride;
  final int? assistantTextColorOverride;
  final bool? showUserAvatar;
  final AvatarConfig? userAvatar;

  factory ConversationAppearance.fromExtras(Map<String, dynamic> extras) =>
      ConversationAppearance(
        wallpaper: switch (extras[wallpaperKey]) {
          final String path when path.isNotEmpty => path,
          _ => null,
        },
        wallpaperSettings: extras[wallpaperSettingsKey] is Map
            ? ChatWallpaperSettings.fromJson(extras[wallpaperSettingsKey])
            : null,
        userBubble: _readBubble(extras[userBubbleKey]),
        assistantBubble: _readBubble(extras[assistantBubbleKey]),
        textColor: _readColor(extras[textColorKey]),
        fonts: (
          chinese: _readFont(extras[fontKey(RyanChatFontScript.chinese)]),
          english: _readFont(extras[fontKey(RyanChatFontScript.english)]),
        ),
        userFontOverrides: _readRoleFonts(extras, RyanChatTextRole.user),
        assistantFontOverrides: _readRoleFonts(
          extras,
          RyanChatTextRole.assistant,
        ),
        userTextColorOverride: _readColor(
          extras[textColorKeyFor(RyanChatTextRole.user)],
        ),
        assistantTextColorOverride: _readColor(
          extras[textColorKeyFor(RyanChatTextRole.assistant)],
        ),
        showUserAvatar: switch (extras[showUserAvatarKey]) {
          final bool value => value,
          _ => null,
        },
        userAvatar: AvatarConfig.fromJson(extras[userAvatarKey]),
      );

  static Iterable<AvatarConfig> avatarHistory(Map<String, dynamic> extras) =>
      switch (extras[userAvatarHistoryKey]) {
        final List entries =>
          entries.map(AvatarConfig.fromJson).whereType<AvatarConfig>(),
        _ => const [],
      };

  static RyanChatTypeface _readRoleFonts(
    Map<String, dynamic> extras,
    RyanChatTextRole role,
  ) => (
    chinese: _readFont(extras[fontKey(RyanChatFontScript.chinese, role)]),
    english: _readFont(extras[fontKey(RyanChatFontScript.english, role)]),
  );

  RyanChatTypeface fontsFor(RyanChatTextRole role) {
    final selected = role == RyanChatTextRole.user
        ? userFontOverrides
        : assistantFontOverrides;
    return (
      chinese: selected.chinese ?? fonts.chinese,
      english: selected.english ?? fonts.english,
    );
  }

  int? textColorFor(RyanChatTextRole role) {
    final selected = role == RyanChatTextRole.user
        ? userTextColorOverride
        : assistantTextColorOverride;
    return selected ?? textColor;
  }

  static ChatBubbleStyleOverrides? _readBubble(Object? value) {
    if (value is Map) {
      final overrides = ChatBubbleStyleOverrides.fromJson(
        Map<String, dynamic>.from(value),
      );
      return overrides.isDefault ? null : overrides;
    }
    final color = _readColor(value);
    if (color == null) return null;
    return ChatBubbleStyleOverrides(
      customBackground: ChatBubbleBackground(
        ChatBubbleBackgroundKind.solid,
        colorArgb: color,
      ),
    );
  }

  ChatBubbleStyleOverrides? bubbleFor(ChatBubbleStyleTarget target) =>
      switch (target) {
        ChatBubbleStyleTarget.user => userBubble,
        ChatBubbleStyleTarget.assistant => assistantBubble,
        ChatBubbleStyleTarget.thinkingToolCard => null,
      };

  static ChatWallpaperAppearance resolveWallpaper(
    Assistant? assistant, [
    ConversationAppearance? local,
    ChatWallpaperAppearance? global,
  ]) {
    final inherited =
        global ??
        (
          image: assistant?.background,
          settings:
              assistant?.wallpaperSettings ?? const ChatWallpaperSettings(),
          animatedTheme: assistant?.useGradientBackground ?? false,
        );
    final settings =
        local?.wallpaperSettings ??
        (local?.wallpaper == null ? inherited.settings : null) ??
        const ChatWallpaperSettings();
    final animatedTheme =
        local?.wallpaper == null &&
        local?.wallpaperSettings == null &&
        inherited.animatedTheme;
    return (
      image: local?.wallpaper ?? inherited.image,
      settings: settings,
      animatedTheme: animatedTheme,
    );
  }

  static String? _readFont(Object? value) => value is String ? value : null;

  static int? _readColor(Object? value) =>
      value is int && value >= 0 && value <= 0xffffffff ? value : null;

  @override
  bool operator ==(Object other) =>
      other is ConversationAppearance &&
      other.wallpaper == wallpaper &&
      other.wallpaperSettings == wallpaperSettings &&
      other.userBubble == userBubble &&
      other.assistantBubble == assistantBubble &&
      other.textColor == textColor &&
      other.fonts == fonts &&
      other.userFontOverrides == userFontOverrides &&
      other.assistantFontOverrides == assistantFontOverrides &&
      other.userTextColorOverride == userTextColorOverride &&
      other.assistantTextColorOverride == assistantTextColorOverride &&
      other.showUserAvatar == showUserAvatar &&
      other.userAvatar == userAvatar;

  @override
  int get hashCode => Object.hash(
    wallpaper,
    wallpaperSettings,
    userBubble,
    assistantBubble,
    textColor,
    fonts,
    userFontOverrides,
    assistantFontOverrides,
    userTextColorOverride,
    assistantTextColorOverride,
    showUserAvatar,
    userAvatar,
  );
}
