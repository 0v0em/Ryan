import 'package:ryan/shared/widgets/settings_scaffold.dart';
import 'dart:io';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/models/conversation_appearance.dart';
import '../../../core/models/ryan_chat_fonts.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/fonts/font_archive.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/segmented_tabs.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_heading_style.dart';
import '../widgets/custom_theme_widgets.dart';

class RyanChatFontsPage extends StatefulWidget {
  const RyanChatFontsPage({
    super.key,
    this.conversationId,
    this.appInterface = false,
  }) : assert(!appInterface || conversationId == null);

  final String? conversationId;
  final bool appInterface;

  @override
  State<RyanChatFontsPage> createState() => _RyanChatFontsPageState();
}

class _RyanChatFontsPageState extends State<RyanChatFontsPage> {
  RyanChatFontScript _script = RyanChatFontScript.chinese;
  RyanChatTextRole _role = RyanChatTextRole.assistant;
  bool _importing = false;
  bool _resetting = false;

  Future<void> _updateConversation(
    String sharedKey,
    String Function(RyanChatTextRole) roleKey,
    RyanChatTextRole role,
    Object? value,
  ) => context.read<ChatService>().updateConversationExtras(
    widget.conversationId!,
    (extras) {
      final shared = extras.remove(sharedKey);
      if (shared != null) {
        for (final recipient in RyanChatTextRole.values) {
          extras.putIfAbsent(roleKey(recipient), () => shared);
        }
      }
      final key = roleKey(role);
      if (value == null) {
        extras.remove(key);
      } else {
        extras[key] = value;
      }
      return extras;
    },
  );

  Future<void> _select(RyanChatFontScript script, String? id) async {
    if (widget.appInterface) {
      await context.read<SettingsProvider>().setRyanAppFont(script, id ?? '');
    } else if (widget.conversationId != null) {
      await _updateConversation(
        ConversationAppearance.fontKey(script),
        (role) => ConversationAppearance.fontKey(script, role),
        _role,
        id,
      );
    } else {
      await context.read<SettingsProvider>().setRyanChatFont(
        script,
        id ?? '',
        role: _role,
      );
    }
  }

  Future<void> _setTextColor(RyanChatTextRole role, int? argb) =>
      widget.conversationId == null
      ? context.read<SettingsProvider>().setRyanChatTextColor(argb, role: role)
      : _updateConversation(
          ConversationAppearance.textColorKey,
          ConversationAppearance.textColorKeyFor,
          role,
          argb,
        );

