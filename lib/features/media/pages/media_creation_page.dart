import '../widgets/creation_reference_actions.dart';
import 'dart:async';

import '../../../shared/widgets/desktop_file_drop_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/app_brand.dart';
import '../../../core/database/app_database.dart';
import '../../../core/models/media_creation.dart';
import '../../../desktop/hotkeys/chat_action_bus.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/interactive_drawer.dart';
import '../../../shared/widgets/page_swipe_navigation.dart';
import '../../../shared/widgets/thinking_sheen.dart';
import '../../../theme/app_font_weights.dart';
import '../providers/media_creation_controller.dart';
import '../widgets/creation_composer.dart';
import '../widgets/creation_controls.dart';
import '../widgets/creation_gallery.dart';
import '../widgets/creation_display_menu.dart';
import '../widgets/creation_reference_picker.dart';
import '../widgets/creation_timeline.dart';
import '../widgets/creation_topic_card.dart';
import '../../model/widgets/mobile_model_title.dart';

class MediaCreationPage extends StatefulWidget {
  const MediaCreationPage({
    super.key,
    required this.onOpenDrawer,
    this.artworkRequest,
    this.onArtworkOpened,
  });

  final VoidCallback onOpenDrawer;
  final OpenCreationArtwork? artworkRequest;
  final VoidCallback? onArtworkOpened;

  @override
  MediaCreationPageState createState() => MediaCreationPageState();
}

