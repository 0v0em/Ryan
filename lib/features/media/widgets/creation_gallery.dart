import 'creation_reference_actions.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/app_brand.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/message_search_index.dart';
import '../../../core/database/extension_entity_store.dart';
import '../../../core/database/saved_article_store.dart';
import '../../../shared/markdown/markdown_with_code_highlight.dart';
import '../../../core/models/media_creation.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../desktop/hotkeys/chat_action_bus.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_date_picker.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_font_weights.dart';
import '../../../utils/display_date.dart';
import '../providers/media_creation_controller.dart';
import 'creation_lightbox.dart';
import 'creation_controls.dart';
import '../../../theme/app_semantic_colors.dart';

class CreationGallery extends StatefulWidget {
  const CreationGallery({
    super.key,
    required this.desktop,
    this.onOpenTopic,
    this.onToggleRail,
    this.onClose,
    this.mobileQuery = '',
    this.artworkRequest,
    this.onArtworkOpened,
    this.onPickReference,
    this.selectedReferencePaths = const {},
  });

  final bool desktop;
  final String mobileQuery;
  final OpenCreationTopic? onOpenTopic;
  final VoidCallback? onToggleRail;
  final VoidCallback? onClose;
  final OpenCreationArtwork? artworkRequest;
  final VoidCallback? onArtworkOpened;
  final ValueChanged<GenerationItemRow>? onPickReference;
  final Set<String> selectedReferencePaths;

  @override
  CreationGalleryState createState() => CreationGalleryState();
}

class CreationGalleryState extends State<CreationGallery> {
  CreationGalleryFilter _filter = CreationGalleryFilter.all;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _touchPositions = <int, Offset>{};
  double? _pinchStartSpan;
  int _pinchStartColumns = 3;
  int _mobileColumns = 3;
  bool _showArticles = false;
  bool _oldestFirst = false;
  bool _movingSelection = false;
  _DatedGalleryGrid? _datedGrid;
  Future<List<ChatArticleAttachment>>? _articles;
  final _gridKey = GlobalKey();
  final _gridScroll = ScrollController();
  final _selected = <String>{};
  bool _selecting = false;
  bool _deleting = false;
  ({int pointer, Offset start})? _selectionSwipe;
  int? _rectangleAnchor;
  bool _rectangleAdds = true;
  Set<String> _beforeRectangle = const {};
  String? _reorderId;
  int? _reorderPointer;
  String? _reorderTarget;
  Offset? _reorderAnchor;
  Offset? _dragPosition;
  bool _suppressPreview = false;
  Timer? _edgeScroll;
  OpenCreationArtwork? _opened;

  bool get selecting => _selecting;

  bool dismissSelection() {
    if (!_selecting) return false;
    if (!_deleting) _setSelecting(false);
    return true;
  }

  @override
  void didUpdateWidget(covariant CreationGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.artworkRequest != null &&
        widget.artworkRequest != oldWidget.artworkRequest) {
      _filter = CreationGalleryFilter.all;
      _showArticles = false;
      _search.clear();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _gridScroll.dispose();
    _edgeScroll?.cancel();
    super.dispose();
  }

  void _setSelecting(bool value) {
    if (_selecting == value) return;
    setState(() {
      _selecting = value;
      if (!value) {
        _selected.clear();
        _selectionSwipe = null;
      }
    });
  }

  Widget _buildSelectAllButton(
    AppLocalizations labels,
    List<GenerationItemRow> items,
    int selectedCount,
  ) {
    final all = selectedCount == items.length;
    return IosIconButton(
      icon: LucideIcons.listChecks400,
      minSize: 44,
      tooltip: all
          ? labels.sideDrawerSelectionDeselectAll
          : labels.sideDrawerSelectionSelectAll,
      onTap: _deleting || items.isEmpty
          ? null
          : () => setState(() {
              if (all) {
                _selected.clear();
              } else {
                _selected.addAll(items.map((item) => item.id));
              }
            }),
    );
  }

