import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../core/models/conversation_appearance.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/avatar_crop_page.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/settings_scaffold.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../theme/palettes.dart';
import '../../../theme/wallpaper_gradient.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/file_import_helper.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../chat/widgets/chat_assistant_background.dart';
import '../widgets/custom_theme_widgets.dart';
import '../widgets/interface_paint_editor.dart';
import '../widgets/ryan_interface_backdrop.dart';
import '../widgets/theme_mode_picker.dart';

class RyanChatBackgroundPage extends StatefulWidget {
  const RyanChatBackgroundPage({super.key, this.conversationId})
    : systemInterface = false;

  const RyanChatBackgroundPage.system({super.key})
    : conversationId = null,
      systemInterface = true;

  final String? conversationId;
  final bool systemInterface;

  @override
  State<RyanChatBackgroundPage> createState() => _RyanChatBackgroundPageState();
}

class _RyanChatBackgroundPageState extends State<RyanChatBackgroundPage> {
  bool _busy = false;
  bool _editingSection = false;
  ChatWallpaperSettings? _gradientDraft;

  Future<void> _save(ChatWallpaperSettings? settings, {String? photo}) async {
    if (widget.systemInterface) {
      final preferences = context.read<SettingsProvider>();
      final imported = photo == null ? null : await _importPhoto(photo);
      await preferences.setRyanInterfaceWallpaper(
        settings == null
            ? null
            : (
                image: imported ?? preferences.ryanInterfaceWallpaper?.image,
                settings: settings,
                animatedTheme: false,
              ),
      );
      return;
    }
    if (widget.conversationId case final id?) {
      final chat = context.read<ChatService>();
      final owner = chat.getConversation(id);
      if (owner == null) return;
      final managedPhoto = photo == null ? null : await _importPhoto(photo);
      await chat.updateConversationExtras(id, (extras) {
        final settingsKey = ConversationAppearance.wallpaperSettingsKey;
        final photoKey = ConversationAppearance.wallpaperKey;
        if (settings == null) {
          extras.remove(settingsKey);
          extras.remove(photoKey);
        } else {
          extras[settingsKey] = settings.toJson();
          if (managedPhoto != null) {
            extras[photoKey] = managedPhoto;
          }
        }
        return extras;
      }, expectedOwner: owner);
      return;
    }
    final preferences = context.read<SettingsProvider>();
    final current = ConversationAppearance.resolveWallpaper(
      context.read<AssistantProvider>().currentAssistant,
      null,
      preferences.ryanGlobalChatWallpaper,
    );
    final imported = photo == null ? null : await _importPhoto(photo);
    await preferences.setRyanGlobalChatWallpaper(
      settings == null
          ? defaultChatWallpaper
          : (
              image: imported ?? current.image,
              settings: settings,
              animatedTheme: false,
            ),
    );
  }

  Future<String> _importPhoto(String photo) async {
    final root = await AppDirectories.getImagesDirectory();
    final saved = await FileImportHelper.copyXFile(
      XFile(photo),
      Directory(p.join(root.path, 'wallpapers')),
    );
    if (saved == null) throw StateError('Could not save the cropped wallpaper');
    return SandboxPathResolver.canonicalize(saved);
  }

  Future<void> _run(
    Future<void> Function() action, {
    String? failureMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message:
              failureMessage ??
              AppLocalizations.of(context)!.backgroundIconError,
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
    final crop = await cropWallpaperPhoto(context, picked.path);
    if (crop == null) return;
    try {
      if (mounted) await _save(settings, photo: crop);
    } finally {
      try {
        await File(crop).delete();
      } on FileSystemException {
        // The file may already have been removed by cache cleanup.
      }
    }
  });