class MediaCreationPageState extends State<MediaCreationPage>
    with SingleTickerProviderStateMixin {
  final _galleryKey = GlobalKey<CreationGalleryState>();
  late final AnimationController _pageSlide;
  bool _searching = false;
  String _query = '';
  bool _gallery = false;
  String? _workbenchHighlightBatchId;
  final _swipePointers = <int>{};
  bool _multiTouch = false;
  bool _swipeStartedSelecting = false;
  double _swipeDistance = 0;
  double _slideStart = 0;

  DrawerOpenDrag? _drawerDrag;

  bool handleBack() {
    if (!AppBrand.isVio) return false;
    if (_galleryKey.currentState?.dismissSelection() == true) return true;
    if (!_gallery) return false;
    _switchPage(false);
    return true;
  }

  @override
  void initState() {
    super.initState();
    _gallery = widget.artworkRequest != null;
    _pageSlide = AnimationController(vsync: this, value: _gallery ? 1 : 0);
  }

  @override
  void dispose() {
    _drawerDrag?.cancel();
    _pageSlide.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MediaCreationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.artworkRequest != null &&
        widget.artworkRequest != oldWidget.artworkRequest) {
      _gallery = true;
      _searching = false;
      _query = '';
      _pageSlide.value = 1;
    }
  }

  void _openTopic(String id, {String? batch}) {
    if (AppBrand.isVio) {
      _workbenchHighlightBatchId = batch;
      context.read<MediaCreationController>().showWorkbenchTopic(id);
      _switchPage(false);
      return;
    }
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              _MobileTopicPage(topicId: id, highlightBatchId: batch),
        ),
      ),
    );
  }

  void _switchPage(bool works) {
    setState(() {
      _gallery = works;
      _searching = false;
      _query = '';
    });
    if (AppBrand.isVio) _settlePage();
  }

  void _settlePage() {
    unawaited(
      _pageSlide.animateTo(
        _gallery ? 1 : 0,
        duration: handoffDuration(context, 220),
        curve: Curves.easeInOutSine,
      ),
    );
  }

  Widget _swipeBetweenPages(Widget content) {
    if (!AppBrand.isVio) return content;
    final width = MediaQuery.sizeOf(context).width;
    final edge = PageSwipePolicy.edgeWidth(context, width);
    final drawer = InteractiveDrawer.maybeControllerOf(context);
    return Listener(
      onPointerDown: (event) {
        if (_swipePointers.isEmpty) {
          _multiTouch = false;
          _swipeStartedSelecting = _galleryKey.currentState?.selecting == true;
        }
        _swipePointers.add(event.pointer);
        if (_swipePointers.length > 1 && !_multiTouch) {
          _multiTouch = true;
          _drawerDrag?.cancel();
          _drawerDrag = null;
          _settlePage();
        }
      },
      onPointerUp: (event) => _swipePointers.remove(event.pointer),
      onPointerCancel: (event) => _swipePointers.remove(event.pointer),
      child: PageSwipeGesture(
        canStart: (x) =>
            _galleryKey.currentState?.selecting != true || x <= edge,
        onStart: (_) {
          _swipeDistance = 0;
          _slideStart = _pageSlide.value;
          if (!_multiTouch && !_swipeStartedSelecting) _pageSlide.stop();
        },
        onUpdate: (details) {
          _swipeDistance += details.primaryDelta ?? 0;
          if (_multiTouch || _swipeStartedSelecting) return;
          if (!_gallery && _swipeDistance > 0) {
            _drawerDrag ??= drawer?.beginOpenDrag();
            _drawerDrag?.update(_swipeDistance);
          } else {
            _drawerDrag?.update(0);
          }
          if (!MediaQuery.disableAnimationsOf(context)) {
            _pageSlide.value = _slideStart - _swipeDistance / width;
          }
        },
        onCancel: () {
          _drawerDrag?.cancel();
          _drawerDrag = null;
          _settlePage();
        },
        onEnd: (details) {
          final drawerDrag = _drawerDrag;
          _drawerDrag = null;
          final velocity = details.primaryVelocity ?? 0;
          final direction = _swipeDistance.sign;
          if (_multiTouch ||
              !PageSwipePolicy.commits(
                _swipeDistance.abs(),
                direction * velocity,
              )) {
            drawerDrag?.cancel();
            _settlePage();
            return;
          }
          if (!_swipeStartedSelecting && _swipeDistance > 0 && !_gallery) {
            _settlePage();
            if (drawerDrag == null) {
              widget.onOpenDrawer();
            } else {
              drawerDrag.settle(velocity, onOpen: widget.onOpenDrawer);
            }
            return;
          }
          drawerDrag?.cancel();
          if (_swipeStartedSelecting) {
            if (direction > 0) _galleryKey.currentState?.dismissSelection();
            _settlePage();
          } else if ((_swipeDistance < 0) != _gallery) {
            _switchPage(_swipeDistance < 0);
          } else {
            _settlePage();
          }
        },
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final workbench = _buildPage(media, l10n, worksOnly: false);
    if (!AppBrand.isVio) return CreationSurface(child: workbench);

    final works = _buildPage(media, l10n, worksOnly: true);
    Widget slide(
      Widget content,
      double offset,
      double opacity, {
      required bool worksOnly,
    }) {
      final active = _gallery == worksOnly;
      return FractionalTranslation(
        key: ValueKey(worksOnly),
        translation: Offset(offset, 0),
        child: ExcludeSemantics(
          excluding: !active,
          child: IgnorePointer(
            ignoring: !active,
            child: Opacity(
              opacity: opacity,
              child: RepaintBoundary(child: content),
            ),
          ),
        ),
      );
    }

    return CreationSurface(
      tint: true,
      child: _swipeBetweenPages(
        ClipRect(
          child: AnimatedBuilder(
            animation: _pageSlide,
            builder: (context, _) {
              final position = _pageSlide.value;
              final fade = Curves.easeInOutSine.transform(position);
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (position < 1)
                    slide(workbench, -position, 1 - fade, worksOnly: false),
                  if (position > 0)
                    slide(works, 1 - position, fade, worksOnly: true),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPage(
    MediaCreationController media,
    AppLocalizations l10n, {
    required bool worksOnly,
  }) {
    final showingGallery = AppBrand.isVio ? worksOnly : _gallery;
    final searchHint = showingGallery
        ? l10n.creationSearchGallery
        : l10n.creationSearchTopics;
    final searchField = CreationSearchBox(
      hint: searchHint,
      mobile: true,
      autofocus: true,
      onChanged: (value) => setState(() => _query = value),
    );
    final gallery = CreationGallery(
      key: _galleryKey,
      desktop: false,
      onClose: worksOnly ? () => _switchPage(false) : null,
      mobileQuery: _searching ? _query : '',
      artworkRequest: widget.artworkRequest,
      onArtworkOpened: widget.onArtworkOpened,
      onOpenTopic: (id, batch) => _openTopic(id, batch: batch),
    );
    if (worksOnly) return SafeArea(child: gallery);

    final topicId = AppBrand.isVio ? media.workbenchTopicId : null;
    final page = CreationComposerStack(
      desktop: false,
      topicId: topicId,
      composer: CreationComposer(
        topicId: topicId,
        desktop: false,
        modelInHeader: AppBrand.isVio,
        onSent: topicId == null ? _openTopic : (_) {},
      ),
      content: showingGallery
          ? gallery
          : topicId != null
          ? CreationTimeline(
              topicId: topicId,
              desktop: false,
              display: media.topicView,
              highlightBatchId: _workbenchHighlightBatchId,
              onClearWorkbench: () {
                _workbenchHighlightBatchId = null;
                media.showWorkbenchTopic(null);
              },
            )
          : AppBrand.isVio
          ? const SizedBox.expand()
          : _MobileTopics(
              query: _query,
              items: media.searchTopics(_query).toList(),
              display: media.topicView,
              onOpen: _openTopic,
            ),
    );
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          if (AppBrand.isVio)
            CreationMobileBar(
              standardLeading: true,
              centerTitle: false,
              leading: AppBackButton(
                tooltip: l10n.sideDrawerHistory,
                onTap: widget.onOpenDrawer,
              ),
              title: _CreationModelTitle(media: media),
              trailing: IosIconButton(
                icon: creationTopicViewIcon(media.topicView),
                size: 20,
                minSize: 44,
                tooltip: l10n.creationTopicDisplay,
                onTap: () => media.setTopicView(
                  CreationTopicView.values[(media.topicView.index + 1) %
                      CreationTopicView.values.length],
                ),
                onLongPress: () =>
                    showCreationDisplayMenu(context, desktop: false),
              ),
            )
          else ...[
            CreationMobileBar(
              searching: _searching,
              leading: _searching
                  ? AppBackButton(
                      onTap: () => setState(() {
                        _searching = false;
                        _query = '';
                      }),
                    )
                  : IosIconButton(
                      builder: (color) => SvgPicture.asset(
                        'assets/icons/list.svg',
                        width: 14,
                        height: 14,
                        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                      ),
                      visualSize: 44,
                      minSize: 44,
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).showMenuTooltip,
                      onTap: widget.onOpenDrawer,
                    ),
              title: _searching
                  ? searchField
                  : Text(
                      l10n.creationTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
              trailing: _searching
                  ? null
                  : IosIconButton(
                      icon: Lucide.Search,
                      size: 20,
                      minSize: 44,
                      tooltip: searchHint,
                      onTap: () => setState(() => _searching = true),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: SlidingSegmentedTabs(
                index: _gallery ? 1 : 0,
                height: 38,
                tabs: [
                  SegmentedTab(label: l10n.creationTopics),
                  SegmentedTab(label: l10n.creationGallery),
                ],
                onChanged: (index) => _switchPage(index == 1),
              ),
            ),
          ],
          Expanded(child: page),
        ],
      ),
    );
  }
}

class _MobileTopics extends StatelessWidget {
  const _MobileTopics({
    required this.items,
    required this.query,
    required this.display,
    required this.onOpen,
  });

  final String query;
  final List<GenerationTopicRow> items;
  final CreationTopicView display;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final covers = display == CreationTopicView.covers;
    final list = display == CreationTopicView.list;
    final showFirst = display == CreationTopicView.coverAndTitle;
    Widget card(GenerationTopicRow topic, {bool wide = false}) =>
        CreationTopicCard(
          key: ValueKey(topic.id),
          topic: topic,
          wide: wide,
          textOnly: AppBrand.isVio,
          onOpen: () => onOpen(topic.id),
        );
    return CustomScrollView(
      slivers: [
        if (!AppBrand.isVio || items.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              covers ? 10 : 16,
              AppBrand.isVio ? 0 : 8,
              AppBrand.isVio ? 8 : 16,
              AppBrand.isVio ? 4 : 10,
            ),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.creationAllTopicCount(items.length),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!AppBrand.isVio)
                    IosIconButton(
                      icon: creationTopicViewIcon(display),
                      size: 18,
                      minSize: 36,
                      tooltip: l10n.creationDisplayAndGames,
                      onTap: () =>
                          showCreationDisplayMenu(context, desktop: false),
                    ),
                ],
              ),
            ),
          ),
        if (items.isEmpty)
          SliverFillRemaining(
            child: query.trim().isEmpty
                ? AppBrand.isVio
                      ? const SizedBox.shrink()
                      : const CreationEmptyState()
                : Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(l10n.creationNoMatchingTopics),
                    ),
                  ),
          ),
        if (items.isNotEmpty) ...[
          if (showFirst)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, AppBrand.isVio ? 16 : 20),
              sliver: SliverToBoxAdapter(child: card(items.first, wide: true)),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              covers ? 10 : 16,
              0,
              covers ? 10 : 16,
              CreationDockInset.bottomOf(context, 156),
            ),
            sliver: list
                ? SliverList.separated(
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemCount: items.length,
                    itemBuilder: (_, i) => card(items[i]),
                  )
                : CreationTopicGrid(
                    desktop: false,
                    covers: covers,
                    itemCount: items.length - (showFirst ? 1 : 0),
                    itemBuilder: (_, i) => card(items[i + (showFirst ? 1 : 0)]),
                  ),
          ),
        ],
      ],
    );
  }
}

