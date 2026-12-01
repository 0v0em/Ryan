import 'package:Kelivo/shared/widgets/settings_scaffold.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/avatar_config.dart';
import '../../../core/models/chat_wallpaper_settings.dart';
import '../../../core/models/conversation_appearance.dart';
import '../../../core/models/conversation_prompt_settings.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/user_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/avatar_image.dart';
import '../../../shared/widgets/custom_bottom_sheet.dart';
import '../../../shared/widgets/emoji_text.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_heading_style.dart';
import '../../../utils/platform_utils.dart';
import '../../chat/widgets/chat_assistant_background.dart';
import '../../home/widgets/conversation_system_prompt_editor.dart';
import '../../home/widgets/user_avatar_picker.dart';
import '../widgets/settings_search_target.dart';
import 'message_style_settings_page.dart';
import 'ryan_chat_background_page.dart';
import 'ryan_chat_fonts_page.dart';
import 'ryan_system_settings_page.dart';

Widget _chatFontsRow(BuildContext context, {String? conversationId}) =>
    IosNavRow(
      icon: Lucide.Type,
      label: AppLocalizations.of(context)!.ryanChatFonts,
      labelWeight: AppFontWeights.semibold,
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => RyanChatFontsPage(conversationId: conversationId),
        ),
      ),
    );

class RyanPersonalizationPage extends StatelessWidget {
  const RyanPersonalizationPage({super.key, this.conversationId});

  final String? conversationId;

