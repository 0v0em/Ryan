import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerDeviceKind;
import 'package:flutter/material.dart';

import 'page_swipe_navigation.dart';

/// Drawer placement side.
enum DrawerSide { left, right }

/// Controller to programmatically control the drawer.
class InteractiveDrawerController extends ChangeNotifier {
  InteractiveDrawerController({double initialValue = 0.0})
    : _valueOffline = initialValue.clamp(0.0, 1.0);

  AnimationController? _controller;
  double _drawerWidth = 0;
  DrawerOpenDrag? _openDrag;
  double _valueOffline;

  /// Current progress in [0.0, 1.0].
  double get value => _controller?.value ?? _valueOffline;
  bool get isOpen => value >= 1.0 - 1e-6;
  bool get isClosed => value <= 1e-6;

  void _attach(AnimationController c) {
    final previous = _controller;
    if (previous != null) _detach(previous);
    _controller = c;
    if (c.value != _valueOffline) c.value = _valueOffline;
    c.addListener(notifyListeners);
  }

  void _detach(AnimationController owner) {
    // A replacement can mount before the old drawer is disposed. Only the
    // currently attached owner may clear the connection or its saved progress.
    owner.removeListener(notifyListeners);
    if (!identical(_controller, owner)) return;
    _valueOffline = owner.value;
    _controller = null;
    _openDrag = null;
  }

  AnimationController _requireAttached() {
    final c = _controller;
    if (c == null) {
      throw FlutterError(
        'InteractiveDrawerController is not attached to any InteractiveDrawer.\n'
        'Pass this controller to InteractiveDrawer(controller: ...) first.',
      );
    }
    return c;
  }

  /// Open with fling-like motion (positive velocity).
  Future<void> open({double velocity = 2.0}) async {
    _requireAttached().fling(velocity: velocity.abs());
  }

  /// Close with fling-like motion (negative velocity).
  Future<void> close({double velocity = -2.0}) async {
    _requireAttached().fling(velocity: -velocity.abs());
  }

  /// Toggle open/close with fling-like motion.
  Future<void> toggle({double velocity = 2.0}) async {
    if (isOpen) {
      await close(velocity: velocity);
    } else {
      await open(velocity: velocity);
    }
  }

  /// Animate to a specific progress.
  Future<void> animateTo(
    double target, {
    Duration duration = const Duration(milliseconds: 250),
    Curve curve = Curves.easeOutCubic,
  }) async {
    assert(target >= 0.0 && target <= 1.0);
    await _requireAttached().animateTo(
      target,
      duration: duration,
      curve: curve,
    );
  }

  /// Jump to a specific progress without animation.
  void jumpTo(double target) {
    assert(target >= 0.0 && target <= 1.0);
    if (_controller != null) {
      _controller!.value = target;
    } else {
      _valueOffline = target;
      notifyListeners();
    }
  }

  bool get _canBeginOpenDrag =>
      isClosed && _controller != null && _drawerWidth > 0 && _openDrag == null;

  /// Lets content participate in opening the drawer with the same swipe policy.
  DrawerOpenDrag? beginOpenDrag() => _canBeginOpenDrag
      ? _openDrag = DrawerOpenDrag._(this, _drawerWidth)
      : null;

  /// When this returns true, a system back is consumed by drawer content
  /// (e.g. leaving sidebar multi-select) and the drawer stays open.
  ///
  /// Flutter 3.44 invokes [PopScope.onPopInvokedWithResult] on every
  /// [PopEntry]; without this, an inner [PopScope] cannot stop this
  /// controller from also closing the drawer.
  bool Function()? handleBack;
}

class DrawerOpenDrag {
  DrawerOpenDrag._(this._drawer, this._width);

  final InteractiveDrawerController _drawer;
  final double _width;
  double _travel = 0;

  void update(double travel) {
    if (_drawer._openDrag != this) return;
    _travel = travel;
    _drawer.jumpTo((travel / _width).clamp(0, 1));
  }

  void settle(double speed, {VoidCallback? onOpen}) {
    if (_drawer._openDrag != this) return;
    if (!PageSwipePolicy.commits(_travel, speed)) {
      cancel();
      return;
    }
    _drawer._openDrag = null;
    if (onOpen != null) {
      onOpen();
    } else {
      unawaited(_drawer.open());
    }
  }

  void cancel() {
    if (_drawer._openDrag != this) return;
    _drawer._openDrag = null;
    if (!_drawer.isClosed) unawaited(_drawer.close());
  }
}