class _MobileTopicPage extends StatelessWidget {
  const _MobileTopicPage({required this.topicId, this.highlightBatchId});

  final String topicId;
  final String? highlightBatchId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final topic = state.topic(topicId);
    final name = topic?.title ?? '';
    final naming = state.namingTopic(topicId) || name.isEmpty;
    return CreationSurface(
      tint: AppBrand.isVio,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              CreationMobileBar(
                standardLeading: AppBrand.isVio,
                centerTitle: !AppBrand.isVio,
                leading: const AppBackButton(),
                title: AppBrand.isVio
                    ? _CreationModelTitle(media: state)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ThinkingSheen(
                            enabled: naming,
                            child: Text(
                              naming ? l10n.creationNaming : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: AppFontWeights.semibold,
                              ),
                            ),
                          ),
                          Text(
                            l10n.creationGenerationCount(
                              state.batchesFor(topicId).length,
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                trailing: topic == null || AppBrand.isVio
                    ? null
                    : IosIconButton(
                        icon: Lucide.Ellipsis,
                        minSize: 42,
                        tooltip: l10n.chatMessageWidgetMoreTooltip,
                        onTap: () => showCreationTopicMenu(
                          context,
                          topic,
                          desktop: false,
                          onDeleted: () => Navigator.of(context).pop(),
                        ),
                      ),
              ),
              Expanded(
                child: CreationComposerStack(
                  desktop: false,
                  topicId: topicId,
                  composer: CreationComposer(
                    topicId: topicId,
                    desktop: false,
                    modelInHeader: AppBrand.isVio,
                    onSent: (_) {},
                  ),
                  content: CreationTimeline(
                    topicId: topicId,
                    desktop: false,
                    highlightBatchId: highlightBatchId,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreationModelTitle extends StatelessWidget {
  const _CreationModelTitle({required this.media});

  final MediaCreationController media;

  @override
  Widget build(BuildContext context) {
    final model = media.model;
    return MobileModelTitle(
      model: model?.spec.displayName,
      onTap: media.models.isEmpty
          ? null
          : () => unawaited(showMobileCreationModelPicker(context, media)),
    );
  }
}

class CreationComposerStack extends StatefulWidget {
  const CreationComposerStack({
    super.key,
    required this.desktop,
    required this.content,
    required this.composer,
    this.topicId,
  });

  final bool desktop;
  final String? topicId;
  final Widget content, composer;

  @override
  State<CreationComposerStack> createState() => _CreationComposerStackState();
}

class _CreationComposerStackState extends State<CreationComposerStack> {
  bool _measurePending = false;
  final _dockKey = GlobalKey();
  double _dockHeight = 0;

  void _measureDock() {
    if (_measurePending) return;
    _measurePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurePending = false;
      if (!mounted) return;
      final size = _dockKey.currentContext?.size;
      if (size != null && size.height != _dockHeight) {
        setState(() => _dockHeight = size.height);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _measureDock();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final media = context.read<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final surface = colors.surface;
    final desktop = widget.desktop;
    final stack = Stack(
      children: [
        Positioned.fill(
          child: CreationDockInset(height: _dockHeight, child: widget.content),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 120,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [surface.withValues(alpha: 0), surface],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: desktop ? 24 : 10,
          right: desktop ? 24 : 10,
          bottom: 0,
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _measureDock();
              return false;
            },
            child: SizeChangedLayoutNotifier(
              key: _dockKey,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 12),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: widget.composer,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (!desktop) return stack;
    return DesktopFileDropTarget(
      overlay: Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.primary, width: 2),
          color: surface.withValues(alpha: .86),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.imagePlus, color: colors.primary, size: 30),
              const SizedBox(height: 10),
              Text(
                media.mode == MediaMode.video
                    ? l10n.creationFirstFrameDrop
                    : l10n.creationReferenceDrop,
              ),
            ],
          ),
        ),
      ),
      onFiles: (files) {
        final paths = creationImagePaths(files.map((file) => file.path));
        if (paths.isEmpty) return;
        addCreationReferences(context, media, widget.topicId, paths);
      },
      child: stack,
    );
  }
}
