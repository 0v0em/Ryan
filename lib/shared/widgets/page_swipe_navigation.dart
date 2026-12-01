import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

Type _typeOf<T>() => T;

/// Keeps forward entries for ordinary screens. Result-returning pickers and
/// dialogs belong to their original callers and are never reopened.
class PageSwipeHistory extends NavigatorObserver {
  final _forward = <({WidgetBuilder builder, RouteSettings settings})>[];
  Route<dynamic>? _reopening;
  Route<dynamic>? _top;

  bool get canGoForward => _forward.isNotEmpty && _top is PageRoute;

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
    final insets = MediaQuery.systemGestureInsetsOf(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        const addedEdge = 32.0;
        final backEdge = insets.left + addedEdge;
        final forwardEdge = bounds.maxWidth - insets.right - addedEdge;
        var distance = 0.0;
        var back = false;
        return RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: {
            _PageEdgeDrag: GestureRecognizerFactoryWithHandlers<_PageEdgeDrag>(
              _PageEdgeDrag.new,
              (recognizer) => recognizer
                ..allowStart = (x) {
                  return x <= backEdge ||
                      (x >= forwardEdge && canForward?.call() == true);
                }
                ..dragStartBehavior = DragStartBehavior.down
                ..onStart = (details) {
                  back = details.localPosition.dx <= backEdge;
                  distance = 0;
                }
                ..onUpdate = (details) {
                  distance += details.primaryDelta ?? 0;
                }
                ..onEnd = (details) {
                  final direction = back ? 1 : -1;
                  final travel = direction * distance;
                  final speed = direction * (details.primaryVelocity ?? 0);
                  if (travel < 58 && (travel < 28 || speed < 480)) return;
                  if (back) {
                    onBack();
                  } else {
                    onForward?.call();
                  }
                },
            ),
          },
          child: child,
        );
      },
    );
  }
}

class _PageEdgeDrag extends HorizontalDragGestureRecognizer {
  bool Function(double x)? allowStart;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      allowStart?.call(event.localPosition.dx) == true &&
      super.isPointerAllowed(event);
}