/// Interactive drawer where:
/// - child is full-screen draggable with in-child scrim
/// - drawer slides in/out following the progress and is also draggable
class InteractiveDrawer extends StatefulWidget {
  const InteractiveDrawer({
    super.key,
    required this.child,
    required this.drawer,
    this.controller,
    this.side = DrawerSide.left,
    this.drawerWidth,
    this.duration = const Duration(milliseconds: 250),
    this.curve = Curves.easeOutCubic,
    this.scrimColor,
    this.maxScrimOpacity = 0.5,
    this.barrierDismissible = true,
    this.elevation = 0.0,
    this.semanticLabel,
    this.enableDrawerTapToClose = false,
    this.tabletMode = false,
    this.overlaysContent = false,
    this.onScrimTap,
    this.onClosedSwipeRight,
    this.edgeSwipeOnly = false,
  });

  /// The main content; it will translate horizontally with the drawer progress.
  final Widget child;

  /// The drawer content with a fixed width.
  final Widget drawer;

  /// External controller. If null, an internal one is created.
  final InteractiveDrawerController? controller;

  /// Left or right side.
  final DrawerSide side;

  /// Drawer width. Default: min(360, screenWidth * 0.86).
  final double? drawerWidth;

  /// Default duration for programmatic animations (not for drag).
  final Duration duration;

  /// Default curve for programmatic animations (drag is always linear).
  final Curve curve;

  /// Scrim base color (applied INSIDE the child only).
  final Color? scrimColor;

  /// Maximum scrim opacity (0 ~ 1).
  final double maxScrimOpacity;

  /// Tap on scrim to close.
  final bool barrierDismissible;

  /// Whether tapping blank area inside the drawer closes it.
  final bool enableDrawerTapToClose;

  /// Tablet mode: persistent sidebar with slide+fade.
  final bool tabletMode;

  /// Keep the main content in place and progressively blur it under the drawer.
  final bool overlaysContent;

  /// Material elevation for the drawer.
  final double elevation;

  /// A11y label.
  final String? semanticLabel;

  /// Optional callback fired when the user taps the right-side scrim
  /// to dismiss the drawer (only when [barrierDismissible] and drawer is open).
  final VoidCallback? onScrimTap;

  /// Handles a right swipe over the content while the drawer is closed.
  /// When set, horizontal gestures on closed content leave the drawer in place.
  final VoidCallback? onClosedSwipeRight;

  /// Open the closed drawer only when a drag starts along the screen edge.
  final bool edgeSwipeOnly;

  @override
  State<InteractiveDrawer> createState() => _InteractiveDrawerState();

  /// Controller of the enclosing [InteractiveDrawer], if any.
  static InteractiveDrawerController? maybeControllerOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_InteractiveDrawerScope>()
        ?.controller;
  }

  /// Extends the drawer gesture over a single piece of content, in either
  /// horizontal direction. Nested controls can still claim their own gestures.
  static Widget openSwipeRegion(
    BuildContext context,
    Widget child, {
    Set<PointerDeviceKind>? supportedDevices,
  }) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_InteractiveDrawerScope>();
    if (scope == null || !scope.allowContentOpenSwipe) return child;
    final drawer = scope.controller;
    DrawerOpenDrag? drag;
    var travel = 0.0;
    var direction = 0.0;
    return PageSwipeGesture(
      supportedDevices: supportedDevices,
      canStart: (_) => drawer._canBeginOpenDrag,
      onStart: (_) {
        drag = drawer.beginOpenDrag();
        travel = 0;
        direction = 0;
      },
      onUpdate: (details) {
        final delta = details.primaryDelta ?? 0;
        if (direction == 0) direction = delta.sign;
        travel += direction * delta;
        drag?.update(travel);
      },
      onEnd: (details) =>
          drag?.settle(direction * (details.primaryVelocity ?? 0)),
      onCancel: () => drag?.cancel(),
      child: child,
    );
  }
}

class _InteractiveDrawerScope extends InheritedWidget {
  const _InteractiveDrawerScope({
    required this.controller,
    required this.allowContentOpenSwipe,
    required super.child,
  });

  final InteractiveDrawerController controller;
  final bool allowContentOpenSwipe;

  @override
  bool updateShouldNotify(_InteractiveDrawerScope oldWidget) {
    return controller != oldWidget.controller ||
        allowContentOpenSwipe != oldWidget.allowContentOpenSwipe;
  }
}

