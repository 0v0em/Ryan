import 'dart:io';

import 'package:ryan/core/app_brand.dart';
import 'package:ryan/core/database/business_preferences.dart';
import 'package:ryan/core/database/business_settings_router.dart';
import 'package:ryan/core/models/chat_wallpaper_settings.dart';
import 'package:ryan/core/models/ryan_chat_fonts.dart';
import "../../../support/business_test_harness.dart";
import 'package:ryan/core/providers/settings_provider.dart';
import 'package:ryan/features/chat/widgets/chat_wallpaper_image.dart';
import 'package:ryan/features/settings/pages/display_settings_page.dart';
import 'package:ryan/features/settings/widgets/interface_paint_editor.dart';
import 'package:ryan/features/settings/widgets/ryan_interface_backdrop.dart';
import 'package:ryan/icons/lucide_adapter.dart';
import 'package:ryan/shared/widgets/ios_switch.dart';
import 'package:ryan/shared/widgets/settings_scaffold.dart';
import 'package:ryan/shared/widgets/snackbar.dart';
import 'package:ryan/shared/widgets/tip_icon.dart';
import 'package:ryan/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_sliders/sliders.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(const {});
  });

  testWidgets('Ryan preferences show timestamps and omit the avatar switch', (
    tester,
  ) async {
    final preferences = createBusinessTestPreferences();
    await preferences.setString(
      'display_mobile_message_nav_buttons_mode_v1',
      'always',
    );
    final settings = SettingsProvider(preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.showUserTimestamp, isFalse);
    expect(settings.showModelTimestamp, isFalse);
    expect(settings.showUserMessageActions, isFalse);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final labels = AppLocalizations.of(
      tester.element(find.byType(DisplaySettingsPage)),
    )!;
    expect(
      find.text(labels.displaySettingsPageShowUserAvatarTitle),
      findsNothing,
    );
    final orderedLabels = [
      labels.displaySettingsPageThemeSettingsTitle,
      labels.ryanInterfaceFonts,
      labels.ryanFontSize,
      labels.ryanAssistantTimestamps,
      labels.displaySettingsPageShowTokenStatsTitle,
      labels.displaySettingsPageAutoScrollEnableTitle,
      labels.ryanAssistantNavigation,
    ];
    final offsets = [
      for (final label in orderedLabels) tester.getCenter(find.text(label)).dy,
    ];
    expect(offsets, orderedEquals(offsets.toList()..sort()));
    final navigationLabel = find.text(labels.ryanAssistantNavigation);
    final navigationRow = find.ancestor(
      of: navigationLabel,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Row && widget.children.any((child) => child is IosSwitch),
      ),
    );
    final navigationSwitch = find.descendant(
      of: navigationRow,
      matching: find.byType(IosSwitch),
    );
    expect(tester.widget<IosSwitch>(navigationSwitch).value, isTrue);
    expect(
      settings.mobileMessageNavButtonsMode,
      MobileMessageNavButtonsMode.scroll,
    );
    await tester.tap(navigationSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(navigationSwitch).value, isFalse);
    expect(
      settings.mobileMessageNavButtonsMode,
      MobileMessageNavButtonsMode.never,
    );
    await tester.tap(navigationLabel);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(navigationSwitch).value, isTrue);
    expect(
      settings.mobileMessageNavButtonsMode,
      MobileMessageNavButtonsMode.scroll,
    );
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(find.text(labels.ryanAssistantTimestamps));
    await tester.pumpAndSettle();
    expect(settings.showUserTimestamp, isTrue);
    expect(settings.showModelTimestamp, isTrue);

    await tester.tap(find.text(labels.ryanAssistantTimestamps));
    await tester.pumpAndSettle();
    expect(settings.showUserTimestamp, isFalse);
    expect(settings.showModelTimestamp, isFalse);

    await tester.tap(find.text(labels.ryanFontSize));
    await tester.pumpAndSettle();
    final slider = tester.widget<SfSlider>(find.byType(SfSlider));
    expect(slider.min, 0.5);
    expect(slider.max, 1.5);
    expect(slider.showTicks, isFalse);
    expect(slider.showLabels, isFalse);
    expect(slider.minorTicksPerInterval, 0);
    expect(slider.enableTooltip && slider.shouldAlwaysShowTooltip, isTrue);
    expect(slider.tooltipShape, isA<SfRectangularTooltipShape>());
    final sheet = find.byType(BottomSheet);
    for (final sideLabel in ['50%', '100%', '150%']) {
      expect(
        find.descendant(of: sheet, matching: find.text(sideLabel)),
        findsNothing,
      );
    }
    final track = tester.getRect(find.byType(SfSlider));
    final sample = find.text(labels.displaySettingsPageChatFontSampleText);
    await tester.tapAt(Offset(track.left + 4, track.center.dy));
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, 0.5);
    expect(tester.widget<Text>(sample).style?.fontSize, 8);
    await tester.tapAt(Offset(track.right - 4, track.center.dy));
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, 1.5);
    expect(tester.widget<Text>(sample).style?.fontSize, 24);
    await tester.pump(const Duration(milliseconds: 550));
  }, skip: !AppBrand.isVio);

  testWidgets(
    'Ryan keeps the interface gradient visible throughout Android page transitions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.reset);
      const wallpaper = (
        image: null,
        settings: ChatWallpaperSettings(
          style: ChatWallpaperStyle.solid,
          solidColor: 0xFFB67752,
          solidEndColor: 0xFFF3E1CC,
          solidGradient: true,
        ),
        animatedTheme: false,
      );
      final settings = (await tester.runAsync(() async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        await settings.setRyanInterfaceWallpaper(wallpaper);
        return settings;
      }))!;
      addTearDown(settings.dispose);
      const frame = ValueKey('interface-transition-frame');
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: MaterialApp(
            theme: keepRyanInterfaceBackdropDuringTransitions(ThemeData()),
            builder: (_, child) => RepaintBoundary(
              key: frame,
              child: RyanInterfaceBackdrop(wallpaper: wallpaper, child: child!),
            ),
            home: Builder(
              builder: (context) => SettingsScaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const SettingsScaffold(
                          body: Center(child: Text('Opened system page')),
                        ),
                      ),
                    ),
                    child: const Text('Open system page'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<List<int>> backgroundPixel() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(frame),
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final bytes = (await image.toByteData())!;
            final offset = (150 * image.width + 8) * 4;
            return List.generate(3, (i) => bytes.getUint8(offset + i));
          } finally {
            image.dispose();
          }
        }))!;
      }

      final first = await backgroundPixel();
      await tester.tap(find.text('Open system page'));
      await tester.pump();
      for (final elapsed in [16, 48, 48, 48, 64]) {
        await tester.pump(Duration(milliseconds: elapsed));
        final pixel = await backgroundPixel();
        for (var channel = 0; channel < pixel.length; channel++) {
          expect(pixel[channel], closeTo(first[channel], 2));
        }
      }
      await tester.pumpAndSettle();
      expect(find.text('Opened system page'), findsOneWidget);
      expect(await backgroundPixel(), first);
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Ryan positions wallpaper and card gradients and resets the display settings',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 1100);
      addTearDown(tester.view.reset);
      final directory = Directory.systemTemp.createTempSync('interface-photo-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final photo = '${directory.path}/background.png';
      File(
        photo,
      ).writeAsBytesSync(image.encodePng(image.Image(width: 12, height: 24)));
      const chatWallpaper = (
        image: null,
        settings: ChatWallpaperSettings(
          style: ChatWallpaperStyle.solid,
          solidColor: 0xFFE2DBF4,
        ),
        animatedTheme: false,
      );
      final (harness, settings) = (await tester.runAsync(() async {
        final harness = await createBusinessTestHarness();
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        await settings.setRyanInterfaceWallpaper((
          image: photo,
          settings: const ChatWallpaperSettings(
            style: ChatWallpaperStyle.clear,
          ),
          animatedTheme: false,
        ));
        await settings.setRyanGlobalChatWallpaper(chatWallpaper);
        await settings.setRyanAppFont(RyanChatFontScript.english, 'lora');
        await settings.setMessageTimestamps(true);
        await settings.setChatFontScale(1.25);
        await settings.setAutoScrollEnabled(false);
        await settings.setShowTokenStats(true);
        await settings.setMobileMessageNavButtonsMode(
          MobileMessageNavButtonsMode.never,
        );
        return (harness, settings);
      }))!;
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => AppSnackBarOverlay(child: child!),
            home: const DisplaySettingsPage(),
          ),
        ),
      );
      final labels = AppLocalizations.of(
        tester.element(find.byType(DisplaySettingsPage)),
      )!;
      Future<void> edit(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          await harness.preferences.flushPendingWrites().timeout(
            const Duration(seconds: 5),
          );
        });
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await edit(() => tester.tap(target));
      }

      Future<void> position(Finder preview, double x, double y) async {
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        final rect = tester.getRect(preview);
        await edit(
          () => tester.tapAt(
            Offset(rect.left + rect.width * x, rect.top + rect.height * y),
          ),
        );
      }

      await tap(find.text(labels.displaySettingsPageThemeSettingsTitle));
      final day = find.text(labels.settingsPageLightMode);
      final night = find.text(labels.settingsPageDarkMode);
      final palette = find.text(labels.ryanThemePalette);
      final choosePhoto = find.text(labels.assistantEditChooseImageButton);
      expect(tester.getCenter(day).dy, tester.getCenter(night).dy);
      expect(tester.getCenter(day).dx, lessThan(tester.getCenter(night).dx));
      expect(
        tester.getCenter(day).dy,
        greaterThan(tester.getCenter(choosePhoto).dy),
      );
      expect(tester.getCenter(day).dy, lessThan(tester.getCenter(palette).dy));
      expect(find.text(labels.themePaletteDefault), findsNothing);
      expect(settings.ryanInterfaceBackdrop?.image, photo);

      final wallpaperPreview = find.byKey(
        const ValueKey('interface-wallpaper-preview'),
      );
      Future<void> saveColor(String hex) async {
        tester.widget<TextField>(find.byType(TextField)).onSubmitted!(hex);
        await tap(find.text(labels.customThemeSave));
      }

      await tap(wallpaperPreview);
      await saveColor('#BDCBEC');
      expect(settings.ryanInterfaceWallpaper?.settings.solidColor, 0xFFBDCBEC);
      expect(settings.ryanInterfaceWallpaper?.settings.solidGradient, isFalse);
      await tap(find.text(labels.ryanBubbleGradient));
      await tap(find.text(labels.ryanWallpaperDiagonal));
      await position(wallpaperPreview, .25, .25);
      expect(settings.ryanInterfaceWallpaper?.settings.gradientOrigin, (
        x: -.5,
        y: -.5,
      ));
      expect(settings.ryanInterfaceWallpaper?.settings.blendSolidPhoto, isTrue);
      final previewPhoto = find.descendant(
        of: wallpaperPreview,
        matching: find.byType(ChatWallpaperImage),
      );
      expect(previewPhoto, findsOneWidget);
      await tap(find.text(labels.ryanWallpaperFadePhoto));
      expect(previewPhoto, findsNothing);
      expect(settings.ryanInterfaceWallpaper?.image, photo);

      final cardColor = find.text(labels.ryanInterfaceSectionColor);
      await tester.scrollUntilVisible(
        cardColor,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(cardColor);
      final cardPreview = find.byKey(
        const ValueKey('interface-section-preview'),
      );
      await tap(cardPreview);
      await saveColor('#DEE7F3');
      expect(settings.ryanInterfaceSectionColor, 0xFFDEE7F3);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).color ==
                  const Color(0xFFDEE7F3),
        ),
        findsWidgets,
      );

      final cardControls = find.byType(InterfacePaintControls).last;
      Finder cardControl(String label) =>
          find.descendant(of: cardControls, matching: find.text(label));
      await tap(cardControl(labels.ryanBubbleGradient));
      await tap(cardControl(labels.ryanWallpaperEdges));
      await position(cardPreview, .75, .5);
      expect(settings.ryanInterfaceSectionPaint?.gradientOrigin, (
        x: .5,
        y: 0.0,
      ));
      expect(
        tester.widgetList<Container>(find.byType(Container)).any((widget) {
          final decoration = widget.decoration;
          return decoration is BoxDecoration &&
              decoration.border != null &&
              decoration.gradient is RadialGradient &&
              (decoration.gradient! as RadialGradient).center ==
                  const Alignment(.5, 0);
        }),
        isTrue,
      );
      await tester.runAsync(() async {
        final reloaded = SettingsProvider(
          BusinessPreferences(harness.repository),
        );
        try {
          await reloaded.loaded;
          expect(
            reloaded.ryanInterfaceWallpaper,
            settings.ryanInterfaceWallpaper,
          );
          expect(
            reloaded.ryanInterfaceSectionPaint,
            settings.ryanInterfaceSectionPaint,
          );
        } finally {
          reloaded.dispose();
        }
      });

      await tester.scrollUntilVisible(
        night,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(night);
      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.ryanInterfaceBackdrop, isNull);
      expect(settings.ryanInterfaceWallpaper?.image, photo);
      await tap(palette);
      expect(settings.ryanInterfaceBackdrop?.settings.solidGradient, isTrue);
      expect(
        settings.ryanInterfaceBackdrop?.settings.solidDirection,
        ChatWallpaperGradientDirection.diagonal,
      );
      await tap(find.text(labels.ryanWallpaperClear));
      expect(settings.ryanInterfaceBackdrop?.image, photo);
      await tap(find.byIcon(Lucide.AppBack));
      await tap(find.byTooltip(labels.ryanDisplayReset));

      expect(settings.ryanInterfaceWallpaper, isNull);
      expect(settings.ryanInterfaceSectionPaint, isNull);
      expect(settings.themeMode, ThemeMode.system);
      expect(settings.ryanAppFontId(RyanChatFontScript.english), isEmpty);
      expect(settings.showMessageTimestamps, isFalse);
      expect(settings.chatFontScale, 1);
      expect(settings.autoScrollEnabled, isTrue);
      expect(settings.showTokenStats, isFalse);
      expect(
        settings.mobileMessageNavButtonsMode,
        MobileMessageNavButtonsMode.scroll,
      );
      expect(settings.ryanGlobalChatWallpaper, chatWallpaper);
      final notifications = AppSnackBarManager();
      for (var i = 0; i < 30 && notifications.activeToasts.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        notifications.activeToasts.single.notification.message,
        labels.ryanDisplayResetDone,
      );
      notifications.dismissAll();
      await tester.pumpAndSettle();
    },
    skip: !AppBrand.isVio,
  );

  testWidgets('Ryan resets interface background and fonts independently', (
    tester,
  ) async {
    const chinese = RyanChatFontScript.chinese;
    const english = RyanChatFontScript.english;
    const cardColor = 0xFFDEE7F3;
    const wallpaper = (
      image: '/test/interface-wallpaper.png',
      settings: ChatWallpaperSettings(
        style: ChatWallpaperStyle.solid,
        solidColor: 0xFFB67752,
        solidEndColor: 0xFFF3E1CC,
        solidGradient: true,
      ),
      animatedTheme: false,
    );
    const chatWallpaper = (
      image: null,
      settings: ChatWallpaperSettings(
        style: ChatWallpaperStyle.solid,
        solidColor: 0xFFE2DBF4,
      ),
      animatedTheme: false,
    );
    final (preferences, settings) = (await tester.runAsync(() async {
      final preferences = createBusinessTestPreferences();
      await preferences.setInt(
        BusinessKeyRegistry.ryanInterfaceSectionColorKey,
        cardColor,
      );
      final settings = SettingsProvider(preferences);
      await settings.loaded;
      await settings.setRyanInterfaceWallpaper(wallpaper);
      await settings.setThemeMode(ThemeMode.dark);
      await settings.setRyanAppFont(chinese, 'wenkai');
      await settings.setRyanAppFont(english, 'lora');
      await settings.setRyanGlobalChatWallpaper(chatWallpaper);
      await settings.setRyanChatFont(chinese, 'source-han-serif');
      await settings.setChatFontScale(1.25);
      await settings.setMessageTimestamps(true);
      return (preferences, settings);
    }))!;
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    final labels = AppLocalizations.of(
      tester.element(find.byType(DisplaySettingsPage)),
    )!;
    final resetLocation = tester.getCenter(
      find.byTooltip(labels.ryanDisplayReset),
    );
    final pageReset = find.byTooltip(labels.ryanPersonalizationReset);
    Future<void> resetPage() async {
      expect(tester.getCenter(pageReset), resetLocation);
      await tester.runAsync(() async {
        await tester.tap(pageReset);
        await preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text(labels.ryanInterfaceFonts));
    await tester.pumpAndSettle();
    await resetPage();
    expect(settings.ryanAppFontId(chinese), isEmpty);
    expect(settings.ryanAppFontId(english), isEmpty);
    expect(settings.ryanInterfaceWallpaper, wallpaper);
    expect(settings.ryanInterfaceSectionColor, cardColor);
    expect(settings.themeMode, ThemeMode.dark);

    await tester.runAsync(() async {
      await settings.setRyanAppFont(chinese, 'wenkai');
      await settings.setRyanAppFont(english, 'lora');
    });
    await tester.tap(find.byIcon(Lucide.AppBack));
    await tester.pumpAndSettle();
    await tester.tap(find.text(labels.displaySettingsPageThemeSettingsTitle));
    await tester.pumpAndSettle();
    await resetPage();
    expect(settings.ryanInterfaceWallpaper, isNull);
    expect(settings.ryanInterfaceSectionColor, isNull);
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.ryanAppFontId(chinese), 'wenkai');
    expect(settings.ryanAppFontId(english), 'lora');
    expect(settings.ryanGlobalChatWallpaper, chatWallpaper);
    expect(settings.ryanChatFontId(chinese), 'source-han-serif');
    expect(settings.chatFontScale, 1.25);
    expect(settings.showMessageTimestamps, isTrue);
  }, skip: !AppBrand.isVio);

  testWidgets('input background opacity sheet shows light and dark controls', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('82%'), findsOneWidget);
    expect(find.textContaining('Day 82% / Night 74%'), findsNothing);

    final opacityRow = find.text('Input Box Background Opacity');
    await tester.scrollUntilVisible(opacityRow, 240);
    await tester.pumpAndSettle();

    await tester.tap(opacityRow);
    await tester.pumpAndSettle();

    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Night'), findsOneWidget);
    expect(find.byType(SfSlider), findsNWidgets(2));
  });

  testWidgets('auto retry sits between message style and haptics', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final autoRetry = find.text('Auto Retry');
    await tester.scrollUntilVisible(
      autoRetry,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(autoRetry, findsOneWidget);
    expect(find.text('Message Style'), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);

    await tester.tap(autoRetry);
    await tester.pumpAndSettle();
    expect(find.text('Enable auto-retry'), findsOneWidget);
  });

  testWidgets(
    'chat item display page shows thinking and tool card switches with tips',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ChatItemDisplaySettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final thinkingTitle = find.text('Show Thinking Cards');
      await tester.scrollUntilVisible(
        thinkingTitle,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(thinkingTitle, findsOneWidget);
      expect(find.text('Show Tool Cards'), findsOneWidget);
      expect(
        find.text('When off, thinking-process cards are hidden in chat.'),
        findsNothing,
      );
      expect(
        find.text('When off, tool-use cards are hidden in chat.'),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is TipIcon &&
              widget.message ==
                  'When off, thinking-process cards are hidden in chat.',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is TipIcon &&
              widget.message == 'When off, tool-use cards are hidden in chat.',
        ),
        findsOneWidget,
      );
      expect(settings.showThinkingCards, isTrue);
      expect(settings.showToolCards, isTrue);

      await tester.tap(thinkingTitle);
      await tester.pumpAndSettle();
      expect(settings.showThinkingCards, isFalse);

      await tester.tap(find.text('Show Tool Cards'));
      await tester.pumpAndSettle();
      expect(settings.showToolCards, isFalse);
      final producedFiles = find.text('Show Files Below Replies');
      await tester.scrollUntilVisible(
        producedFiles,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(settings.showProducedFiles, isTrue);
      await tester.tap(producedFiles);
      await tester.pumpAndSettle();
      expect(settings.showProducedFiles, isFalse);
    },
  );

  testWidgets('behavior page shows long-paste threshold only when enabled', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BehaviorStartupSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Show Thinking Cards'), findsNothing);
    expect(find.text('Show Tool Cards'), findsNothing);

    final keepCardsToggle = find.text(
      'Keep thinking and tool cards when editing assistant',
    );
    await tester.scrollUntilVisible(
      keepCardsToggle,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(keepCardsToggle, findsOneWidget);
    expect(settings.keepThinkingAndToolCardsWhenEditingAssistant, isFalse);

    await tester.tap(keepCardsToggle);
    await tester.pumpAndSettle();
    expect(settings.keepThinkingAndToolCardsWhenEditingAssistant, isTrue);

    final toggle = find.text('Paste long text as file');
    await tester.scrollUntilVisible(
      toggle,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(toggle, findsOneWidget);
    expect(find.text('Conversion threshold'), findsOneWidget);
    expect(find.text('5000'), findsOneWidget);

    await settings.setLongPasteAsFile(false);
    await tester.pumpAndSettle();
    expect(find.text('Conversion threshold'), findsNothing);
  });

  testWidgets('mobile threshold saves while typing and survives back', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BehaviorStartupSettingsPage(),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final thresholdLabel = find.text('Conversion threshold');
    await tester.scrollUntilVisible(
      thresholdLabel,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '8000');
    await tester.pump();
    expect(settings.longPasteAsFileThreshold, 8000);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(settings.longPasteAsFileThreshold, 8000);
  });

  testWidgets(
    'mobile threshold keeps a typed value when the switch turns off',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BehaviorStartupSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Conversion threshold'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1200');
      await tester.pump();
      expect(settings.longPasteAsFileThreshold, 1200);

      await tester.tap(find.text('Paste long text as file'));
      await tester.pumpAndSettle();
      expect(find.text('Conversion threshold'), findsNothing);
      expect(settings.longPasteAsFile, isFalse);
      expect(settings.longPasteAsFileThreshold, 1200);
    },
  );
}
