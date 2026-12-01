import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

Type _typeOf<T>() => T;

abstract final class PageSwipePolicy {
  static double edgeWidth(
    BuildContext context,
    double width, {
    bool right = false,
  }) {
    final insets = MediaQuery.systemGestureInsetsOf(context);
    return (right ? insets.right : insets.left) +
        (width * .30).clamp(0.0, 120.0);
  }

  static bool commits(double travel, double speed) =>
      travel >= 52 || (travel >= 24 && speed >= 450);
}

/// Keeps forward entries for ordinary screens. Result-returning pickers and
/// dialogs belong to their original callers and are never reopened.
class PageSwipeHistory extends NavigatorObserver {
  PageSwipeHistory({this.allowForwardFromRoot = true});

  final bool allowForwardFromRoot;
  final _forward = <({WidgetBuilder builder, RouteSettings settings})>[];
  Route<dynamic>? _reopening;
  Route<dynamic>? _top;

  bool get canGoForward {
    final top = _top;
    return _forward.isNotEmpty &&
        top is PageRoute &&
        (allowForwardFromRoot || !top.isFirst);
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _top = topRoute;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route == _reopening) {
      _reopening = null;
    } else if (route is PageRoute) {
      _forward.clear();
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute || oldRoute is PageRoute) _forward.clear();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _forward.clear();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is MaterialPageRoute<dynamic> &&
        previousRoute is PageRoute &&
        (route.runtimeType == _typeOf<MaterialPageRoute<void>>() ||
            route.runtimeType == _typeOf<MaterialPageRoute<dynamic>>())) {
      _forward.add((builder: route.builder, settings: route.settings));
      if (_forward.length > 12) _forward.removeAt(0);
    }
  }

  void goForward() {
    final nav = navigator;
    if (nav == null || !canGoForward) return;
    final entry = _forward.removeLast();
    final route = MaterialPageRoute<void>(
      builder: entry.builder,
      settings: entry.settings,
    );
    _reopening = route;
    unawaited(nav.push(route));
  }
}

class PageSwipeNavigation extends StatelessWidget {
  const PageSwipeNavigation({
    super.key,
    required this.history,
    required this.child,
  });

  final PageSwipeHistory history;
  final Widget child;

  @override
  Widget build(BuildContext context) => PageSwipeRegion(
    onBack: () {
      final navigator = history.navigator;
      if (navigator != null) unawaited(navigator.maybePop());
    },
    canForward: () => history.canGoForward,
    onForward: history.goForward,
    child: child,
  );
}

class PageSwipeRegion extends StatelessWidget {
  const PageSwipeRegion({
    super.key,
    required this.onBack,
    required this.child,
    this.canForward,
    this.onForward,
  });

  final VoidCallback onBack;
  final bool Function()? canForward;
  final VoidCallback? onForward;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final backEdge = PageSwipePolicy.edgeWidth(context, width);
    final forwardEdge =
        width - PageSwipePolicy.edgeWidth(context, width, right: true);
    var distance = 0.0;
    var back = false;
    return PageSwipeGesture(
      canStart: (x) =>
          x <= backEdge || (x >= forwardEdge && canForward?.call() == true),
      onStart: (details) {
        back = details.localPosition.dx <= backEdge;
        distance = 0;
      },
      onUpdate: (details) => distance += details.primaryDelta ?? 0,
      onEnd: (details) {
        final direction = back ? 1 : -1;
        if (!PageSwipePolicy.commits(
          direction * distance,
          direction * (details.primaryVelocity ?? 0),
        )) {
          return;
        }
        if (back) {
          onBack();
        } else {
          onForward?.call();
        }
      },
      child: child,
    );
  }
}

/// Lets a page claim its navigation edge before entering the gesture arena.
class PageSwipeGesture extends StatefulWidget {
  const PageSwipeGesture({
    super.key,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.child,
    this.onCancel,
    this.canStart,
    this.supportedDevices,
    this.dragStartBehavior = DragStartBehavior.down,
  });

  final GestureDragStartCallback onStart;
  final GestureDragUpdateCallback onUpdate;
  final GestureDragEndCallback onEnd;
  final GestureDragCancelCallback? onCancel;
  final bool Function(double x)? canStart;
  final Set<PointerDeviceKind>? supportedDevices;
  final DragStartBehavior dragStartBehavior;
  final Widget child;

  @override
  State<PageSwipeGesture> createState() => _PageSwipeGestureState();
}

class _PageSwipeGestureState extends State<PageSwipeGesture> {
  PageSwipeGesture? _active;

  void _cancel() {
    final active = _active;
    _active = null;
    active?.onCancel?.call();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerCancel: (_) => _cancel(),
    child: RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _PageEdgeDrag: GestureRecognizerFactoryWithHandlers<_PageEdgeDrag>(
          _PageEdgeDrag.new,
          (recognizer) {
            recognizer.allowStart = widget.canStart;
            recognizer.supportedDevices = widget.supportedDevices;
            recognizer.dragStartBehavior = widget.dragStartBehavior;
            recognizer.onStart = (details) {
              _active = widget;
              widget.onStart(details);
            };
            recognizer.onUpdate = (details) => _active?.onUpdate(details);
            recognizer.onEnd = (details) {
              final active = _active;
              _active = null;
              active?.onEnd(details);
            };
            recognizer.onCancel = _cancel;
          },
        ),
      },
      child: widget.child,
    ),
  );
}

class _PageEdgeDrag extends HorizontalDragGestureRecognizer {
  bool Function(double x)? allowStart;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (allowStart?.call(event.localPosition.dx) ?? true) &&
      super.isPointerAllowed(event);
}
