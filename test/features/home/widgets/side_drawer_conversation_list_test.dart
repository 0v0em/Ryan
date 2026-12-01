import 'package:ryan/core/app_brand.dart';
import 'package:ryan/features/home/services/chat_image_routing.dart';
import 'package:ryan/features/home/utils/model_display_helper.dart';
import 'dart:async';
import 'dart:io';

import "../../../support/business_test_harness.dart";
import 'package:ryan/core/providers/assistant_provider.dart';
import 'package:ryan/core/providers/user_provider.dart';
import 'package:ryan/core/providers/settings_provider.dart';
import 'package:ryan/core/providers/update_provider.dart';
import 'package:ryan/core/providers/backup_reminder_provider.dart';
import 'package:ryan/core/providers/tag_provider.dart';
import 'package:ryan/core/services/chat/chat_service.dart';
import 'package:ryan/core/models/conversation.dart';
import 'package:ryan/features/home/widgets/side_drawer.dart';
import 'package:ryan/features/search/controllers/conversation_search_controller.dart';
import 'package:ryan/features/search/pages/conversation_search_page.dart';
import 'package:ryan/features/search/widgets/conversation_search_list.dart';
import 'package:ryan/features/home/widgets/conversation_title_builder.dart';
import 'package:ryan/features/home/widgets/mobile_chat_welcome.dart';
import 'package:ryan/features/home/pages/home_mobile_layout.dart';
import 'package:ryan/icons/lucide_adapter.dart';
import 'package:ryan/shared/animations/status_animation.dart';
import 'package:ryan/shared/animations/widgets.dart';
import 'package:ryan/shared/widgets/interactive_drawer.dart';
import 'package:ryan/shared/widgets/ios_tactile.dart';
import 'package:ryan/shared/widgets/snackbar.dart';
import 'package:ryan/shared/widgets/visible_route_theme.dart';
import 'package:ryan/l10n/app_localizations.dart';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

class _TestChatService extends ChatService {
  final List<String> timelineCalls = <String>[];
  int notifyCount = 0;
  List<Conversation>? _stubConversations;
  int? _stubRevision;
  bool? _stubInitialized;

  void poke() => notifyListeners();

  /// Seeds thousands of conversations without per-item persistence I/O.
  void seedConversationsForTest(List<Conversation> conversations) {
    _stubConversations = conversations;
    _stubRevision = (_stubRevision ?? super.conversationListRevision) + 1;
    notifyListeners();
  }

  /// Reproduces startup ordering: summaries and their revision are published
  /// before the service flips its public initialized flag.
  void stageConversationsBeforeInitialization(
    List<Conversation> conversations,
  ) {
    _stubConversations = conversations;
    _stubRevision = (_stubRevision ?? super.conversationListRevision) + 1;
    _stubInitialized = false;
  }

  void completeInitializationForTest() {
    _stubInitialized = true;
    notifyListeners();
  }

  @override
  bool get initialized => _stubInitialized ?? super.initialized;

  @override
  int get conversationListRevision =>
      _stubRevision ?? super.conversationListRevision;

  @override
  List<Conversation> getAllConversations() {
    if (_stubConversations != null) {
      if (_stubInitialized == false) return const <Conversation>[];
      return List<Conversation>.of(_stubConversations!);
    }
    return super.getAllConversations();
  }

  @override
  void notifyListeners() {
    notifyCount++;
    super.notifyListeners();
  }

