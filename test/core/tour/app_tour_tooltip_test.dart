import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/tour/app_tour_mixin.dart';
import 'package:tawseel/core/tour/app_tour_step.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';

const _title = 'إرشادات الاستخدام';
const _description = 'اضغط على أي طلب عشان تشوف تفاصيله، أو ألغِه لو لسه ممكن.';

Future<void> _showTour(
  WidgetTester tester, {
  Size size = const Size(375, 667),
  Rect target = const Rect.fromLTWH(16, 150, 280, 330),
  String description = _description,
  double textScale = 1,
  bool nested = false,
  bool? preferBelow,
  bool isLast = false,
  EdgeInsets insets = const EdgeInsets.only(top: 20, bottom: 20),
  EdgeInsets keyboard = EdgeInsets.zero,
  Widget Function(Widget target)? targetWrapper,
  VoidCallback? onNext,
  VoidCallback? onSkip,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final rootKey = GlobalKey<NavigatorState>();
  final nestedKey = GlobalKey<NavigatorState>();
  final targetKey = GlobalKey();
  final contentKey = GlobalKey();
  final targetWidget = Container(key: targetKey, color: AppColors.primary);
  final content = Material(
    key: contentKey,
    child: Stack(
      children: [
        Positioned.fromRect(
          rect: target,
          child: targetWrapper?.call(targetWidget) ?? targetWidget,
        ),
      ],
    ),
  );

  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: rootKey,
      theme: ThemeData(platform: TargetPlatform.iOS),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewPadding: insets,
          padding: insets,
          viewInsets: keyboard,
        ),
        child: child!,
      ),
      home: nested
          ? Column(
              children: [
                const SizedBox(height: 80),
                Expanded(
                  child: Navigator(
                    key: nestedKey,
                    onGenerateRoute: (_) =>
                        MaterialPageRoute<void>(builder: (_) => content),
                  ),
                ),
                const SizedBox(height: 80),
              ],
            )
          : content,
    ),
  );
  await tester.pumpAndSettle();

  final entry = OverlayEntry(
    builder: (_) => Positioned(
      top: 0,
      left: 0,
      child: Material(
        type: MaterialType.transparency,
        child: AppTourTooltip(
          step: AppTourStep(
            targetKey: targetKey,
            title: _title,
            description: description,
            preferBelow: preferBelow,
          ),
          stepIndex: 0,
          stepCount: 3,
          isLast: isLast,
          onNext: onNext ?? () {},
          onSkip: onSkip ?? () {},
          contentRegionResolver: () {
            final box =
                contentKey.currentContext!.findRenderObject()! as RenderBox;
            return box.localToGlobal(Offset.zero) & box.size;
          },
        ),
      ),
    ),
  );
  (nested ? nestedKey : rootKey).currentState!.overlay!.insert(entry);
  await tester.pumpAndSettle();
}

Finder get _card => find
    .descendant(
      of: find.byType(AppTourTooltip),
      matching: find.byWidgetPredicate(
        (widget) => widget is Container && widget.decoration is BoxDecoration,
      ),
    )
    .first;

