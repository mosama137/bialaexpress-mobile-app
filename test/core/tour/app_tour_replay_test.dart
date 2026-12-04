import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/tour/app_tour_controller.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_mixin.dart';
import 'package:tawseel/core/tour/app_tour_step.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/branded_app_bar.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart';

class _AdsCubit extends MockCubit<List<Ad>> implements AdsCubit {}

class _Coverage extends Mock implements CoverageController {}

class _ImageCache extends Mock implements BaseCacheManager {}

Future<void> _pumpTour(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _app(Widget child) => MaterialApp(
  builder: (_, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  home: child,
);

IconButton _help(WidgetTester tester) => tester.widget<IconButton>(
  find
      .descendant(
        of: find.byType(AppTourHelpButton),
        matching: find.byType(IconButton),
      )
      .first,
);

void main() {
  late AppTourService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = AppTourService(await SharedPreferences.getInstance());
    getIt.registerSingleton<AppTourService>(service);
  });
  tearDown(() => getIt.reset());

  for (final replay in [false, true]) {
    testWidgets('coverage blocker defers and resumes tour, replay=$replay', (
      tester,
    ) async {
      if (replay) await service.markCompleted('screen');
      final blocked = ValueNotifier(!replay);
      addTearDown(blocked.dispose);
      final key = GlobalKey<_ReplayScreenState>();
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder<bool>(
            valueListenable: blocked,
            builder: (_, value, child) =>
                AppTourBlocker(blocking: value, child: child!),
            child: _ReplayScreen(key: key),
          ),
        ),
      );
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      if (replay) {
        await tester.tap(find.byType(AppTourHelpButton));
      } else {
        expect(_help(tester).onPressed, isNull);
        blocked.value = false;
      }
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsOneWidget);
      blocked.value = true;
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(service.isCompleted('screen'), replay);
      blocked.value = false;
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsOneWidget);
      await tester.tap(find.text('تخطي'));
      await _pumpTour(tester);
      blocked.value = true;
      await tester.pump();
      blocked.value = false;
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(service.isCompleted('screen'), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('deferred tour waits for the route and enabled tab', (
    tester,
  ) async {
    final blocked = ValueNotifier(true);
    final visible = ValueNotifier(false);
    addTearDown(blocked.dispose);
    addTearDown(visible.dispose);
    final key = GlobalKey<_ReplayScreenState>();
    await tester.pumpWidget(
      _app(
        ValueListenableBuilder<bool>(
          valueListenable: blocked,
          builder: (_, blocking, child) => AppTourBlocker(
            blocking: blocking,
            child: ValueListenableBuilder<bool>(
              valueListenable: visible,
              builder: (_, enabled, child) =>
                  TickerMode(enabled: enabled, child: child!),
              child: child,
            ),
          ),
          child: _ReplayScreen(key: key),
        ),
      ),
    );
    await _pumpTour(tester);
    blocked.value = false;
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsNothing);
    final navigator = Navigator.of(key.currentContext!);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    visible.value = true;
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip, skipOffstage: false), findsNothing);
    navigator.pop();
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsOneWidget);
    key.currentState!.stopActiveTour();
    await _pumpTour(tester);
    expect(service.isCompleted('screen'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'completed tour replays repeatedly without resetting other flags',
    (tester) async {
      await service.markCompleted('screen');
      await service.markCompleted('other');
      final key = GlobalKey<_ReplayScreenState>();
      await tester.pumpWidget(_app(_ReplayScreen(key: key)));
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(_help(tester).onPressed, isNotNull);

      for (final action in ['إنهاء', 'تخطي']) {
        await tester.tap(find.byType(AppTourHelpButton));
        key.currentState!.replayTour();
        key.currentState!.replayTour();
        await _pumpTour(tester);
        expect(find.byType(AppTourTooltip), findsOneWidget);
        expect(_help(tester).onPressed, isNull);
        expect(service.isCompleted('screen'), isTrue);
        expect(service.isCompleted('other'), isTrue);
        await tester.tap(find.text(action));
        await _pumpTour(tester);
        expect(find.byType(AppTourTooltip), findsNothing);
        expect(_help(tester).onPressed, isNotNull);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'automatic launch and repeated manual requests share one overlay',
    (tester) async {
      final key = GlobalKey<_ReplayScreenState>();
      await tester.pumpWidget(_app(_ReplayScreen(key: key)));
      key.currentState!.replayTour();
      key.currentState!.replayTour();
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsOneWidget);
      expect(service.isCompleted('screen'), isFalse);
      await tester.tap(find.text('تخطي'));
      await _pumpTour(tester);
      expect(service.isCompleted('screen'), isTrue);
      expect(_help(tester).onPressed, isNotNull);
    },
  );

  testWidgets('loading disables help and becoming ready enables it', (
    tester,
  ) async {
    await service.markCompleted('screen');
    final key = GlobalKey<_ReplayScreenState>();
    await tester.pumpWidget(
      _app(_ReplayScreen(key: key, initiallyReady: false)),
    );
    await tester.pump();
    expect(_help(tester).onPressed, isNull);
    key.currentState!.replayTour();
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsNothing);
    key.currentState!.setReady(true);
    await tester.pump();
    await tester.pump();
    expect(_help(tester).onPressed, isNotNull);
    await tester.tap(find.byType(AppTourHelpButton));
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsOneWidget);
    key.currentState!.setReady(false);
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsNothing);
    expect(_help(tester).onPressed, isNull);
  });

  testWidgets(
    'dispose cancels delayed automatic launch without completing it',
    (tester) async {
      await tester.pumpWidget(
        _app(const _ReplayScreen(delay: Duration(seconds: 5))),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(_app(const SizedBox.shrink()));
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(service.isCompleted('screen'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving during preparation cannot insert a ghost overlay', (
    tester,
  ) async {
    await service.markCompleted('screen');
    final preparation = Completer<void>();
    await tester.pumpWidget(
      _app(_ReplayScreen(prepare: () => preparation.future)),
    );
    await tester.pump();
    await tester.tap(find.byType(AppTourHelpButton));
    await tester.pump();
    await tester.pumpWidget(_app(const SizedBox.shrink()));
    preparation.complete();
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pushing a route closes an active uncompleted tour', (
    tester,
  ) async {
    final key = GlobalKey<_ReplayScreenState>();
    await tester.pumpWidget(_app(_ReplayScreen(key: key)));
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsOneWidget);
    Navigator.of(key.currentContext!).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('another page')),
      ),
    );
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip, skipOffstage: false), findsNothing);
    expect(service.isCompleted('screen'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shared header selects current tab instead of last registered tab',
    (tester) async {
      await service.markCompleted('one');
      await service.markCompleted('two');
      final registry = AppTourRegistry();
      final index = ValueNotifier(0);
      addTearDown(registry.dispose);
      addTearDown(index.dispose);
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (_, active, _) => AppTourScope(
              registry: registry,
              isCurrent: () => true,
              child: Scaffold(
                appBar: AppBar(
                  leading: ListenableBuilder(
                    listenable: registry,
                    builder: (_, _) => AppTourHelpButton(
                      controller: registry[active == 0 ? 'one' : 'two'],
                    ),
                  ),
                ),
                body: IndexedStack(
                  index: active,
                  children: [
                    TickerMode(
                      enabled: active == 0,
                      child: const _ReplayScreen(
                        tourId: 'one',
                        localHelp: false,
                      ),
                    ),
                    TickerMode(
                      enabled: active == 1,
                      child: const _ReplayScreen(
                        tourId: 'two',
                        localHelp: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      for (final tab in [0, 1, 0]) {
        registry.cancelAll();
        index.value = tab;
        await tester.pump();
        await tester.pump();
        await tester.tap(find.byType(AppTourHelpButton));
        await _pumpTour(tester);
        expect(find.byType(AppTourTooltip), findsOneWidget);
        expect(
          tester.widget<AppTourTooltip>(find.byType(AppTourTooltip)).step.title,
          tab == 0 ? 'one' : 'two',
        );
      }
      registry.cancelAll();
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shipping tour starts promptly and remeasures after late ads', (
    tester,
  ) async {
    final cache = _ImageCache();
    when(
      () => cache.getFileStream(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
      ),
    ).thenAnswer((_) => const Stream<FileResponse>.empty());
    final previousCache = CachedNetworkImageProvider.defaultCacheManager;
    CachedNetworkImageProvider.defaultCacheManager = cache;
    addTearDown(() {
      CachedNetworkImageProvider.defaultCacheManager = previousCache;
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    });
    final ads = _AdsCubit();
    final updates = StreamController<List<Ad>>();
    whenListen(ads, updates.stream, initialState: <Ad>[]);
    addTearDown(updates.close);
    addTearDown(ads.close);
    final coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    getIt.registerSingleton<CoverageController>(coverage);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: BlocProvider<AdsCubit>.value(
            value: ads,
            child: const ShippingTypeSelectionScreen(),
          ),
        ),
      ),
    );
    await _pumpTour(tester); // Two seconds, not the old five-second delay.
    expect(find.byType(AppTourTooltip), findsOneWidget);
    final originalOverlay = tester.element(find.byType(AppTourTooltip));
    updates.add(const [Ad(id: 1, imgUrl: 'https://ads.invalid/shipping.webp')]);
    await _pumpTour(tester);
    expect(originalOverlay.mounted, isFalse);
    expect(find.byType(AppTourTooltip), findsOneWidget);
    expect(
      tester.widget<AppTourTooltip>(find.byType(AppTourTooltip)).step.title,
      'اختار الخدمة',
    );
    expect(service.isCompleted('shipping_type_screen_tour'), isFalse);
    await tester.tap(find.text('تخطي'));
    await _pumpTour(tester);
    expect(service.isCompleted('shipping_type_screen_tour'), isTrue);
    updates.add(const []);
    await _pumpTour(tester);
    expect(find.byType(AppTourTooltip), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'shipping tab uses shell help on the left with no back at 320px',
    (tester) async {
      await service.markCompleted('shipping_type_screen_tour');
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 667);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final ads = _AdsCubit();
      whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
      addTearDown(ads.close);
      final coverage = _Coverage();
      when(() => coverage.isCustomer).thenReturn(false);
      getIt.registerSingleton<CoverageController>(coverage);
      getIt.registerSingleton<StorageService>(
        StorageService(await SharedPreferences.getInstance()),
      );
      final registry = AppTourRegistry();
      addTearDown(registry.dispose);
      await tester.pumpWidget(
        _app(
          AppTourScope(
            registry: registry,
            isCurrent: () => true,
            child: Scaffold(
              appBar: BrandedAppBar(
                trailingActions: [
                  ListenableBuilder(
                    listenable: registry,
                    builder: (_, _) => AppTourHelpButton(
                      controller: registry['shipping_type_screen_tour'],
                    ),
                  ),
                ],
              ),
              body: BlocProvider<AdsCubit>.value(
                value: ads,
                child: const ShippingTypeSelectionScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        tester.getCenter(find.byType(AppTourHelpButton)).dx,
        lessThan(160),
      );
      expect(find.byType(BackButtonIcon), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(AppTourHelpButton))),
        TextDirection.rtl,
      );
      expect(
        tester.getSize(find.byType(AppTourHelpButton)),
        const Size(48, 48),
      );
      expect(_help(tester).tooltip, 'إعادة عرض الإرشادات');
      await tester.tap(find.byType(AppTourHelpButton));
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsOneWidget);
      expect(
        tester.widget<AppTourTooltip>(find.byType(AppTourTooltip)).step.title,
        'اختار الخدمة',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('branded header fits help, branding and two actions at 320px', (
    tester,
  ) async {
    getIt.registerSingleton<StorageService>(
      StorageService(await SharedPreferences.getInstance()),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 667);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      _app(
        Scaffold(
          appBar: BrandedAppBar(
            trailingActions: [
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.notifications_none_rounded),
              ),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.shopping_cart_outlined),
              ),
              const AppTourHelpButton(),
            ],
          ),
        ),
      ),
    );
    expect(tester.getCenter(find.byType(AppTourHelpButton)).dx, lessThan(160));
    expect(find.text('ع السريع بيلا'), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'auto-ignores unmounted and zero-size targets while keeping order and counts',
    (tester) async {
      await tester.pumpWidget(_app(const _ConditionalStepsScreen()));
      await _pumpTour(tester);

      // Step 0 (zero-size SizedBox.shrink) and step 2 (unmounted) are ignored;
      // only the 2 visible targets remain in order with 1/2 -> 2/2 counters.
      expect(find.byType(AppTourTooltip), findsOneWidget);
      var tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
      expect(tooltip.step.title, 'الأقسام');
      expect(tooltip.stepIndex, 0);
      expect(tooltip.stepCount, 2);
      expect(find.text('1/2'), findsOneWidget);

      await tester.tap(find.text('التالي'));
      await _pumpTour(tester);

      tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
      expect(tooltip.step.title, 'طلباتك الأخيرة');
      expect(tooltip.stepIndex, 1);
      expect(tooltip.stepCount, 2);
      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('إنهاء'), findsOneWidget);

      await tester.tap(find.text('إنهاء'));
      await _pumpTour(tester);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(service.isCompleted('conditional_tour'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ConditionalStepsScreen extends StatefulWidget {
  const _ConditionalStepsScreen();

  @override
  State<_ConditionalStepsScreen> createState() =>
      _ConditionalStepsScreenState();
}

class _ConditionalStepsScreenState extends State<_ConditionalStepsScreen>
    with AppTourMixin {
  final _emptyOffersKey = GlobalKey();
  final _categoriesKey = GlobalKey();
  final _unmountedKey = GlobalKey();
  final _recentOrdersKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'conditional_tour',
      steps: () => [
        AppTourStep(
          targetKey: _emptyOffersKey,
          title: 'عروض عشانك',
          description: 'يجب تجاهله عند عدم وجود عروض',
        ),
        AppTourStep(
          targetKey: _categoriesKey,
          title: 'الأقسام',
          description: 'الخطوة الأولى الظاهرة',
        ),
        AppTourStep(
          targetKey: _unmountedKey,
          title: 'قسم غير مركّب',
          description: 'يجب تجاهله تلقائياً',
        ),
        AppTourStep(
          targetKey: _recentOrdersKey,
          title: 'طلباتك الأخيرة',
          description: 'الخطوة الثانية الظاهرة',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox.shrink(key: _emptyOffersKey),
            Container(
              key: _categoriesKey,
              width: 160,
              height: 80,
              color: Colors.green,
            ),
            const SizedBox(height: 24),
            Container(
              key: _recentOrdersKey,
              width: 160,
              height: 80,
              color: Colors.blue,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplayScreen extends StatefulWidget {
  final String tourId;
  final bool initiallyReady;
  final bool localHelp;
  final Duration delay;
  final Future<void> Function()? prepare;

  const _ReplayScreen({
    super.key,
    this.tourId = 'screen',
    this.initiallyReady = true,
    this.localHelp = true,
    this.delay = Duration.zero,
    this.prepare,
  });

  @override
  State<_ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<_ReplayScreen> with AppTourMixin {
  final _target = GlobalKey();
  late bool _ready;

  @override
  void initState() {
    super.initState();
    _ready = widget.initiallyReady;
    setTourAvailable(_ready);
    startTourOnce(
      tourId: widget.tourId,
      startDelay: widget.delay,
      prepare: widget.prepare,
      steps: () => [
        AppTourStep(
          targetKey: _target,
          title: widget.tourId,
          description: 'test instructions',
        ),
      ],
    );
  }

  void setReady(bool value) => setState(() => _ready = value);

  @override
  Widget build(BuildContext context) {
    setTourAvailable(_ready);
    return Scaffold(
      appBar: widget.localHelp
          ? AppBar(leading: AppTourHelpButton(controller: tourController))
          : null,
      body: _ready
          ? Center(child: SizedBox(key: _target, width: 100, height: 100))
          : const SizedBox.shrink(),
    );
  }
}
