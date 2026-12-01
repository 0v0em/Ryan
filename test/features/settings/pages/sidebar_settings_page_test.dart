import 'package:ryan/core/app_brand.dart';
import 'package:ryan/core/database/business_preferences.dart';
import 'package:ryan/core/models/sidebar_layout.dart';
import 'package:ryan/core/providers/settings_provider.dart';
import 'package:ryan/features/settings/pages/settings_page.dart';
import 'package:ryan/features/settings/pages/sidebar_settings_page.dart';
import 'package:ryan/features/settings/widgets/sidebar_entries_editor.dart';
import 'package:ryan/icons/lucide_adapter.dart';
import 'package:ryan/l10n/app_localizations.dart';
import 'package:ryan/shared/widgets/ios_settings_rows.dart';
import 'package:ryan/shared/widgets/page_swipe_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  testWidgets(
    'Ryan sidebar deletion confirmation is reachable and persists',
    (tester) async {
      final (harness, settings) = (await tester.runAsync(() async {
        final harness = await createBusinessTestHarness();
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        return (harness, settings);
      }))!;
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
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
      final sidebar = find.text(labels.sidebarSettingsTitle);
      await tester.scrollUntilVisible(sidebar, 160);
      await tester.tap(sidebar);
      await tester.pumpAndSettle();
      expect(find.byType(SidebarSettingsPage), findsOneWidget);
      final blocks = tester.widget<SidebarReorderList<SidebarBlock>>(
        find.byType(SidebarReorderList<SidebarBlock>),
      );
      expect(blocks.items, isNot(contains(SidebarBlock.search)));
      final toggle = find.widgetWithText(
        IosSwitchRow,
        labels.sidebarConfirmSwipeDelete,
      );
      expect(tester.widget<IosSwitchRow>(toggle).value, isFalse);
      await tester.runAsync(() async {
        await tester.tap(find.text(labels.sidebarConfirmSwipeDelete));
        await harness.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(tester.widget<IosSwitchRow>(toggle).value, isTrue);
      await tester.runAsync(() async {
        final reloaded = SettingsProvider(
          BusinessPreferences(harness.repository),
        );
        try {
          await reloaded.loaded;
          expect(reloaded.ryanSidebarConfirmSwipeDelete, isTrue);
        } finally {
          reloaded.dispose();
        }
      });
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'sidebar settings push and swipe back like other settings pages',
    (tester) async {
      final settings = (await tester.runAsync(() async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        return settings;
      }))!;
      addTearDown(settings.dispose);
      final history = PageSwipeHistory();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: MaterialApp(
            navigatorObservers: [history],
            builder: (_, child) =>
                PageSwipeNavigation(history: history, child: child!),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => openSidebarSettings(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(tester.element(find.byType(SidebarSettingsPage))),
        isA<MaterialPageRoute<void>>(),
      );
      expect(find.byType(AppBar), findsOneWidget);
      await tester.dragFrom(
        const Offset(104, 180),
        Offset(
          tester.view.physicalSize.width / tester.view.devicePixelRatio * .85,
          0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(find.byType(SidebarSettingsPage), findsNothing);
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      await tester.dragFrom(Offset(width - 104, 180), const Offset(-160, 0));
      await tester.pumpAndSettle();
      expect(find.byType(SidebarSettingsPage), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('moving blocks shows the drop line and Escape cancels the move', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late SettingsProvider settings;
    await tester.runAsync(() async {
      settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      await settings.setMobileSidebarLayout(SidebarPreset.navigation.layout);
    });
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: SidebarSettingsPage(),
        ),
      ),
    );
    final handles = find.descendant(
      of: find.byType(SidebarReorderList<SidebarBlock>),
      matching: find.byIcon(Lucide.GripVertical),
    );
    await tester.ensureVisible(handles.last);
    await tester.pumpAndSettle();
    final original = settings.mobileSidebarLayout.order;
    final dropLine = find.byKey(const ValueKey('sidebar-drop-indicator'));
    final drag = await tester.startGesture(tester.getCenter(handles.last));
    await drag.moveBy(const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(dropLine, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await drag.up();
    await tester.pumpAndSettle();
    expect(dropLine, findsNothing);
    expect(settings.mobileSidebarLayout.order, original);

    final cancelled = await tester.startGesture(tester.getCenter(handles.last));
    await cancelled.moveBy(const Offset(0, -110));
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(dropLine, findsNothing);
    expect(settings.mobileSidebarLayout.order, original);
    await tester.tap(handles.last);
    await tester.pump();
    final grip = tester.widget<Container>(
      find.ancestor(of: handles.last, matching: find.byType(Container)).first,
    );
    expect((grip.decoration as BoxDecoration?)?.border, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      settings.mobileSidebarLayout.isBelowConversations(SidebarBlock.user),
      isFalse,
    );
    final userHandle = find.descendant(
      of: find.byKey(const ValueKey(SidebarBlock.user)),
      matching: find.byIcon(Lucide.GripVertical),
    );
    await tester.ensureVisible(userHandle);
    await tester.pumpAndSettle();
    final rowLeft = tester.getCenter(userHandle).dx;
    final move = await tester.startGesture(tester.getCenter(userHandle));
    await move.moveBy(const Offset(0, 24));
    await tester.pump();
    await move.moveBy(const Offset(0, 36));
    await tester.pumpAndSettle();
    expect(tester.getCenter(userHandle).dx, closeTo(rowLeft, .01));
    final stack = tester.widget<Stack>(
      find.ancestor(of: dropLine, matching: find.byType(Stack)).first,
    );
    expect(stack.children.last.key, const ValueKey('sidebar-drop-indicator'));
    await move.up();
    await tester.pumpAndSettle();
    expect(
      settings.mobileSidebarLayout.isBelowConversations(SidebarBlock.user),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
