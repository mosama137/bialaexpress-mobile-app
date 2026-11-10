import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/router/app_router.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/core/widgets/app_refresh_indicator.dart';
import 'package:tawseel/core/widgets/coverage_banner.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_cubit.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_state.dart';
import 'package:tawseel/features/customer_history/presentation/views/history_screen.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_state.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_screen.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_kiosk_screen.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_shipping_screen.dart';
import 'package:tawseel/features/customer_layout/presentation/views/customer_layout_screen.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/shipping_request_args.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_cubit.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_state.dart';
import 'package:tawseel/features/customer_profile/presentation/views/profile_screen.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_scope_screen.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_shop/presentation/shop_categories.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_category_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_item_entry_screen.dart';
import 'package:tawseel/features/customer_stores/domain/entities/shop_store.dart';
import 'package:tawseel/features/customer_stores/domain/repositories/stores_repository.dart';
import 'package:tawseel/features/customer_stores/domain/usecases/get_stores_usecase.dart';
import 'package:tawseel/features/customer_stores/presentation/cubit/shop_stores_cubit.dart';

class _HomeCubit extends MockCubit<HomeState> implements HomeCubit {}

class _AdsCubit extends MockCubit<List<Ad>> implements AdsCubit {}

class _Coverage extends Mock implements CoverageController {}

class _ShopCubit extends MockCubit<ShopState> implements ShopCubit {}

class _HistoryCubit extends MockCubit<HistoryState> implements HistoryCubit {}

class _ProfileCubit extends MockCubit<ProfileState> implements ProfileCubit {}

class _Connectivity extends MockCubit<ConnectivityState>
    implements ConnectivityCubit {}

class _Pricing extends Mock implements PricingCubit {}

class _Storage extends Mock implements StorageService {}

class _Notifications extends Mock implements NotificationStore {}

class _ImageCache extends Mock implements BaseCacheManager {}

class _FakeStoresRepository implements StoresRepository {
  final Result<List<ShopStore>> result;
  _FakeStoresRepository(this.result);