  @override
  Future<LoadedTimelinePage?> loadTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) {
    timelineCalls.add(conversationId);
    return super.loadTimelinePage(
      conversationId,
      beforeRevisionId: beforeRevisionId,
      afterRevisionId: afterRevisionId,
      aroundRevisionId: aroundRevisionId,
      fromStart: fromStart,
      limit: limit,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  final services = <ChatService>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'kelivo_side_drawer_list_test_',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    SideDrawer.debugConversationListBuildCount = 0;
    SideDrawer.debugSidebarRowsComputeCount = 0;
    SideDrawer.debugRequestConversationListHostRebuild = null;
  });

  tearDown(() async {
    for (final service in services) {
      await service.close();
    }
    services.clear();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  _TestChatService createService() {
    final service = _TestChatService();
    services.add(service);
    return service;
  }

  // The drawer only enables topics-only mode and hover prefetch on desktop;
  // the platform override must be reset inside the test body because the
  // binding verifies foundation debug variables before package:test tearDowns.
  Future<void> asDesktop(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pumpDrawer(
    WidgetTester tester,
    ChatService service, {
    bool desktopTopicsOnly = true,
    bool desktopAssistantsOnly = false,
    bool useDesktopTabs = false,
    Locale locale = const Locale('en'),
    ValueNotifier<Locale>? localeListenable,
    ValueNotifier<Set<String>>? loadingConversationIds,
    bool showChatListDate = false,
    AssistantProvider? assistantProvider,
    InteractiveDrawerController? mobileDrawer,
    VoidCallback? openCreation,
    VoidCallback? returnToChat,
    bool creationSelected = false,
    ValueListenable<ChatCreationDraft>? creationDraft,
    ModelDisplayInfo? Function(ChatCreationDraft)? previewModel,
    ValueNotifier<bool>? temporaryMode,
    VoidCallback? onSelectModel,
    VoidCallback? onOpenConversationNavigation,
    Future<void> Function()? onCreateNewConversation,
    SettingsProvider? settingsProvider,
    FutureOr<void> Function(String id, {bool closeDrawer})?
    onSelectConversation,
    Future<void> Function(String, String, String?)? onOpenSearchResult,
  }) async {
    tester.view.physicalSize = mobileDrawer == null
        ? const Size(1200, 900)
        : const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settingsPrefs = createBusinessTestPreferences();
    final assistantPrefs = createBusinessTestPreferences();
    final backupPrefs = createBusinessTestPreferences();
    final tagPrefs = createBusinessTestPreferences();
    final settings = settingsProvider ?? SettingsProvider(settingsPrefs);
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final closeTick = ValueNotifier(0);
    addTearDown(closeTick.dispose);
    Widget materialFor(
      Locale currentLocale,
      Set<String> loadingIds, {
      bool temporary = false,
    }) {
      return MaterialApp(
        locale: currentLocale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: mobileDrawer != null
            ? VisibleRouteTheme(
                child: HomeMobileScaffold(
                  scaffoldKey: scaffoldKey,
                  drawerController: mobileDrawer,
                  assistantPickerCloseTick: closeTick,
                  loadingConversationIds: loadingIds,
                  conversationId: service.currentConversationId,
                  providerName: null,
                  modelDisplay: null,
                  creationDraft: creationDraft,
                  previewModel: previewModel,
                  onToggleDrawer: mobileDrawer.toggle,
                  onOpenCreation: openCreation,
                  onReturnToChat: returnToChat,
                  creationSelected: creationSelected,
                  onDismissKeyboard: () {},
                  onSelectConversation:
                      (id, {required revealWithDrawer}) async {
                        await onSelectConversation?.call(id);
                        return true;
                      },
                  onNewConversation: () {},
                  onOpenConversationNavigation:
                      onOpenConversationNavigation ?? () {},
                  onCreateNewConversation:
                      onCreateNewConversation ?? () async {},
                  onToggleTemporaryConversation: () async {
                    if (temporaryMode != null) temporaryMode.value = !temporary;
                  },
                  onSelectModel: onSelectModel ?? () {},
                  canToggleTemporaryConversation: temporaryMode != null,
                  temporaryConversationEnabled: temporary,
                  onOpenSearchResult: onOpenSearchResult ?? (_, _, _) async {},
                  welcome: temporaryMode != null,
                  body: temporaryMode == null
                      ? const SizedBox.expand()
                      : MobileChatWelcome(
                          temporary: temporary,
                          topInset: kToolbarHeight,
                          bottomInset: 60,
                        ),
                ),
              )
            : Scaffold(
                body: SideDrawer(
                  userName: 'User',
                  assistantName: 'Assistant',
                  embedded: true,
                  desktopTopicsOnly: desktopTopicsOnly,
                  desktopAssistantsOnly: desktopAssistantsOnly,
                  useDesktopTabs: useDesktopTabs,
                  loadingConversationIds: loadingIds,
                  showBottomBar: false,
                  onSelectConversation: onSelectConversation,
                  onOpenSearchResult: onOpenSearchResult,
                ),
              ),
      );
    }

    Widget withLoadingIds(Locale currentLocale) {
      Widget build(Set<String> ids) => temporaryMode == null
          ? materialFor(currentLocale, ids)
          : ValueListenableBuilder<bool>(
              valueListenable: temporaryMode,
              builder: (_, temporary, _) =>
                  materialFor(currentLocale, ids, temporary: temporary),
            );
      return loadingConversationIds == null
          ? build(const {})
          : ValueListenableBuilder<Set<String>>(
              valueListenable: loadingConversationIds,
              builder: (_, ids, _) => build(ids),
            );
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          if (mobileDrawer != null)
            ChangeNotifierProvider(
              create: (_) =>
                  UserProvider(preferences: createBusinessTestPreferences()),
            ),
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          if (assistantProvider != null)
            ChangeNotifierProvider<AssistantProvider>.value(
              value: assistantProvider,
            )
          else
            ChangeNotifierProvider(
              create: (_) => AssistantProvider(preferences: assistantPrefs),
            ),
          ChangeNotifierProvider(
            create: (_) => BackupReminderProvider(preferences: backupPrefs),
          ),
          ChangeNotifierProvider(
            create: (_) => TagProvider(preferences: tagPrefs),
          ),
          ChangeNotifierProvider(create: (_) => UpdateProvider()),
          ChangeNotifierProvider(
            create: (context) => ConversationSearchController(
              chatService: context.read<ChatService>(),
              assistantProvider: context.read<AssistantProvider>(),
              businessPreferences: createBusinessTestPreferences(),
            ),
          ),
        ],
        child: localeListenable == null
            ? withLoadingIds(locale)
            : ValueListenableBuilder<Locale>(
                valueListenable: localeListenable,
                builder: (_, currentLocale, __) =>
                    withLoadingIds(currentLocale),
              ),
      ),
    );
    // Let providers finish their async loads, then settle animations.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    if (showChatListDate) {
      await tester.runAsync(() async {
        await settings.loaded;
        await settings.setShowChatListDate(true);
      });
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets(
    'Ryan sidebar gives the workbench one direct entry',
    (tester) async {
      final service = createService();
      await tester.runAsync(
        () => service.createConversation(title: 'Saved chat'),
      );
      final drawer = InteractiveDrawerController(initialValue: 1);
      addTearDown(drawer.dispose);
      var opened = 0;
      Future<void> mount({bool inCreation = false}) => pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        creationSelected: inCreation,
        openCreation: () => opened++,
        returnToChat: () {},
      );

      await mount();
      final labels = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      expect(find.text(labels.ryanDrawerHome), findsNothing);
      expect(find.text(labels.ryanDrawerTools), findsNothing);
      expect(find.text(labels.ryanAppAssistant), findsNothing);
      final workbench = find.text(labels.ryanCreationWorkbench);
      expect(workbench, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SideDrawer),
          matching: find.byTooltip(labels.sideDrawerHistory),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(SideDrawer),
          matching: find.text('Saved chat'),
        ),
        findsOneWidget,
      );
      await tester.tap(workbench);
      expect(opened, 1);

      await mount(inCreation: true);
      expect(workbench, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
    skip: !AppBrand.isVio,
  );

  Finder assistantLoadingDots(String name) => find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(IosCardPress)),
    matching: find.byType(StatusAnimation),
  );

  for (final useTabs in [false, true]) {
    testWidgets(
      'desktop assistant indicators aggregate generation (tabs: $useTabs)',
      (tester) async {
        await asDesktop(() async {
          final service = createService();
          late AssistantProvider assistants;
          final loading = ValueNotifier(<String>{});
          addTearDown(loading.dispose);
          late String first;
          late String second;
          late Conversation firstTopic;
          late Conversation anotherFirstTopic;
          late Conversation secondTopic;
          await tester.runAsync(() async {
            await service.init();
            assistants = AssistantProvider(
              preferences: createBusinessTestPreferences(),
            );
            await assistants.loaded;
            first = await assistants.addAssistant(name: 'First');
            second = await assistants.addAssistant(name: 'Second');
            await assistants.setCurrentAssistant(first);
            firstTopic = await service.createConversation(assistantId: first);
            anotherFirstTopic = await service.createConversation(
              assistantId: first,
            );
            secondTopic = await service.createConversation(assistantId: second);
          });
          addTearDown(assistants.dispose);
          await pumpDrawer(
            tester,
            service,
            assistantProvider: assistants,
            loadingConversationIds: loading,
            desktopTopicsOnly: false,
            desktopAssistantsOnly: !useTabs,
            useDesktopTabs: useTabs,
          );
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsNothing);

          loading.value = {firstTopic.id, anotherFirstTopic.id, secondTopic.id};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsOneWidget);
          expect(assistantLoadingDots('Second'), findsOneWidget);
          final rowComputes = SideDrawer.debugSidebarRowsComputeCount;
          final listBuilds = SideDrawer.debugConversationListBuildCount;
          service.poke();
          await tester.pump(const Duration(milliseconds: 100));
          expect(SideDrawer.debugSidebarRowsComputeCount, rowComputes);
          expect(SideDrawer.debugConversationListBuildCount, listBuilds);

          // Completing one conversation must leave the other one's assistant
          // indicator alive, including after switching the selected assistant.
          loading.value = {anotherFirstTopic.id, secondTopic.id};
          await tester.runAsync(() => assistants.setCurrentAssistant(second));
          await tester.pump();
          expect(assistantLoadingDots('First'), findsOneWidget);
          expect(assistantLoadingDots('Second'), findsOneWidget);

          loading.value = {secondTopic.id};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsOneWidget);

          // A stale ID must not light up the selected assistant.
          loading.value = {'missing-conversation'};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      },
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('mobile assistant indicators update on $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final service = createService();
        late AssistantProvider assistants;
        final loading = ValueNotifier(<String>{});
        addTearDown(loading.dispose);
        late String first;
        late String second;
        late Conversation firstTopic;
        late Conversation secondTopic;
        await tester.runAsync(() async {
          await service.init();
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          await assistants.loaded;
          first = await assistants.addAssistant(name: 'First');
          second = await assistants.addAssistant(name: 'Second');
          await assistants.setCurrentAssistant(first);
          firstTopic = await service.createConversation(assistantId: first);
          secondTopic = await service.createConversation(assistantId: second);
        });
        addTearDown(assistants.dispose);
        final drawer = InteractiveDrawerController();
        addTearDown(drawer.dispose);
        await pumpDrawer(
          tester,
          service,
          assistantProvider: assistants,
          loadingConversationIds: loading,
          mobileDrawer: drawer,
        );
        await drawer.open();
        await tester.pumpAndSettle();
        expect(assistantLoadingDots('First'), findsNothing);
        loading.value = {firstTopic.id, secondTopic.id};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsOneWidget);

        await tester.tap(find.text('First'));
        await tester.pumpAndSettle();
        // Current-assistant header and its expanded list row both show a dot.
        expect(assistantLoadingDots('First'), findsNWidgets(2));
        expect(assistantLoadingDots('Second'), findsOneWidget);
        await tester.runAsync(() => assistants.setCurrentAssistant(second));
        await tester.pumpAndSettle();
        expect(assistantLoadingDots('First'), findsOneWidget);
        expect(assistantLoadingDots('Second'), findsNWidgets(2));

        loading.value = {firstTopic.id};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsOneWidget);
        expect(assistantLoadingDots('Second'), findsNothing);
        loading.value = {};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsNothing);
        expect(assistantLoadingDots('Second'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('assistant indicators follow conversation ownership updates', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      late AssistantProvider assistants;
      final loading = ValueNotifier(<String>{});
      addTearDown(loading.dispose);
      late String first;
      late String second;
      late Conversation topic;
      late Conversation orphan;
      late Conversation unbound;
      await tester.runAsync(() async {
        await service.init();
        assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await assistants.loaded;
        first = await assistants.addAssistant(name: 'First');
        second = await assistants.addAssistant(name: 'Second');
        await assistants.setCurrentAssistant(first);
        topic = await service.createConversation(assistantId: first);
        orphan = await service.createConversation(assistantId: 'missing-owner');
        unbound = await service.createConversation();
      });
      addTearDown(assistants.dispose);
      loading.value = {topic.id};
      await pumpDrawer(
        tester,
        service,
        assistantProvider: assistants,
        loadingConversationIds: loading,
        desktopTopicsOnly: false,
        desktopAssistantsOnly: true,
      );
      expect(assistantLoadingDots('First'), findsOneWidget);
      expect(assistantLoadingDots('Second'), findsNothing);
      await tester.runAsync(
        () => service.moveConversationToAssistant(
          conversationId: topic.id,
          assistantId: second,
        ),
      );
      await tester.pump();
      expect(assistantLoadingDots('First'), findsNothing);
      expect(assistantLoadingDots('Second'), findsOneWidget);
      await tester.runAsync(() => service.deleteConversation(topic.id));
      await tester.pump();
      expect(assistantLoadingDots('Second'), findsNothing);

      // Orphaned conversations keep their recovery assistant across selection
      // changes, while unbound conversations follow the selected assistant.
      loading.value = {orphan.id};
      await tester.runAsync(() => assistants.setCurrentAssistant(second));
      await tester.pump();
      expect(assistantLoadingDots('First'), findsOneWidget);
      expect(assistantLoadingDots('Second'), findsNothing);
      loading.value = {unbound.id};
      await tester.pump();
      expect(assistantLoadingDots('First'), findsNothing);
      expect(assistantLoadingDots('Second'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets(
    'mobile topic taps close the drawer unless keep-open is enabled',
    (tester) async {
      final service = createService();
      late SettingsProvider settings;
      await tester.runAsync(() async {
        await service.init();
        settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
      });
      service.seedConversationsForTest([
        Conversation(id: 'one', title: 'Topic one'),
        Conversation(id: 'two', title: 'Topic two'),
      ]);
      final drawer = InteractiveDrawerController();
      String? selected;
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        settingsProvider: settings,
        onSelectConversation: (id, {closeDrawer = true}) => selected = id,
      );
      for (final keepOpen in [false, true, false]) {
        await tester.runAsync(
          () => settings.setKeepSidebarOpenOnTopicTap(keepOpen),
        );
        await drawer.open();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Topic two'));
        await tester.pumpAndSettle();
        expect(selected, 'two');
        expect(drawer.isOpen, keepOpen);
        expect(drawer.isClosed, !keepOpen);
      }
      // Covering the page freezes its theme but must not act like a user
      // request to close the drawer or collapse the inline assistant list.
      await tester.runAsync(
        () => settings.setKeepAssistantListExpandedOnSidebarClose(true),
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final sideDrawer = tester.widget<SideDrawer>(find.byType(SideDrawer));
      await tester.tap(find.text(sideDrawer.assistantName).first);
      await tester.pumpAndSettle();
      final inlineAssistants = find.byKey(const ValueKey('assistants-inline'));
      expect(inlineAssistants, findsOneWidget);
      final drawerState = tester.state(find.byType(InteractiveDrawer));
      final navigator = Navigator.of(tester.element(find.byType(SideDrawer)));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(InteractiveDrawer)), same(drawerState));
      expect(drawer.isOpen, isTrue);
      expect(inlineAssistants, findsOneWidget);
      await tester.tap(find.text('Topic one'));
      await tester.pumpAndSettle();
      expect(selected, 'one');
      expect(drawer.isClosed, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      drawer.dispose();
    },
  );

  testWidgets(
    'Ryan topic tap waits for the chat before reversing the drawer',
    (tester) async {
      final service = createService();
      await tester.runAsync(() => service.init());
      service.seedConversationsForTest([
        Conversation(id: 'one', title: 'Topic one'),
        Conversation(id: 'two', title: 'Topic two'),
      ]);
      final drawer = InteractiveDrawerController(initialValue: 1);
      addTearDown(drawer.dispose);
      final ready = Completer<void>();
      String? selected;
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        onSelectConversation: (id, {closeDrawer = true}) async {
          selected = id;
          await ready.future;
        },
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Topic two'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(selected, 'two');
      expect(drawer.isOpen, isTrue);

      ready.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(drawer.value, inExclusiveRange(0.0, 1.0));
      await tester.pumpAndSettle();
      expect(drawer.isClosed, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Finder drawerScrollable(WidgetTester tester) {
    // Prefer the onstage conversation ListView. PageTransitionSwitcher can
    // keep an offstage prior ListView; pick the one with the largest extent.
    final listViews = find.descendant(
      of: find.byType(SideDrawer),
      matching: find.byType(ListView),
    );
    final elements = listViews.evaluate().toList();
    expect(elements, isNotEmpty, reason: 'expected a conversation ListView');
    Element best = elements.first;
    var bestExtent = -1.0;
    for (final element in elements) {
      final scrollableFinder = find.descendant(
        of: find.byWidget(element.widget),
        matching: find.byType(Scrollable),
      );
      if (scrollableFinder.evaluate().isEmpty) continue;
      final extent = tester
          .state<ScrollableState>(scrollableFinder)
          .position
          .maxScrollExtent;
      if (extent >= bestExtent) {
        bestExtent = extent;
        best = element;
      }
    }
    return find
        .descendant(
          of: find.byWidget(best.widget),
          matching: find.byType(Scrollable),
        )
        .first;
  }

  testWidgets('orphaned topics remain visible after switching assistants', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      late AssistantProvider assistants;
      late String first;
      late String second;
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(
          title: 'Orphaned topic',
          assistantId: 'missing-assistant',
        );
        assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await assistants.loaded;
        first = await assistants.addAssistant(name: 'First');
        second = await assistants.addAssistant(name: 'Second');
        await assistants.setCurrentAssistant(first);
        await service.createConversation(
          title: 'First topic',
          assistantId: first,
        );
        await service.createConversation(
          title: 'Second topic',
          assistantId: second,
        );
      });
      await pumpDrawer(tester, service, assistantProvider: assistants);
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('First topic'), findsOneWidget);
      expect(find.text('Second topic'), findsNothing);

      await tester.runAsync(() => assistants.setCurrentAssistant(second));
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsNothing);
      expect(find.text('First topic'), findsNothing);
      expect(find.text('Second topic'), findsOneWidget);
      await tester.runAsync(() => assistants.setCurrentAssistant(first));
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(
        service
            .getAllConversations()
            .singleWhere((c) => c.title == 'Orphaned topic')
            .assistantId,
        'missing-assistant',
      );
      // Reordering must not move recovered history away from the selected
      // assistant, including after reopening the persisted assistant snapshot.
      await tester.runAsync(() => assistants.reorderAssistants(1, 0));
      await tester.pumpAndSettle();
      expect(assistants.currentAssistantId, first);
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('First topic'), findsOneWidget);
      final originalAssistants = assistants;
      await tester.runAsync(() async {
        assistants = AssistantProvider(
          preferences: originalAssistants.preferences,
        );
        await assistants.loaded;
      });
      await pumpDrawer(tester, service, assistantProvider: assistants);
      await tester.pumpAndSettle();
      expect(assistants.assistants.first.id, second);
      expect(assistants.currentAssistantId, first);
      expect(find.text('Orphaned topic'), findsOneWidget);
      await tester.runAsync(() => assistants.deleteAssistant(first));
      await tester.pumpAndSettle();
      expect(assistants.currentAssistantId, second);
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('Second topic'), findsOneWidget);
    });
  });

  testWidgets('the chat header shows the actual creation model', (
    tester,
  ) async {
    final service = createService();
    final conversation = (await tester.runAsync(
      () => service.createDraftConversation(title: 'Open chat'),
    ))!;
    final drawer = InteractiveDrawerController();
    var modelPicks = 0;
    var navigationOpened = 0;
    final draft = ValueNotifier<ChatCreationDraft>((
      mode: null,
      referenceCount: 0,
    ));
    addTearDown(drawer.dispose);
    addTearDown(draft.dispose);
    await pumpDrawer(
      tester,
      service,
      mobileDrawer: drawer,
      onSelectModel: () => modelPicks++,
      onOpenConversationNavigation: () => navigationOpened++,
      creationDraft: draft,
      previewModel: (value) => switch (value.mode) {
        ChatCreationMode.image => const ModelDisplayInfo(
          modelDisplay: 'image-model',
          providerName: 'Photo line',
          providerKey: 'photo-id',
        ),
        ChatCreationMode.video => const ModelDisplayInfo(
          modelDisplay: 'video-model',
          providerName: 'Video line',
          providerKey: 'video-id',
        ),
        ChatCreationMode.text || ChatCreationMode.defaultModel || null => null,
      },
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(AppBar)))!;
    if (AppBrand.isVio) {
      expect(find.byTooltip(l10n.miniMapTooltip), findsNothing);
      await tester.tap(find.byTooltip(l10n.conversationFindOpenTooltip));
      expect(navigationOpened, 1);

      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Open chat',
      );
      await tester.enterText(find.byType(EditableText), '  My trip  ');
      await tester.tap(find.widgetWithText(TextButton, l10n.sideDrawerOK));
      await tester.pumpAndSettle();
      expect(service.getConversation(conversation.id)?.title, 'My trip');
    }
    final select = find.text(
      AppBrand.isVio
          ? l10n.ryanNoActiveModel
          : l10n.chatInputBarSelectModelTooltip,
    );
    expect(select, findsOneWidget);
    draft.value = (mode: ChatCreationMode.image, referenceCount: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final imageName = find.text(
      AppBrand.isVio ? 'image-model' : 'image-model (Photo line)',
    );
    expect(imageName, findsOneWidget);
    if (AppBrand.isVio) {
      final headerTitle = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('My trip'),
      );
      expect(headerTitle, findsOneWidget);
      final modelLabel = tester.widget<Text>(imageName);
      final provider = find.text('photo-id');
      expect(
        modelLabel.style!.fontSize,
        lessThan(tester.widget<Text>(headerTitle).style!.fontSize!),
      );
      expect(
        tester.getCenter(provider).dy,
        closeTo(tester.getCenter(imageName).dy, 2),
      );
      expect(
        tester.getCenter(provider).dx,
        greaterThan(tester.getCenter(imageName).dx),
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Open chat'),
        ),
        findsNothing,
      );
      final providerId = tester.widget<Text>(find.text('photo-id'));
      expect(
        providerId.style!.fontSize,
        lessThan(tester.widget<Text>(imageName).style!.fontSize!),
      );
    }
    await tester.tap(imageName);
    expect(modelPicks, 1);
    draft.value = (mode: ChatCreationMode.video, referenceCount: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text(AppBrand.isVio ? 'video-model' : 'video-model (Video line)'),
      findsOneWidget,
    );
    if (AppBrand.isVio) expect(find.text('video-id'), findsOneWidget);
    draft.value = (mode: null, referenceCount: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(select, findsOneWidget);
  });

  testWidgets(
    'Ryan welcome uses local time and retains the quote when the app resumes',
    (tester) async {
      var localTime = DateTime(2026, 12, 1, 8);
      await withClock(Clock(() => localTime), () async {
        await tester.pumpWidget(
          const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: MobileChatWelcome(
                temporary: false,
                topInset: 0,
                bottomInset: 0,
              ),
            ),
          ),
        );
        final welcome = find.byType(MobileChatWelcome);
        final l10n = AppLocalizations.of(tester.element(welcome))!;
        expect(find.text(l10n.ryanWelcomeMorning), findsOneWidget);
        final quoteLines = {
          l10n.ryanWelcomeQuoteUncertainty,
          l10n.ryanWelcomeQuoteAssumptions,
          l10n.ryanWelcomeQuoteWrite,
          l10n.ryanWelcomeQuoteTime,
          l10n.ryanWelcomeQuotePerspective,
        };
        final quote = find.descendant(
          of: welcome,
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && quoteLines.contains(widget.data),
          ),
        );
        final originalQuote = tester.widget<Text>(quote).data;
        for (final (hour, greeting) in [
          (12, l10n.ryanWelcomeAfternoon),
          (18, l10n.ryanWelcomeEvening),
          (0, l10n.ryanWelcomeLateNight),
        ]) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          localTime = DateTime(2026, 12, 1, hour);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          expect(find.text(greeting), findsOneWidget);
          expect(tester.widget<Text>(quote).data, originalQuote);
        }
      });
    },
  );

  testWidgets(
    'Ryan aligns the two welcome states and uses one temporary toggle',
    (tester) async {
      final service = createService();
      final drawer = InteractiveDrawerController();
      final temporary = ValueNotifier(false);
      addTearDown(drawer.dispose);
      addTearDown(temporary.dispose);
      await pumpDrawer(
        tester,
        service,
        locale: const Locale('zh'),
        mobileDrawer: drawer,
        temporaryMode: temporary,
      );

      final l10n = AppLocalizations.of(tester.element(find.byType(AppBar)))!;
      final toggle = find.byTooltip(l10n.temporaryChatToggleTooltip);
      final search = find.descendant(
        of: find.byType(AppBar),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is IosIconButton && widget.icon == LucideIcons.search400,
        ),
      );
      expect(tester.widget<IosIconButton>(search).enabled, isFalse);
      final welcome = find.byType(MobileChatWelcome);
      final ordinaryTitle = find
          .descendant(of: welcome, matching: find.byType(Text))
          .first;
      final ordinaryIcon = find.descendant(
        of: welcome,
        matching: find.byType(Image),
      );
      final titleCenter = tester.getCenter(ordinaryTitle);
      expect(ordinaryIcon, findsNothing);
      final switchCenter = tester.getCenter(toggle);
      final switchIcon = find.descendant(
        of: toggle,
        matching: find.byIcon(Lucide.HatGlasses),
      );
      expect(switchIcon, findsOneWidget);

      await tester.tap(toggle);
      await tester.pump();
      expect(temporary.value, isTrue);
      expect(switchIcon, findsOneWidget);
      expect(tester.getCenter(toggle), switchCenter);
      final temporaryWelcomeTitle = find.descendant(
        of: welcome,
        matching: find.text(l10n.temporaryChatTitle),
      );
      expect(tester.getCenter(temporaryWelcomeTitle), titleCenter);
      final temporaryIcon = find.descendant(
        of: welcome,
        matching: find.byIcon(Lucide.HatGlasses),
      );
      expect(temporaryIcon, findsNothing);

      await tester.tap(toggle);
      await tester.pump();
      expect(temporary.value, isFalse);
      expect(tester.getCenter(ordinaryTitle), titleCenter);
    },
    skip: !AppBrand.isVio,
  );

  testWidgets(
    'Ryan chat opens the sidebar from its back arrow or widened edge',
    (tester) async {
      final service = createService();
      await tester.runAsync(
        () => service.createConversation(title: 'Open chat'),
      );
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      var newChats = 0;
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        onCreateNewConversation: () async => newChats++,
      );

      final appBar = find.byType(AppBar);
      final l10n = AppLocalizations.of(tester.element(appBar))!;
      final bar = tester.widget<AppBar>(appBar);
      expect(bar.automaticallyImplyLeading, isFalse);
      expect(bar.leading, isA<AppBackButton>());
      expect(bar.leadingWidth, 48);
      expect(bar.titleSpacing, 8);
      final back = find.descendant(
        of: find.byTooltip(l10n.sideDrawerHistory),
        matching: find.byIcon(Lucide.AppBack),
      );
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(drawer.isOpen, isTrue);
      unawaited(drawer.close());
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(100, 370), const Offset(208, 0));
      await tester.pumpAndSettle();
      expect(drawer.isClosed, isTrue);
      await tester.dragFrom(const Offset(40, 370), const Offset(3, 140));
      await tester.pumpAndSettle();
      expect(drawer.isClosed, isTrue);
      await tester.timedDragFrom(
        const Offset(40, 370),
        const Offset(54, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(drawer.isOpen, isTrue);
      unawaited(drawer.close());
      await tester.pumpAndSettle();
      expect(find.byTooltip(l10n.temporaryChatToggleTooltip), findsNothing);
      final newChatIcon = find.descendant(
        of: find.byTooltip(l10n.titleForLocale),
        matching: find.byIcon(LucideIcons.plus400),
      );
      expect(newChatIcon, findsOneWidget);
      await tester.tap(newChatIcon);
      expect(newChats, 1);
    },
    skip: !AppBrand.isVio,
  );

  testWidgets('Ryan drawer actions sit just above the system navigation area', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final drawer = InteractiveDrawerController(initialValue: 1);
    addTearDown(drawer.dispose);
    await pumpDrawer(
      tester,
      createService(),
      mobileDrawer: drawer,
      returnToChat: () {},
    );

    final sidebar = find.byType(SideDrawer);
    final l10n = AppLocalizations.of(tester.element(sidebar))!;
    expect(find.text(l10n.desktopNavChatTooltip), findsNothing);
    expect(find.text(l10n.ryanDrawerChats), findsNothing);
    final newChat = find.byTooltip(l10n.ryanDrawerNewChat);
    expect(find.text(l10n.ryanDrawerNewChat), findsNothing);
    expect(
      find.descendant(
        of: newChat,
        matching: find.byIcon(LucideIcons.squarePen400),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip(l10n.conversationSearchHint), findsNothing);
    expect(find.text(l10n.conversationSearchHint), findsNothing);
    final settings = find.byTooltip(l10n.ryanAssistantSettings);
    final footerY = tester.getCenter(newChat).dy;
    expect(tester.getCenter(settings).dy, footerY);
    final gap =
        tester.getRect(sidebar).bottom - tester.getRect(settings).bottom;
    expect(gap, inInclusiveRange(24, 32));
  }, skip: !AppBrand.isVio);

  testWidgets('the open chat header rebuilds only for its own title', (
    tester,
  ) async {
    final service = createService();
    late Conversation open;
    late Conversation other;
    await tester.runAsync(() async {
      other = await service.createConversation(title: 'Other chat');
      open = await service.createConversation(title: 'Open chat');
    });
    final drawer = InteractiveDrawerController();
    addTearDown(drawer.dispose);
    await pumpDrawer(tester, service, mobileDrawer: drawer);
    await tester.pumpAndSettle();

    final appBar = find.byType(AppBar);
    final titleBuilder = find.descendant(
      of: appBar,
      matching: find.byType(ConversationTitleBuilder),
    );
    AnimatedTextSwap header() => tester.widget<AnimatedTextSwap>(
      find.descendant(
        of: titleBuilder,
        matching: find.byType(AnimatedTextSwap),
      ),
    );
    final initial = header();
    expect(initial.text, 'Open chat');

    // Appending replaces the service's cached Conversation for the same ID.
    await tester.runAsync(() async {
      await service.addMessage(
        conversationId: open.id,
        role: 'user',
        content: 'Hello',
      );
      await service.renameConversation(other.id, 'Another name');
    });
    await tester.pumpAndSettle();
    expect(header(), same(initial));

    final initialBar = tester.widget<AppBar>(appBar);
    await tester.runAsync(() => service.renameConversation(open.id, 'Renamed'));
    await tester.pumpAndSettle();
    expect(header().text, 'Renamed');
    expect(tester.widget<AppBar>(appBar), same(initialBar));

    await tester.runAsync(() => service.renameConversation(open.id, '   '));
    await tester.pumpAndSettle();
    expect(
      header().text,
      AppLocalizations.of(tester.element(appBar))!.titleForLocale,
    );
  }, skip: AppBrand.isVio);

  testWidgets('temporary and empty headers stop observing the previous chat', (
    tester,
  ) async {
    final service = createService();
    late Conversation open;
    late Conversation temporary;
    await tester.runAsync(() async {
      open = await service.createConversation(title: 'Open');
      temporary = await service.createDraftConversation(temporary: true);
    });

    var builds = 0;
    Future<void> showHeader(String? id) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatService>.value(
          value: service,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ConversationTitleBuilder(
              conversationId: id,
              isTemporary: service.isTemporaryConversation(id),
              builder: (_, title) {
                builds++;
                return Text(title);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final id in [temporary.id, null]) {
      await showHeader(open.id);
      await showHeader(id);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ConversationTitleBuilder)),
      )!;
      expect(
        find.text(id == null ? l10n.titleForLocale : l10n.temporaryChatTitle),
        findsOneWidget,
      );
      final before = builds;
      await tester.runAsync(
        () => service.renameConversation(open.id, 'Renamed while showing $id'),
      );
      await tester.pumpAndSettle();
      expect(builds, before);
    }
  });

  testWidgets('list does not rebuild on unrelated ChatService notify', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);

      final builds = SideDrawer.debugConversationListBuildCount;
      service.poke();
      await tester.pump();

      expect(SideDrawer.debugConversationListBuildCount, builds);
    });
  });

  testWidgets('list rebuilds when the conversation list revision changes', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);
      expect(find.text('Alpha'), findsOneWidget);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      final builds = SideDrawer.debugConversationListBuildCount;
      await tester.runAsync(
        () => service.renameConversation(alpha.id, 'Alpha2'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(SideDrawer.debugConversationListBuildCount, greaterThan(builds));
      expect(find.text('Alpha2'), findsOneWidget);
      expect(find.text('Alpha'), findsNothing);
    });
  });

  testWidgets(
    'topics appear when initialization completes after revision is published',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        service.stageConversationsBeforeInitialization([
          Conversation(title: 'Recovered topic'),
        ]);

        await pumpDrawer(tester, service);
        expect(find.text('Recovered topic'), findsNothing);
        final computesBeforeReady = SideDrawer.debugSidebarRowsComputeCount;

        service.completeInitializationForTest();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Recovered topic'), findsOneWidget);
        expect(
          SideDrawer.debugSidebarRowsComputeCount,
          greaterThan(computesBeforeReady),
        );
      });
    },
  );

  testWidgets('switching the selected conversation does not rebuild the list', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      expect(service.currentConversationId, isNot(alpha.id));
      final builds = SideDrawer.debugConversationListBuildCount;
      service.setCurrentConversation(alpha.id);
      await tester.pump();

      expect(service.currentConversationId, alpha.id);
      expect(SideDrawer.debugConversationListBuildCount, builds);
    });
  });

  testWidgets('desktop hover prefetches the tail window without notifying', (
    tester,
  ) async {
    await asDesktop(() async {
      var service = createService();
      late final String alphaId;
      await tester.runAsync(() async {
        await service.init();
        final alpha = await service.createConversation(title: 'Alpha');
        alphaId = alpha.id;
        for (var i = 0; i < 3; i++) {
          await service.addMessage(
            conversationId: alpha.id,
            role: i.isEven ? 'user' : 'assistant',
            content: 'message $i',
          );
        }
        // The most recently created conversation becomes the current one, so
        // Alpha is a non-current hover target.
        await service.createConversation(title: 'Beta');
        await service.close();
        service = createService();
        await service.init();
      });
      await pumpDrawer(tester, service);
      expect(service.isConversationFullyCached(alphaId), isFalse);

      final notifyBefore = service.notifyCount;
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Alpha')));
      await tester.pump();

      expect(service.timelineCalls, contains(alphaId));
      expect(service.notifyCount, notifyBefore);

      // The cold index install and prefetch chain sequential database hops; each needs
      // a real-async window (isolate round trip) followed by a pump (fake-zone
      // continuation microtasks).
      for (var i = 0; i < 80; i++) {
        if (service.isConversationFullyCached(alphaId)) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(
        service.isConversationFullyCached(alphaId),
        isTrue,
        reason:
            'count=${service.getMessageCount(alphaId)}, '
            'cached=${service.getMessages(alphaId).length}',
      );
      expect(service.notifyCount, notifyBefore);

      await gesture.removePointer();
    });
  });

  testWidgets(
    'sidebar rows recompute when memo key changes but not on host rebuild',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() async {
          await service.init();
          await service.createConversation(title: 'Alpha');
          await service.createConversation(title: 'Beta');
        });
        await pumpDrawer(tester, service);
        expect(find.text('Alpha'), findsOneWidget);

        final computes = SideDrawer.debugSidebarRowsComputeCount;
        expect(computes, greaterThan(0));

        // Host setState without changing
        // (revision, initialized, query, assistantId).
        final rebuild = SideDrawer.debugRequestConversationListHostRebuild;
        expect(rebuild, isNotNull);
        rebuild!();
        await tester.pump();
        expect(SideDrawer.debugSidebarRowsComputeCount, computes);

        final alpha = service.getAllConversations().firstWhere(
          (c) => c.title == 'Alpha',
        );
        await tester.runAsync(() => service.togglePinConversation(alpha.id));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(SideDrawer.debugSidebarRowsComputeCount, greaterThan(computes));
      });
    },
  );

  testWidgets('pin moves a conversation into the pinned section', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      expect(find.text(l10n.sideDrawerPinnedLabel), findsNothing);
      expect(find.text(l10n.ryanDrawerChats), findsNothing);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      await tester.runAsync(() => service.togglePinConversation(alpha.id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(l10n.sideDrawerPinnedLabel), findsOneWidget);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(service.getConversation(alpha.id)!.isPinned, isTrue);

      await tester.runAsync(() => service.togglePinConversation(alpha.id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(l10n.sideDrawerPinnedLabel), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(service.getConversation(alpha.id)!.isPinned, isFalse);
    });
  });

  testWidgets(
    'Ryan sidebar reorders by dragging, pins by double tapping, and slides to select',
    (tester) async {
      final service = createService();
      final (settings, alpha, beta, gamma) = (await tester.runAsync(() async {
        final preferences = createBusinessTestPreferences();
        final settings = SettingsProvider(preferences);
        await service.init();
        await settings.loaded;
        for (final title in ['Alpha', 'Beta', 'Gamma']) {
          await service.createConversation(title: title);
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        final byTitle = {
          for (final c in service.getAllConversations()) c.title: c.id,
        };
        return (
          settings,
          byTitle['Alpha']!,
          byTitle['Beta']!,
          byTitle['Gamma']!,
        );
      }))!;
      addTearDown(settings.dispose);
      final drawer = InteractiveDrawerController(initialValue: 1);
      addTearDown(drawer.dispose);
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        settingsProvider: settings,
        openCreation: () {},
        returnToChat: () {},
      );
      await tester.pumpAndSettle();

      Finder title(String label) => find.descendant(
        of: find.byType(SideDrawer),
        matching: find.text(label),
      );
      final alphaTitle = title('Alpha');
      final betaTitle = title('Beta');
      final gammaTitle = title('Gamma');
      double y(Finder finder) => tester.getCenter(finder).dy;
      expect(y(alphaTitle), greaterThan(y(gammaTitle)));
      final start = tester.getCenter(alphaTitle);
      final target = Offset(start.dx, y(gammaTitle) - 12);
      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 650));
      await drag.moveTo(target);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(drag.up);
      await tester.pumpAndSettle();
      expect(y(alphaTitle), lessThan(y(betaTitle)));
      expect(settings.ryanSidebarConversationOrder, [gamma, alpha, beta]);

      await tester.tap(betaTitle);
      await tester.pump(const Duration(milliseconds: 64));
      await tester.runAsync(() async {
        await tester.tap(betaTitle);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(service.getConversation(beta)!.isPinned, isTrue);
      expect(y(betaTitle), lessThan(y(alphaTitle)));

      final drawerContext = tester.element(find.byType(SideDrawer));
      final l10n = AppLocalizations.of(drawerContext)!;
      expect(find.byKey(ValueKey('conversation-menu-$beta')), findsNothing);
      final pinnedActions = find.byKey(
        const ValueKey('conversation-group-actions-pinned'),
      );
      expect(find.text(l10n.sideDrawerPinnedLabel), findsNothing);
      final pinnedLine = find.descendant(
        of: find.byKey(const ValueKey('conversation-group-header-pinned')),
        matching: find.byType(Divider),
      );
      expect(
        tester.getBottomRight(pinnedActions).dy,
        lessThanOrEqualTo(tester.getTopRight(pinnedLine).dy),
      );
      expect(
        find.byKey(const ValueKey('conversation-group-actions-chat')),
        findsNothing,
      );
      expect(tester.getBottomRight(pinnedLine).dy, lessThan(y(betaTitle)));
      final menu = find.byKey(const ValueKey('conversation-group-menu'));
      final list = find.descendant(
        of: find.byType(SideDrawer),
        matching: find.byType(ReorderableListView),
      );
      final position = tester
          .widget<ReorderableListView>(list)
          .scrollController!
          .position;
      final offset = position.pixels;
      final buttonLocation = tester.getCenter(pinnedActions);
      await tester.tap(pinnedActions);
      await tester.pumpAndSettle();
      expect(ModalRoute.of(drawerContext)!.isCurrent, isTrue);
      expect(find.text(l10n.sideDrawerSelectionTitle(0)), findsOneWidget);
      expect(
        tester.getBottomLeft(menu).dy,
        lessThan(tester.getTopLeft(pinnedActions).dy),
      );
      expect(
        tester
            .widgetList<Text>(
              find.descendant(of: menu, matching: find.byType(Text)),
            )
            .map((label) => label.data),
        [
          l10n.sideDrawerSelectionSelectAll,
          l10n.sideDrawerMenuCopy,
          l10n.sideDrawerMenuRename,
        ],
      );
      expect(find.text(l10n.sideDrawerMenuRegenerateTitle), findsNothing);
      expect(find.text(l10n.sideDrawerMenuUnpin), findsNothing);
      await tester.tap(find.text(l10n.sideDrawerSelectionSelectAll));
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(3)), findsOneWidget);
      expect(menu, findsOneWidget);
      expect(find.text(l10n.ryanCreationWorkbench), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sidebar-selection-header')),
        findsNothing,
      );
      expect(tester.getCenter(pinnedActions), buttonLocation);
      expect(
        tester.widget<ReorderableListView>(list).scrollController!.position,
        same(position),
      );
      expect(position.pixels, offset);
      await tester.tap(find.text(l10n.sideDrawerSelectionDeselectAll));
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(0)), findsOneWidget);
      await tester.tap(find.text(l10n.sideDrawerSelectionSelectAll));
      await tester.pumpAndSettle();
      await tester.tap(pinnedActions);
      await tester.pumpAndSettle();
      expect(drawer.isOpen, isTrue);
      expect(menu, findsNothing);
      expect(find.text(l10n.sideDrawerSelectionTitle(3)), findsNothing);
      await tester.tap(pinnedActions);
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(0)), findsOneWidget);
      await tester.tap(betaTitle);
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(1)), findsOneWidget);
      await tester.tap(alphaTitle);
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(2)), findsOneWidget);
      final renameAction = find.descendant(
        of: menu,
        matching: find.text(l10n.sideDrawerMenuRename),
      );
      await tester.ensureVisible(renameAction);
      await tester.tap(renameAction);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      await tester.tap(gammaTitle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).initialValue,
        'Gamma',
      );
      await tester.tap(find.widgetWithText(TextButton, l10n.sideDrawerCancel));
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(2)), findsOneWidget);
      await tester.tap(alphaTitle);
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(1)), findsOneWidget);
      final footer = find.byKey(const ValueKey('sidebar-selection-action-bar'));
      final share = find.descendant(
        of: footer,
        matching: find.byTooltip(l10n.messageMoreSheetShare),
      );
      final delete = find.descendant(
        of: footer,
        matching: find.byIcon(Lucide.Trash2),
      );
      expect(tester.getCenter(share).dx, lessThan(tester.getCenter(delete).dx));
      expect(
        find.descendant(of: footer, matching: find.byType(Text)),
        findsNothing,
      );
      expect(
        find.descendant(of: footer, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(
        find.descendant(of: footer, matching: find.byType(IosCardPress)),
        findsNothing,
      );
      await tester.longPress(betaTitle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).initialValue,
        'Beta',
      );
      await tester.tap(find.widgetWithText(TextButton, l10n.sideDrawerCancel));
      await tester.pumpAndSettle();
      final selectionStart =
          tester.getTopLeft(betaTitle) +
          Offset(-14, tester.getSize(betaTitle).height / 2);
      await tester.dragFrom(
        selectionStart,
        Offset(0, y(alphaTitle) - selectionStart.dy),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerSelectionTitle(3)), findsOneWidget);
      expect(find.text(l10n.sideDrawerMenuRename), findsOneWidget);

      await tester.tap(pinnedActions);
      await tester.runAsync(() async {
        await service.setConversationsPinned([alpha, gamma], true);
        service.setCurrentConversation(alpha);
      });
      await tester.pumpAndSettle();

      IosCardPress card(Finder title) => tester.widget<IosCardPress>(
        find.ancestor(of: title, matching: find.byType(IosCardPress)).first,
      );
      final pinned = [alphaTitle, betaTitle, gammaTitle]
        ..sort((a, b) => y(a).compareTo(y(b)));
      final shades = pinned
          .map((title) => card(title).baseColor!.computeLuminance())
          .toList();
      expect(shades[0], lessThan(shades[1]));
      expect(shades[1], lessThan(shades[2]));
      expect(card(alphaTitle).border, isNotNull);
      expect(card(betaTitle).border, isNull);
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Ryan sidebar commits at the midpoint and can confirm swipe deletion',
    (tester) async {
      final service = createService();
      final answer = '${'Long answer. ' * 32}Last line of the original answer';
      final target = (await tester.runAsync(() async {
        await service.createConversation(title: 'Keep this chat');
        final target = await service.createConversation(title: 'Swipe target');
        await service.addMessage(
          conversationId: target.id,
          role: 'user',
          content: 'Original question',
        );
        await service.addMessage(
          conversationId: target.id,
          role: 'assistant',
          content: answer,
        );
        return target;
      }))!;
      final drawer = InteractiveDrawerController(initialValue: 1);
      addTearDown(drawer.dispose);
      final settings = (await tester.runAsync(() async {
        final provider = SettingsProvider(createBusinessTestPreferences());
        await provider.loaded;
        return provider;
      }))!;
      addTearDown(settings.dispose);
      expect(settings.ryanSidebarConfirmSwipeDelete, isFalse);
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        settingsProvider: settings,
      );
      await tester.pumpAndSettle();
      final row = find.descendant(
        of: find.byType(SideDrawer),
        matching: find.text('Swipe target'),
      );
      final copyStrip = find.byKey(const ValueKey('conversation-swipe-copy'));
      final deleteStrip = find.byKey(
        const ValueKey('conversation-swipe-delete'),
      );
      final threshold = find.byKey(
        const ValueKey('conversation-swipe-threshold'),
      );
      final tile = find
          .ancestor(of: row, matching: find.byType(IosCardPress))
          .first;
      final tileBounds = tester.getRect(tile);
      final drawerBounds = tester.getRect(find.byType(InteractiveDrawer));
      await tester.timedDragFrom(
        Offset(drawerBounds.right - 4, tileBounds.center.dy),
        Offset(-drawerBounds.width * .55, 0),
        const Duration(milliseconds: 280),
      );
      await tester.pumpAndSettle();
      expect(drawer.isClosed, isTrue);
      expect(service.getAllConversations(), hasLength(2));
      await drawer.open();
      await tester.pumpAndSettle();

      final start = tester.getCenter(row) - const Offset(18, 0);
      final short = await tester.startGesture(start);
      await short.moveBy(Offset(tileBounds.width * .48, 0));
      await tester.pump();
      expect(copyStrip, findsOneWidget);
      expect(tester.getCenter(threshold).dx, closeTo(tileBounds.center.dx, 1));
      await short.up();
      await tester.pumpAndSettle();
      expect(copyStrip, findsNothing);
      expect(threshold, findsNothing);
      expect(service.getAllConversations(), hasLength(2));

      final long = await tester.startGesture(start);
      await tester.runAsync(() async {
        await long.moveBy(Offset(tileBounds.width * .52, 0));
        final stop = DateTime.now().add(const Duration(seconds: 3));
        while (service.getAllConversations().length == 2 &&
            DateTime.now().isBefore(stop)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(service.getAllConversations(), hasLength(3));
      await long.up();
      await tester.pumpAndSettle();
      expect(drawer.isOpen, isTrue);
      final copy = service.getAllConversations().singleWhere(
        (conversation) =>
            conversation.id != target.id &&
            conversation.title != 'Keep this chat',
      );
      final messages = await tester.runAsync(
        () => service.loadMessages(copy.id),
      );
      expect(messages!.map((message) => message.content), [
        'Original question',
        answer,
      ]);
      expect(find.text(copy.title), findsOneWidget);
      expect(row, findsOneWidget);
      expect(find.text('Keep this chat'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      final l10n = AppLocalizations.of(tester.element(row))!;
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger = tester.binding.defaultBinaryMessenger;
      final shared = Completer<String>.sync();
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        expect(call.method, 'share');
        shared.complete((call.arguments as Map)['text'] as String);
        return '';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
      await tester.tap(
        find.byKey(const ValueKey('conversation-group-actions-pinned')),
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip(l10n.messageMoreSheetShare));
        expect(
          await shared.future.timeout(const Duration(seconds: 4)),
          contains(answer),
        );
      });
      await tester.tap(
        find.byKey(const ValueKey('conversation-group-actions-pinned')),
      );
      await tester.pumpAndSettle();

      Future<void> swipeToDelete(Finder targetRow) async {
        final card = find
            .ancestor(of: targetRow, matching: find.byType(IosCardPress))
            .first;
        final position = tester.getRect(card).centerRight - const Offset(16, 0);
        final gesture = await tester.startGesture(position);
        await gesture.moveBy(Offset(-tileBounds.width * .32, 0));
        await tester.pump();
        expect(deleteStrip, findsOneWidget);
        expect(threshold, findsOneWidget);
        expect(copyStrip, findsNothing);
        await tester.runAsync(
          () => gesture.moveBy(Offset(-tileBounds.width * .20, 0)),
        );
        await tester.runAsync(gesture.up);
        await tester.pumpAndSettle();
        expect(drawer.isOpen, isTrue);
      }

      Future<void> waitForDeletion(String id) async {
        for (var i = 0; i < 100 && service.getConversation(id) != null; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pumpAndSettle();
        expect(service.getConversation(id), isNull);
      }

      await swipeToDelete(find.text(copy.title));
      expect(find.byType(AlertDialog), findsNothing);
      await waitForDeletion(copy.id);

      await tester.runAsync(
        () => settings.setRyanSidebarConfirmSwipeDelete(true),
      );
      await tester.pumpAndSettle();
      await swipeToDelete(row);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, l10n.sideDrawerCancel));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('conversation-swipe-delete')),
        findsNothing,
      );
      expect(service.getConversation(target.id), isNotNull);
      await swipeToDelete(row);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(
        find.widgetWithText(TextButton, l10n.sideDrawerMenuDelete),
      );
      await waitForDeletion(target.id);
      expect(service.getAllConversations().single.title, 'Keep this chat');
      await tester.pump(const Duration(seconds: 4));
      AppSnackBarManager().dismissAll();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !AppBrand.isVio,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'virtualized conversation list builds only viewport-constrained tiles',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() => service.init());
        final now = DateTime.now();
        const total = 2000;
        service.seedConversationsForTest([
          for (var i = 0; i < total; i++)
            Conversation(
              id: 'c-$i',
              title: 'Chat $i',
              // Newer first in getAllConversations sort via updatedAt.
              // Seconds keep the bulk of rows in one local-day group.
              updatedAt: now.subtract(Duration(seconds: i)),
              createdAt: now.subtract(Duration(seconds: i)),
            ),
        ]);
        await pumpDrawer(tester, service);

        final tileCount = find
            .byType(SideDrawer.debugChatTileType)
            .evaluate()
            .length;
        expect(tileCount, greaterThan(0));
        expect(tileCount, lessThan(80));
        expect(tileCount, lessThan(total ~/ 4));

        // Top of the list is visible; far rows are not built yet.
        expect(find.text('Chat 0'), findsOneWidget);
        expect(find.text('Chat ${total - 1}'), findsNothing);
      });
    },
  );

  test('capped stagger delay plateaus for deep absolute indices', () {
    // Date-group step 16ms; pinned step 20ms; cap index 7 → 112ms / 140ms.
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 0,
        pinnedSection: false,
      ),
      Duration.zero,
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 7,
        pinnedSection: false,
      ),
      const Duration(milliseconds: 112),
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: false,
      ),
      const Duration(milliseconds: 112),
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: true,
      ),
      const Duration(milliseconds: 140),
    );
    // Uncapped absolute index 1000 would be multi-second; cap stays ≤160ms.
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: true,
      ).inMilliseconds,
      lessThanOrEqualTo(160),
    );
  });

  testWidgets('scroll to end keeps last tile tappable with correct id', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      final now = DateTime.now();
      const total = 2000;
      String? selectedId;
      service.seedConversationsForTest([
        for (var i = 0; i < total; i++)
          Conversation(
            id: 'c-$i',
            title: 'Chat $i',
            updatedAt: now.subtract(Duration(seconds: i)),
            createdAt: now.subtract(Duration(seconds: i)),
          ),
      ]);
      await pumpDrawer(
        tester,
        service,
        onSelectConversation: (id, {closeDrawer = true}) async {
          selectedId = id;
        },
      );

      expect(find.text('Chat 0'), findsOneWidget);
      // Tap near the top first to prove selection wiring, then scroll away.
      await tester.tap(find.text('Chat 0'));
      await tester.pump();
      expect(selectedId, 'c-0');

      final scrollable = drawerScrollable(tester);
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.maxScrollExtent, greaterThan(0));
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Top item is gone; a far chat title remains in the built viewport.
      expect(find.text('Chat 0'), findsNothing);
      final farIndexes = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .whereType<String>()
          .map((t) => RegExp(r'^Chat (\d+)$').firstMatch(t))
          .whereType<RegExpMatch>()
          .map((m) => int.parse(m.group(1)!))
          .toList();
      expect(farIndexes, isNotEmpty);
      expect(
        farIndexes.reduce((a, b) => a > b ? a : b),
        greaterThan(total ~/ 2),
      );
      expect(find.byType(SideDrawer.debugChatTileType), findsWidgets);
    });
  });

  testWidgets(
    'locale switch relocalizes headers without recomputing rows or jumping scroll',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() => service.init());
        final now = DateTime.now();
        service.seedConversationsForTest([
          Conversation(
            id: 'pin-1',
            title: 'Pinned Chat',
            isPinned: true,
            updatedAt: now,
            createdAt: now,
          ),
          Conversation(
            id: 'today-1',
            title: 'Today Chat',
            updatedAt: now,
            createdAt: now,
          ),
          Conversation(
            id: 'today-2',
            title: 'Today Chat 2',
            updatedAt: now.subtract(const Duration(minutes: 1)),
            createdAt: now.subtract(const Duration(minutes: 1)),
          ),
        ]);
        final localeListenable = ValueNotifier<Locale>(const Locale('en'));
        addTearDown(localeListenable.dispose);
        // Pinned header is enough to prove locale is resolved at render time
        // (not memoized into row labels). Avoid showChatListDate prefs I/O.
        await pumpDrawer(tester, service, localeListenable: localeListenable);

        final en = await AppLocalizations.delegate.load(const Locale('en'));
        final zh = await AppLocalizations.delegate.load(const Locale('zh'));
        expect(find.text(en.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text('Pinned Chat'), findsOneWidget);
        expect(find.text('Today Chat'), findsOneWidget);

        final computesBefore = SideDrawer.debugSidebarRowsComputeCount;
        final offsetBefore = tester
            .state<ScrollableState>(drawerScrollable(tester))
            .position
            .pixels;
        final tileCountBefore = find
            .byType(SideDrawer.debugChatTileType)
            .evaluate()
            .length;

        localeListenable.value = const Locale('zh');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(zh.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text(en.sideDrawerPinnedLabel), findsNothing);
        expect(SideDrawer.debugSidebarRowsComputeCount, computesBefore);
        expect(
          find.byType(SideDrawer.debugChatTileType).evaluate().length,
          tileCountBefore,
        );
        expect(find.text('Pinned Chat'), findsOneWidget);
        expect(find.text('Today Chat'), findsOneWidget);
        expect(find.text('Today Chat 2'), findsOneWidget);
        expect(
          tester
              .state<ScrollableState>(drawerScrollable(tester))
              .position
              .pixels,
          offsetBefore,
        );

        localeListenable.value = const Locale('en');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(en.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text(zh.sideDrawerPinnedLabel), findsNothing);
        expect(SideDrawer.debugSidebarRowsComputeCount, computesBefore);
        expect(
          tester
              .state<ScrollableState>(drawerScrollable(tester))
              .position
              .pixels,
          offsetBefore,
        );
      });
    },
  );

  testWidgets('topicsOnly mode renders the conversation list without errors', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Topic A');
      });
      await pumpDrawer(tester, service, desktopTopicsOnly: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Topic A'), findsOneWidget);
      expect(find.byType(SideDrawer), findsOneWidget);
    });
  });

  testWidgets('assistOnly mode renders without errors', (tester) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: false,
        desktopAssistantsOnly: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SideDrawer), findsOneWidget);
      // Assistants path must not mount conversation tiles.
      expect(find.byType(SideDrawer.debugChatTileType), findsNothing);
    });
  });

  testWidgets('the mobile sidebar capsule opens search and a chosen topic '
      'closes the drawer', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final service = createService();
      late Conversation topic;
      await tester.runAsync(() async {
        await service.init();
        topic = await service.createConversation(title: 'Quarterly budget');
      });
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      final opened = <(String, String, String?)>[];
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        onOpenSearchResult: (conversationId, messageId, surfaceKey) async =>
            opened.add((conversationId, messageId, surfaceKey)),
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;

      // The capsule is an entry, not a field that filters the list in place.
      expect(find.byType(EditableText), findsNothing);
      await tester.tap(find.text(l10n.conversationSearchHint));
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSearchPage), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'budget');
      final search = tester
          .element(find.byType(ConversationSearchList))
          .read<ConversationSearchController>();
      // Each database answer arrives in real time and resumes on a pump.
      for (var i = 0; i < 100 && !search.settled; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(search.settled, isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(
        find.descendant(
          of: find.byType(ConversationSearchList),
          matching: find.textContaining('Quarterly', findRichText: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ConversationSearchPage), findsNothing);
      expect(opened, [(topic.id, '', null)]);
      expect(drawer.isOpen, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('desktop search keeps its height when switching between the '
      'assistant filter and the topic search entry', (tester) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: false,
        useDesktopTabs: true,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      final assistantFilter = find.byKey(
        const ValueKey('sidebar-assistant-filter'),
      );
      final topicEntry = find.byKey(const ValueKey('sidebar-search-entry'));
      final tabs = find.byKey(const ValueKey('desktopSidebarTabsSurface'));
      final assistantHeight = tester.getSize(assistantFilter).height;
      final tabTop = tester.getTopLeft(tabs).dy;

      await tester.tap(find.text(l10n.desktopSidebarTabTopics));
      await tester.pump();
      expect(tester.getTopLeft(tabs).dy, tabTop);
      await tester.pumpAndSettle();
      expect(tester.getSize(topicEntry).height, assistantHeight);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(topicEntry);
      await tester.pumpAndSettle();
      final panelField = find.byType(EditableText);
      expect(panelField, findsOneWidget);
      expect(find.text(l10n.conversationSearchKeyOpen), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing);

      await tester.tap(find.text(l10n.desktopSidebarTabAssistants));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tabs).dy, tabTop);
      expect(topicEntry, findsNothing);
      expect(
        tester.widget<TextField>(assistantFilter).decoration?.hintText,
        l10n.sideDrawerSearchAssistantsHint,
      );
    });
  });
}
