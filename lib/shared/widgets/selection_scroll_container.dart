import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:markstream/markstream.dart';

/// Selection handles express user scroll intent even when their overlay is
/// outside the message list's pointer listener.
class SelectionAutoScrollNotification extends Notification {}

/// Exposes the enclosing list's own drag updates to its selection areas.
class SelectionScrollScope extends InheritedWidget {
  const SelectionScrollScope({
    super.key,
    required this.readDragRevision,
    required this.handleViewportInsets,
    required super.child,
  });

  final int Function() readDragRevision;
  final EdgeInsets handleViewportInsets;

  static SelectionScrollScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SelectionScrollScope>();

  @override
  bool updateShouldNotify(SelectionScrollScope oldWidget) =>
      readDragRevision != oldWidget.readDragRevision ||
      handleViewportInsets != oldWidget.handleViewportInsets;
}

/// Connects a message-local SelectionArea to its enclosing vertical viewport.
/// Scrollables inside the selection area continue using Flutter's own handler.
class SelectionScrollContainer extends StatefulWidget {
  const SelectionScrollContainer({super.key, required this.child});
  final Widget child;

  @override
  State<SelectionScrollContainer> createState() =>
      SelectionScrollContainerState();
}

class SelectionScrollContainerState extends State<SelectionScrollContainer>
    with SingleTickerProviderStateMixin {
  late final _delegate = _ScrollSelectionDelegate(_edgeUpdated, _stop);
  String? get selectedText => _delegate.getSelectedContent()?.plainText;
  SelectedContentRange? get selectedRange => _delegate.getSelection();
  List<Rect> get globalSelectionRects => [
    for (final rect in _delegate.getSelectionGeometry().selectionRects)
      MatrixUtils.transformRect(_delegate.getTransformTo(null), rect),
  ];
  Rect? get globalViewport => _delegate.globalViewport;

  ScrollPosition? _position;
  _SelectionEdgeScrollActivity? _activity;
  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  double _speed = 0;
  ValueListenable<SelectableRegionSelectionStatus>? _status;
  SelectionEdgeUpdateEvent? _edge;
  bool _layoutScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = SelectionScrollScope.maybeOf(context);
    final handleViewport = scope == null
        ? null
        : (
            context: context
                .getElementForInheritedWidgetOfExactType<
                  SelectionScrollScope
                >()!,
            insets: scope.handleViewportInsets,
          );
    if (_delegate.handleViewport != handleViewport) {
      _delegate.handleViewport = handleViewport;
      _scrolled();
    }
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (_delegate.scrollable != scrollable ||
        _position != scrollable?.position) {
      _stop();
      _position?.removeListener(_scrolled);
      _delegate.scrollable = scrollable;
      _position = scrollable?.position;
      _position?.addListener(_scrolled);
    }
    final status = SelectableRegionSelectionStatusScope.maybeOf(context);
    if (_status != status) {
      _status?.removeListener(_statusChanged);
      _status = status;
      _status?.addListener(_statusChanged);
    }
  }

  void _statusChanged() {
    if (_status?.value == SelectableRegionSelectionStatus.changing) {
      _updateAutoScroll();
    } else {
      _stop();
    }
  }

  void _edgeUpdated(SelectionEdgeUpdateEvent event, SelectionResult result) {
    // A nested code/table scroller gets to finish before the outer page moves.
    if (result == SelectionResult.pending) {
      _stop();
      return;
    }
    _edge = event;
    if (_status?.value == SelectableRegionSelectionStatus.changing) {
      _updateAutoScroll();
    }
  }

  void _updateAutoScroll() {
    final position = _position;
    if (position is! ScrollPositionWithSingleContext) return;
    if (_desiredSpeed(position) == 0) {
      _stopScrolling();
      return;
    }
    if (_activity != null) return;

    SelectionAutoScrollNotification().dispatch(context);
    final activity = _SelectionEdgeScrollActivity(position, () {
      _activity = null;
      _ticker?.stop();
      _speed = 0;
    });
    _activity = activity;
    position.beginActivity(activity);
    _lastTick = Duration.zero;
    (_ticker ??= createTicker(_tick)).start();
  }

  double _desiredSpeed(ScrollPosition position) {
    final edge = _edge;
    final viewport = globalViewport;
    if (edge == null ||
        viewport == null ||
        viewport.isEmpty ||
        !position.hasContentDimensions) {
      return 0;
    }
    final band = math.min(56.0, viewport.height / 3);
    final y = edge.globalPosition.dy;
    final fromTop = ((viewport.top + band - y) / band).clamp(0.0, 1.0);
    final fromBottom = ((y - viewport.bottom + band) / band).clamp(0.0, 1.0);
    final direction = position.axisDirection == AxisDirection.up ? -1 : 1;
    final speed =
        (fromBottom * fromBottom - fromTop * fromTop) * 640 * direction;
    if ((speed < 0 && position.pixels <= position.minScrollExtent) ||
        (speed > 0 && position.pixels >= position.maxScrollExtent)) {
      return 0;
    }
    return speed;
  }

  void _tick(Duration elapsed) {
    final activity = _activity;
    if (activity == null) return;
    final position = activity.delegate as ScrollPositionWithSingleContext;
    final targetSpeed = _desiredSpeed(position);
    if (targetSpeed == 0) {
      _stopScrolling();
      return;
    }
    final seconds = math.min(
      (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond,
      1 / 30,
    );
    _lastTick = elapsed;
    if (_speed.sign != targetSpeed.sign) _speed = 0;
    _speed += (targetSpeed - _speed) * (1 - math.exp(-seconds / .055));
    activity.pixelsPerSecond = _speed;
    activity.delegate.setPixels(
      (position.pixels + _speed * seconds).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _scrolled() {
    if (_layoutScheduled || !_delegate.value.hasSelection) return;
    _layoutScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutScheduled = false;
      if (!mounted) return;
      final edge = _edge;
      if (edge != null &&
          _status?.value == SelectableRegionSelectionStatus.changing) {
        // The finger can remain stationary at the edge. Extend into the newly
        // visible text after layout, while retaining the opposite text anchor.
        _delegate.dispatchSelectionEvent(edge);
      } else {
        _delegate.layoutDidChange();
      }
      _delegate.updateHandleLayers();
    });
  }

  void _stop() {
    _edge = null;
    _stopScrolling();
  }

  void _stopScrolling() {
    final activity = _activity;
    _activity = null;
    _ticker?.stop();
    _speed = 0;
    activity?.finish();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);

  @override
  void dispose() {
    _stop();
    _ticker?.dispose();
    _position?.removeListener(_scrolled);
    _status?.removeListener(_statusChanged);
    _delegate.dispose();
    super.dispose();
  }
}

