import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_brand.dart';
import '../../theme/app_semantic_colors.dart';

/// Presents forms and pickers in a floating panel on Ryan.
Future<T?> showFloatingPanel<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  AnimationStyle? sheetAnimationStyle,
}) {
  if (!AppBrand.isVio) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      backgroundColor: backgroundColor,
      barrierLabel: barrierLabel,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      barrierColor: barrierColor,
      isScrollControlled: isScrollControlled,
      useRootNavigator: useRootNavigator,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      sheetAnimationStyle: sheetAnimationStyle,
    );
  }

  return showDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: isDismissible,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: .30),
    barrierLabel: barrierLabel,
    animationStyle: sheetAnimationStyle,
    builder: (dialogContext) {
      final screen = MediaQuery.sizeOf(dialogContext);
      final width = math.min(560.0, constraints?.maxWidth ?? 560.0);
      final height = math.min(
        screen.height * (isScrollControlled ? .92 : .62),
        constraints?.maxHeight ?? double.infinity,
      );
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        constraints: BoxConstraints(
          minWidth: math.min(300.0, width),
          maxWidth: width,
          maxHeight: height,
        ),
        backgroundColor: backgroundColor ?? dialogContext.overlaySurface,
        elevation: elevation ?? 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Builder(builder: builder),
      );
    },
  );
}
