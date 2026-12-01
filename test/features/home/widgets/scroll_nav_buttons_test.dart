import 'dart:ui' show PointerDeviceKind;

import 'package:Kelivo/features/home/widgets/scroll_nav_buttons.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('single arrows sit between the two timeline edge actions', (
    tester,
  ) async {
    final taps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScrollNavButtonsPanel(
            visible: true,
            onScrollToTop: () => taps.add('start'),
            onPreviousMessage: () => taps.add('previous'),
            onNextMessage: () => taps.add('next'),
            onScrollToBottom: () => taps.add('latest'),
          ),
        ),
      ),
    );

    final start = find.byIcon(Lucide.ChevronsUp);
    final previous = find.byIcon(Lucide.ChevronUp);
    final next = find.byIcon(Lucide.ChevronDown);
    final latest = find.byIcon(Lucide.ChevronsDown);
    expect(
      tester.getCenter(previous).dy,
      greaterThan(tester.getCenter(start).dy),
    );
    expect(
      tester.getCenter(next).dy,
      greaterThan(tester.getCenter(previous).dy),
    );
    expect(tester.getCenter(latest).dy, greaterThan(tester.getCenter(next).dy));
    expect(
      tester.getSize(previous).width,
      lessThan(tester.getSize(start).width),
    );
    for (final button in [start, previous, next, latest]) {
      await tester.tap(button);
    }
    expect(taps, ['start', 'previous', 'next', 'latest']);
  });

  testWidgets('desktop hover hot zone reveals hidden navigation buttons', (
    tester,
  ) async {
    var hovered = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              ScrollNavButtonsPanel(
                visible: hovered,
                hoverEnabled: true,
                onHoverChanged: (value) {
                  hovered = value;
                },
                onScrollToTop: () {},
                onPreviousMessage: () {},
                onNextMessage: () {},
                onScrollToBottom: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byIcon(Lucide.ChevronsDown), findsOneWidget);
    expect(
      tester
          .widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first)
          .opacity,
      0,
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.byKey(scrollNavHoverRegionKey)));
    await tester.pump();

    expect(hovered, isTrue);
  });
}