  Future<void> _resetGlobal(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.ryanPersonalizationReset),
        content: Text(l10n.ryanPersonalizationResetDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.customThemeCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.messageStyleSettingsPageReset),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      await settings.resetRyanPersonalization();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final appBar = settingsAppBar(
      title: Text(
        l10n.ryanPersonalization,
        style: appHeadingStyle(const TextStyle()),
      ),
      actions: conversationId != null
          ? null
          : [
              IosIconButton(
                icon: Lucide.RotateCcw,
                size: 20,
                minSize: 44,
                tooltip: l10n.ryanPersonalizationReset,
                onTap: () => _resetGlobal(context),
              ),
            ],
    );
    if (conversationId case final id?) {
      return SettingsScaffold(
        appBar: appBar,
        body: _ConversationPersonalization(conversationId: id),
      );
    }
    final settings = context.watch<SettingsProvider>();
    final showUserAvatar = context.select<SettingsProvider, bool>(
      (settings) => settings.showUserAvatar,
    );
    final avatarLabel = l10n.displaySettingsPageShowUserAvatarTitle;
    final wallpaper = ConversationAppearance.resolveWallpaper(
      context.watch<AssistantProvider>().currentAssistant,
      null,
      settings.ryanGlobalChatWallpaper,
    );
    final hasWallpaper =
        (wallpaper.image?.trim().isNotEmpty ?? false) ||
        wallpaper.animatedTheme ||
        wallpaper.settings.themed;
    return SettingsScaffold(
      appBar: appBar,
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SectionCard(
              children: [
                IosNavRow(
                  icon: Lucide.Image,
                  label: l10n.assistantEditChatBackgroundTitle,
                  labelWeight: AppFontWeights.semibold,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const RyanChatBackgroundPage(),
                    ),
                  ),
                ),
                if (hasWallpaper) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 136,
                        child: ChatAssistantBackground(preview: wallpaper),
                      ),
                    ),
                  ),
                  const IosRowDivider(),
                  IosNavRow(
                    icon: Lucide.RotateCcw,
                    label: l10n.assistantEditClearButton,
                    onTap: () => settings.setRyanGlobalChatWallpaper(
                      defaultChatWallpaper,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            SectionCard(
              children: [
                IosNavRow(
                  icon: Lucide.MessageSquare,
                  label: l10n.ryanBubbleBackground,
                  labelWeight: AppFontWeights.semibold,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          const MessageStyleSettingsPage(backgroundOnly: true),
                    ),
                  ),
                ),
                const IosRowDivider(),
                _chatFontsRow(context),
                const IosRowDivider(),
                IosNavRow(
                  icon: Lucide.Settings,
                  label: l10n.ryanSystemSettings,
                  labelWeight: AppFontWeights.semibold,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const RyanSystemSettingsPage(),
                    ),
                  ),
                ),
                const IosRowDivider(),
                SettingsSearchTarget.wrap(
                  context,
                  avatarLabel,
                  IosSwitchRow(
                    icon: Lucide.User,
                    label: avatarLabel,
                    value: showUserAvatar,
                    onChanged: context
                        .read<SettingsProvider>()
                        .setShowUserAvatar,
                  ),
                ),
                AnimatedSize(
                  duration: handoffDuration(context, 200),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: showUserAvatar
                      ? const _UserAvatarPreview()
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UserAvatarPreview extends StatelessWidget {
  const _UserAvatarPreview({this.conversationId});

  final String? conversationId;

  @override
  Widget build(BuildContext context) {
    final global = context.select<UserProvider, AvatarConfig?>(
      (user) => user.avatar,
    );
    final id = conversationId;
    final local = id == null
        ? null
        : context.select<ChatService, AvatarConfig?>(
            (chat) => AvatarConfig.fromJson(
              chat
                  .getConversation(id)
                  ?.extras[ConversationAppearance.userAvatarKey],
            ),
          );
    final avatar = local ?? global;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 14),
      child: Center(
        child: Tooltip(
          message: l10n.ryanAvatarPreview,
          child: IosCardPress(
            borderRadius: BorderRadius.circular(28),
            baseColor: Colors.transparent,
            onTap: () => _open(context, avatar),
            child: _AvatarCircle(avatar: avatar, size: 56),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, AvatarConfig? avatar) async {
    final l10n = AppLocalizations.of(context)!;
    List<Widget> content(BuildContext sheet) => [
      Center(child: _AvatarCircle(avatar: avatar, size: 104)),
      const SizedBox(height: 18),
      SectionCard(
        children: [
          IosNavRow(
            icon: Lucide.Upload,
            label: l10n.ryanAvatarUpload,
            onTap: () => Navigator.pop(sheet, _AvatarAction.upload),
          ),
          const IosRowDivider(),
          IosNavRow(
            icon: Lucide.History,
            label: l10n.ryanAvatarHistory,
            onTap: () => Navigator.pop(sheet, _AvatarAction.history),
          ),
        ],
      ),
    ];
    final action = PlatformUtils.isDesktopTarget
        ? await showDialog<_AvatarAction>(
            context: context,
            builder: (sheet) => AlertDialog(
              title: Text(l10n.ryanAvatarPreview),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: content(sheet),
              ),
            ),
          )
        : await showCustomBottomSheet<_AvatarAction>(
            context: context,
            title: l10n.ryanAvatarPreview,
            partialHeightFactor: .45,
            builder: (sheet, scroll) => ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              children: content(sheet),
            ),
          );
    if (!context.mounted) return;
    switch (action) {
      case _AvatarAction.upload:
        await pickUserAvatarImage(context, conversationId: conversationId);
      case _AvatarAction.history:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _AvatarHistoryPage(conversationId: conversationId),
          ),
        );
      case null:
        break;
    }
  }
}

enum _AvatarAction { upload, history }

class _AvatarCircle extends StatelessWidget {
  const _AvatarCircle({required this.avatar, required this.size});

  final AvatarConfig? avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = Icon(
      Lucide.User,
      size: size / 2,
      color: colors.primary,
    );
    final picture = switch (avatar) {
      AvatarConfig(type: AvatarType.emoji, :final value) => EmojiText(
        value,
        fontSize: size / 2,
      ),
      AvatarConfig(:final type, :final value)
          when type == AvatarType.file || type == AvatarType.url =>
        AvatarImage(
          source: value,
          size: size,
          isNetwork: type == AvatarType.url,
          fallback: placeholder,
        ),
      _ => placeholder,
    };
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: colors.primary.withValues(alpha: .10),
      child: picture,
    );
  }
}

class _AvatarHistoryPage extends StatelessWidget {
  const _AvatarHistoryPage({this.conversationId});