  @override
  Future<Result<List<ShopStore>>> getStores() async => result;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'tour_completed_home_screen_tour': true,
      'tour_completed_shipping_type_screen_tour': true,
      'tour_completed_shipping_scope_tour': true,
      'tour_completed_shop_item_entry_screen_tour': true,
    });
    getIt.registerSingleton<AppTourService>(
      AppTourService(await SharedPreferences.getInstance()),
    );
    final coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    getIt.registerSingleton<CoverageController>(coverage);
  });
  tearDown(() => getIt.reset());

  testWidgets(
    'phone categories use three circular columns above recent orders',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 667);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final home = _HomeCubit();
      final ads = _AdsCubit();
      whenListen(
        home,
        const Stream<HomeState>.empty(),
        initialState: const HomeLoaded([]),
      );
      whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
      when(() => home.loadRecentActivities()).thenAnswer((_) async {});
      addTearDown(home.close);
      addTearDown(ads.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MultiBlocProvider(
              providers: [
                BlocProvider<HomeCubit>.value(value: home),
                BlocProvider<AdsCubit>.value(value: ads),
              ],
              child: const HomeScreen(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final images = find.descendant(
        of: find.byType(ShopCategoryGrid),
        matching: find.byType(Image),
      );
      expect(images, findsNWidgets(kShopCategories.length));
      for (var i = 0; i < kShopCategories.length; i++) {
        final image = tester.widget<Image>(images.at(i));
        final provider = image.image is ResizeImage
            ? (image.image as ResizeImage).imageProvider
            : image.image;
        expect(
          (provider as AssetImage).assetName,
          kShopCategories[i].imageAsset,
        );
        expect(image.fit, BoxFit.cover);
        expect(
          find.ancestor(of: images.at(i), matching: find.byType(ClipOval)),
          findsOneWidget,
        );
        final size = tester.getSize(images.at(i));
        expect(size.width / size.height, closeTo(1, 0.01));
      }
      for (var i = 0; i + 1 < kShopCategories.length; i += 3) {
        final right = tester.getRect(images.at(i));
        if (i + 1 < kShopCategories.length) {
          final middle = tester.getRect(images.at(i + 1));
          expect(right.top, closeTo(middle.top, 0.01));
          expect(right.left, greaterThan(middle.right));
        }
        if (i + 2 < kShopCategories.length) {
          final left = tester.getRect(images.at(i + 2));
          expect(right.top, closeTo(left.top, 0.01));
          expect(left.right, lessThan(right.left));
        }
        if (i > 0) {
          expect(
            right.top,
            greaterThan(tester.getRect(images.at(i - 3)).bottom),
          );
        }
      }
      final recent = find.text('طلباتك الأخيرة');
      expect(find.text('تسالي ومشروبات'), findsOneWidget);
      expect(find.text('عناية شخصية'), findsOneWidget);
      expect(find.text('لب ومكسرات ومشروبات'), findsNothing);
      expect(find.text('مقلة'), findsNothing);
      expect(find.text('مأكولات مقلية'), findsNothing);
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getBottomLeft(find.byType(ShopCategoryGrid)).dy),
      );
      await tester.ensureVisible(recent);
      await tester.pumpAndSettle();
      expect(recent.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('category cart payloads and shipping bools reach their routes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final shop = _ShopCubit();
    final ads = _AdsCubit();
    final stores = ShopStoresCubit(
      GetStoresUseCase(_FakeStoresRepository(const Success([]))),
    );
    const items = [ShopItem(name: 'fixture rice', quantity: 2)];
    const cart = [
      ShopPlace(name: 'سوبرماركت', items: items),
      ShopPlace(name: 'محلات اخرى', items: items),
      ShopPlace(name: 'custom place', items: items),
    ];
    whenListen(
      shop,
      const Stream<ShopState>.empty(),
      initialState: const ShopInitial(cart: cart),
    );
    whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
    addTearDown(shop.close);
    addTearDown(ads.close);
    addTearDown(stores.close);
    Object? extra;
    String? destination;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(child: ShopCategoryGrid()),
          ),
        ),
        GoRoute(
          path: '/shipping',
          builder: (_, _) =>
              const Scaffold(body: ShippingTypeSelectionScreen()),
        ),
        GoRoute(
          path: '/customer/shop/items',
          builder: (_, state) {
            extra = state.extra;
            destination = state.uri.path;
            return const Scaffold(body: Text('destination'));
          },
        ),
        GoRoute(
          path: '/customer/shipping_request/scope',
          builder: (_, state) {
            extra = state.extra;
            destination = state.uri.path;
            return ShippingScopeScreen(
              args: state.extra is ShippingRequestArgs
                  ? state.extra! as ShippingRequestArgs
                  : const ShippingRequestArgs(),
            );
          },
        ),
        GoRoute(
          path: '/customer/shipping_request',
          builder: (_, state) {
            extra = state.extra;
            destination = state.uri.path;
            return const Scaffold(body: Text('destination'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ShopCubit>.value(value: shop),
          BlocProvider<AdsCubit>.value(value: ads),
          BlocProvider<ShopStoresCubit>.value(value: stores),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    for (final category in ['سوبرماركت', 'صيدلية', 'محلات اخرى']) {
      final card = find.descendant(
        of: find.ancestor(
          of: find.text(category),
          matching: find.byType(MergeSemantics),
        ),
        matching: find.byType(InkWell),
      );
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(destination, '/customer/shop/items');
      if (category == 'سوبرماركت') {
        expect(extra, isA<ShopItemEntryArgs>());
        final args = extra! as ShopItemEntryArgs;
        expect(args.category, category);
        expect(args.existingItems, items);
        expect(args.existingPlaceName, isNull);
      } else {
        expect(extra, category);
      }
      router.pop();
      await tester.pumpAndSettle();
    }
    expect(shop.state.cart, cart);
    router.go('/shipping');
    await tester.pumpAndSettle();
    await tester.tap(find.text('عايز أستلم حاجة'));
    await tester.pumpAndSettle();
    expect(destination, '/customer/shipping_request/scope');
    final receiverArgs = extra! as ShippingRequestArgs;
    expect(receiverArgs.role, ShippingPartyRole.receiver);
    expect(receiverArgs.isOutside, isNull);
    expect(receiverArgs.scopeHandled, isFalse);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابعت شحنة'));
    await tester.pumpAndSettle();
    expect(destination, '/customer/shipping_request/scope');
    final firstArgs = extra! as ShippingRequestArgs;
    expect(firstArgs.role, ShippingPartyRole.sender);
    expect(firstArgs.isOutside, isNull);
    expect(firstArgs.scopeHandled, isFalse);
    final inside = find.text('شحن داخل مدينة بيلا');
    final outside = find.text('شحن خارج مدينة بيلا');
    expect(inside, findsOneWidget);
    expect(outside, findsOneWidget);
    final shippingImages = find.byWidgetPredicate(
      (widget) =>
          widget is Ink &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).image?.image is AssetImage,
    );
    expect(shippingImages, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final size = tester.getSize(shippingImages.at(i));
      expect(size.width / size.height, closeTo(1.5, 0.01));
    }
    await tester.tap(inside);
    await tester.pumpAndSettle();
    var nextButton = find.widgetWithText(ElevatedButton, 'التالي');
    expect(tester.widget<ElevatedButton>(nextButton).onPressed, isNotNull);
    await tester.tap(outside);
    await tester.pumpAndSettle();
    nextButton = find.widgetWithText(ElevatedButton, 'التالي');
    expect(tester.widget<ElevatedButton>(nextButton).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('landing ads share geometry, refresh, and pause offstage', (
    tester,
  ) async {
    // Leave image decoding unresolved: layout/timers need no HTTP or disk cache.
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
    final home = _HomeCubit();
    final updates = StreamController<List<Ad>>();
    final active = ValueNotifier(true);
    whenListen(ads, updates.stream, initialState: <Ad>[]);
    whenListen(
      home,
      const Stream<HomeState>.empty(),
      initialState: const HomeLoaded([]),
    );
    when(() => ads.reload()).thenAnswer((_) async {});
    when(() => home.loadRecentActivities()).thenAnswer((_) async {});
    addTearDown(updates.close);
    addTearDown(active.dispose);
    addTearDown(ads.close);
    addTearDown(home.close);
    const fixtures = [
      Ad(id: 1, imgUrl: 'https://ads.invalid/landing-one.webp'),
      Ad(id: 2, imgUrl: 'https://ads.invalid/landing-two.webp'),
    ];
    Rect? geometry;
    for (final page in [
      const HomeScreen(),
      const ShippingTypeSelectionScreen(),
    ]) {
      active.value = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MultiBlocProvider(
              providers: [
                BlocProvider<HomeCubit>.value(value: home),
                BlocProvider<AdsCubit>.value(value: ads),
              ],
              child: ValueListenableBuilder<bool>(
                valueListenable: active,
                builder: (_, enabled, child) => Offstage(
                  offstage: !enabled,
                  child: TickerMode(enabled: enabled, child: child!),
                ),
                child: page,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(PageView), findsNothing);
      expect(find.byType(CoverageBanner), findsNothing);
      clearInteractions(home);
      for (final populated in [false, true, false]) {
        updates.add(populated ? fixtures : <Ad>[]);
        await tester.pump();
        await tester.pump();
        expect(
          find.byType(PageView),
          populated ? findsOneWidget : findsNothing,
        );
        await tester
            .widget<AppRefreshIndicator>(find.byType(AppRefreshIndicator))
            .onRefresh();
        verify(() => ads.reload()).called(1);
        if (page is HomeScreen) {
          verify(() => home.loadRecentActivities()).called(1);
        } else {
          verifyNever(() => home.loadRecentActivities());
        }
        if (!populated) continue;
        final rect = tester.getRect(find.byType(PageView));
        expect(rect.width / rect.height, closeTo(16 / 9, 0.01));
        if (geometry != null) expect(rect, geometry);
        geometry = rect;
        final controller = tester
            .widget<PageView>(find.byType(PageView))
            .controller!;
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page, closeTo(1, 0.01));
        active.value = false;
        await tester.pump();
        final pausedPage = controller.page;
        await tester.pump(const Duration(seconds: 9));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page, pausedPage);
        active.value = true;
        await tester.pump();
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page, closeTo(pausedPage! + 1, 0.01));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('actual customer router switches four tabs and retains state', (
    tester,
  ) async {
    final storage = _Storage();
    when(() => storage.isOnboardingCompleted()).thenReturn(true);
    when(() => storage.getUserRole()).thenReturn('customer');
    when(() => storage.getFullName()).thenReturn('Fixture Customer');
    getIt.registerSingleton<StorageService>(storage);
    final notifications = _Notifications();
    when(() => notifications.unreadCount).thenReturn(0);
    getIt.registerSingleton<NotificationStore>(notifications);
    getIt.registerSingleton<PricingCubit>(_Pricing());
    final connectivity = _Connectivity();
    whenListen(
      connectivity,
      const Stream<ConnectivityState>.empty(),
      initialState: const ConnectivityOnline(),
    );
    getIt.registerSingleton<ConnectivityCubit>(connectivity);
    addTearDown(connectivity.close);
    final home = _HomeCubit();
    final ads = _AdsCubit();
    final shop = _ShopCubit();
    final history = _HistoryCubit();
    final profile = _ProfileCubit();
    whenListen(
      home,
      const Stream<HomeState>.empty(),
      initialState: const HomeLoaded([]),
    );
    whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
    whenListen(
      shop,
      const Stream<ShopState>.empty(),
      initialState: const ShopInitial(
        cart: [
          ShopPlace(
            name: 'سوبرماركت',
            items: [ShopItem(name: 'saved cart item', quantity: 2)],
          ),
        ],
      ),
    );
    whenListen(
      history,
      const Stream<HistoryState>.empty(),
      initialState: const HistorySuccess([]),
    );
    // Navigation does not need the profile's separate support-network widget.
    whenListen(
      profile,
      const Stream<ProfileState>.empty(),
      initialState: const ProfileError('fixture profile unavailable'),
    );
    when(() => home.loadRecentActivities()).thenAnswer((_) async {});
    when(() => history.loadHistory()).thenAnswer((_) async {});
    when(() => profile.loadProfile()).thenAnswer((_) async {});
    getIt.registerSingleton<HomeCubit>(home);
    getIt.registerSingleton<AdsCubit>(ads);
    getIt.registerSingleton<ShopCubit>(shop);
    getIt.registerSingleton<HistoryCubit>(history);
    getIt.registerSingleton<ProfileCubit>(profile);
    final stores = ShopStoresCubit(
      GetStoresUseCase(_FakeStoresRepository(const Success([]))),
    );
    getIt.registerSingleton<ShopStoresCubit>(stores);
    addTearDown(stores.close);
    addTearDown(shop.close);
    appRouter.go('/customer/home');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: appRouter,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final shellState = tester.state(find.byType(CustomerLayoutScreen));
    final homeState = tester.state(find.byType(HomeScreen));
    const labels = ['تسوق', 'شحن', 'سجل', 'حسابي'];
    const paths = ['home', 'shipping_type', 'history', 'profile'];
    final screens = [
      HomeScreen,
      ShippingTypeSelectionScreen,
      HistoryScreen,
      ProfileScreen,
    ];
    expect(
      tester
          .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
          .items
          .map((item) => item.label),
      labels,
    );
    for (final index in [1, 2, 3, 0, 1]) {
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text(labels[index]),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        appRouter.routeInformationProvider.value.uri.path,
        '/customer/${paths[index]}',
      );
      expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        index,
      );
      expect(find.byType(screens[index]), findsOneWidget);
      expect(find.byType(BackButtonIcon), findsNothing);
      expect(tester.state(find.byType(CustomerLayoutScreen)), same(shellState));
      final context = tester.element(find.byType(screens[index]));
      expect(context.read<AdsCubit>(), same(ads));
      expect(context.read<ShopCubit>(), same(shop));
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/customer/home');
    expect(tester.state(find.byType(HomeScreen)), same(homeState));
    final category = find
        .descendant(
          of: find.byType(ShopCategoryGrid),
          matching: find.byType(InkWell),
        )
        .first;
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    final entry = tester.widget<ShopItemEntryScreen>(
      find.byType(ShopItemEntryScreen),
    );
    expect(entry.category, 'سوبرماركت');
    expect(entry.existingItems, shop.state.cart.first.items);
    expect(find.text('saved cart item'), findsOneWidget);
    appRouter.pop();
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(HomeScreen)), same(homeState));
    verify(() => home.loadRecentActivities()).called(1);
    verify(() => history.loadHistory()).called(1);
    verify(() => profile.loadProfile()).called(1);
    verifyNever(() => ads.close());
    verifyNever(() => shop.close());
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    // appRouter is module-owned; only this test mounts it.
    appRouter.dispose();
  });

  testWidgets('home tour preparation scrolls in a short large-text viewport', (
    tester,
  ) async {
    await getIt<AppTourService>().reset('home_screen_tour');
    final home = _HomeCubit();
    final ads = _AdsCubit();
    whenListen(
      home,
      const Stream<HomeState>.empty(),
      initialState: const HomeLoaded([]),
    );
    whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
    when(() => home.loadRecentActivities()).thenAnswer((_) async {});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 120,
              child: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<HomeCubit>.value(value: home),
                    BlocProvider<AdsCubit>.value(value: ads),
                  ],
                  child: const HomeScreen(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('جارٍ تجهيز الإرشادات…'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<AbsorbPointer>(find.byType(AbsorbPointer).last).absorbing,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    await home.close();
    await ads.close();
  });

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('home cards, states and orphan screens fit $size at scale 2', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Widget host(Widget child) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: child,
      );
      for (final state in <HomeState>[
        const HomeInitial(),
        const HomeLoaded([]),
        const HomeLoaded([
          HistoryOrder(
            orderId: '12345678901234567890',
            type: OrderType.shipping,
            status: 'حالة طلب طويلة للاختبار على شاشة صغيرة',
            date: '2026-10-05 12:34',
            totalPrice: 99999999.99,
            isActive: true,
          ),
        ]),
      ]) {
        final home = _HomeCubit();
        final ads = _AdsCubit();
        whenListen(home, const Stream<HomeState>.empty(), initialState: state);
        whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
        when(() => home.loadRecentActivities()).thenAnswer((_) async {});
        await tester.pumpWidget(
          host(
            Scaffold(
              body: AppContent(
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<HomeCubit>.value(value: home),
                    BlocProvider<AdsCubit>.value(value: ads),
                  ],
                  child: const HomeScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -1500),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await home.close();
        await ads.close();
      }
      for (final screen in [
        const HomeKioskScreen(),
        const HomeShippingScreen(),
      ]) {
        await tester.pumpWidget(host(screen));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
