import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_brand.dart';
import '../../core/providers/settings_provider.dart';
import '../../features/settings/widgets/ryan_interface_backdrop.dart';
import '../../theme/app_semantic_colors.dart';
import '../../theme/wallpaper_gradient.dart';
import '../../utils/platform_utils.dart';
import 'ios_tactile.dart';
import 'page_swipe_navigation.dart';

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
/// mobile Ryan settings routes a swipe back gesture from the left edge.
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
    final appearance = usesSettingsSwipeBack
        ? context.select(
            (SettingsProvider? settings) => (
              wallpaper: settings?.ryanInterfaceBackdrop,
              sections: settings?.ryanInterfaceSectionPaint,
            ),
          )
        : null;
    final wallpaper = appearance?.wallpaper;
    Widget scaffold = Scaffold(
      appBar: appBar,
      body: body,
      backgroundColor: wallpaper == null ? backgroundColor : Colors.transparent,
      bottomNavigationBar: bottomNavigationBar,
    );
    if (appearance?.sections case final paint?) {
      final colors = context.appColors;
      final start = Color(paint.solidColor ?? colors.surfaceCard.toARGB32());
      final end = Color(
        paint.solidEndColor ?? Theme.of(context).colorScheme.surface.toARGB32(),
      );
      scaffold = AppSurfaceColorsScope(
        colors: colors.copyWith(surfaceCard: start),
        sectionGradient: paint.solidGradient
            ? wallpaperPaintGradient(paint, start: start, end: end)
            : null,
        child: scaffold,
      );
    }
    if (wallpaper != null) {
      final theme = Theme.of(context);
      scaffold = Theme(
        data: theme.copyWith(
          appBarTheme: theme.appBarTheme.copyWith(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
          ),
        ),
        child: RyanInterfaceBackdrop(wallpaper: wallpaper, child: scaffold),
      );
    }
    return SettingsSwipeBack(child: scaffold);
  }
}

class SettingsSwipeBack extends StatelessWidget {
  const SettingsSwipeBack({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => usesSettingsSwipeBack
      ? PageSwipeRegion(
          onBack: () {
            if (ModalRoute.of(context)?.isCurrent == true) {
              unawaited(Navigator.of(context).maybePop());
            }
          },
          child: child,
        )
      : child;
}