  Widget _buildWorksToolbar(
    AppLocalizations labels,
    MediaCreationController media,
    List<GenerationItemRow> items,
    List<GenerationItemRow> selected,
  ) {
    final material = MaterialLocalizations.of(context);
    final widgets = WidgetsLocalizations.of(context);
    final item = selected.singleOrNull;
    final ordered = _oldestFirst ? items.reversed : items;
    final sameDay = item == null
        ? const <GenerationItemRow>[]
        : ordered
              .where((entry) => _artworkDay(entry) == _artworkDay(item))
              .toList();
    final index = sameDay.indexWhere((entry) => entry.id == item?.id);
    final canMove = !_deleting && !_movingSelection;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: CreationMobileBar.rowHeight,
        child: Row(
          children: [
            if (_selecting)
              IosIconButton(
                icon: Lucide.X,
                minSize: 44,
                tooltip: material.closeButtonTooltip,
                onTap: _deleting ? null : dismissSelection,
              )
            else
              AppBackButton(onTap: widget.onClose),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _selecting
                    ? labels.sideDrawerSelectionTitle(selected.length)
                    : labels.creationWorksPage,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: AppFontWeights.semibold),
              ),
            ),
            if (item != null) ...[
              IosIconButton(
                icon: Lucide.ArrowUp,
                minSize: 44,
                tooltip: widgets.reorderItemUp,
                onTap: canMove && index > 0
                    ? () => _moveArtwork(media, item, sameDay[index - 1])
                    : null,
              ),
              IosIconButton(
                icon: Lucide.ArrowDown,
                minSize: 44,
                tooltip: widgets.reorderItemDown,
                onTap: canMove && index + 1 < sameDay.length
                    ? () => _moveArtwork(media, item, sameDay[index + 1])
                    : null,
              ),
            ] else
              IosIconButton(
                icon: Lucide.ArrowDownUp,
                minSize: 44,
                tooltip: _oldestFirst
                    ? labels.storageSpaceSortNewest
                    : labels.storageSpaceSortOldest,
                onTap: _deleting || items.isEmpty
                    ? null
                    : () {
                        if (_gridScroll.hasClients) _gridScroll.jumpTo(0);
                        setState(() => _oldestFirst = !_oldestFirst);
                      },
              ),
            if (_selecting)
              _buildSelectAllButton(labels, items, selected.length),
          ],
        ),
      ),
    );
  }

  Future<void> _moveArtwork(
    MediaCreationController media,
    GenerationItemRow item,
    GenerationItemRow neighbor,
  ) async {
    if (_movingSelection) return;
    setState(() => _movingSelection = true);
    try {
      await media.reorderGalleryItem(item.id, neighbor.id);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: AppLocalizations.of(context)!.creationActionFailed,
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _movingSelection = false);
    }
  }

  Future<void> _chooseGalleryDay(DateTime date) async {
    final dates = _datedGrid?.dates;
    if (dates == null || dates.isEmpty) return;
    final chosen = await showIosDatePicker(
      context,
      firstDate: dates.first,
      lastDate: dates.last,
      initialDate: date,
      selectableDay: dates.toSet().contains,
    );
    if (!mounted || chosen == null || !_gridScroll.hasClients) return;
    final offset = _datedGrid?.offsetForDate(chosen);
    if (offset == null) return;
    final target = offset.clamp(0.0, _gridScroll.position.maxScrollExtent);
    final duration = handoffDuration(context, 220);
    if (duration == Duration.zero) {
      _gridScroll.jumpTo(target);
      return;
    }
    await _gridScroll.animateTo(
      target,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildGalleryDate(DateTime date) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      key: ValueKey(date),
      child: IosCardPress(
        onTap: () => _chooseGalleryDay(date),
        baseColor: colors.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Flexible(
                child: Text(
                  formatDisplayDay(context, date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: AppFontWeights.semibold,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Lucide.ChevronDown,
                size: 14,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionActions(
    AppLocalizations labels,
    MediaCreationController media,
    List<GenerationItemRow> selected,
  ) {
    final colors = Theme.of(context).colorScheme;
    Widget action(
      IconData icon,
      String label,
      Color color,
      VoidCallback? onTap,
    ) => Material(
      color: colors.surface.withValues(alpha: .92),
      shape: const CircleBorder(),
      child: IosIconButton(
        icon: icon,
        size: 22,
        minSize: 44,
        shape: BoxShape.circle,
        color: color,
        tooltip: label,
        onTap: onTap,
      ),
    );
    final enabled = !_deleting && selected.isNotEmpty;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Builder(
            builder: (anchor) => action(
              Lucide.Share2,
              labels.creationShare,
              colors.primary,
              enabled ? () => shareCreationArtworks(anchor, selected) : null,
            ),
          ),
          const Spacer(),
          action(
            LucideIcons.trash2400,
            labels.chatHistoryPageDelete,
            colors.error,
            enabled ? () => _deleteSelection(media, selected) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSelection(
    MediaCreationController media,
    List<GenerationItemRow> items,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.sideDrawerSelectionTitle(items.length)),
        content: Text(l10n.creationDeleteSelectionBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.chatHistoryPageDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    var failed = false;
    for (final item in items) {
      try {
        await media.deleteItem(item);
        _selected.remove(item.id);
      } catch (_) {
        failed = true;
      }
    }
    if (!mounted) return;
    setState(() => _deleting = false);
    if (_selected.isEmpty) _setSelecting(false);
    if (failed) {
      showAppSnackBar(
        context,
        message: l10n.creationActionFailed,
        type: NotificationType.error,
      );
    }
  }

  int? _gridSlot(Offset position, int itemCount) {
    final box = _gridKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !_gridScroll.hasClients || itemCount == 0) {
      return null;
    }
    final point = box.globalToLocal(position);
    final stride = (box.size.width - 14) / _mobileColumns;
    if (stride <= 0) return null;
    final fromLeft = Directionality.of(context) == TextDirection.ltr
        ? point.dx
        : box.size.width - point.dx;
    final offset = point.dy + _gridScroll.offset;
    final column = ((fromLeft - 10) / stride).floor().clamp(
      0,
      _mobileColumns - 1,
    );
    if (_datedGrid case final grid?) return grid.slotAt(offset, column);
    final row = (offset / stride).floor();
    return (row * _mobileColumns + column).clamp(0, itemCount - 1);
  }

  int? _itemAtSlot(int slot) =>
      _datedGrid == null ? slot : _datedGrid!.itemAt(slot);

  void _updateRectangle(List<GenerationItemRow> items, Offset position) {
    final start = _rectangleAnchor;
    final end = _gridSlot(position, items.length);
    if (start == null || end == null) return;
    _dragPosition = position;
    final firstRow = math.min(start ~/ _mobileColumns, end ~/ _mobileColumns);
    final lastRow = math.max(start ~/ _mobileColumns, end ~/ _mobileColumns);
    final firstColumn = math.min(start % _mobileColumns, end % _mobileColumns);
    final lastColumn = math.max(start % _mobileColumns, end % _mobileColumns);
    setState(() {
      _selected
        ..clear()
        ..addAll(_beforeRectangle);
      for (var row = firstRow; row <= lastRow; row++) {
        for (var column = firstColumn; column <= lastColumn; column++) {
          final index = _itemAtSlot(row * _mobileColumns + column);
          if (index == null || index >= items.length) continue;
          final id = items[index].id;
          if (_rectangleAdds) {
            _selected.add(id);
          } else {
            _selected.remove(id);
          }
        }
      }
    });
  }

  void _startRectangle(
    int index,
    List<GenerationItemRow> items,
    Offset position,
  ) {
    if (_deleting || _reorderId != null || _touchPositions.length > 1) return;
    _selectionSwipe = null;
    _beforeRectangle = Set.of(_selected);
    _rectangleAdds = !_selected.contains(items[index].id);
    _rectangleAnchor = _datedGrid?.slotFor(index) ?? index;
    _setSelecting(true);
    _updateRectangle(items, position);
  }

  void _scrollAtDragEdge(List<GenerationItemRow> items) {
    if (_edgeScroll != null) return;
    _edgeScroll = Timer.periodic(const Duration(milliseconds: 24), (_) {
      final box = _gridKey.currentContext?.findRenderObject();
      final position = _dragPosition;
      if (box is! RenderBox || position == null || !_gridScroll.hasClients) {
        return;
      }
      final y = box.globalToLocal(position).dy;
      final step = y < 48
          ? -12
          : y > box.size.height - 48
          ? 12
          : 0;
      if (step == 0) return;
      final offset = (_gridScroll.offset + step).clamp(
        0.0,
        _gridScroll.position.maxScrollExtent,
      );
      if (offset == _gridScroll.offset) return;
      _gridScroll.jumpTo(offset);
      if (_rectangleAnchor != null) {
        _updateRectangle(items, position);
      } else if (_reorderId != null) {
        _updateReorder(items, position);
      }
    });
  }

  void _finishGesture() {
    _edgeScroll?.cancel();
    _edgeScroll = null;
    setState(() {
      _rectangleAnchor = null;
      _dragPosition = null;
      _reorderId = null;
      _reorderPointer = null;
      _reorderTarget = null;
      _reorderAnchor = null;
    });
  }

  void _updateReorder(List<GenerationItemRow> items, Offset position) {
    final slot = _gridSlot(position, items.length);
    final index = slot == null ? null : _itemAtSlot(slot);
    final target = index == null || index >= items.length ? null : items[index];
    final source = items.where((item) => item.id == _reorderId).firstOrNull;
    setState(() {
      _dragPosition = position;
      _reorderTarget =
          target != null &&
              source != null &&
              _artworkDay(target) == _artworkDay(source)
          ? target.id
          : null;
    });
  }

  void _gridPointer(
    PointerEvent event,
    MediaCreationController media,
    List<GenerationItemRow> items,
  ) {
    _updatePinch(event);
    if (_selecting && !_deleting) _trackSelectionSwipe(event);
    final source = _reorderId;
    if (source == null) return;
    if (_touchPositions.length > 1 || event is PointerCancelEvent) {
      _finishGesture();
      return;
    }
    if (event is PointerDownEvent) {
      _reorderPointer = event.pointer;
      _reorderAnchor = event.position;
    } else if (event is PointerMoveEvent && event.pointer == _reorderPointer) {
      _updateReorder(items, event.position);
      _scrollAtDragEdge(items);
    } else if (event is PointerUpEvent && event.pointer == _reorderPointer) {
      final target = _reorderTarget;
      final anchor = _reorderAnchor;
      if (anchor != null && (event.position - anchor).distance < 8) {
        _reorderPointer = null;
        return;
      }
      _suppressPreview = true;
      _finishGesture();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _suppressPreview = false,
      );
      if (target != null && target != source) {
        unawaited(
          media.reorderGalleryItem(source, target).catchError((Object error) {
            if (mounted) {
              showAppSnackBar(
                context,
                message: AppLocalizations.of(context)!.creationActionFailed,
                type: NotificationType.error,
              );
            }
          }),
        );
      }
    }
  }

  void _trackSelectionSwipe(PointerEvent event) {
    if (event is PointerDownEvent) {
      _selectionSwipe = _touchPositions.length == 1 && _rectangleAnchor == null
          ? (pointer: event.pointer, start: event.position)
          : null;
      return;
    }
    final swipe = _selectionSwipe;
    if (swipe == null || event.pointer != swipe.pointer) return;
    final delta = event.position - swipe.start;
    if (event is PointerCancelEvent ||
        (event is PointerMoveEvent &&
            delta.dy.abs() > 22 &&
            delta.dy.abs() > delta.dx.abs())) {
      _selectionSwipe = null;
    } else if (event is PointerUpEvent) {
      _selectionSwipe = null;
      if (delta.dx < -64 && delta.dy.abs() < -delta.dx / 2) {
        _setSelecting(false);
      }
    }
  }

  void _updatePinch(PointerEvent event) {
    final wasPinching = _touchPositions.length >= 2;
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _touchPositions.remove(event.pointer);
      if (_touchPositions.length < 2) _pinchStartSpan = null;
      if (wasPinching && _touchPositions.length < 2) setState(() {});
      return;
    }
    if (event is PointerMoveEvent &&
        !_touchPositions.containsKey(event.pointer)) {
      return;
    }
    _touchPositions[event.pointer] = event.position;
    if (_rectangleAnchor != null) return;
    if (!wasPinching && _touchPositions.length == 2) setState(() {});
    if (_touchPositions.length > 2) _pinchStartSpan = null;
    if (_touchPositions.length != 2) return;
    final span =
        (_touchPositions.values.first - _touchPositions.values.last).distance;
    if (span < 8) return;
    if (_pinchStartSpan == null) {
      _pinchStartSpan = span;
      _pinchStartColumns = _mobileColumns;
      return;
    }
    final steps = (math.log(span / _pinchStartSpan!) / math.log(1.28)).round();
    final columns = (_pinchStartColumns - steps).clamp(1, 6);
    if (columns != _mobileColumns) setState(() => _mobileColumns = columns);
  }

  @override
  Widget build(BuildContext context) {
    final galleryContext = context;
    final media = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final query = widget.desktop ? _search.text : widget.mobileQuery;
    final chat = context.read<ChatService?>();
    final pickReference = widget.onPickReference;
    final picking = pickReference != null;
    String? conversationTitle(String id) => chat?.getConversation(id)?.title;
    final items = media.galleryItems(
      picking ? CreationGalleryFilter.images : _filter,
      query,
      conversationTitle: conversationTitle,
    );
    if (widget.artworkRequest case final request? when request != _opened) {
      final item = media.item(request.itemId);
      if (item != null) {
        _opened = request;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || widget.artworkRequest != request) return;
          widget.onArtworkOpened?.call();
          showCreationLightbox(
            galleryContext,
            item,
            desktop: widget.desktop,
            gallery: items,
            onOpenTopic: widget.onOpenTopic,
          );
        });
      }
    }
    final colors = Theme.of(context).colorScheme;
    final mobileRecords = AppBrand.isVio && !widget.desktop;
    final manageMobileWorks = mobileRecords && !picking;
    final selectedItems = items
        .where((item) => _selected.contains(item.id))
        .toList();
    final labels = [
      l10n.creationFilterAll,
      l10n.creationFilterImages,
      l10n.creationFilterVideos,
      l10n.creationFilterFavorites,
      if (widget.desktop && AppBrand.isVio) l10n.creationFilterArticles,
    ];
    void setFilter(int index) => setState(() {
      _showArticles = index == CreationGalleryFilter.values.length;
      _filter = _showArticles
          ? CreationGalleryFilter.all
          : CreationGalleryFilter.values[index];
    });
    final tabs = SlidingSegmentedTabs(
      height: 28,
      compact: true,
      index: _showArticles
          ? CreationGalleryFilter.values.length
          : _filter.index,
      tabs: [for (final label in labels) SegmentedTab(label: label)],
      onChanged: setFilter,
    );
    final search = CreationSearchBox(
      controller: _search,
      focusNode: _searchFocus,
      hint: l10n.creationSearchGallery,
      onChanged: (_) => setState(() {}),
    );
    const mobileFilterInset = 12.0;
    final mobileFilters = [
      (
        CreationGalleryFilter.all,
        LucideIcons.copyMinus400,
        l10n.creationFilterAll,
      ),
      (
        CreationGalleryFilter.images,
        LucideIcons.image400,
        l10n.creationFilterImages,
      ),
      (
        CreationGalleryFilter.videos,
        LucideIcons.video400,
        l10n.creationFilterVideos,
      ),
      (null, LucideIcons.fileText400, l10n.creationFilterArticles),
    ];
    Widget mobileFilter(
      CreationGalleryFilter? filter,
      IconData icon,
      String label,
    ) {
      final selected = filter == null
          ? _showArticles
          : !_showArticles && _filter == filter;
      return Semantics(
        selected: selected,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: selected ? colors.secondaryContainer : Colors.transparent,
          ),
          child: IosIconButton(
            icon: icon,
            minSize: 44,
            size: 20,
            tooltip: label,
            onTap: _deleting
                ? null
                : () {
                    _finishGesture();
                    _setSelecting(false);
                    setState(() {
                      _filter = filter ?? CreationGalleryFilter.all;
                      _showArticles = filter == null;
                    });
                  },
          ),
        ),
      );
    }

    final title = Text(
      l10n.creationGallery,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 15, fontWeight: AppFontWeights.semibold),
    );
    final favoritesOnly = _filter == CreationGalleryFilter.favorites;
    final includeArticles =
        manageMobileWorks &&
        !_showArticles &&
        _filter == CreationGalleryFilter.all;
    final articleAttachments =
        (includeArticles || _showArticles) && chat != null
        ? _articles ??= chat.listArticleAttachments()
        : null;
    Widget galleryContent(List<ChatArticleAttachment> articles) => _showArticles
        ? _CreationArticles(articles: articleAttachments, query: query)
        : items.isEmpty && articles.isEmpty
        ? SingleChildScrollView(
            padding: EdgeInsets.only(
              top: widget.desktop ? 96 : 48,
              bottom: mobileRecords
                  ? 12
                  : CreationDockInset.bottomOf(context, 140),
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    favoritesOnly
                        ? AppBrand.isVio
                              ? LucideIcons.heart400
                              : LucideIcons.star300
                        : LucideIcons.images300,
                    color: colors.onSurface.withValues(alpha: .42),
                    size: widget.desktop ? 56 : 48,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    query.trim().isNotEmpty
                        ? l10n.creationGalleryNoResults
                        : favoritesOnly
                        ? l10n.creationFavoritesEmpty
                        : media.galleryCount == 0
                        ? l10n.creationGalleryEmpty
                        : l10n.creationGalleryNoResults,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final columns = widget.desktop
                  ? ((constraints.maxWidth - 48) ~/ 170).clamp(2, 4)
                  : _mobileColumns;
              final dated = manageMobileWorks
                  ? _DatedGalleryGrid(
                      crossAxisCount: columns,
                      items: items,
                      articleCount: articles.length,
                      oldestFirst: _oldestFirst,
                    )
                  : null;
              _datedGrid = dated;
              final visibleItems = dated == null
                  ? items
                  : [
                      for (final cell in dated.cells)
                        if (cell is int && cell < items.length) items[cell],
                    ];
              final grid = GridView.builder(
                key: ValueKey((_filter, query)),
                controller: mobileRecords ? _gridScroll : null,
                physics:
                    _touchPositions.length >= 2 ||
                        _rectangleAnchor != null ||
                        _reorderId != null
                    ? const NeverScrollableScrollPhysics()
                    : null,
                padding: EdgeInsets.fromLTRB(
                  widget.desktop ? 24 : 10,
                  widget.desktop ? 8 : 0,
                  widget.desktop ? 24 : 10,
                  manageMobileWorks
                      ? 60
                      : mobileRecords
                      ? 8
                      : CreationDockInset.bottomOf(context, 168),
                ),
                gridDelegate:
                    dated ??
                    (!widget.desktop
                        ? SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                          )
                        : _MasonryDelegate(
                            columns: columns,
                            ratios: [
                              for (final item in items) _galleryRatio(item),
                            ],
                          )),
                itemCount:
                    dated?.cells.length ?? items.length + articles.length,
                itemBuilder: (context, cellIndex) {
                  final cell = dated == null
                      ? cellIndex
                      : dated.cells[cellIndex];
                  if (cell is DateTime) return _buildGalleryDate(cell);
                  if (cell is! int) {
                    return Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(l10n.creationFilterArticles),
                    );
                  }
                  final index = cell;
                  if (index >= items.length) {
                    return _CreationArticleTile(
                      article: articles[index - items.length],
                      enabled: !_selecting && !_deleting,
                    );
                  }
                  final item = items[index];
                  final batch = media.batch(item.batchId);
                  final conversationId = batch?.conversationId;
                  final title = conversationId == null
                      ? null
                      : conversationTitle(conversationId);
                  return CreationArtworkTile(
                    key: ValueKey(item.id),
                    item: item,
                    galleryTile: true,
                    desktop: widget.desktop,
                    marked: picking
                        ? widget.selectedReferencePaths.contains(item.path)
                        : _selecting
                        ? _selected.contains(item.id)
                        : null,
                    allowMenu: !picking,
                    dragTarget: _reorderTarget == item.id,
                    onSelectStart: manageMobileWorks && !_deleting
                        ? (details) => _startRectangle(
                            index,
                            items,
                            details.globalPosition,
                          )
                        : null,
                    onSelectUpdate: manageMobileWorks && !_deleting
                        ? (details) {
                            if (_rectangleAnchor == null) return;
                            _updateRectangle(items, details.globalPosition);
                            _scrollAtDragEdge(items);
                          }
                        : null,
                    onSelectEnd: manageMobileWorks && !_deleting
                        ? (_) {
                            if (_rectangleAnchor != null) {
                              _finishGesture();
                            }
                          }
                        : null,
                    onReorderStart: manageMobileWorks && !_selecting
                        ? (details) => setState(() {
                            _reorderId = item.id;
                            _reorderPointer = _touchPositions.keys.firstOrNull;
                            _reorderAnchor = details.globalPosition;
                            _dragPosition = details.globalPosition;
                            _reorderTarget = item.id;
                          })
                        : null,
                    showSource: batch?.source == GenerationSource.chat,
                    sourceLabel: batch?.topicId == null
                        ? title != null && title.trim().isNotEmpty
                              ? l10n.creationChatSource(title)
                              : l10n.creationRecentChat
                        : media.topic(batch!.topicId!)?.title,
                    onMenu: (anchor) => showCreationArtworkMenu(
                      galleryContext,
                      item,
                      desktop: widget.desktop,
                      gallery: visibleItems,
                      onOpenTopic: widget.onOpenTopic,
                      anchor: anchor,
                    ),
                    onOpen: () {
                      if (pickReference != null) {
                        pickReference(item);
                        return;
                      }
                      if (_deleting || _suppressPreview) return;
                      if (_reorderId != null) {
                        if (_reorderPointer == null) _finishGesture();
                      } else if (_selecting) {
                        setState(() {
                          if (!_selected.add(item.id)) {
                            _selected.remove(item.id);
                          }
                        });
                      } else {
                        showCreationLightbox(
                          galleryContext,
                          item,
                          desktop: widget.desktop,
                          gallery: visibleItems,
                          onOpenTopic: widget.onOpenTopic,
                        );
                      }
                    },
                    onEdit: () => showCreationLightbox(
                      galleryContext,
                      item,
                      desktop: widget.desktop,
                      gallery: visibleItems,
                      onOpenTopic: widget.onOpenTopic,
                      startEditing: true,
                    ),
                  );
                },
              );
              final dragItem = _reorderId == null
                  ? null
                  : media.item(_reorderId!);
              final dragBox = _dragPosition == null
                  ? null
                  : _gridKey.currentContext?.findRenderObject();
              final point = dragBox is RenderBox
                  ? dragBox.globalToLocal(_dragPosition!)
                  : null;
              return !mobileRecords
                  ? grid
                  : Listener(
                      key: _gridKey,
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) =>
                          _gridPointer(event, media, items),
                      onPointerMove: (event) =>
                          _gridPointer(event, media, items),
                      onPointerUp: (event) => _gridPointer(event, media, items),
                      onPointerCancel: (event) =>
                          _gridPointer(event, media, items),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          grid,
                          if (dragItem != null && point != null)
                            Positioned(
                              left: point.dx - 33,
                              top: point.dy - 42,
                              width: 66,
                              height: 66,
                              child: IgnorePointer(
                                child: Opacity(
                                  opacity: .82,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: CreationMediaCover(
                                      dragItem,
                                      thumbnail: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
            },
          );

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !mobileRecords) dismissSelection();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!picking && widget.desktop)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 16, 0),
              child: LayoutBuilder(
                builder: (context, box) {
                  final heading = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onToggleRail case final toggle?)
                        IosIconButton(
                          icon: Lucide.panelLeft,
                          tooltip: l10n.creationTopics,
                          onTap: toggle,
                        ),
                      Flexible(child: title),
                    ],
                  );
                  if (box.maxWidth < 540) {
                    return Column(
                      children: [
                        SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: heading,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(flex: 2, child: search),
                            ],
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: SizedBox(width: 210, child: tabs),
                        ),
                      ],
                    );
                  }
                  return SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(child: heading),
                              const SizedBox(width: 12),
                              SizedBox(width: 195, child: tabs),
                            ],
                          ),
                        ),
                        ListenableBuilder(
                          listenable: _searchFocus,
                          child: search,
                          builder: (context, child) => AnimatedContainer(
                            duration: handoffDuration(context, 200),
                            curve: handoffCurve,
                            width: box.maxWidth < 670
                                ? 162
                                : _searchFocus.hasFocus
                                ? 280
                                : 220,
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            )
          else if (manageMobileWorks) ...[
            _buildWorksToolbar(l10n, media, items, selectedItems),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: mobileFilterInset,
              ),
              child: SizedBox(
                height: CreationMobileBar.rowHeight,
                child: Row(
                  children: [
                    for (final (filter, icon, label) in mobileFilters)
                      Expanded(
                        child: Center(child: mobileFilter(filter, icon, label)),
                      ),
                  ],
                ),
              ),
            ),
          ] else if (!picking)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  for (final (i, label) in labels.indexed)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Semantics(
                        selected: _filter.index == i,
                        button: true,
                        child: IosCardPress(
                          baseColor: _filter.index == i
                              ? colors.onSurface
                              : context.appColors.surfaceFill,
                          duration: handoffDuration(context, 160),
                          focusable: true,
                          borderRadius: BorderRadius.circular(16),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          onTap: () => setFilter(i),
                          child: SizedBox(
                            height: 32,
                            child: Row(
                              children: [
                                if (i == 3) ...[
                                  Icon(
                                    LucideIcons.star,
                                    size: 13,
                                    color: _filter.index == i
                                        ? colors.surface
                                        : colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: _filter.index == i
                                        ? colors.surface
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (includeArticles && articleAttachments != null)
                  FutureBuilder<List<ChatArticleAttachment>>(
                    future: articleAttachments,
                    builder: (context, snapshot) => galleryContent(
                      _matchingArticles(snapshot.data ?? const [], query),
                    ),
                  )
                else
                  galleryContent(const []),
                if (_selecting)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _buildSelectionActions(l10n, media, selectedItems),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

List<ChatArticleAttachment> _matchingArticles(
  List<ChatArticleAttachment> articles,
  String query,
) {
  final term = query.trim().toLowerCase();
  if (term.isEmpty) return articles;
  return [
    for (final article in articles)
      if (article.name.toLowerCase().contains(term) ||
          article.conversationTitle.toLowerCase().contains(term))
        article,
  ];
}

void _openArticle(ChatArticleAttachment article) =>
    ChatActionBus.instance.fireNavigation(
      OpenConversationMessage(article.conversationId, article.messageId),
    );

class _CreationArticleTile extends StatelessWidget {
  const _CreationArticleTile({required this.article, required this.enabled});

  final ChatArticleAttachment article;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IosCardPress(
      baseColor: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? () => _openArticle(article) : null,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.fileText400, size: 20, color: scheme.primary),
            const SizedBox(height: 4),
            Flexible(
              child: Text(
                article.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreationArticles extends StatefulWidget {
  const _CreationArticles({required this.articles, required this.query});

  final Future<List<ChatArticleAttachment>>? articles;
  final String query;

  @override
  State<_CreationArticles> createState() => _CreationArticlesState();
}

class _CreationArticlesState extends State<_CreationArticles> {
  ExtensionEntityStore? _store;
  Stream<List<SavedArticle>>? _savedArticles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = context.watch<ExtensionEntityStore?>();
    if (identical(store, _store)) return;
    _store = store;
    _savedArticles = store == null ? null : SavedArticleStore(store).watch();
  }

  void _read(SavedArticle article) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(article.title)),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: SelectionArea(
                    child: MarkdownWithCodeHighlight(text: article.markdown),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<List<SavedArticle>>(
      stream: _savedArticles,
      builder: (context, saved) => FutureBuilder<List<ChatArticleAttachment>>(
        future: widget.articles,
        builder: (context, attachments) {
          final term = widget.query.trim().toLowerCase();
          final articles = [
            for (final article in saved.data ?? const <SavedArticle>[])
              if (article.title.toLowerCase().contains(term) ||
                  article.markdown.toLowerCase().contains(term))
                article,
          ];
          final files = _matchingArticles(
            attachments.data ?? const [],
            widget.query,
          );
          if (articles.isEmpty && files.isEmpty) {
            if (saved.connectionState == ConnectionState.waiting ||
                attachments.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                saved.hasError || attachments.hasError
                    ? l10n.creationActionFailed
                    : l10n.creationGalleryNoResults,
                textAlign: TextAlign.center,
              ),
            );
          }
          return Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: articles.length + files.length,
              itemBuilder: (context, index) {
                if (index < articles.length) {
                  final article = articles[index];
                  return ListTile(
                    key: ValueKey(article.id),
                    leading: const Icon(LucideIcons.bookOpen),
                    title: Text(article.title, maxLines: 2),
                    onTap: () => _read(article),
                  );
                }
                final file = files[index - articles.length];
                return ListTile(
                  leading: const Icon(LucideIcons.fileText400),
                  title: Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    file.conversationTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _openArticle(file),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

double _galleryRatio(GenerationItemRow item) {
  final width = item.width;
  final height = item.height;
  return width != null && height != null && width > 0 && height > 0
      ? (width / height).clamp(.52, 2.4)
      : item.mode == MediaMode.video
      ? 16 / 9
      : 1;
}

class CreationArtworkTile extends StatefulWidget {
  const CreationArtworkTile({
    super.key,
    required this.item,
    required this.desktop,
    this.galleryTile = false,
    required this.onOpen,
    this.sourceLabel,
    this.draftTopicId,
    this.onMenu,
    this.onEdit,
    this.showSource = false,
    this.marked,
    this.dragTarget = false,
    this.allowMenu = true,
    this.onSelectStart,
    this.onSelectUpdate,
    this.onSelectEnd,
    this.onReorderStart,
  });

  final GenerationItemRow item;
  final bool desktop;
  final bool galleryTile;
  final VoidCallback onOpen;
  final String? sourceLabel, draftTopicId;
  final ValueChanged<Rect?>? onMenu;
  final VoidCallback? onEdit;
  final bool showSource;
  final bool? marked;
  final bool dragTarget;
  final bool allowMenu;
  final GestureLongPressStartCallback? onSelectStart;
  final GestureLongPressMoveUpdateCallback? onSelectUpdate;
  final GestureLongPressEndCallback? onSelectEnd;
  final GestureTapDownCallback? onReorderStart;

  @override
  State<CreationArtworkTile> createState() => _CreationArtworkTileState();
}

class _CreationArtworkTileState extends State<CreationArtworkTile> {
  bool _hovered = false, _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final showTools = widget.desktop && (_hovered || _focused);
    final l10n = AppLocalizations.of(context)!;
    final media = context.read<MediaCreationController>();
    void openMenu([Rect? anchor]) {
      if (widget.onMenu case final callback?) {
        callback(anchor);
      } else {
        showCreationArtworkMenu(
          context,
          item,
          desktop: widget.desktop,
          draftTopicId: widget.draftTopicId,
          anchor: anchor,
        );
      }
    }

    return Focus(
      skipTraversal: !widget.desktop,
      onFocusChange: (value) => setState(() => _focused = value),
      onKeyEvent: (node, event) {
        if (!node.hasPrimaryFocus ||
            event is! KeyDownEvent ||
            (event.logicalKey != LogicalKeyboardKey.enter &&
                event.logicalKey != LogicalKeyboardKey.space)) {
          return KeyEventResult.ignored;
        }
        widget.onOpen();
        return KeyEventResult.handled;
      },
      child: MouseRegion(
        onEnter: widget.desktop ? (_) => setState(() => _hovered = true) : null,
        onExit: widget.desktop ? (_) => setState(() => _hovered = false) : null,
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onOpen,
          onDoubleTapDown: widget.onReorderStart,
          onSecondaryTapDown: widget.desktop
              ? (details) => openMenu(details.globalPosition & Size.zero)
              : null,
          onLongPressStart:
              widget.onSelectStart ??
              (widget.allowMenu && !widget.desktop
                  ? (details) => openMenu(details.globalPosition & Size.zero)
                  : null),
          onLongPressMoveUpdate: widget.onSelectUpdate,
          onLongPressEnd: widget.onSelectEnd,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              widget.galleryTile
                  ? widget.desktop
                        ? 12
                        : 8
                  : 16,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CreationMediaCover(item, thumbnail: widget.galleryTile),
                if (widget.marked == true || widget.dragTarget)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 3,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                if (widget.marked case final selected?)
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: Icon(
                      selected
                          ? LucideIcons.circleCheck400
                          : LucideIcons.circle400,
                      size: 20,
                      color: Colors.white,
                      shadows: const [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                  ),
                if (widget.desktop)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: CreationHoverActions(
                      visible: showTools,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0x5c000000)],
                          ),
                        ),
                        padding: const EdgeInsets.fromLTRB(5, 38, 5, 5),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final size = width < 150 ? 26.0 : 30.0;
                            Widget button(
                              IconData icon,
                              String label,
                              VoidCallback tap, {
                              bool showLabel = false,
                            }) => DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .18),
                                borderRadius: BorderRadius.circular(size / 2),
                              ),
                              child: IosIconButton(
                                builder: (color) => Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(icon, color: color, size: 14),
                                    if (showLabel) ...[
                                      const SizedBox(width: 4),
                                      Text(
                                        label,
                                        style: TextStyle(
                                          color: color,
                                          fontSize: 12.5,
                                          fontWeight: AppFontWeights.semibold,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                color: Colors.white,
                                borderRadius: size / 2,
                                minSize: size,
                                tooltip: showLabel ? null : label,
                                padding: EdgeInsets.symmetric(
                                  horizontal: showLabel ? 9 : 4,
                                  vertical: 4,
                                ),
                                onTap: tap,
                              ),
                            );
                            final edit = media.editingModel(item) != null;
                            return FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: math.max(width, 120),
                                child: Row(
                                  spacing: 3,
                                  children: [
                                    if (edit)
                                      button(
                                        Lucide.Pencil,
                                        l10n.creationEditImage,
                                        widget.onEdit ??
                                            () => showCreationLightbox(
                                              context,
                                              item,
                                              desktop: true,
                                              draftTopicId: widget.draftTopicId,
                                              startEditing: true,
                                            ),
                                        showLabel: width >= 220,
                                      ),
                                    Expanded(
                                      child: Text(
                                        widget.sourceLabel ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    button(
                                      AppBrand.isVio
                                          ? LucideIcons.heart400
                                          : item.favorite
                                          ? LucideIcons.starOff
                                          : LucideIcons.star,
                                      item.favorite
                                          ? l10n.creationUnfavorite
                                          : l10n.creationFavorite,
                                      () => toggleCreationArtworkFavorite(
                                        context,
                                        media,
                                        item,
                                      ),
                                    ),
                                    if (item.mode == MediaMode.image)
                                      button(
                                        LucideIcons.imagePlus,
                                        l10n.creationUseReference,
                                        () => addCreationReferences(
                                          context,
                                          media,
                                          widget.draftTopicId,
                                          [item.path],
                                        ),
                                      ),
                                    Builder(
                                      builder: (anchor) => button(
                                        Lucide.Ellipsis,
                                        l10n.chatMessageWidgetMoreTooltip,
                                        () {
                                          final box =
                                              anchor.findRenderObject()!
                                                  as RenderBox;
                                          openMenu(
                                            Rect.fromPoints(
                                              box.localToGlobal(Offset.zero),
                                              box.localToGlobal(
                                                box.size.bottomRight(
                                                  Offset.zero,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                if (widget.showSource && widget.sourceLabel != null)
                  PositionedDirectional(
                    start: 6,
                    end: 6,
                    bottom: 6,
                    child: CreationHoverActions(
                      visible: !showTools,
                      child: Text(
                        widget.sourceLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                        ),
                      ),
                    ),
                  ),
                if (item.favorite)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: CreationHoverActions(
                      visible: !showTools,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(
                            AppBrand.isVio
                                ? LucideIcons.heart400
                                : LucideIcons.star,
                            color: Color(0xffffd86b),
                            size: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

DateTime _artworkDay(GenerationItemRow item) =>
    DateUtils.dateOnly(item.createdAt.toLocal());

class _DatedGalleryGrid extends SliverGridDelegateWithFixedCrossAxisCount {
  _DatedGalleryGrid({
    required super.crossAxisCount,
    required List<GenerationItemRow> items,
    required int articleCount,
    required bool oldestFirst,
  }) : super(mainAxisSpacing: 6, crossAxisSpacing: 6) {
    final byDay = <DateTime, List<int>>{};
    for (var index = 0; index < items.length; index++) {
      (byDay[_artworkDay(items[index])] ??= []).add(index);
    }
    dates = byDay.keys.toList()..sort();
    for (final date in oldestFirst ? dates : dates.reversed) {
      _dateHeaders[date] = cells.length;
      _addHeader(date);
      final items = byDay[date]!;
      _addTiles(oldestFirst ? items.reversed : items);
    }
    if (articleCount > 0) {
      _addHeader(null);
      _addTiles([
        for (var index = 0; index < articleCount; index++) items.length + index,
      ]);
    }
  }

  static const headerHeight = 40.0;
  final cells = <Object?>[];
  late final List<DateTime> dates;
  final _dateHeaders = <DateTime, int>{};
  final _cellSlots = <int>[];
  final _slots = <int?>[];
  final _itemSlots = <int, int>{};
  _GalleryGridLayout? _layout;

  void _addHeader(DateTime? date) {
    cells.add(date);
    _cellSlots.add(_slots.length);
  }

  void _addTiles(Iterable<int> items) {
    for (final item in items) {
      cells.add(item);
      _itemSlots[item] = _slots.length;
      _cellSlots.add(_slots.length);
      _slots.add(item);
    }
    // The next group starts on a fresh row. Drag selection still uses columns.
    final padding =
        (crossAxisCount - _slots.length % crossAxisCount) % crossAxisCount;
    _slots.addAll(List.filled(padding, null));
  }

  int slotFor(int itemIndex) => _itemSlots[itemIndex]!;
  int? itemAt(int slot) => _slots.elementAtOrNull(slot);

  int slotAt(double offset, int column) {
    final index = _layout?.getMaxChildIndexForScrollOffset(offset) ?? 0;
    return (_cellSlots[index] ~/ crossAxisCount) * crossAxisCount + column;
  }

  double? offsetForDate(DateTime date) {
    final index = _dateHeaders[date];
    return index == null
        ? null
        : _layout?.getGeometryForChildIndex(index).scrollOffset;
  }

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final grid = super.getLayout(constraints) as SliverGridRegularTileLayout;
    final positions = <SliverGridGeometry>[];
    final bottoms = <double>[];
    var top = 0.0;
    var column = 0;
    for (final cell in cells) {
      if (cell is int) {
        final tile = grid.getGeometryForChildIndex(column);
        positions.add(
          SliverGridGeometry(
            scrollOffset: top,
            crossAxisOffset: tile.crossAxisOffset,
            mainAxisExtent: tile.mainAxisExtent,
            crossAxisExtent: tile.crossAxisExtent,
          ),
        );
        bottoms.add(top + tile.mainAxisExtent);
        column++;
        if (column == crossAxisCount) {
          column = 0;
          top += grid.mainAxisStride;
        }
      } else {
        if (column != 0) top += grid.mainAxisStride;
        column = 0;
        positions.add(
          SliverGridGeometry(
            scrollOffset: top,
            crossAxisOffset: 0,
            mainAxisExtent: headerHeight,
            crossAxisExtent: constraints.crossAxisExtent,
          ),
        );
        top += headerHeight;
        bottoms.add(top);
      }
    }
    return _layout = _GalleryGridLayout(positions, bottoms);
  }

  @override
  bool shouldRelayout(_DatedGalleryGrid oldDelegate) {
    final changed =
        super.shouldRelayout(oldDelegate) ||
        !listEquals(cells, oldDelegate.cells);
    if (!changed) _layout = oldDelegate._layout;
    return changed;
  }
}

class _MasonryDelegate extends SliverGridDelegate {
  _MasonryDelegate({required this.columns, required this.ratios});

  final int columns;
  final List<double> ratios;
  double? _width;
  bool? _reverse;
  _GalleryGridLayout? _cached;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final reverse = axisDirectionIsReversed(constraints.crossAxisDirection);
    if (_width == width && _reverse == reverse && _cached != null) {
      return _cached!;
    }
    const gap = 10.0;
    final tileWidth = math.max(1.0, (width - gap * (columns - 1)) / columns);
    final heights = List.filled(columns, 0.0);
    final positions = <SliverGridGeometry>[];
    final bottoms = <double>[];
    for (final ratio in ratios) {
      var column = 0;
      for (var index = 1; index < columns; index++) {
        if (heights[index] < heights[column]) column = index;
      }
      final left =
          (reverse ? columns - 1 - column : column) * (tileWidth + gap);
      final top = heights[column];
      final height = tileWidth / ratio;
      positions.add(
        SliverGridGeometry(
          scrollOffset: top,
          crossAxisOffset: left,
          mainAxisExtent: height,
          crossAxisExtent: tileWidth,
        ),
      );
      bottoms.add(math.max(top + height, bottoms.lastOrNull ?? 0));
      heights[column] += height + gap;
    }
    _width = width;
    _reverse = reverse;
    return _cached = _GalleryGridLayout(positions, bottoms);
  }

  @override
  bool shouldRelayout(_MasonryDelegate oldDelegate) =>
      columns != oldDelegate.columns || !listEquals(ratios, oldDelegate.ratios);
}

class _GalleryGridLayout extends SliverGridLayout {
  const _GalleryGridLayout(this.positions, this.bottoms);

  final List<SliverGridGeometry> positions;
  final List<double> bottoms;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) => _firstIndex(
    (index) => bottoms[index] >= scrollOffset,
  ).clamp(0, math.max(0, positions.length - 1));

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) => math.max(
    0,
    _firstIndex((index) => positions[index].scrollOffset > scrollOffset) - 1,
  );

  int _firstIndex(bool Function(int) predicate) {
    var low = 0;
    var high = positions.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (predicate(middle)) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return low;
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) => positions[index];

  @override
  double computeMaxScrollOffset(int childCount) =>
      childCount == 0 ? 0 : bottoms[childCount - 1];
}