  Future<void> _resetInterfaceFonts() async {
    if (_resetting || _importing) return;
    final settings = context.read<SettingsProvider>();
    setState(() => _resetting = true);
    try {
      await settings.resetRyanInterfaceFonts();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.ryanDisplayResetFailed,
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  Future<void> _import() async {
    if (_importing) return;
    final settings = context.read<SettingsProvider>();
    setState(() => _importing = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['ttf', 'otf', 'ttc', 'zip'],
      );
      final file = picked?.files.singleOrNull;
      if (file == null || !mounted) return;
      final path = file.path;
      final font = path == null
          ? null
          : p.extension(file.name).toLowerCase() == '.zip'
          ? await _importArchive(settings, path, file.name)
          : await settings.importRyanChatFont(path, file.name);
      if (font == null) throw const FormatException();
      if (!mounted) return;
      setState(() => _script = RyanChatFontScript.chinese);
      await _select(RyanChatFontScript.chinese, font.id);
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.ryanChatFontImportFailed,
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<RyanChatFont?> _importArchive(
    SettingsProvider settings,
    String path,
    String name,
  ) async {
    final font = await Isolate.run(() => readFontArchive(path));
    final temporary = await Directory.systemTemp.createTemp('ryan-chat-font-');
    try {
      final file = File(p.join(temporary.path, 'font${font.extension}'));
      await file.writeAsBytes(font.bytes);
      return await settings.importRyanChatFont(file.path, name);
    } finally {
      await temporary.delete(recursive: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final conversationId = widget.conversationId;
    final role = _role;
    final appearance = conversationId == null
        ? const ConversationAppearance()
        : context.select<ChatService, ConversationAppearance>(
            (chat) => ConversationAppearance.fromExtras(
              chat.getConversation(conversationId)?.extras ?? const {},
            ),
          );
    final overrides = appearance.fontsFor(role);
    final typeface = settings.resolveRyanChatTypeface(overrides, role: role);
    final globalColor = settings.ryanChatTextColorFor(role);
    final localColor = appearance.textColorFor(role);
    final activeColor = localColor ?? globalColor;
    final editableColor = conversationId == null ? globalColor : localColor;
    final fonts = settings.ryanChatFonts(_script);
    final english = _script == RyanChatFontScript.english;
    final selected = widget.appInterface
        ? settings.ryanAppFontId(_script)
        : conversationId != null
        ? (english ? overrides.english : overrides.chinese)
        : settings.ryanChatFontId(_script, role: role) ?? '';
    final colors = Theme.of(context).colorScheme;
    final previewStyle = Theme.of(
      context,
    ).textTheme.bodyLarge!.copyWith(height: 1.65);

    Widget option(String label, String? id) => IosNavRow(
      label: label,
      trailing: selected == id
          ? Icon(Lucide.Check, size: 18, color: colors.primary)
          : const SizedBox(width: 18),
      onTap: _resetting ? null : () => _select(_script, id),
    );

    String fontName(RyanChatFont font) => switch (font.id) {
      'wenkai' => l10n.ryanChatFontWenKai,
      'source-han-serif' => l10n.ryanChatFontSerif,
      _ => font.name,
    };

    return SettingsScaffold(
      appBar: settingsAppBar(
        title: Text(
          widget.appInterface ? l10n.ryanInterfaceFonts : l10n.ryanChatFonts,
          style: appHeadingStyle(const TextStyle()),
        ),
        actions: widget.appInterface
            ? [
                IosIconButton(
                  icon: Lucide.RotateCcw,
                  minSize: 44,
                  tooltip: l10n.ryanPersonalizationReset,
                  onTap: _importing || _resetting ? null : _resetInterfaceFonts,
                ),
              ]
            : null,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (!widget.appInterface) ...[
              SegmentedTabs(
                tabs: [
                  SegmentedTab(label: l10n.messageStyleSettingsPageRoleUser),
                  SegmentedTab(
                    label: l10n.messageStyleSettingsPageRoleAssistant,
                  ),
                ],
                index: role.index,
                onChanged: (index) =>
                    setState(() => _role = RyanChatTextRole.values[index]),
              ),
              const SizedBox(height: 12),
            ],
            SectionCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                widget.appInterface
                    ? '${l10n.ryanPersonalization} · ${l10n.settingsPageTitle}\nABCDEFGHIJKLMNOPQRSTUVWXYZ'
                    : '愿每一次聊天，都轻松一点。\nA quieter way to read and write.',
                style: widget.appInterface
                    ? applyRyanAppTypeface(
                        previewStyle.copyWith(
                          fontFamily: switch (Theme.of(context).platform) {
                            TargetPlatform.iOS => '.SF UI Text',
                            _ => 'Roboto',
                          },
                        ),
                        settings.ryanAppTypeface,
                      )
                    : applyRyanChatTypeface(
                        previewStyle.copyWith(
                          color: activeColor == null
                              ? null
                              : Color(activeColor),
                        ),
                        typeface,
                      ),
              ),
            ),
            if (!widget.appInterface) ...[
              const SizedBox(height: 12),
              SectionCard(
                child: IosNavRow(
                  icon: Lucide.Palette,
                  label: l10n.messageStyleSettingsPageTextColor,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: activeColor == null
                            ? colors.onSurface
                            : Color(activeColor),
                      ),
                      if (editableColor != null)
                        IosIconButton(
                          icon: Lucide.RotateCcw,
                          size: 18,
                          minSize: 44,
                          tooltip: l10n.assistantEditClearButton,
                          onTap: () => _setTextColor(role, null),
                        ),
                    ],
                  ),
                  onTap: () async {
                    final picked = await showAppColorPicker(
                      context,
                      title: l10n.messageStyleSettingsPageTextColor,
                      initial: activeColor == null
                          ? colors.onSurface
                          : Color(activeColor),
                    );
                    if (mounted && picked != null) {
                      await _setTextColor(
                        role,
                        picked.withValues(alpha: 1).toARGB32(),
                      );
                    }
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            SegmentedTabs(
              tabs: [
                SegmentedTab(label: l10n.ryanChatFontChinese),
                SegmentedTab(label: l10n.ryanChatFontEnglish),
              ],
              index: _script.index,
              onChanged: (index) =>
                  setState(() => _script = RyanChatFontScript.values[index]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              children: [
                if (conversationId != null) ...[
                  option(l10n.ryanChatFontFollowDefault, null),
                  const IosRowDivider(),
                ],
                option(
                  english && !widget.appInterface
                      ? l10n.ryanChatFontFollowChinese
                      : l10n.desktopFontFamilySystemDefault,
                  '',
                ),
                for (final font in fonts) ...[
                  const IosRowDivider(),
                  option(fontName(font), font.id),
                ],
                if (!english) ...[
                  const IosRowDivider(),
                  IosNavRow(
                    icon: Lucide.FileUp,
                    label: l10n.ryanChatFontImport,
                    subtitle: 'TTF · OTF · TTC · ZIP',
                    trailing: _importing
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onTap: _importing || _resetting ? null : _import,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
