import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/checkout_layout.dart';

void main() {
  for (final suppliedController in [false, true]) {
    testWidgets(
      'breakpoint preserves visible content with ${suppliedController ? "supplied" : "internal"} controller',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(400, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final controller = suppliedController ? ScrollController() : null;
        addTearDown(() => controller?.dispose());
        late StateSetter rebuild;
        const markerKey = ValueKey('visible content');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return CheckoutLayout(
                    controller: controller,
                    content: const Column(
                      children: [
                        SizedBox(height: 600),
                        SizedBox(
                          key: markerKey,
                          height: 40,
                          child: Text('Visible content'),
                        ),
                        SizedBox(height: 1800),
                      ],
                    ),
                    footer: const SizedBox(height: 160),
                  );
                },
              ),
            ),
          ),
        );

        ScrollPosition activePosition() {
          final activeView = find.byWidgetPredicate(
            (widget) =>
                widget is SingleChildScrollView &&
                widget.physics is! NeverScrollableScrollPhysics,
          );
          return tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: activeView,
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
        }

        activePosition().jumpTo(500);
        await tester.pumpAndSettle();
        final markerTop = tester.getTopLeft(find.byKey(markerKey)).dy;

        for (final height in [400.0, 800.0]) {
          tester.view.physicalSize = Size(400, height);
          await tester.pumpAndSettle();
          expect(activePosition().pixels, 500);
          expect(tester.getTopLeft(find.byKey(markerKey)).dy, markerTop);
          expect(find.text('Visible content').hitTestable(), findsOneWidget);
          if (controller != null) {
            expect(controller.positions, hasLength(1));
            expect(controller.position, same(activePosition()));
          }
          expect(tester.takeException(), isNull);
        }

        // An ordinary rebuild must not restore the earlier breakpoint offset.
        activePosition().jumpTo(550);
        rebuild(() {});
        await tester.pumpAndSettle();
        expect(activePosition().pixels, 550);
        expect(tester.getTopLeft(find.byKey(markerKey)).dy, markerTop - 50);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('footer stays at the bottom with short and long content', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final controller = ScrollController();
    addTearDown(controller.dispose);
    const footerKey = ValueKey('footer');
    for (final contentHeight in [100.0, 1200.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CheckoutLayout(
              controller: controller,
              content: SizedBox(height: contentHeight),
              footer: const SizedBox(key: footerKey, height: 160),
            ),
          ),
        ),
      );
      expect(tester.getBottomLeft(find.byKey(footerKey)).dy, 800);
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      expect(tester.getBottomLeft(find.byKey(footerKey)).dy, 800);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'resizing and IME preserve form state and keep actions reachable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);

      final controller = ScrollController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CheckoutLayout(
              controller: controller,
              content: Column(
                children: [
                  TextFormField(
                    focusNode: focusNode,
                    validator: (_) => 'Review draft',
                  ),
                  const SizedBox(height: 900),
                ],
              ),
              footer: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const SizedBox(height: 100),
                    ElevatedButton(
                      onPressed: () => taps++,
                      child: const Text('Submit'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), 'Draft recipient');
      final fieldState = tester.state<FormFieldState<String>>(
        find.byType(TextFormField),
      );
      fieldState.validate();
      await tester.pump();

      for (final (size, keyboardHeight) in [
        (const Size(900, 400), 0.0),
        (const Size(900, 400), 320.0),
        (const Size(1024, 1000), 0.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
        await tester.pumpAndSettle();

        expect(tester.state(find.byType(TextFormField)), same(fieldState));
        expect(fieldState.value, 'Draft recipient');
        expect(fieldState.errorText, 'Review draft');
        expect(focusNode.hasFocus, isTrue);
        expect(controller.positions.length, 1);
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(find.text('Submit').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Submit'));
      expect(taps, 1);
    },
  );

  testWidgets('large text uses whole-page scrolling at medium height', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: CheckoutLayout(
              controller: controller,
              content: const SizedBox(height: 900),
              footer: const SizedBox(height: 200, child: Text('Submit')),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Submit').hitTestable(), findsNothing);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Submit').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'CheckoutLayout.slivers lazily virtualizes SliverGrid and preserves focus across IME/resizes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);

      final controller = ScrollController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);
      final builtIndices = <int>{};
      var taps = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CheckoutLayout.slivers(
              controller: controller,
              slivers: [
                SliverToBoxAdapter(
                  child: TextFormField(
                    focusNode: focusNode,
                    validator: (_) => 'Review search',
                  ),
                ),
                SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 120,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    builtIndices.add(index);
                    return SizedBox(
                      height: 120,
                      child: Text('Product $index'),
                    );
                  }, childCount: 100),
                ),
              ],
              footer: SizedBox(
                height: 120,
                child: ElevatedButton(
                  onPressed: () => taps++,
                  child: const Text('Submit slivers'),
                ),
              ),
            ),
          ),
        ),
      );

      // SliverGrid must build only viewport + cacheExtent items, not all 100.
      expect(builtIndices.length, lessThan(40));
      expect(find.text('Submit slivers').hitTestable(), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'Milk');
      final fieldState = tester.state<FormFieldState<String>>(
        find.byType(TextFormField),
      );
      fieldState.validate();
      await tester.pump();

      for (final (size, keyboardHeight) in [
        (const Size(900, 400), 0.0),
        (const Size(900, 400), 320.0),
        (const Size(400, 800), 0.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
        await tester.pumpAndSettle();

        expect(tester.state(find.byType(TextFormField)), same(fieldState));
        expect(fieldState.value, 'Milk');
        expect(fieldState.errorText, 'Review search');
        expect(focusNode.hasFocus, isTrue);
        expect(controller.positions.length, 1);
        expect(tester.takeException(), isNull);
      }

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit slivers'));
      expect(taps, 1);
    },
  );
}
