import 'package:ryan/icons/lucide_adapter.dart';
import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ryan/core/app_brand.dart';
import 'package:ryan/core/models/chat_wallpaper_settings.dart';
import 'package:ryan/core/models/ryan_chat_fonts.dart';
import 'package:ryan/core/providers/assistant_provider.dart';
import 'package:ryan/core/providers/settings_provider.dart';
import 'package:ryan/core/providers/user_provider.dart';
import 'package:ryan/core/services/storage/storage_usage_service.dart';
import 'package:ryan/features/chat/pages/image_editor_page.dart';
import 'package:ryan/features/chat/widgets/chat_wallpaper_image.dart';
import 'package:ryan/features/home/widgets/user_avatar_picker.dart';
import 'package:ryan/features/settings/pages/display_settings_page.dart';
import 'package:ryan/features/settings/pages/ryan_personalization_page.dart';
import 'package:ryan/features/settings/pages/settings_page.dart';
import 'package:ryan/l10n/app_localizations.dart';
import 'package:ryan/shared/widgets/ios_settings_rows.dart';
import 'package:ryan/theme/chat_bubble_style.dart';
import 'package:ryan/utils/sandbox_path_resolver.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/storage_images_test_fixture.dart';

class _WallpaperPicker extends ImagePickerPlatform {
  _WallpaperPicker(this.path);

  final String path;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    expect(source, ImageSource.gallery);
    return XFile(path);
  }
}

class _ChatFontPicker extends FilePicker {
  _ChatFontPicker(this.file);

  final File file;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['ttf', 'otf', 'ttc', 'zip']);
    return FilePickerResult([
      PlatformFile(
        name: 'My handwriting.zip',
        path: file.path,
        size: file.lengthSync(),
      ),
    ]);
  }
}