class _SelectionEdgeScrollActivity extends ScrollActivity {
  _SelectionEdgeScrollActivity(super.delegate, this.onStopped);

  final VoidCallback onStopped;
  double pixelsPerSecond = 0;

  void finish() => delegate.goIdle();

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => pixelsPerSecond;

  @override
  void dispose() {
    onStopped();
    super.dispose();
  }
}

class _ScrollSelectionDelegate extends StableSelectionDelegate {
  _ScrollSelectionDelegate(this.onEdge, this.onReset);
  final void Function(SelectionEdgeUpdateEvent, SelectionResult) onEdge;
  final VoidCallback onReset;
  ScrollableState? scrollable;
  ({BuildContext context, EdgeInsets insets})? handleViewport;
  LayerLink? _startHandle;
  LayerLink? _endHandle;

  Rect? get globalViewport {
    final viewport = scrollable?.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
      return null;
    }
    final bounds = MatrixUtils.transformRect(
      viewport.getTransformTo(null),
      Offset.zero & viewport.size,
    );
    final handleViewport = this.handleViewport;
    final usableBox = handleViewport?.context.findRenderObject();
    if (handleViewport == null ||
        usableBox is! RenderBox ||
        !usableBox.attached ||
        !usableBox.hasSize) {
      return bounds;
    }
    final usableBounds = MatrixUtils.transformRect(
      usableBox.getTransformTo(null),
      handleViewport.insets.deflateRect(Offset.zero & usableBox.size),
    );
    return bounds.intersect(usableBounds);
  }

  @override
  void pushHandleLayers(LayerLink? startHandle, LayerLink? endHandle) {
    _startHandle = startHandle;
    _endHandle = endHandle;
    updateHandleLayers();
  }

  void updateHandleLayers() {
    final handleViewport = this.handleViewport;
    if (handleViewport == null ||
        (_startHandle == null && _endHandle == null)) {
      super.pushHandleLayers(_startHandle, _endHandle);
      return;
    }
    final viewport = handleViewport.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
      super.pushHandleLayers(_startHandle, _endHandle);
      return;
    }
    // Keep both text anchors for copy and drag, but unlink handles whose
    // followers would otherwise intercept input outside the usable timeline.
    final bounds = handleViewport.insets.deflateRect(
      Offset.zero & viewport.size,
    );
    final transform = getTransformTo(viewport);
    bool visible(SelectionPoint? point) =>
        point != null &&
        bounds.contains(
          MatrixUtils.transformPoint(transform, point.localPosition),
        );
    super.pushHandleLayers(
      visible(value.startSelectionPoint) ? _startHandle : null,
      visible(value.endSelectionPoint) ? _endHandle : null,
    );
  }

  @override
  SelectionGeometry getSelectionGeometry() {
    final geometry = super.getSelectionGeometry();
    final viewport = globalViewport;
    if (viewport == null || geometry.selectionRects.isEmpty) {
      return geometry;
    }
    final toLocal = getTransformTo(null);
    if (toLocal.invert() == 0) return geometry;
    final visible = MatrixUtils.transformRect(toLocal, viewport);
    // Match Flutter's scrollable selection container: only visible highlight
    // rectangles reach the region/magnifier. Text ranges and both anchors stay
    // complete, including selected text above and below the viewport.
    return SelectionGeometry(
      startSelectionPoint: geometry.startSelectionPoint,
      endSelectionPoint: geometry.endSelectionPoint,
      status: geometry.status,
      hasContent: geometry.hasContent,
      selectionRects: [
        for (final rect in geometry.selectionRects)
          if (rect.intersect(visible) case final clipped
              when !clipped.isEmpty && clipped.isFinite)
            clipped,
      ],
    );
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    if (event is SelectionEdgeUpdateEvent) {
      final movingEnd = event.type == SelectionEventType.endEdgeUpdate;
      final stationary = movingEnd
          ? value.startSelectionPoint
          : value.endSelectionPoint;
      if (stationary != null) {
        // Static delegates otherwise replay the old *screen* coordinate when
        // the moving edge reaches another paragraph after the page scrolls.
        updateLastSelectionEdgeLocation(
          globalSelectionEdgeLocation: MatrixUtils.transformPoint(
            getTransformTo(null),
            stationary.localPosition - Offset(0, stationary.lineHeight / 2),
          ),
          forEnd: !movingEnd,
        );
      }
      final result = super.dispatchSelectionEvent(event);
      onEdge(event, result);
      return result;
    }
    onReset();
    return super.dispatchSelectionEvent(event);
  }
}