void _expectReadable(WidgetTester tester, Rect safeRect) {
  expect(tester.takeException(), isNull);
  final card = tester.getRect(_card);
  expect(card.left, greaterThanOrEqualTo(safeRect.left));
  expect(card.top, greaterThanOrEqualTo(safeRect.top));
  expect(card.right, lessThanOrEqualTo(safeRect.right));
  expect(card.bottom, lessThanOrEqualTo(safeRect.bottom));
  expect(find.text(_title).hitTestable(), findsOneWidget);
  expect(find.text(_description).hitTestable(), findsOneWidget);
  expect(find.text('تخطي').hitTestable(), findsOneWidget);
  expect(find.byType(ElevatedButton).hitTestable(), findsOneWidget);
  final viewport = tester.getRect(
    find.descendant(
      of: find.byType(AppTourTooltip),
      matching: find.byType(SingleChildScrollView),
    ),
  );
  final description = tester.getRect(find.text(_description));
  expect(description.bottom, lessThanOrEqualTo(viewport.bottom + 0.01));
  expect(
    tester.getRect(find.text(_title)).top,
    greaterThanOrEqualTo(viewport.top),
  );
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await font.load();
  });

  for (final size in [
    const Size(320, 568),
    const Size(375, 667),
    const Size(390, 844),
    const Size(393, 852),
    const Size(430, 932),
  ]) {
    testWidgets('text and actions fit around a tall target on $size', (
      tester,
    ) async {
      var nextCount = 0;
      var skipCount = 0;
      await _showTour(
        tester,
        size: size,
        target: Rect.fromLTWH(16, 140, size.width - 32, size.height - 260),
        onNext: () => nextCount++,
        onSkip: () => skipCount++,
      );
      _expectReadable(
        tester,
        Rect.fromLTRB(0, 20, size.width, size.height - 20),
      );
      await tester.tap(find.text('التالي'));
      await tester.tap(find.text('تخطي'));
      expect(nextCount, 1);
      expect(skipCount, 1);
    });
  }

  testWidgets('fallback stays inside a small nested tab navigator', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(320, 568),
      nested: true,
      target: const Rect.fromLTWH(12, 60, 296, 290),
    );
    _expectReadable(tester, const Rect.fromLTRB(0, 80, 320, 488));
  });

  testWidgets('uses content area when a nested viewport is too short', (
    tester,
  ) async {
    await _showTour(
      tester,
      target: const Rect.fromLTWH(16, 260, 343, 80),
      targetWrapper: (target) =>
          SingleChildScrollView(child: SizedBox(height: 80, child: target)),
    );
    expect(tester.getSize(_card).height, greaterThan(80));
    _expectReadable(tester, const Rect.fromLTRB(0, 20, 375, 647));
  });

  testWidgets('keeps the preferred side when its text fits', (tester) async {
    await _showTour(
      tester,
      target: const Rect.fromLTWH(16, 80, 343, 60),
      preferBelow: true,
    );
    expect(tester.getRect(_card).top, greaterThan(140));
    _expectReadable(tester, const Rect.fromLTRB(0, 20, 375, 647));
  });

  testWidgets('long text scrolls at large text size while actions stay fixed', (
    tester,
  ) async {
    final description = List.filled(30, _description).join('\n');
    var finished = false;
    await _showTour(
      tester,
      size: const Size(320, 568),
      description: description,
      textScale: 2,
      isLast: true,
      onNext: () => finished = true,
    );
    expect(tester.takeException(), isNull);
    expect(
      MediaQuery.textScalerOf(tester.element(find.text(description))).scale(13),
      26,
    );
    final buttonRect = tester.getRect(find.byType(ElevatedButton));
    final scrollFinder = find.byType(SingleChildScrollView);
    expect(tester.getSize(scrollFinder).height, greaterThan(100));
    await tester.drag(scrollFinder, const Offset(0, -250));
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: scrollFinder, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, greaterThan(0));
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    expect(
      tester.getRect(find.text(description)).bottom,
      closeTo(tester.getRect(scrollFinder).bottom, 0.1),
    );
    expect(tester.getRect(find.byType(ElevatedButton)), buttonRect);
    expect(find.text('تخطي').hitTestable(), findsOneWidget);
    await tester.tap(find.text('إنهاء'));
    expect(finished, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape respects horizontal safe areas and keyboard', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(667, 375),
      target: const Rect.fromLTWH(60, 60, 547, 200),
      insets: const EdgeInsets.fromLTRB(44, 0, 44, 21),
      keyboard: const EdgeInsets.only(bottom: 80),
    );
    _expectReadable(tester, const Rect.fromLTRB(44, 0, 623, 295));
  });

  testWidgets('notched iPhone keeps enlarged text inside safe areas', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(393, 852),
      target: const Rect.fromLTWH(16, 140, 361, 560),
      insets: const EdgeInsets.only(top: 59, bottom: 34),
      textScale: 1.5,
    );
    _expectReadable(tester, const Rect.fromLTRB(0, 59, 393, 818));
  });

  testWidgets('short keyboard window keeps both actions outside long text', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(667, 375),
      target: const Rect.fromLTWH(60, 30, 547, 220),
      insets: const EdgeInsets.fromLTRB(44, 0, 44, 21),
      keyboard: const EdgeInsets.only(bottom: 216),
      description: List.filled(20, _description).join('\n'),
    );
    expect(tester.takeException(), isNull);
    final nextRect = tester.getRect(find.byType(ElevatedButton));
    expect(nextRect.bottom, lessThan(159));
    expect(
      tester.getSize(find.byType(SingleChildScrollView)).height,
      greaterThan(40),
    );
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ElevatedButton)), nextRect);
    expect(find.text('التالي').hitTestable(), findsOneWidget);
    expect(find.text('تخطي').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open tooltip follows a nested navigator when rotated', (
    tester,
  ) async {
    await _showTour(tester, nested: true);
    tester.view.physicalSize = const Size(667, 375);
    await tester.pumpAndSettle();
    _expectReadable(tester, const Rect.fromLTRB(0, 80, 667, 295));
  });

  testWidgets('tour actions retain 48dp touch targets', (tester) async {
    await _showTour(tester, size: const Size(320, 568));
    for (final type in [TextButton, ElevatedButton]) {
      final size = tester.getSize(find.byType(type));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('tablet keeps the card bounded with doubled text', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(1024, 768),
      textScale: 2,
      target: const Rect.fromLTWH(80, 160, 864, 450),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(_card).width, lessThanOrEqualTo(380));
    expect(find.text('تخطي').hitTestable(), findsOneWidget);
    expect(find.text('التالي').hitTestable(), findsOneWidget);
  });

  testWidgets('side keyboard inset is excluded from tour placement', (
    tester,
  ) async {
    await _showTour(
      tester,
      size: const Size(667, 375),
      keyboard: const EdgeInsets.only(left: 180),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_card).left, greaterThanOrEqualTo(180));
    expect(find.text('تخطي').hitTestable(), findsOneWidget);
  });

  testWidgets('very short keyboard window can scroll to both actions at 2x', (
    tester,
  ) async {
    var skipped = false;
    var advanced = false;
    await _showTour(
      tester,
      size: const Size(320, 320),
      textScale: 2,
      insets: const EdgeInsets.symmetric(horizontal: 44),
      keyboard: const EdgeInsets.only(bottom: 190),
      description: List.filled(10, _description).join('\n'),
      onSkip: () => skipped = true,
      onNext: () => advanced = true,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_card).bottom, lessThanOrEqualTo(130));
    for (final label in ['تخطي', 'التالي']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(label).hitTestable(), findsOneWidget);
      await tester.tap(find.text(label));
    }
    expect(skipped, isTrue);
    expect(advanced, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'startTourOnce shows readable copy and finishes on a small screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      SharedPreferences.setMockInitialValues({});
      final service = AppTourService(await SharedPreferences.getInstance());
      getIt.registerSingleton<AppTourService>(service);
      addTearDown(() => getIt.unregister<AppTourService>());

      await tester.pumpWidget(const MaterialApp(home: _TourScreen()));
      // The real spotlight pulses continuously, so use bounded pumps.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      _expectReadable(tester, const Rect.fromLTWH(0, 0, 320, 568));
      await tester.tap(find.text('إنهاء'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(service.isCompleted('responsive_test'), isTrue);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

class _TourScreen extends StatefulWidget {
  const _TourScreen();

  @override
  State<_TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends State<_TourScreen> with AppTourMixin {
  final _targetKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'responsive_test',
      steps: () => [
        AppTourStep(
          targetKey: _targetKey,
          title: _title,
          description: _description,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: SizedBox(key: _targetKey, height: 330, width: 280)),
  );
}