void main() {
  testWidgets(
    'Ryan avatar waits for a round crop and saves the adjusted photo',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final (fixture, user, photo) = (await tester.runAsync(() async {
        final fixture = await StorageImagesFixture.create();
        final user = UserProvider(preferences: fixture.preferences);
        final pixels = image.Image(width: 96, height: 48);
        for (final pixel in pixels) {
          pixel.setRgb(pixel.x < 48 ? 255 : 0, 0, pixel.x < 48 ? 0 : 255);
        }
        final photo = await fixture.file('avatar.png', image.encodePng(pixels));
        return (fixture, user, photo);
      }))!;
      final previous = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _WallpaperPicker(photo.path);
      addTearDown(() async {
        ImagePickerPlatform.instance = previous;
        user.dispose();
        await fixture.dispose();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: user,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => pickUserAvatarImage(context),
                  child: const Text('Choose avatar'),
                ),
              ),
            ),
          ),
        ),
      );
      final choose = find.text('Choose avatar');
      await tester.runAsync(() => tester.tap(choose));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(user.avatarValue, isNull);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(user.avatarValue, isNull);

      await tester.runAsync(() => tester.tap(choose));
      await tester.pump(const Duration(milliseconds: 320));
      for (var i = 0; i < 40 && find.byType(RawImage).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      final photoView = find.byType(RawImage);
      expect(photoView, findsOneWidget);
      await tester.pumpAndSettle();
      final center = tester.getCenter(photoView);
      await tester.dragFrom(center, const Offset(185, 0));
      await tester.runAsync(() => tester.tap(find.text('Done')));
      for (var i = 0; i < 40 && user.avatarValue == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      final cropped = image.decodePng(
        File(user.avatarValue!).readAsBytesSync(),
      )!;
      expect((cropped.width, cropped.height), (512, 512));
      expect(cropped.getPixel(0, 0).a, 0);
      final middle = cropped.getPixel(256, 256);
      expect(middle.r, 255);
      expect(middle.b, 0);
      await tester.runAsync(() => fixture.preferences.flushPendingWrites());
      await tester.pumpAndSettle();
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Ryan opens avatar upload and history from the preview',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final (
        fixture,
        user,
        assistants,
        settings,
      ) = (await tester.runAsync(() async {
        final fixture = await StorageImagesFixture.create();
        final user = UserProvider(preferences: fixture.preferences);
        final assistants = AssistantProvider(preferences: fixture.preferences);
        final settings = SettingsProvider(fixture.preferences);
        await Future.wait([assistants.loaded, settings.loaded]);
        await settings.setShowUserAvatar(true);
        await user.setAvatarEmoji('😺');
        await user.setAvatarEmoji('🦊');
        return (fixture, user, assistants, settings);
      }))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        user.dispose();
        assistants.dispose();
        settings.dispose();
        await fixture.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: user),
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: RyanPersonalizationPage(),
          ),
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(RyanPersonalizationPage)),
      )!;
      final preview = find.byTooltip(l10n.ryanAvatarPreview);
      final upload = find.text(l10n.ryanAvatarUpload);
      final history = find.text(l10n.ryanAvatarHistory);
      expect(upload, findsNothing);
      expect(history, findsNothing);
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(upload, findsOneWidget);
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.text('😺'), findsOneWidget);
      expect(find.text('🦊'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Ryan personalizes chat appearance and avatar visibility in settings',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final (
        fixture,
        assistants,
        settings,
        pickedImage,
        otherId,
      ) = (await tester.runAsync(() async {
        final fixture = await StorageImagesFixture.create();
        final assistants = AssistantProvider(preferences: fixture.preferences);
        final settings = SettingsProvider(fixture.preferences);
        await assistants.loaded;
        await settings.loaded;
        await settings.setShowUserAvatar(true);
        await assistants.addAssistant(name: 'Current assistant');
        final otherId = await assistants.addAssistant(name: 'Other assistant');
        final file = await fixture.file(
          'gallery.png',
          image.encodePng(image.Image(width: 24, height: 24)),
        );
        return (fixture, assistants, settings, file, otherId);
      }))!;
      final previousPicker = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _WallpaperPicker(pickedImage.path);
      addTearDown(() async {
        ImagePickerPlatform.instance = previousPicker;
        assistants.dispose();
        settings.dispose();
        await fixture.dispose();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider(
              create: (_) => UserProvider(preferences: fixture.preferences),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsPage(),
          ),
        ),
      );
      final labels = AppLocalizations.of(
        tester.element(find.byType(SettingsPage)),
      )!;
      expect(find.text(labels.settingsPageModelsServicesSection), findsNothing);
      expect(find.text(labels.settingsPageColorMode), findsNothing);
      expect(
        tester.getCenter(find.text(labels.ryanLanguageTools)).dy,
        greaterThan(tester.getCenter(find.text(labels.ryanVoiceSettings)).dy),
      );
      expect(
        tester.getCenter(find.text(labels.settingsPageProviders)).dy,
        greaterThan(tester.getCenter(find.text(labels.ryanLanguageTools)).dy),
      );
      expect(
        tester.getCenter(find.text(labels.settingsPageDefaultModel)).dy,
        greaterThan(
          tester.getCenter(find.text(labels.settingsPageProviders)).dy,
        ),
      );
      await tester.tap(find.text(labels.settingsPageDisplay));
      await tester.pumpAndSettle();
      expect(find.byType(DisplaySettingsPage), findsOneWidget);
      expect(find.text(labels.settingsPageColorMode), findsNothing);
      expect(
        find.text(labels.displaySettingsPageThemeSettingsTitle),
        findsOneWidget,
      );
      expect(find.byIcon(Lucide.AppBack), findsOneWidget);
      await tester.dragFrom(const Offset(325, 250), const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(find.byType(DisplaySettingsPage), findsOneWidget);
      await tester.dragFrom(const Offset(6, 250), const Offset(145, 0));
      await tester.pumpAndSettle();
      expect(find.byType(DisplaySettingsPage), findsNothing);
      await tester.tap(find.text(labels.settingsPageDisplay));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      expect(find.byType(DisplaySettingsPage), findsNothing);
      await tester.tap(find.text('Personalization'));
      await tester.pumpAndSettle();
      expect(find.byType(RyanPersonalizationPage), findsOneWidget);
      final currentId = assistants.currentAssistantId!;
      expect(currentId, isNot(otherId));

      Future<void> tapAndWaitForWallpaper(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.runAsync(() async {
          final updated = Completer<void>();
          void onUpdated() {
            if (!updated.isCompleted) updated.complete();
          }

          settings.addListener(onUpdated);
          try {
            await tester.tap(find.text(label));
            await updated.future.timeout(const Duration(seconds: 5));
          } finally {
            settings.removeListener(onUpdated);
          }
        });
        final progress = find.byType(LinearProgressIndicator);
        await tester.pump();
        for (var i = 0; i < 40 && progress.evaluate().isNotEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(progress, findsNothing);
        await tester.pump(const Duration(milliseconds: 350));
      }

      final wallpaperLabels = AppLocalizations.of(
        tester.element(find.byType(RyanPersonalizationPage)),
      )!;
      await tester.tap(find.text('Chat Background'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(
          find.text(wallpaperLabels.assistantEditChooseImageButton),
        ),
      );
      final crop = find.byType(RawImage);
      for (var i = 0; i < 40 && crop.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(crop, findsOneWidget);
      expect(settings.ryanGlobalChatWallpaper?.image, isNull);
      await tester.pumpAndSettle();
      await tapAndWaitForWallpaper(wallpaperLabels.imageEditorDone);
      final wallpaper = settings.ryanGlobalChatWallpaper?.image;
      expect(wallpaper, isNotNull);
      expect(wallpaper, isNot(pickedImage.path));
      final wallpaperFile = File(SandboxPathResolver.fix(wallpaper!));
      expect(wallpaperFile.existsSync(), isTrue);
      final decoded = image.decodePng(wallpaperFile.readAsBytesSync())!;
      expect([decoded.width, decoded.height], contains(1440));
      expect(decoded.getPixel(0, 0).a, 255);
      expect(assistants.getById(otherId)?.background, isNull);

      await tapAndWaitForWallpaper(wallpaperLabels.ryanWallpaperGradient);
      expect(settings.ryanGlobalChatWallpaper?.image, wallpaper);
      expect(find.byType(ChatWallpaperImage), findsOneWidget);
      await tapAndWaitForWallpaper(wallpaperLabels.ryanWallpaperEdges);
      await tapAndWaitForWallpaper(
        wallpaperLabels.displaySettingsPageChatMessageBackgroundSolid,
      );
      expect(settings.ryanGlobalChatWallpaper?.image, wallpaper);
      expect(find.byType(ChatWallpaperImage), findsNothing);
      expect(
        find.text(wallpaperLabels.assistantEditChooseImageButton),
        findsNothing,
      );
      await tester.runAsync(
        () => tester.tap(
          find.text(wallpaperLabels.messageStyleSettingsPageBackgroundColor),
        ),
      );
      await tester.pumpAndSettle();
      tester.widget<TextField>(find.byType(TextField)).onSubmitted!('#335577');
      await tapAndWaitForWallpaper(wallpaperLabels.customThemeSave);
      expect(settings.ryanGlobalChatWallpaper?.settings.solidColor, 0xFF335577);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xFF335577),
        ),
        findsOneWidget,
      );
      await tapAndWaitForWallpaper(wallpaperLabels.ryanBubbleGradient);
      expect(settings.ryanGlobalChatWallpaper?.settings.solidGradient, isTrue);
      expect(find.text(wallpaperLabels.ryanBubbleGradientEnd), findsOneWidget);
      await tapAndWaitForWallpaper(wallpaperLabels.ryanWallpaperDiagonal);
      expect(
        settings.ryanGlobalChatWallpaper?.settings.solidDirection,
        ChatWallpaperGradientDirection.diagonal,
      );
      expect(find.byType(ChatWallpaperImage), findsNothing);
      final horizontal = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label ==
                wallpaperLabels.assistantEditGradientHorizontal,
      );
      final slider = find.descendant(
        of: horizontal,
        matching: find.byType(Slider),
      );
      await tester.ensureVisible(slider);
      tester.widget<Slider>(slider).onChanged!(.5);
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, .5);
      await tester.runAsync(() async {
        tester.widget<Slider>(slider).onChangeEnd!(.5);
        await fixture.preferences.flushPendingWrites();
      });
      expect(settings.ryanGlobalChatWallpaper?.settings.solidGradientX, .5);
      await tester.pumpAndSettle();
      await tapAndWaitForWallpaper(wallpaperLabels.ryanWallpaperGradient);
      expect(settings.ryanGlobalChatWallpaper?.image, wallpaper);
      expect(find.byType(ChatWallpaperImage), findsOneWidget);
      expect(
        settings.ryanGlobalChatWallpaper?.settings.direction.name,
        'edges',
      );
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(RyanPersonalizationPage)),
      )!;
      await tapAndWaitForWallpaper(l10n.assistantEditClearButton);
      expect(settings.ryanGlobalChatWallpaper, defaultChatWallpaper);

      final avatarLabel = l10n.displaySettingsPageShowUserAvatarTitle;
      final avatarRow = find.byWidgetPredicate(
        (widget) => widget is IosSwitchRow && widget.label == avatarLabel,
      );
      expect(tester.widget<IosSwitchRow>(avatarRow).value, isTrue);
      await tester.runAsync(() async {
        await tester.tap(find.text(avatarLabel));
        await fixture.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(settings.showUserAvatar, isFalse);
      expect(tester.widget<IosSwitchRow>(avatarRow).value, isFalse);

      await tester.tap(find.text(l10n.ryanChatFonts));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(find.text(l10n.messageStyleSettingsPageTextColor)),
      );
      await tester.pumpAndSettle();
      tester.widget<TextField>(find.byType(TextField)).onSubmitted!('#224466');
      await tester.runAsync(() async {
        final saved = Completer<void>();
        void onChanged() {
          if (settings.ryanChatTextColorFor(RyanChatTextRole.assistant) ==
                  0xFF224466 &&
              !saved.isCompleted) {
            saved.complete();
          }
        }

        settings.addListener(onChanged);
        try {
          await tester.tap(find.text(l10n.customThemeSave));
          await saved.future.timeout(const Duration(seconds: 5));
          await fixture.preferences.flushPendingWrites();
        } finally {
          settings.removeListener(onChanged);
        }
      });
      await tester.pumpAndSettle();
      expect(
        settings.ryanChatTextColorFor(RyanChatTextRole.assistant),
        0xFF224466,
      );
      expect(settings.ryanChatTextColorFor(RyanChatTextRole.user), isNull);
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.ryanBubbleBackground));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(
          find.text(l10n.displaySettingsPageChatMessageBackgroundSolid),
        );
        await fixture.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(
        settings.chatMessageBackgroundStyleFor(ChatBubbleStyleTarget.assistant),
        ChatMessageBackgroundStyle.solid,
      );
      expect(
        settings.ryanChatTextColorFor(RyanChatTextRole.assistant),
        0xFF224466,
      );
      expect(
        settings.chatMessageBackgroundStyleFor(ChatBubbleStyleTarget.user),
        ChatMessageBackgroundStyle.defaultStyle,
      );
      await tester.scrollUntilVisible(
        find.text(l10n.messageStyleSettingsPageBackgroundColor),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.text(l10n.messageStyleSettingsPageBackgroundColor),
        findsOneWidget,
      );
      expect(find.text(l10n.messageStyleSettingsPageLight), findsNothing);
      expect(find.text(l10n.messageStyleSettingsPageDark), findsNothing);
      expect(find.text(l10n.messageStyleSettingsPageBorderColor), findsNothing);
      expect(
        find.text(l10n.messageStyleSettingsPageCustomizeThinkingToolCards),
        findsNothing,
      );
      await tester.ensureVisible(find.text(l10n.ryanBubbleGradient));
      await tester.runAsync(() async {
        await tester.tap(find.text(l10n.ryanBubbleGradient));
        await fixture.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(l10n.ryanBubbleGradientEnd),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(l10n.ryanBubbleGradientStart), findsOneWidget);
      expect(find.text(l10n.ryanBubbleGradientEnd), findsOneWidget);
      expect(
        settings.assistantChatBubbleStyleOverrides.customBackground?.kind,
        ChatBubbleBackgroundKind.gradient,
      );

      await tester.ensureVisible(find.text(l10n.creationImage));
      await tester.tap(find.text(l10n.creationImage));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final editor = find.byType(ImageEditorPage);
      for (
        var i = 0;
        i < 200 &&
            (editor.evaluate().isEmpty ||
                find.byType(CircularProgressIndicator).evaluate().isNotEmpty);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(tester.widget<ImageEditorPage>(editor).startInCropMode, isTrue);
      await tester.tap(find.text(l10n.imageEditorDone));
      for (
        var i = 0;
        i < 200 && find.byType(ImageEditorPage).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      final saved =
          settings.assistantChatBubbleStyleOverrides.customBackground!;
      expect(saved.kind, ChatBubbleBackgroundKind.image);
      final localPath = SandboxPathResolver.resolveForIo(saved.imagePath!)!;
      expect(localPath, isNot(pickedImage.path));
      expect(File(localPath).existsSync(), isTrue);
      await tester.runAsync(() async {
        final session = StorageUploadSession();
        await session.refreshDirectory();
        final inventory = await session.inspect();
        final photo = inventory.images.singleWhere(
          (entry) => entry.path == localPath,
        );
        expect(photo.isInUse, isTrue);
      });
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.settingsPageDisplay));
      await tester.pumpAndSettle();
      expect(find.text(l10n.ryanPersonalTheme), findsOneWidget);
      expect(find.text(l10n.ryanInterfaceFonts), findsOneWidget);
      final fonts = find.text(l10n.ryanInterfaceFonts);
      final background = find.text(l10n.displaySettingsPageThemeSettingsTitle);
      expect(
        tester.getCenter(fonts).dy,
        greaterThan(tester.getCenter(background).dy),
      );
      await tester.tap(background);
      await tester.pumpAndSettle();
      expect(find.text(l10n.ryanThemePalette), findsOneWidget);
      expect(find.text(l10n.ryanInterfaceSectionColor), findsOneWidget);
      expect(settings.ryanGlobalChatWallpaper, defaultChatWallpaper);
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.ryanPersonalization));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(find.byTooltip(l10n.ryanPersonalizationReset)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text(l10n.messageStyleSettingsPageReset));
      });
      await tester.pumpAndSettle();
      expect(settings.ryanInterfaceWallpaper, isNull);
      expect(settings.ryanInterfaceBackdrop, isNull);
      expect(settings.assistantChatBubbleStyleOverrides.isDefault, isTrue);
      expect(settings.ryanChatTextColorFor(RyanChatTextRole.assistant), isNull);
      await tester.runAsync(
        () => fixture.preferences.flushPendingWrites().timeout(
          const Duration(seconds: 5),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !AppBrand.isVio,
  );

  testWidgets(
    'Ryan selects and imports chat fonts in Personalization and reloads them',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final (fixture, assistants, settings) = (await tester.runAsync(() async {
        final fixture = await StorageImagesFixture.create();
        final assistants = AssistantProvider(preferences: fixture.preferences);
        final settings = SettingsProvider(fixture.preferences);
        await assistants.loaded;
        await settings.loaded;
        return (fixture, assistants, settings);
      }))!;
      FilePicker? previousPicker;
      try {
        previousPicker = FilePicker.platform;
      } on Error catch (_) {
        // The Dart plugin can be unregistered on the widget-test host.
      }
      final archive = Archive()
        ..addFile(
          ArchiveFile.bytes(
            'folder/font.ttf',
            File(
              'test/fixtures/fonts/JetBrainsMono-Regular.ttf',
            ).readAsBytesSync(),
          ),
        );
      final fontArchive = await tester.runAsync(
        () => fixture.file('font.zip', ZipEncoder().encodeBytes(archive)),
      );
      FilePicker.platform = _ChatFontPicker(fontArchive!);
      addTearDown(() async {
        if (previousPicker != null) FilePicker.platform = previousPicker;
        assistants.dispose();
        settings.dispose();
        await fixture.dispose();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider(
              create: (_) => UserProvider(preferences: fixture.preferences),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsPage(),
          ),
        ),
      );
      final labels = AppLocalizations.of(
        tester.element(find.byType(SettingsPage)),
      )!;
      await tester.tap(find.text(labels.ryanPersonalization));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chat fonts'));
      await tester.pumpAndSettle();
      final preview = find.textContaining('A quieter way');
      const chinese = RyanChatFontScript.chinese;
      const english = RyanChatFontScript.english;
      const assistantRole = RyanChatTextRole.assistant;

      Future<void> selectFont(String name) async {
        await tester.ensureVisible(find.text(name));
        await tester.runAsync(() async {
          await tester.tap(find.text(name));
          await fixture.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
      }

      await selectFont('LXGW WenKai Lite');
      expect(find.text('方正喵呜'), findsOneWidget);
      expect(find.text('龙藏体'), findsOneWidget);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('DM Sans'), findsOneWidget);
      expect(find.text('Lora'), findsOneWidget);
      await selectFont('Niconne');
      final style = tester.widget<Text>(preview).style!;
      expect(style.fontFamily, 'Ryan Niconne');
      expect(style.fontFamilyFallback, contains('Ryan WenKai'));

      await tester.tap(find.text('Chinese'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Import font'), 120);
      await tester.runAsync(() async {
        final selected = Completer<void>();
        void onChange() {
          if (settings
                      .ryanChatFontId(chinese, role: assistantRole)
                      ?.endsWith('.ttf') ==
                  true &&
              !selected.isCompleted) {
            selected.complete();
          }
        }

        settings.addListener(onChange);
        try {
          await tester.tap(find.text('Import font'));
          await selected.future.timeout(const Duration(seconds: 5));
          await fixture.preferences.flushPendingWrites();
        } finally {
          settings.removeListener(onChange);
        }

        final reloaded = SettingsProvider(fixture.preferences);
        try {
          await reloaded.loaded;
          expect(
            reloaded.ryanChatFontId(chinese, role: assistantRole),
            settings.ryanChatFontId(chinese, role: assistantRole),
          );
          expect(
            reloaded.ryanChatFontId(english, role: assistantRole),
            'niconne',
          );
          expect(
            reloaded.ryanChatFontId(english, role: RyanChatTextRole.user),
            isNull,
          );
          expect(reloaded.ryanChatFonts(chinese).last.name, 'My handwriting');
        } finally {
          reloaded.dispose();
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('My handwriting'), findsOneWidget);

      await tester.dragFrom(const Offset(6, 250), const Offset(145, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Lucide.AppBack));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.settingsPageDisplay));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.ryanInterfaceFonts));
      await tester.pumpAndSettle();
      final interfacePreview = find.textContaining(
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
      );
      await selectFont('龙藏体');
      expect(
        tester.widget<Text>(interfacePreview).style!.fontFamilyFallback,
        contains('Ryan Long Cang'),
      );
      expect(
        settings.ryanChatFontId(chinese, role: assistantRole),
        endsWith('.ttf'),
      );
      expect(settings.ryanChatFontId(english, role: assistantRole), 'niconne');

      await tester.scrollUntilVisible(find.text('My handwriting'), 120);
      await selectFont('My handwriting');
      expect(
        settings.ryanAppTypeface.chinese,
        settings.ryanChatFonts(chinese).last.family,
      );
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await selectFont('Niconne');
      final dualStyle = tester.widget<Text>(interfacePreview).style!;
      expect(dualStyle.fontFamily, 'Ryan Niconne');
      expect(
        dualStyle.fontFamilyFallback,
        contains(settings.ryanAppTypeface.chinese),
      );
      await tester.runAsync(() async {
        final reloaded = SettingsProvider(fixture.preferences);
        try {
          await reloaded.loaded;
          expect(
            reloaded.ryanAppTypeface.chinese,
            reloaded.ryanChatFonts(chinese).last.family,
          );
          expect(reloaded.ryanAppTypeface, settings.ryanAppTypeface);
        } finally {
          reloaded.dispose();
        }
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
