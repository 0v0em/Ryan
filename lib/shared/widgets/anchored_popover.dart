import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart' show CodeEditorTapRegion;

import '../../theme/app_semantic_colors.dart';
import 'ios_tactile.dart';

/// A local menu that leaves the current route and editor focus in place.
class AnchoredPopover extends StatefulWidget {
  const AnchoredPopover({
    super.key,
    required this.width,
    required this.anchorBuilder,
    required this.panelBuilder,
  });

  final double width;
  final Widget Function(BuildContext context, VoidCallback toggle)
  anchorBuilder;
  final Widget Function(BuildContext context, VoidCallback close) panelBuilder;

  @override
  State<AnchoredPopover> createState() => _AnchoredPopoverState();
}

class _AnchoredPopoverState extends State<AnchoredPopover> {
  final _menu = MenuController();
  LocalHistoryEntry? _history;

  void _toggle() => _menu.isOpen ? _menu.close() : _menu.open();

  void _addHistory() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        _history = null;
        _menu.close();
      },
    );
    _history = entry;
    route.addLocalHistoryEntry(entry);
  }

  void _removeHistory() {
    final entry = _history;
    _history = null;
    entry?.remove();
  }

  @override
  void dispose() {
    _removeHistory();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawMenuAnchor(
      controller: _menu,
      consumeOutsideTaps: true,
      onOpen: _addHistory,
      onClose: _removeHistory,
      builder: (context, _, _) => CodeEditorTapRegion(
        child: TextFieldTapRegion(
          child: widget.anchorBuilder(context, _toggle),
        ),
      ),
      overlayBuilder: (context, info) => AnchoredPopoverPosition(
        anchor: info.anchorRect,
        overlaySize: info.overlaySize,
        width: widget.width,
        child: TapRegion(
          groupId: info.tapRegionGroupId,
          onTapOutside: (_) => _menu.close(),
          child: CodeEditorTapRegion(
            child: TextFieldTapRegion(
              child: _PopoverSurface(
                child: widget.panelBuilder(context, _menu.close),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a contextual menu for callers that already have a pointer location.
class PositionedPopoverSettings extends RouteSettings {
  const PositionedPopoverSettings();
}

Future<T?> showPositionedPopover<T>(
  BuildContext context, {
  required Offset globalPosition,
  required double width,
  required WidgetBuilder builder,
}) {
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = overlay.globalToLocal(globalPosition);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: false,
    requestFocus: false,
    routeSettings: const PositionedPopoverSettings(),
    barrierDismissible: true,
    barrierColor: Colors.transparent,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => LayoutBuilder(
      builder: (context, constraints) => AnchoredPopoverPosition(
        anchor: anchor & Size.zero,
        overlaySize: constraints.biggest,
        width: width,
        child: themes.wrap(_PopoverSurface(child: Builder(builder: builder))),
      ),
    ),
  );
}

class AnchoredPopoverPosition extends StatelessWidget {
  const AnchoredPopoverPosition({
    super.key,
    required this.anchor,
    required this.overlaySize,
    required this.width,
    required this.child,
    this.preferAbove = false,
  });

  final Rect anchor;
  final Size overlaySize;
  final double width;
  final Widget child;
  final bool preferAbove;

  @override
  Widget build(BuildContext context) {
    // A Scaffold can remove the keyboard inset from its child MediaQuery.
    final media = MediaQueryData.fromView(View.of(context));
    const gutter = 8.0;
    final bounds = Rect.fromLTRB(
      media.viewPadding.left + gutter,
      media.viewPadding.top + gutter,
      overlaySize.width - media.viewPadding.right - gutter,
      overlaySize.height -
          math.max(media.viewPadding.bottom, media.viewInsets.bottom) -
          gutter,
    );
    return CustomSingleChildLayout(
      delegate: _PopoverLayout(
        anchor: anchor,
        bounds: bounds,
        width: width,
        preferAbove: preferAbove,
        direction: Directionality.of(context),
      ),
      child: child,
    );
  }
}

class _PopoverSurface extends StatelessWidget {
  const _PopoverSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.overlaySurface,
    borderRadius: BorderRadius.circular(18),
    elevation: 8,
    clipBehavior: Clip.antiAlias,
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(6),
      child: child,
    ),
  );
}

class _PopoverLayout extends SingleChildLayoutDelegate {
  const _PopoverLayout({
    required this.anchor,
    required this.bounds,
    required this.width,
    required this.direction,
    required this.preferAbove,
  });

  final Rect anchor;
  final Rect bounds;
  final double width;
  final TextDirection direction;
  final bool preferAbove;

  static const _gap = 6.0;
  double get _above => math.max(0, anchor.top - bounds.top - _gap);
  double get _below => math.max(0, bounds.bottom - anchor.bottom - _gap);
  bool get _stayAbove => preferAbove && _above > 0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final panelWidth = math.min(width, math.max(0.0, bounds.width));
    return BoxConstraints(
      minWidth: panelWidth,
      maxWidth: panelWidth,
      maxHeight: math.min(
        math.max(0, bounds.height),
        _stayAbove ? _above : math.max(_above, _below),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final x = direction == TextDirection.ltr
        ? anchor.left
        : anchor.right - childSize.width;
    final above = _stayAbove || childSize.height <= _above || _above >= _below;
    final y = above
        ? anchor.top - _gap - childSize.height
        : anchor.bottom + _gap;
    return Offset(
      x.clamp(
        bounds.left,
        math.max(bounds.left, bounds.right - childSize.width),
      ),
      y.clamp(
        bounds.top,
        math.max(bounds.top, bounds.bottom - childSize.height),
      ),
    );
  }

  @override
  bool shouldRelayout(_PopoverLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      bounds != oldDelegate.bounds ||
      width != oldDelegate.width ||
      preferAbove != oldDelegate.preferAbove ||
      direction != oldDelegate.direction;
}

class AnchoredPopoverAction extends StatelessWidget {
  const AnchoredPopoverAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.subtitle,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final String? subtitle;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = destructive ? colors.error : colors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: IosCardPress(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        baseColor: selected ? colors.secondaryContainer : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            children: [
              Icon(icon, size: 20, color: foreground),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(color: foreground)),
                    if (subtitle case final text?)
                      Text(
                        text,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check, size: 17, color: colors.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
