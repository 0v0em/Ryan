import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/app_brand.dart';
import '../../../core/models/avatar_config.dart';
import '../../../core/models/conversation_appearance.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/user_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/storage/attachment_file_lock.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/avatar_crop_page.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/file_import_helper.dart';
import '../../../utils/platform_utils.dart';
import '../../../utils/sandbox_path_resolver.dart';

Future<bool> pickUserAvatarImage(
  BuildContext context, {
  String? conversationId,
}) async {
  if (kIsWeb) return false;
  if (conversationId != null) {
    final chat = context.read<ChatService>();
    return _pickAvatarImage(context, (path) async {
      await AttachmentFileLock.synchronized(() async {
        final saved = await FileImportHelper.copyXFile(
          XFile(path),
          await AppDirectories.getAvatarsDirectory(),
        );
        if (saved == null) throw StateError('Could not save avatar');
        await setConversationUserAvatar(
          chat,
          conversationId,
          AvatarConfig(
            type: AvatarType.file,
            value: SandboxPathResolver.canonicalize(saved),
          ),
        );
      });
      if (AppBrand.isVio && PlatformUtils.isMobileTarget) {
        await File(
          path,
        ).delete().onError<FileSystemException>((_, _) => File(path));
      }
    });
  }
  final user = context.read<UserProvider>();
  return _pickAvatarImage(context, user.setAvatarFilePath);
}

Future<void> setConversationUserAvatar(
  ChatService chat,
  String id,
  AvatarConfig avatar,
) => chat.updateConversationExtras(id, (extras) {
  final current = AvatarConfig.fromJson(
    extras[ConversationAppearance.userAvatarKey],
  );
  final history = <AvatarConfig>{
    avatar,
    if (current != null) current,
    ...ConversationAppearance.avatarHistory(extras),
  };
  extras[ConversationAppearance.userAvatarKey] = avatar.toJson();
  extras[ConversationAppearance.userAvatarHistoryKey] = [
    for (final item in history) item.toJson(),
  ];
  return extras;
});

Future<bool> pickAssistantAvatarImage(
  BuildContext context,
  String assistantId,
) async {
  if (kIsWeb) return false;
  final assistants = context.read<AssistantProvider>();
  return _pickAvatarImage(context, (path) async {
    final assistant = assistants.getById(assistantId);
    if (assistant == null) return;
    await assistants.updateAssistant(
      assistant.copyWith(avatar: path, useAssistantAvatar: true),
    );
  });
}

Future<bool> _pickAvatarImage(
  BuildContext context,
  Future<void> Function(String path) save,
) async {
  final l10n = AppLocalizations.of(context)!;
  try {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 90,
    );
    if (file == null || !context.mounted) return true;
    final path = AppBrand.isVio && PlatformUtils.isMobileTarget
        ? await cropAvatarPhoto(context, file.path)
        : file.path;
    if (path != null && context.mounted) await save(path);
    return true;
  } catch (error) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        message: error is PlatformException
            ? l10n.sideDrawerGalleryOpenError
            : l10n.sideDrawerGeneralImageError,
        type: NotificationType.error,
      );
    }
    return false;
  }
}