class _InteractiveDrawerState extends State<InteractiveDrawer>
    with SingleTickerProviderStateMixin {
  static const double _kMinFlingVelocityPxPerSec = 365.0;

  late final AnimationController _anim;
  late InteractiveDrawerController _controllerProxy;
  double _drawerWidth = 0.0;
  double _closedSwipeDistance = 0;
  bool _opening = false;
  double _dragDistance = 0;

  bool get _isLeft => widget.side == DrawerSide.left;
  double get _overlayProgress => Curves.easeInOutSine.transform(_anim.value);

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      value: widget.controller?.value ?? 0.0,
      duration: widget.duration,
    );
    _controllerProxy = widget.controller ?? InteractiveDrawerController();
    _controllerProxy._attach(_anim);
  }

  @override
  void didUpdateWidget(covariant InteractiveDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controllerProxy._detach(_anim);
      if (oldWidget.controller == null) _controllerProxy.dispose();
      _controllerProxy = widget.controller ?? InteractiveDrawerController();
      _controllerProxy._attach(_anim);
    }
    if (oldWidget.duration != widget.duration) {
      _anim.duration = widget.duration;
    }
  }

  @override
  void dispose() {
    _controllerProxy._detach(_anim);
    if (widget.controller == null) _controllerProxy.dispose();
    _anim.dispose();
    super.dispose();
  }

  // -------- Shared drag handlers (used by both child and drawer) --------

  void _onDragStart(DragStartDetails details) {
    _anim.stop();
    _opening = _anim.value < .5;
    _dragDistance = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_drawerWidth <= 0) return;
    final double deltaPx = details.primaryDelta ?? 0.0;
    final signedDistance = _isLeft ? deltaPx : -deltaPx;
    _dragDistance += signedDistance;
    final signedDelta = signedDistance / _drawerWidth;
    _anim.value = (_anim.value + signedDelta).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_drawerWidth <= 0) return;
    final double vxPx = details.velocity.pixelsPerSecond.dx;
    final signedVxPx = _isLeft ? vxPx : -vxPx;
    if (widget.edgeSwipeOnly) {
      final direction = _opening ? 1 : -1;
      final commit = PageSwipePolicy.commits(
        direction * _dragDistance,
        direction * signedVxPx,
      );
      if (_opening == commit) {
        _controllerProxy.open();
      } else {
        _controllerProxy.close();
      }
      return;
    }

    // Velocity-based fling if fast enough.
    if (signedVxPx.abs() >= _kMinFlingVelocityPxPerSec) {
      final double visualVelocity = (signedVxPx / _drawerWidth).clamp(
        -2.0,
        2.0,
      ); // progress/sec
      _anim.fling(velocity: visualVelocity);
      return;
    }

    // Otherwise settle to the nearest state.
    if (_anim.value >= 0.5) {
      _controllerProxy.open();
    } else {
      _controllerProxy.close();
    }
  }

  void _cancelDrag() {
    if (_opening) {
      _controllerProxy.close();
    } else {
      _controllerProxy.open();
    }
  }

  /// Draggable child with an in-child scrim (does not cover the drawer).
  Widget _buildDraggableChild() {
    if (widget.tabletMode) {
      // In tablet mode the child is static (no translation, no scrim).
      return widget.child;
    }
    final double dx = widget.overlaysContent
        ? 0
        : (_isLeft ? 1 : -1) * _drawerWidth * _anim.value;
    // Tint and blur the same full viewport while the drawer slides over it.
    final progress = widget.overlaysContent ? _overlayProgress : _anim.value;
    final scrimOpacity = (widget.maxScrimOpacity * progress).clamp(0.0, 1.0);
    final back = _anim.isDismissed ? widget.onClosedSwipeRight : null;
    final content = RepaintBoundary(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        hidden: widget.overlaysContent && _controllerProxy.isOpen,
        child: widget.child,
      ),
    );
    final blur = 23 * progress;
    final width = MediaQuery.sizeOf(context).width;
    final edge = PageSwipePolicy.edgeWidth(context, width, right: !_isLeft);

    return Transform.translate(
      offset: Offset(dx, 0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.barrierDismissible && _controllerProxy.isOpen
            ? () {
                // Haptic or other side effects can be hooked by parent.
                widget.onScrimTap?.call();
                _controllerProxy.close();
              }
            : null,
        child: PageSwipeGesture(
          canStart: (x) =>
              !widget.edgeSwipeOnly ||
              !_anim.isDismissed ||
              (_isLeft ? x <= edge : x >= width - edge),
          dragStartBehavior: widget.edgeSwipeOnly
              ? DragStartBehavior.down
              : DragStartBehavior.start,
          onStart: back == null
              ? _onDragStart
              : (_) => _closedSwipeDistance = 0,
          onUpdate: back == null
              ? _onDragUpdate
              : (details) => _closedSwipeDistance += details.primaryDelta ?? 0,
          onEnd: back == null
              ? _onDragEnd
              : (details) {
                  final speed = details.primaryVelocity ?? 0;
                  if (PageSwipePolicy.commits(_closedSwipeDistance, speed)) {
                    back();
                  }
                },
          onCancel: back == null ? _cancelDrag : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.overlaysContent)
                ClipRect(
                  child: ImageFiltered(
                    enabled: blur > 0,
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: blur,
                      sigmaY: blur,
                      tileMode: ui.TileMode.clamp,
                    ),
                    child: content,
                  ),
                )
              else
                content,
              if (_anim.value > 0.0)
                IgnorePointer(
                  ignoring: !widget.barrierDismissible,
                  child: Container(
                    color:
                        (widget.scrimColor ??
                                Theme.of(context).colorScheme.scrim)
                            .withValues(alpha: scrimOpacity),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Draggable drawer that follows progress (slides from offscreen to edge).
  Widget _buildDraggableDrawer() {
    if (widget.tabletMode) {
      // Slide + fade (width fixed to configured _drawerWidth). When closed: translated fully offscreen.
      final targetWidth = _drawerWidth; // already resolved in build()
      final double translateX =
          (_isLeft ? -1 : 1) * (1 - _anim.value) * targetWidth;
      final drawerBody = Material(
        elevation: widget.elevation,
        clipBehavior: Clip.none,
        child: Semantics(
          label: widget.semanticLabel,
          container: true,
          child: RepaintBoundary(child: widget.drawer),
        ),
      );
      return Align(
        alignment: _isLeft ? Alignment.centerLeft : Alignment.centerRight,
        child: SizedBox(
          width: targetWidth,
          child: Opacity(
            opacity: _anim.value.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(translateX, 0),
              child: IgnorePointer(
                // Only interactive when sufficiently open.
                ignoring: _anim.value < 0.95,
                child: drawerBody,
              ),
            ),
          ),
        ),
      );
    }
    // When closed (value=0), drawer is fully offscreen.
    // It moves toward 0 offset as it opens.
    final double hiddenOffset = _isLeft ? -_drawerWidth : _drawerWidth;
    final double dx =
        hiddenOffset * (1.0 - _anim.value); // 1->hidden, 0->onscreen

    final drawerBody = Material(
      type: widget.overlaysContent
          ? MaterialType.transparency
          : MaterialType.canvas,
      elevation: widget.elevation,
      clipBehavior: Clip.none,
      child: Semantics(
        label: widget.semanticLabel,
        container: true,
        child: RepaintBoundary(child: widget.drawer),
      ),
    );

    return Offstage(
      offstage: widget.overlaysContent && _anim.isDismissed,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Align(
          alignment: _isLeft ? Alignment.centerLeft : Alignment.centerRight,
          child: SizedBox(
            width: _drawerWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enableDrawerTapToClose
                  ? (_controllerProxy.isOpen ? _controllerProxy.close : null)
                  : null,
              child: PageSwipeGesture(
                dragStartBehavior: widget.edgeSwipeOnly
                    ? DragStartBehavior.down
                    : DragStartBehavior.start,
                onStart: _onDragStart,
                onUpdate: _onDragUpdate,
                onEnd: _onDragEnd,
                onCancel: _cancelDrag,
                child: widget.overlaysContent
                    ? Opacity(opacity: _overlayProgress, child: drawerBody)
                    : drawerBody,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (widget.tabletMode) {
            _drawerWidth = widget.drawerWidth ?? 250.0; // tablet default 250
          } else {
            _drawerWidth =
                widget.drawerWidth ??
                math.max(300.0, constraints.maxWidth * 0.80);
          }
          _controllerProxy._drawerWidth = _drawerWidth;

          return PopScope(
            canPop: !_controllerProxy.isOpen,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_controllerProxy.handleBack?.call() == true) return;
              if (_controllerProxy.isOpen) {
                _controllerProxy.close();
              }
            },
            child: _InteractiveDrawerScope(
              controller: _controllerProxy,
              allowContentOpenSwipe:
                  widget.edgeSwipeOnly &&
                  !widget.tabletMode &&
                  widget.onClosedSwipeRight == null,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) {
                  if (widget.tabletMode) {
                    // Stack: main content with dynamic padding + sliding drawer on top alignment.
                    final sidePadding = _drawerWidth * _anim.value;
                    EdgeInsets mainPadding;
                    if (_isLeft) {
                      mainPadding = EdgeInsets.only(left: sidePadding);
                    } else {
                      mainPadding = EdgeInsets.only(right: sidePadding);
                    }
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        // Main content shifts via padding to make space as drawer reveals.
                        AnimatedContainer(
                          duration: const Duration(
                            milliseconds: 16,
                          ), // near-frame for smoothness
                          curve: Curves.linear,
                          padding: mainPadding,
                          child: _buildDraggableChild(),
                        ),
                        _buildDraggableDrawer(),
                      ],
                    );
                  }
                  return Stack(
                    fit: StackFit.expand,
                    children: [_buildDraggableChild(), _buildDraggableDrawer()],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
