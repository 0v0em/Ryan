import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ryan/core/app_brand.dart';
import 'package:ryan/shared/widgets/floating_panel.dart';

void main() {
  testWidgets('Ryan forms float above the keyboard and return their result', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    const panel = ValueKey('form-content');
    String? selection;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selection = await showFloatingPanel<String>(
                  context: context,
                  isScrollControlled: true,
                  builder: (panelContext) => SizedBox(
                    key: panel,
                    height: 160,
                    child: Column(
                      children: [
                        const TextField(),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(panelContext).pop('done'),
                          child: const Text('Confirm'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    final content = find.byKey(panel);
    expect(tester.getCenter(content).dy, closeTo(422, 1));

    await tester.enterText(find.byType(TextField), 'Draft');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(content).dy, lessThan(564));
    expect(find.text('Draft'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(selection, 'done');
  }, skip: !AppBrand.isVio);
}
