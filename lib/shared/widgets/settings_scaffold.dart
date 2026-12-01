import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_brand.dart';
import '../../core/providers/settings_provider.dart';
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
    final showsWallpaper =
        usesSettingsSwipeBack &&
        context.select<SettingsProvider?, bool>(
          (settings) => settings?.ryanInterfaceWallpaper != null,
        );
    final scaffold = Scaffold(
      appBar: appBar,
      body: body,
      backgroundColor: showsWallpaper ? Colors.transparent : backgroundColor,
      bottomNavigationBar: bottomNavigationBar,
    );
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
