import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/app_brand.dart';
import '../../utils/platform_utils.dart';
import 'ios_tactile.dart';

bool get usesSettingsSwipeBack =>
    AppBrand.isVio && PlatformUtils.isMobileTarget;

AppBar settingsAppBar({
  Widget? leading,
  bool automaticallyImplyLeading = true,
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double? elevation,
  Color? backgroundColor,
  bool? centerTitle,
  double? titleSpacing,
  double? toolbarHeight,
  double? leadingWidth,
  bool keepLeading = false,
}) {
  final standardLayout = usesSettingsSwipeBack && !keepLeading;
  return AppBar(
    leading:
        leading ??
        (standardLayout && automaticallyImplyLeading
            ? const AppBackButton()
            : null),
    automaticallyImplyLeading: !standardLayout && automaticallyImplyLeading,
    title: title,
    actions: actions,
    bottom: bottom,
    elevation: elevation,
    backgroundColor: backgroundColor,
    centerTitle: standardLayout ? false : centerTitle,
    titleSpacing: standardLayout ? 8 : titleSpacing,
    toolbarHeight: toolbarHeight,
    leadingWidth: standardLayout ? 48 : leadingWidth,
  );
}

/// Keeps the settings page's content within its normal Scaffold and gives
/// mobile Ryan settings routes a swipe back gesture from the right edge.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    this.appBar,
    this.body,
    this.backgroundColor,
    this.bottomNavigationBar,
  });

  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Color? backgroundColor;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: appBar,
      body: body,
      backgroundColor: backgroundColor,
      bottomNavigationBar: bottomNavigationBar,
    );
    return SettingsSwipeBack(child: scaffold);
  }
}

class SettingsSwipeBack extends StatelessWidget {
  const SettingsSwipeBack({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      usesSettingsSwipeBack ? _SettingsBackGesture(child: child) : child;
}

class _SettingsBackGesture extends StatefulWidget {
  const _SettingsBackGesture({required this.child});

  final Widget child;

  @override
  State<_SettingsBackGesture> createState() => _SettingsBackGestureState();
}

class _SettingsBackGestureState extends State<_SettingsBackGesture> {
  double _distance = 0;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.systemGestureInsetsOf(context).right;
    return LayoutBuilder(
      builder: (context, bounds) => RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          _RightEdgeDrag: GestureRecognizerFactoryWithHandlers<_RightEdgeDrag>(
            _RightEdgeDrag.new,
            (recognizer) => recognizer
              ..minStartX = bounds.maxWidth - inset - 24
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = (_) {
                _distance = 0;
              }
              ..onUpdate = (details) {
                _distance += details.primaryDelta ?? 0;
              }
              ..onEnd = (details) {
                final velocity = details.primaryVelocity ?? 0;
                final back =
                    _distance <= -64 || (_distance <= -32 && velocity <= -500);
                if (back && ModalRoute.of(context)?.isCurrent == true) {
                  unawaited(Navigator.of(context).maybePop());
                }
              },
          ),
        },
        child: widget.child,
      ),
    );
  }
}

class _RightEdgeDrag extends HorizontalDragGestureRecognizer {
  double minStartX = 0;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.localPosition.dx >= minStartX && super.isPointerAllowed(event);
}
