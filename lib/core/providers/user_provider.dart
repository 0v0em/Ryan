import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';
import '../app_brand.dart';
import '../database/business_preferences.dart';
import '../database/business_settings_router.dart';
import '../models/avatar_config.dart';
import '../../utils/sandbox_path_resolver.dart';
import '../../utils/avatar_cache.dart';
import '../../utils/app_directories.dart';

class UserProvider extends ChangeNotifier {
  static const String _prefsUserNameKey = 'user_name';
  static const String _prefsAvatarTypeKey =
      'avatar_type'; // emoji | url | file | null
  static const String _prefsAvatarValueKey = 'avatar_value';

  final BusinessPreferences preferences;
  String _name = 'User';
  String get name => _name;
  bool _hasSavedName = false;

  String? _avatarType; // 'emoji', 'url', 'file'
  String? _avatarValue;
  String? get avatarType => _avatarType;
  String? get avatarValue => _avatarValue;

  AvatarConfig? get avatar =>
      AvatarConfig.fromJson({'type': _avatarType, 'value': _avatarValue});
  List<AvatarConfig> _avatarHistory = const [];
  Iterable<AvatarConfig> get avatarHistory =>
      _avatarHistory.where((item) => item != avatar);
  late final Future<void> _loaded;
  Future<void> _avatarWrites = Future<void>.value();

  UserProvider({required this.preferences}) {
    _loaded = _load();
  }

  Future<void> _load() async {
    await preferences.load();
    final n = preferences.getString(_prefsUserNameKey);
    if (n != null && n.isNotEmpty) {
      _name = n;
      _hasSavedName = true;
      notifyListeners();
    }
    _avatarType = preferences.getString(_prefsAvatarTypeKey);
    final rawAvatar = preferences.getString(_prefsAvatarValueKey);
    _avatarValue = rawAvatar == null
        ? null
        : SandboxPathResolver.fix(rawAvatar);
    if (AppBrand.isVio) {
      _avatarHistory = [
        for (final entry
            in preferences.getStringList(
                  BusinessKeyRegistry.userAvatarHistoryKey,
                ) ??
                const <String>[])
          if (_readAvatar(entry) case final item?) item,
      ];
    }
    // Persist the fixed path back if it changed (helps desktop after imports)
    if (rawAvatar != null &&
        _avatarValue != null &&
        rawAvatar != _avatarValue) {
      try {
        await preferences.setString(_prefsAvatarValueKey, _avatarValue!);
      } catch (_) {}
    }
    // Only notify if avatar exists; otherwise rely on name notify above
    if (avatar != null || _avatarHistory.isNotEmpty) {
      notifyListeners();
    }
  }

  AvatarConfig? _readAvatar(String value) {
    try {
      final saved = AvatarConfig.fromJson(jsonDecode(value));
      if (saved?.type == AvatarType.file) {
        return AvatarConfig(
          type: AvatarType.file,
          value: SandboxPathResolver.fix(saved!.value),
        );
      }
      return saved;
    } on FormatException {
      return null;
    }
  }

  // Set localized default name if user hasn't saved a custom one
  void setDefaultNameIfUnset(String localizedDefaultName) {
    if (_hasSavedName) return;
    final v = localizedDefaultName.trim();
    if (v.isEmpty) return;
    if (_name != v) {
      _name = v;
      notifyListeners();
    }
  }

  Future<void> setName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == _name) return;
    _name = trimmed;
    notifyListeners();
    await preferences.setString(_prefsUserNameKey, _name);
  }

  Future<void> setAvatarEmoji(String emoji) async {
    final e = emoji.trim();
    if (e.isEmpty) return;
    await _changeAvatar(AvatarConfig(type: AvatarType.emoji, value: e));
  }

  Future<void> setAvatarUrl(String url) async {
    final u = url.trim();
    if (u.isEmpty) return;
    await _changeAvatar(AvatarConfig(type: AvatarType.url, value: u));
    // Prefetch to enable offline display later
    try {
      await AvatarCache.getPath(u);
    } catch (_) {}
  }

  Future<void> setAvatarFilePath(String path) async {
    final p = path.trim();
    if (p.isEmpty) return;
    final fixedInput = SandboxPathResolver.fix(p);
    var savedPath = fixedInput;
    // Copy the picked image into app persistent storage so it survives reinstall/update
    try {
      final src = File(fixedInput);
      if (!await src.exists()) return;
      final avatars = await AppDirectories.getAvatarsDirectory();
      if (!await avatars.exists()) {
        await avatars.create(recursive: true);
      }
      String ext = '';
      final dot = fixedInput.lastIndexOf('.');
      if (dot != -1 && dot < p.length - 1) {
        ext = fixedInput.substring(dot + 1).toLowerCase();
        // Basic sanitize
        if (ext.length > 6) ext = 'jpg';
      } else {
        ext = 'jpg';
      }
      final filename = 'avatar_${DateTime.now().microsecondsSinceEpoch}.$ext';
      final dest = File('${avatars.path}/$filename');
      await src.copy(dest.path);
      savedPath = dest.path;
    } catch (_) {
      // Fallback to original path if copy fails (may still be temporary)
    }
    await _changeAvatar(AvatarConfig(type: AvatarType.file, value: savedPath));
  }

  Future<void> selectPreviousAvatar(AvatarConfig previous) async {
    await _loaded;
    if (_avatarHistory.contains(previous)) await _changeAvatar(previous);
  }

  Future<void> resetAvatar() => _changeAvatar(null);

  Future<void> _changeAvatar(AvatarConfig? next) {
    final update = _avatarWrites.then((_) async {
      await _loaded;
      final previous = avatar;
      if (previous == next) return;
      final recent = <AvatarConfig>{
        if (next != null) next,
        if (previous != null) previous,
        ..._avatarHistory,
      }.toList(growable: false);
      final changes = <String, Object>{
        if (next != null) ...{
          _prefsAvatarTypeKey: next.type.name,
          _prefsAvatarValueKey: next.value,
        },
        if (AppBrand.isVio)
          BusinessKeyRegistry.userAvatarHistoryKey: [
            for (final item in recent) jsonEncode(item.toJson()),
          ],
      };
      if (changes.isNotEmpty) await preferences.setMany(changes);
      if (next == null) {
        await preferences.remove(_prefsAvatarTypeKey);
        await preferences.remove(_prefsAvatarValueKey);
      }
      _avatarType = next?.type.name;
      _avatarValue = next?.value;
      if (AppBrand.isVio) _avatarHistory = recent;
      notifyListeners();

      if (!AppBrand.isVio &&
          previous?.type == AvatarType.file &&
          next?.type == AvatarType.file) {
        final old = File(previous!.value);
        try {
          if ((old.path.contains('/avatars/') ||
                  old.path.contains('\\avatars\\')) &&
              await old.exists()) {
            await old.delete();
          }
        } on FileSystemException {
          // The selection is already saved; the previous file may be gone.
        }
      }
    });
    _avatarWrites = update.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return update;
  }
}
