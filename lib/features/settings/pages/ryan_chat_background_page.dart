import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../core/models/conversation_appearance.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/avatar_crop_page.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/settings_scaffold.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/file_import_helper.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../chat/widgets/chat_assistant_background.dart';
import '../widgets/custom_theme_widgets.dart';

class RyanChatBackgroundPage extends StatefulWidget {
  const RyanChatBackgroundPage({
    super.key,
    this.assistantId,
    this.conversationId,
  }) : assert((assistantId == null) != (conversationId == null));

  final String? assistantId;
  final String? conversationId;

  @override
  State<RyanChatBackgroundPage> createState() => _RyanChatBackgroundPageState();
}

class _RyanChatBackgroundPageState extends State<RyanChatBackgroundPage> {
  bool _busy = false;

  Future<void> _save(ChatWallpaperSettings? settings, {String? photo}) async {
    if (widget.conversationId case final id?) {
      final chat = context.read<ChatService>();
      final owner = chat.getConversation(id);
      if (owner == null) return;
      String? managedPhoto;
      if (photo != null) {
        final root = await AppDirectories.getImagesDirectory();
        managedPhoto = await FileImportHelper.copyXFile(
          XFile(photo),
          Directory(p.join(root.path, 'wallpapers')),
        );
        if (managedPhoto == null) {
          throw StateError('Could not save the cropped wallpaper');
        }
      }
      await chat.updateConversationExtras(id, (extras) {
        final settingsKey = ConversationAppearance.wallpaperSettingsKey;
        final photoKey = ConversationAppearance.wallpaperKey;
        if (settings == null) {
          extras.remove(settingsKey);
          extras.remove(photoKey);
        } else {
          extras[settingsKey] = settings.toJson();
          if (managedPhoto != null) {
            extras[photoKey] = SandboxPathResolver.canonicalize(managedPhoto);
          }
        }
        return extras;
      }, expectedOwner: owner);
      return;
    }
    final assistants = context.read<AssistantProvider>();
    final assistant = assistants.getById(widget.assistantId!);
    if (assistant == null) return;
    await assistants.updateAssistant(
      assistant.copyWith(
        background: photo,
        clearBackground: settings == null,
        useGradientBackground: false,
        wallpaperSettings:
            settings ??
            assistant.wallpaperSettings.copyWith(
              style: ChatWallpaperStyle.automatic,
            ),
      ),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.backgroundIconError,
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choosePhoto(ChatWallpaperSettings settings) => _run(() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final assistants = context.read<AssistantProvider>();
    final assistantId = widget.assistantId;
    final crop = await cropWallpaperPhoto(context, picked.path);
    if (crop == null) return;
    try {
      if (mounted) await _save(settings, photo: crop);
    } finally {
      // The assistant importer can keep the source on a copy failure.
      // Preserve it only if the saved reference still points at the source.
      if (assistantId == null ||
          assistants.getById(assistantId)?.background != crop) {
        try {
          await File(crop).delete();
        } on FileSystemException {
          // The file may already have been removed by cache cleanup.
        }
      }
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final assistants = context.watch<AssistantProvider>();
    final id = widget.conversationId;
    final conversation = id == null
        ? null
        : context.watch<ChatService>().getConversation(id);
    final assistantId = widget.assistantId ?? conversation?.assistantId;
    final assistant = assistantId == null
        ? assistants.currentAssistant
        : assistants.getById(assistantId);
    final local = conversation == null
        ? null
        : ConversationAppearance.fromExtras(conversation.extras);
    final appearance = ConversationAppearance.resolveWallpaper(
      assistant,
      local,
    );
    final settings = appearance.settings;
    final hasPhoto = appearance.image?.trim().isNotEmpty ?? false;
    final gradient = settings.style == ChatWallpaperStyle.gradient;

    void changeStyle(ChatWallpaperStyle style) {
      final next = settings.copyWith(style: style);
      if (!hasPhoto &&
          (style == ChatWallpaperStyle.clear ||
              style == ChatWallpaperStyle.softFocus)) {
        _choosePhoto(next);
      } else {
        _run(() => _save(next));
      }
    }

    String directionLabel(ChatWallpaperGradientDirection value) =>
        switch (value) {
          ChatWallpaperGradientDirection.vertical => l10n.ryanWallpaperVertical,
          ChatWallpaperGradientDirection.edges => l10n.ryanWallpaperEdges,
          ChatWallpaperGradientDirection.diagonal => l10n.ryanWallpaperDiagonal,
        };

    Widget colorRow(String label, Color color, {required bool end}) =>
        IosNavRow(
          icon: Lucide.Palette,
          label: label,
          trailing: CircleAvatar(radius: 10, backgroundColor: color),
          onTap: _busy
              ? null
              : () => _run(() async {
                  final picked = await showAppColorPicker(
                    context,
                    title: label,
                    initial: color,
                  );
                  if (picked == null || !mounted) return;
                  final argb = picked.withValues(alpha: 1).toARGB32();
                  await _save(
                    end
                        ? settings.copyWith(endColor: argb)
                        : settings.copyWith(startColor: argb),
                  );
                }),
        );

    return SettingsScaffold(
      appBar: settingsAppBar(
        title: Text(l10n.assistantEditChatBackgroundTitle),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: ColoredBox(
                color: colors.surfaceContainerLow,
                child: SizedBox(
                  height: 220,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: AspectRatio(
                          aspectRatio: MediaQuery.sizeOf(context).aspectRatio,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ChatAssistantBackground(preview: appearance),
                          ),
                        ),
                      ),
                      if (_busy)
                        const Align(
                          alignment: Alignment.topCenter,
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              children: [
                IosNavRow(
                  icon: Lucide.Image,
                  label: l10n.assistantEditChooseImageButton,
                  onTap: _busy
                      ? null
                      : () => _choosePhoto(
                          settings.copyWith(
                            style:
                                gradient ||
                                    settings.style ==
                                        ChatWallpaperStyle.softFocus
                                ? settings.style
                                : ChatWallpaperStyle.clear,
                            fadePhoto: gradient ? true : null,
                          ),
                        ),
                ),
                const IosRowDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final (style, label) in [
                        (ChatWallpaperStyle.clear, l10n.ryanWallpaperClear),
                        (
                          ChatWallpaperStyle.softFocus,
                          l10n.ryanWallpaperSoftFocus,
                        ),
                        (
                          ChatWallpaperStyle.solid,
                          l10n.displaySettingsPageChatMessageBackgroundSolid,
                        ),
                        (
                          ChatWallpaperStyle.gradient,
                          l10n.ryanWallpaperGradient,
                        ),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: settings.style == style,
                          showCheckmark: false,
                          onSelected: _busy
                              ? null
                              : (selected) {
                                  if (selected) changeStyle(style);
                                },
                        ),
                    ],
                  ),
                ),
                if (gradient) ...[
                  const IosRowDivider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final direction
                            in ChatWallpaperGradientDirection.values)
                          ChoiceChip(
                            label: Text(directionLabel(direction)),
                            selected: settings.direction == direction,
                            showCheckmark: false,
                            onSelected: _busy
                                ? null
                                : (selected) {
                                    if (selected) {
                                      _run(
                                        () => _save(
                                          settings.copyWith(
                                            direction: direction,
                                          ),
                                        ),
                                      );
                                    }
                                  },
                          ),
                      ],
                    ),
                  ),
                  const IosRowDivider(),
                  colorRow(
                    l10n.ryanBubbleGradientStart,
                    settings.startColor == null
                        ? colors.primaryContainer
                        : Color(settings.startColor!),
                    end: false,
                  ),
                  const IosRowDivider(),
                  colorRow(
                    l10n.ryanBubbleGradientEnd,
                    settings.endColor == null
                        ? colors.surface
                        : Color(settings.endColor!),
                    end: true,
                  ),
                  if (hasPhoto) ...[
                    const IosRowDivider(),
                    IosSwitchRow(
                      icon: Lucide.Image,
                      label: l10n.ryanWallpaperFadePhoto,
                      value: settings.fadePhoto,
                      onChanged: (value) => _run(
                        () => _save(settings.copyWith(fadePhoto: value)),
                      ),
                    ),
                  ],
                ],
              ],
            ),
            if (id == null
                ? hasPhoto ||
                      appearance.animatedTheme ||
                      settings.style != ChatWallpaperStyle.automatic
                : local?.wallpaper != null ||
                      local?.wallpaperSettings != null) ...[
              const SizedBox(height: 12),
              SectionCard(
                child: IosNavRow(
                  icon: Lucide.RotateCcw,
                  label: l10n.assistantEditClearButton,
                  onTap: _busy ? null : () => _run(() => _save(null)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