  final String? conversationId;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final id = conversationId;
    final extras = id == null
        ? null
        : context.select<ChatService, Map<String, dynamic>>(
            (chat) => chat.getConversation(id)?.extras ?? const {},
          );
    final current =
        AvatarConfig.fromJson(extras?[ConversationAppearance.userAvatarKey]) ??
        user.avatar;
    final history = <AvatarConfig>{
      if (extras != null) ...ConversationAppearance.avatarHistory(extras),
      if (id != null && user.avatar != null) user.avatar!,
      ...user.avatarHistory,
    }.where((avatar) => avatar != current).toList();
    final l10n = AppLocalizations.of(context)!;
    return SettingsScaffold(
      appBar: settingsAppBar(title: Text(l10n.ryanAvatarHistory)),
      body: SafeArea(
        top: false,
        child: history.isEmpty
            ? Center(child: Text(l10n.ryanAvatarHistoryEmpty))
            : GridView.builder(
                padding: const EdgeInsets.all(20),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 104,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: history.length,
                itemBuilder: (context, index) => IosCardPress(
                  baseColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    if (id == null) {
                      await user.selectPreviousAvatar(history[index]);
                    } else {
                      await setConversationUserAvatar(
                        context.read<ChatService>(),
                        id,
                        history[index],
                      );
                    }
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _AvatarCircle(avatar: history[index], size: 72),
                  ),
                ),
              ),
      ),
    );
  }
}

class _ConversationPersonalization extends StatelessWidget {
  const _ConversationPersonalization({required this.conversationId});

  final String conversationId;

  Future<void> _update(ChatService chat, String key, Object? value) =>
      chat.updateConversationExtras(conversationId, (extras) {
        if (value == null) {
          extras.remove(key);
        } else {
          extras[key] = value;
        }
        return extras;
      });

  Future<void> _editPersona(
    BuildContext context,
    ChatService chat,
    String initial,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final text = await showConversationSystemPromptEditor(
      context,
      initial: initial,
      title: l10n.ryanConversationPersona,
      hint: l10n.ryanConversationPersonaHint,
    );
    if (text == null) return;
    await _update(
      chat,
      ConversationPromptSettings.personaKey,
      text.trim().isEmpty ? null : text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final chat = context.read<ChatService>();
    final extras = context.select<ChatService, Map<String, dynamic>>(
      (chat) => chat.getConversation(conversationId)?.extras ?? const {},
    );
    final persona = ConversationPromptSettings.fromExtras(extras).persona;
    final showAvatar =
        ConversationAppearance.fromExtras(extras).showUserAvatar ??
        context.select<SettingsProvider, bool>(
          (settings) => settings.showUserAvatar,
        );

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          SectionCard(
            children: [
              IosNavRow(
                icon: Lucide.Bot,
                label: l10n.ryanConversationPersona,
                labelWeight: AppFontWeights.semibold,
                subtitle: persona.isEmpty ? null : persona,
                onTap: () => _editPersona(context, chat, persona),
              ),
              const IosRowDivider(),
              IosNavRow(
                icon: Lucide.Image,
                label: l10n.assistantEditChatBackgroundTitle,
                labelWeight: AppFontWeights.semibold,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        RyanChatBackgroundPage(conversationId: conversationId),
                  ),
                ),
              ),
              const IosRowDivider(),
              IosNavRow(
                icon: Lucide.MessageSquare,
                label: l10n.ryanBubbleBackground,
                labelWeight: AppFontWeights.semibold,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => MessageStyleSettingsPage(
                      backgroundOnly: true,
                      conversationId: conversationId,
                    ),
                  ),
                ),
              ),
              const IosRowDivider(),
              _chatFontsRow(context, conversationId: conversationId),
              const IosRowDivider(),
              IosSwitchRow(
                icon: Lucide.User,
                label: l10n.displaySettingsPageShowUserAvatarTitle,
                value: showAvatar,
                onChanged: (value) => _update(
                  chat,
                  ConversationAppearance.showUserAvatarKey,
                  value,
                ),
              ),
              AnimatedSize(
                duration: handoffDuration(context, 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: showAvatar
                    ? _UserAvatarPreview(conversationId: conversationId)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
