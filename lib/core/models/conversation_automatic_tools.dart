enum AutomaticChatTool { webSearch, selectedFiles, generateImage }

enum AutomaticChatMediaSetting { inherit, enabled, disabled }

abstract final class ConversationAutomaticTools {
  static const _key = 'paused_automatic_tools_v1';
  static const _mediaKey = 'automatic_chat_media_v1';

  static AutomaticChatMediaSetting mediaSetting(Map<String, dynamic>? extras) =>
      switch (extras?[_mediaKey]) {
        true => AutomaticChatMediaSetting.enabled,
        false => AutomaticChatMediaSetting.disabled,
        _ => AutomaticChatMediaSetting.inherit,
      };

  static bool mediaEnabled(Map<String, dynamic>? extras, bool global) =>
      switch (mediaSetting(extras)) {
        AutomaticChatMediaSetting.inherit => global,
        AutomaticChatMediaSetting.enabled => true,
        AutomaticChatMediaSetting.disabled => false,
      };

  static Map<String, dynamic> setMediaSetting(
    Map<String, dynamic> extras,
    AutomaticChatMediaSetting setting,
  ) => switch (setting) {
    AutomaticChatMediaSetting.inherit => {...extras}..remove(_mediaKey),
    AutomaticChatMediaSetting.enabled => {...extras, _mediaKey: true},
    AutomaticChatMediaSetting.disabled => {...extras, _mediaKey: false},
  };

  static bool isPaused(Map<String, dynamic>? extras, AutomaticChatTool tool) {
    final paused = extras?[_key];
    return paused is List && paused.contains(tool.name);
  }

  static Map<String, dynamic> setPaused(
    Map<String, dynamic> extras,
    AutomaticChatTool tool,
    bool paused,
  ) {
    final stored = extras[_key];
    final names = <String>{if (stored is List) ...stored.whereType<String>()};
    if (paused) {
      names.add(tool.name);
    } else {
      names.remove(tool.name);
    }
    return {...extras}
      ..remove(_key)
      ..addAll({if (names.isNotEmpty) _key: names.toList()});
  }
}