  Future<void> _chooseColor(
    String label,
    Color initial,
    Future<void> Function(int) save,
  ) async {
    final picked = await showAppColorPicker(
      context,
      title: label,
      initial: initial,
    );
    if (picked == null || !mounted) return;
    await _run(() => save(picked.withValues(alpha: 1).toARGB32()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final system = widget.systemInterface;
    final sectionPaint = system
        ? context.select(
            (SettingsProvider settings) => settings.ryanInterfaceSectionPaint,
          )
        : null;
    final assistants = system ? null : context.watch<AssistantProvider>();
    final scopedWallpaper = context
        .select<SettingsProvider, ChatWallpaperAppearance?>(
          (settings) => system
              ? settings.ryanInterfaceWallpaper
              : settings.ryanGlobalChatWallpaper,
        );
    final id = widget.conversationId;
    final conversation = id == null
        ? null
        : context.watch<ChatService>().getConversation(id);
    final assistantId = conversation?.assistantId;
    final assistant = assistantId == null
        ? assistants?.currentAssistant
        : assistants?.getById(assistantId);
    final local = conversation == null
        ? null
        : ConversationAppearance.fromExtras(conversation.extras);
    final appearance = system
        ? scopedWallpaper ?? defaultChatWallpaper
        : ConversationAppearance.resolveWallpaper(
            assistant,
            local,
            scopedWallpaper,
          );
    final settings = appearance.settings;
    final hasPhoto = appearance.image?.trim().isNotEmpty ?? false;
    final gradient = settings.style == ChatWallpaperStyle.gradient;
    final solid = settings.style == ChatWallpaperStyle.solid;
    final solidStart = settings.solidColor == null
        ? colors.surfaceContainerHigh
        : Color(settings.solidColor!);
    final preview = (
      image: system && settings.style == ChatWallpaperStyle.automatic
          ? null
          : appearance.image,
      settings: _gradientDraft ?? settings,
      animatedTheme: appearance.animatedTheme,
    );
    Widget previewBackground = system
        ? RyanInterfaceBackdrop(
            wallpaper: preview,
            child: const SizedBox.expand(),
          )
        : ChatAssistantBackground(preview: preview);

    final wallpaperPaint = settings.copyWith(
      style: ChatWallpaperStyle.solid,
      blendSolidPhoto:
          hasPhoto &&
          (settings.blendSolidPhoto ||
              settings.style == ChatWallpaperStyle.clear ||
              settings.style == ChatWallpaperStyle.softFocus),
    );
    final solidEnd = Color(settings.solidEndColor ?? colors.surface.toARGB32());

    void pickStart(
      ChatWallpaperSettings paint,
      Color start,
      Future<void> Function(ChatWallpaperSettings) save,
    ) {
      _chooseColor(
        paint.solidGradient
            ? l10n.ryanBubbleGradientStart
            : l10n.messageStyleSettingsPageBackgroundColor,
        start,
        (argb) => save(paint.copyWith(solidColor: argb)),
      );
    }

    Widget paintPreview({
      required Widget surface,
      required Key key,
      required ChatWallpaperSettings paint,
      required Color start,
      required Future<void> Function(ChatWallpaperSettings) save,
    }) => InterfacePaintPreview(
      key: key,
      gradient: paint.solidGradient ? paint : null,
      onPosition: _busy
          ? null
          : (origin) =>
                _run(() => save(paint.copyWith(gradientOrigin: origin))),
      onColor: _busy ? null : () => pickStart(paint, start, save),
      child: surface,
    );

    Widget paintControls(
      ChatWallpaperSettings paint,
      Color start,
      Color end,
      Future<void> Function(ChatWallpaperSettings) save,
    ) => InterfacePaintControls(
      paint: paint,
      start: start,
      end: end,
      enabled: !_busy,
      onChanged: (next) => _run(() => save(next)),
      onPickStart: () => pickStart(paint, start, save),
      onPickEnd: () => _chooseColor(
        l10n.ryanBubbleGradientEnd,
        end,
        (argb) => save(paint.copyWith(solidEndColor: argb)),
      ),
    );

    if (system) {
      previewBackground = paintPreview(
        key: const ValueKey('interface-wallpaper-preview'),
        surface: previewBackground,
        paint: solid
            ? wallpaperPaint
            : wallpaperPaint.copyWith(solidGradient: false),
        start: solidStart,
        save: _save,
      );
    }

    Widget sectionEditor() {
      final paint =
          sectionPaint ??
          const ChatWallpaperSettings(style: ChatWallpaperStyle.solid);
      final start = Color(
        paint.solidColor ?? context.appColors.surfaceCard.toARGB32(),
      );
      final end = Color(paint.solidEndColor ?? colors.surface.toARGB32());
      final save = context
          .read<SettingsProvider>()
          .setRyanInterfaceSectionPaint;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 88,
                child: paintPreview(
                  key: const ValueKey('interface-section-preview'),
                  surface: DecoratedBox(
                    decoration: BoxDecoration(
                      color: paint.solidGradient ? null : start,
                      gradient: paint.solidGradient
                          ? wallpaperPaintGradient(
                              paint,
                              start: start,
                              end: end,
                            )
                          : null,
                    ),
                  ),
                  paint: paint,
                  start: start,
                  save: save,
                ),
              ),
            ),
          ),
          const IosRowDivider(),
          paintControls(paint, start, end, save),
        ],
      );
    }

    void changeStyle(ChatWallpaperStyle style) {
      final next = settings.copyWith(
        style: style,
        fadePhoto: hasPhoto && style == ChatWallpaperStyle.gradient
            ? true
            : null,
      );
      if (!hasPhoto &&
          (style == ChatWallpaperStyle.clear ||
              style == ChatWallpaperStyle.softFocus)) {
        _choosePhoto(next);
      } else {
        _run(() => _save(next));
      }
    }

    Widget themeChoices() {
      final preferences = context.read<SettingsProvider>();
      final mode = context.select(
        (SettingsProvider settings) => settings.themeMode,
      );
      final selectedMode = mode == ThemeMode.system
          ? (theme.brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light)
          : mode;
      Future<void> apply(ThemeMode mode) => _run(() async {
        await Future.wait([
          if (scopedWallpaper != null)
            _save(settings.copyWith(style: ChatWallpaperStyle.automatic)),
          preferences.setThemeMode(mode),
          preferences.setThemePalette(ThemePalettes.defaultId),
        ]);
      });
      Widget button(ThemeMode mode, ThemeMode opposite, IconData icon) {
        final selected =
            settings.style == ChatWallpaperStyle.automatic &&
            selectedMode == mode;
        final foreground = selected
            ? colors.onPrimaryContainer
            : colors.onSurface;
        return Semantics(
          selected: selected,
          child: IosCardPress(
            onTap: _busy ? null : () => apply(mode),
            onLongPress: _busy ? null : () => apply(opposite),
            borderRadius: BorderRadius.circular(12),
            baseColor: selected
                ? colors.primaryContainer
                : colors.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                Icon(icon, size: 18, color: foreground),
                Flexible(
                  child: Text(
                    themeModeLabel(l10n, mode),
                    style: TextStyle(color: foreground),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: button(ThemeMode.light, ThemeMode.dark, Lucide.Sun),
            ),
            Expanded(
              child: button(ThemeMode.dark, ThemeMode.light, Lucide.Moon),
            ),
          ],
        ),
      );
    }

    String directionLabel(ChatWallpaperGradientDirection value) =>
        switch (value) {
          ChatWallpaperGradientDirection.vertical => l10n.ryanWallpaperVertical,
          ChatWallpaperGradientDirection.edges => l10n.ryanWallpaperEdges,
          ChatWallpaperGradientDirection.diagonal => l10n.ryanWallpaperDiagonal,
        };

    Widget positionSlider({required bool horizontal}) {
      final label = horizontal
          ? l10n.assistantEditGradientHorizontal
          : l10n.assistantEditGradientVertical;
      final position = horizontal
          ? preview.settings.solidGradientX
          : preview.settings.solidGradientY;
      ChatWallpaperSettings update(double value) => horizontal
          ? settings.copyWith(solidGradientX: value)
          : settings.copyWith(solidGradientY: value);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            Semantics(
              label: label,
              child: Slider(
                min: -1,
                max: 1,
                value: position,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _gradientDraft = update(value)),
                onChangeEnd: (value) => _run(() async {
                  try {
                    await _save(update(value));
                  } finally {
                    if (mounted) setState(() => _gradientDraft = null);
                  }
                }),
              ),
            ),
          ],
        ),
      );
    }

    Widget colorRow(
      String label,
      Color color,
      ChatWallpaperSettings Function(int) update,
    ) => IosNavRow(
      icon: Lucide.Palette,
      label: label,
      trailing: CircleAvatar(radius: 10, backgroundColor: color),
      onTap: _busy
          ? null
          : () => _chooseColor(label, color, (argb) => _save(update(argb))),
    );

    return SettingsScaffold(
      appBar: settingsAppBar(
        title: Text(
          system
              ? l10n.ryanSystemWallpaper
              : l10n.assistantEditChatBackgroundTitle,
        ),
        actions: system
            ? [
                IosIconButton(
                  icon: Lucide.RotateCcw,
                  minSize: 44,
                  tooltip: l10n.ryanPersonalizationReset,
                  onTap: _busy
                      ? null
                      : () => _run(() {
                          _gradientDraft = null;
                          return context
                              .read<SettingsProvider>()
                              .resetRyanInterfaceBackground();
                        }, failureMessage: l10n.ryanDisplayResetFailed),
                ),
              ]
            : null,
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
                      if ((solid && !wallpaperPaint.blendSolidPhoto) ||
                          (system &&
                              settings.style == ChatWallpaperStyle.automatic))
                        previewBackground
                      else
                        Center(
                          child: AspectRatio(
                            aspectRatio: MediaQuery.sizeOf(context).aspectRatio,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: previewBackground,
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
                if (system || !solid) ...[
                  IosNavRow(
                    icon: Lucide.Image,
                    label: l10n.assistantEditChooseImageButton,
                    onTap: _busy
                        ? null
                        : () => _choosePhoto(
                            settings.copyWith(
                              style:
                                  settings.style ==
                                          ChatWallpaperStyle.automatic ||
                                      (system &&
                                          settings.style !=
                                              ChatWallpaperStyle.softFocus &&
                                          !(solid && settings.blendSolidPhoto))
                                  ? ChatWallpaperStyle.clear
                                  : settings.style,
                              fadePhoto: !system && gradient ? true : null,
                            ),
                          ),
                  ),
                  const IosRowDivider(),
                ],
                if (system) ...[themeChoices(), const IosRowDivider()],
                if (!system || hasPhoto)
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
                          if (!system)
                            (
                              ChatWallpaperStyle.gradient,
                              l10n.ryanWallpaperGradient,
                            ),
                          if (!system)
                            (
                              ChatWallpaperStyle.solid,
                              l10n.displaySettingsPageChatMessageBackgroundSolid,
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
                if (system) ...[
                  if (hasPhoto) const IosRowDivider(),
                  IosNavRow(
                    icon: Lucide.Palette,
                    label: l10n.ryanThemePalette,
                    trailing: solid
                        ? Icon(Lucide.Check, color: colors.primary, size: 18)
                        : null,
                    onTap: _busy
                        ? null
                        : () => _run(() => _save(wallpaperPaint)),
                  ),
                ],
                if (system && solid) ...[
                  const IosRowDivider(),
                  if (hasPhoto) ...[
                    IosSwitchRow(
                      icon: Lucide.Image,
                      label: l10n.ryanWallpaperFadePhoto,
                      value: settings.blendSolidPhoto,
                      onChanged: (value) => _run(
                        () => _save(settings.copyWith(blendSolidPhoto: value)),
                      ),
                    ),
                    const IosRowDivider(),
                  ],
                  paintControls(wallpaperPaint, solidStart, solidEnd, _save),
                ],
                if (!system && solid) ...[
                  const IosRowDivider(),
                  IosSwitchRow(
                    icon: Lucide.Palette,
                    label: l10n.ryanBubbleGradient,
                    value: settings.solidGradient,
                    onChanged: (value) => _run(
                      () => _save(settings.copyWith(solidGradient: value)),
                    ),
                  ),
                  if (!settings.solidGradient) ...[
                    const IosRowDivider(),
                    colorRow(
                      l10n.messageStyleSettingsPageBackgroundColor,
                      solidStart,
                      (color) => settings.copyWith(solidColor: color),
                    ),
                  ],
                ],
                if (gradient ||
                    (!system && solid && settings.solidGradient)) ...[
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
                            selected:
                                (solid
                                    ? settings.solidDirection
                                    : settings.direction) ==
                                direction,
                            showCheckmark: false,
                            onSelected: _busy
                                ? null
                                : (selected) {
                                    if (selected) {
                                      _run(
                                        () => _save(
                                          solid
                                              ? settings.copyWith(
                                                  solidDirection: direction,
                                                )
                                              : settings.copyWith(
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
                    solid
                        ? solidStart
                        : settings.startColor == null
                        ? colors.primaryContainer
                        : Color(settings.startColor!),
                    (color) => solid
                        ? settings.copyWith(solidColor: color)
                        : settings.copyWith(startColor: color),
                  ),
                  const IosRowDivider(),
                  colorRow(
                    l10n.ryanBubbleGradientEnd,
                    Color(
                      (solid ? settings.solidEndColor : settings.endColor) ??
                          colors.surface.toARGB32(),
                    ),
                    (color) => solid
                        ? settings.copyWith(solidEndColor: color)
                        : settings.copyWith(endColor: color),
                  ),
                  if (solid) ...[
                    const IosRowDivider(),
                    if (settings.solidDirection !=
                        ChatWallpaperGradientDirection.vertical)
                      positionSlider(horizontal: true),
                    positionSlider(horizontal: false),
                  ],
                  if (gradient && hasPhoto) ...[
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
            if (system) ...[
              const SizedBox(height: 12),
              SectionCard(
                children: [
                  IosNavRow(
                    icon: Lucide.Palette,
                    label: l10n.ryanInterfaceSectionColor,
                    trailing: RotatedBox(
                      quarterTurns: _editingSection ? 3 : 1,
                      child: Icon(
                        Lucide.ChevronRight,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    onTap: _busy
                        ? null
                        : () => setState(
                            () => _editingSection = !_editingSection,
                          ),
                  ),
                  if (_editingSection) sectionEditor(),
                ],
              ),
            ],
            if (!system &&
                (id == null
                    ? hasPhoto ||
                          appearance.animatedTheme ||
                          settings.style != ChatWallpaperStyle.automatic
                    : local?.wallpaper != null ||
                          local?.wallpaperSettings != null)) ...[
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
