import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_state.dart';
import 'package:tawseel/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_state.dart';
import 'package:tawseel/features/driver_earnings/presentation/views/driver_earnings_screen.dart';
import 'package:tawseel/features/driver_home/data/collected_shops_store.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/domain/repositories/captain_order_repository.dart';
import 'package:tawseel/features/driver_home/domain/usecases/confirm_shop_collected_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/mark_order_on_the_way_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';
import 'package:tawseel/features/driver_home/presentation/views/driver_layout_screen.dart';
import 'package:tawseel/features/driver_order_details/presentation/views/active_order_details_screen.dart';
import 'package:tawseel/features/driver_order_details/presentation/views/order_completion_screen.dart';
import 'package:tawseel/features/driver_profile/presentation/cubit/driver_profile_cubit.dart';
import 'package:tawseel/features/driver_profile/presentation/views/driver_profile_screen.dart';

class _Session extends Mock implements DriverSessionCubit {}

class _Stats extends Mock implements DriverStatsCubit {}

class _Profile extends Mock implements DriverProfileCubit {}

class _Repository extends Mock implements CaptainOrderRepository {}

final _longText = List.filled(
  10,
  'تعليمات طويلة للاختبار Parcel 123',
).join(' ');

CaptainOrderEntity _order({bool shopping = false, bool external = false}) =>
    CaptainOrderEntity(
      id: 41,
      formattedOrderId: 'TEST-41',
      type: shopping ? CaptainOrderType.shopping : CaptainOrderType.shipping,
      status: 'IN_PROGRESS',
      deliveryCost: 123456.75,
      collectedPrice: 987654.50,
      receiverName: _longText,
      receiverPhone: '01000000000',
      senderName: _longText,
      senderPhone: '01000000001',
      senderAddress: _longText,
      address: _longText,
      from: _longText,
      to: _longText,
      notes: _longText,
      createdAt: DateTime(2026, 10, 5),
      shippingType: external ? 'EXTERNAL' : 'INTERNAL',
      shipmentType: 'طرد',
      shoppingDetails: shopping
          ? CaptainShoppingDetails(
              id: 5,
              shopCount: 1,
              shops: [
                CaptainShopDetail(
                  id: 7,
                  shopSequence: 1,
                  shopName: _longText,
                  status: 'PENDING',
                  items: [
                    CaptainShopItem(
                      itemName: _longText,
                      quantity: 12.5,
                      unit: 'كيلوجرام',
                    ),
                  ],
                ),
              ],
            )
          : null,
    );

void main() {
  late _Session session;
  late _Stats stats;
  late _Profile profile;
  late DriverSessionState sessionState;
  late DriverStatsState statsState;
  late ProfileState profileState;
  CaptainOrderEntity? order;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repository = _Repository();
    getIt.registerSingleton<CollectedShopsStore>(CollectedShopsStore(prefs));
    getIt.registerSingleton<AppRatingService>(AppRatingService(prefs));
    getIt.registerSingleton<ConfirmShopCollectedUseCase>(
      ConfirmShopCollectedUseCase(repository),
    );
    getIt.registerSingleton<MarkOrderOnTheWayUseCase>(
      MarkOrderOnTheWayUseCase(repository),
    );
    session = _Session();
    stats = _Stats();
    profile = _Profile();
    sessionState = const DriverSessionReady(
      completedOrders: [],
      isAvailable: false,
    );
    statsState = const DriverStatsLoading();
    profileState = ProfileLoading();
    order = null;
    when(() => session.state).thenAnswer((_) => sessionState);
    when(
      () => session.stream,
    ).thenAnswer((_) => const Stream<DriverSessionState>.empty());
    when(() => session.getOrderById(any())).thenAnswer((_) => order);
    when(() => session.refreshNow()).thenAnswer((_) async {});
    when(() => stats.state).thenAnswer((_) => statsState);
    when(
      () => stats.stream,
    ).thenAnswer((_) => const Stream<DriverStatsState>.empty());
    when(() => profile.state).thenAnswer((_) => profileState);
    when(
      () => profile.stream,
    ).thenAnswer((_) => const Stream<ProfileState>.empty());
    when(() => profile.loadProfile()).thenAnswer((_) async {});
  });

  tearDown(() async => getIt.reset());

  Future<void> pump(
    WidgetTester tester,
    Widget screen,
    Size size, {
    double keyboard = 0,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Remount between mocked states rather than bypassing Cubit stream behavior.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            padding: EdgeInsets.fromLTRB(24, 24, 24, keyboard > 0 ? 0 : 20),
            viewPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: MultiBlocProvider(
          providers: [
            BlocProvider<DriverSessionCubit>.value(value: session),
            BlocProvider<DriverStatsCubit>.value(value: stats),
            BlocProvider<DriverProfileCubit>.value(value: profile),
          ],
          child: screen,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  Widget shell(Widget child) => Scaffold(body: AppContent(child: child));

  Future<void> reachable(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, maxScrolls: 150);
    await tester.pump();
    expect(finder.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  for (final size in [
    const Size(320, 640),
    const Size(640, 320),
    const Size(1280, 800),
  ]) {
    testWidgets(
      'dashboard status messages and offer actions at $size, scale 2',
      (tester) async {
        final states = <DriverSessionState>[
          const DriverSessionInitial(),
          for (final sync in AvailabilitySync.values)
            DriverSessionReady(
              completedOrders: const [],
              isAvailable: false,
              availabilitySync: sync,
            ),
          const DriverSessionReady(completedOrders: [], isAvailable: true),
          DriverSessionError(
            _longText,
            completedOrders: const [],
            isAvailable: false,
          ),
        ];
        for (final state in states) {
          sessionState = state;
          await pump(tester, shell(const DriverDashboardScreen()), size);
        }
        for (final value in [
          _order(shopping: true),
          _order(external: true),
          _order(),
        ]) {
          order = value.copyWith(status: 'PENDING');
          sessionState = DriverSessionReady(
            completedOrders: const [],
            isAvailable: true,
            availableOffer: order,
          );
          await pump(tester, shell(const DriverDashboardScreen()), size);
          await reachable(tester, find.text('قبول'));
          expect(find.text(_longText), findsNothing);
          sessionState = DriverSessionReady(
            completedOrders: const [],
            isAvailable: false,
            activeOrder: value,
          );
          await pump(tester, shell(const DriverDashboardScreen()), size);
          await reachable(
            tester,
            find.text(
              value.type == CaptainOrderType.shopping
                  ? 'عرض تفاصيل الطلب'
                  : value.shippingType == 'EXTERNAL'
                  ? 'تم التسليم للمكتب'
                  : 'تم التسليم للعميل',
            ),
          );
          if (value.type == CaptainOrderType.shipping) {
            final external = value.shippingType == 'EXTERNAL';
            await tester.tap(
              find.text(external ? 'تم التسليم للمكتب' : 'تم التسليم للعميل'),
            );
            await tester.pumpAndSettle();
            expect(
              find.text(
                external
                    ? 'هل أنت متأكد من إتمام تسليم هذا الطلب للمكتب؟'
                    : 'هل أنت متأكد من إتمام تسليم هذا الطلب للعميل؟',
              ),
              findsOneWidget,
            );
            await tester.tap(find.text('تراجع'));
            await tester.pumpAndSettle();
            verifyNever(() => session.completeActiveOrder());
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    testWidgets(
      'active detail contacts, shopping collection and completion at $size',
      (tester) async {
        for (final value in [
          _order(shopping: true),
          _order(external: true),
          _order(),
        ]) {
          order = value;
          sessionState = DriverSessionReady(
            completedOrders: const [],
            isAvailable: false,
            activeOrder: order,
          );
          await pump(
            tester,
            const ActiveOrderDetailsScreen(orderId: '41'),
            size,
          );
          await reachable(tester, find.text('01000000000'));
          final calls = find.byTooltip('اتصال');
          final expectedCalls = value.type == CaptainOrderType.shopping ? 1 : 2;
          expect(calls, findsNWidgets(expectedCalls));
          for (final element in calls.evaluate()) {
            final target = tester.getSize(find.byWidget(element.widget));
            expect(target.width, greaterThanOrEqualTo(48));
            expect(target.height, greaterThanOrEqualTo(48));
          }
          if (value.type == CaptainOrderType.shopping) {
            await reachable(tester, find.text('بيانات المستلم'));
            expect(find.text('اسم المستلم'), findsOneWidget);
            expect(find.text('رقم المستلم'), findsOneWidget);
            expect(find.text('العنوان'), findsOneWidget);

            await reachable(tester, find.text('تم'));
            final button = find.ancestor(
              of: find.text('تم'),
              matching: find.byType(ElevatedButton),
            );
            expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          }
          final action = value.type == CaptainOrderType.shopping
              ? 'حدد كل الأماكن كمُجمَّعة أولاً'
              : value.shippingType == 'EXTERNAL'
              ? 'تم التسليم للمكتب'
              : 'تم التسليم للعميل';
          await reachable(tester, find.text(action));
          await pump(tester, const OrderCompletionScreen(orderId: '41'), size);
          await reachable(tester, find.text('توصيل الطلب'));
        }
        order = null;
        await pump(
          tester,
          const ActiveOrderDetailsScreen(orderId: 'missing'),
          size,
        );
        expect(find.text('الطلب غير موجود'), findsOneWidget);
        await pump(
          tester,
          const OrderCompletionScreen(orderId: 'missing'),
          size,
        );
        expect(find.text('الطلب غير موجود'), findsOneWidget);
      },
    );

    testWidgets('earnings totals, cached, empty and error states at $size', (
      tester,
    ) async {
      for (final state in <DriverStatsState>[
        const DriverStatsLoading(),
        DriverStatsError(_longText),
        const DriverStatsLoaded([]),
        DriverStatsLoaded([
          for (final period in ['today', 'yesterday', 'this_week'])
            CaptainStatsPeriod(
              period: period,
              totalOrders: 123456,
              totalDeliveryCost: 123456789,
            ),
        ], cachedAt: DateTime(2026, 10, 5)),
      ]) {
        statsState = state;
        await pump(tester, shell(const DriverEarningsScreen()), size);
        if (state is DriverStatsLoaded && state.stats.isNotEmpty) {
          await reachable(tester, find.text('123456789 ج.م').last);
        }
      }
    });

    testWidgets('profile long fields and growing logout button at $size', (
      tester,
    ) async {
      for (final state in <ProfileState>[
        ProfileInitial(),
        ProfileLoading(),
        ProfileError(_longText),
        ProfileNameUpdateError(
          'خطأ',
          UserProfile(
            name: _longText,
            phone: '01000000000',
            address: _longText,
          ),
        ),
      ]) {
        profileState = state;
        await pump(tester, shell(const DriverProfileScreen()), size);
      }
      profileState = ProfileLoaded(
        profile: UserProfile(
          name: _longText,
          phone: '01000000000',
          address: _longText,
        ),
      );
      final logout = Completer<void>();
      when(() => profile.logout()).thenAnswer((_) => logout.future);
      await pump(tester, shell(const DriverProfileScreen()), size);
      expect(
        tester.widget<Text>(find.text('01000000000').first).textDirection,
        TextDirection.ltr,
      );
      await reachable(tester, find.text('تسجيل الخروج'));
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pump();
      await reachable(tester, find.text('جارٍ تسجيل الخروج...'));
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      logout.complete();
      await tester.pump();
    });

    testWidgets('captain tab navigation and inset targets at $size', (
      tester,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream<List<ConnectivityResult>>.empty(),
      );
      addTearDown(connectivity.close);
      getIt.registerSingleton<ConnectivityCubit>(connectivity);
      getIt.registerSingleton<StorageService>(StorageService(prefs));
      getIt.registerSingleton<NotificationStore>(NotificationStore(prefs));
      getIt.registerSingleton<DriverSessionCubit>(session);
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) =>
                DriverLayoutScreen(navigationShell: navigationShell),
            branches: [
              for (final path in ['home', 'earnings', 'profile'])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/$path',
                      builder: (context, state) =>
                          Center(child: Text('page-$path')),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
              viewPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final entry in {
        'الاجمالي': 'earnings',
        'حسابي': 'profile',
        'الرئيسية': 'home',
      }.entries) {
        final tab = find.text(entry.key);
        expect(tab.hitTestable(), findsOneWidget);
        final rect = tester.getRect(tab);
        expect(rect.bottom, lessThanOrEqualTo(size.height - 20));
        expect(rect.left, greaterThanOrEqualTo(24));
        expect(rect.right, lessThanOrEqualTo(size.width - 24));
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(find.text('page-${entry.value}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(find.byTooltip('الإشعارات'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'profile name and address dialogs stay reachable above keyboard',
    (tester) async {
      profileState = const ProfileLoaded(
        profile: UserProfile(
          name: 'اسم تجريبي',
          phone: '01000000000',
          address: 'عنوان تجريبي',
        ),
      );
      for (final address in [false, true]) {
        await pump(
          tester,
          shell(const DriverProfileScreen()),
          const Size(320, 640),
          keyboard: 220,
        );
        final edit = address
            ? find.text('عنوان تجريبي')
            : find.byTooltip('تعديل الاسم');
        await reachable(tester, edit);
        await tester.tap(edit);
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('حفظ').hitTestable(), findsOneWidget);
        expect(find.text('إلغاء').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'shopping store whatsapp share button displays only when store phone exists',
    (tester) async {
      final shoppingOrder = _order(shopping: true);
      order = shoppingOrder;
      sessionState = DriverSessionReady(
        completedOrders: const [],
        isAvailable: false,
        activeOrder: order,
      );

      // 1. Without registered whatsapp number -> share button hidden
      setCaptainStoreLookupForTesting(
        _FakeStoreLookup({}),
      );
      await pump(
        tester,
        const ActiveOrderDetailsScreen(orderId: '41'),
        const Size(360, 640),
      );
      expect(find.byTooltip('مشاركة عبر واتساب'), findsNothing);

      // 2. With registered whatsapp number -> share button visible
      final shopName = shoppingOrder.shoppingDetails!.shops.first.shopName;
      setCaptainStoreLookupForTesting(
        _FakeStoreLookup({shopName: '01012345678'}),
      );
      await pump(
        tester,
        const ActiveOrderDetailsScreen(orderId: '41'),
        const Size(360, 640),
      );
      await reachable(tester, find.byTooltip('مشاركة عبر واتساب'));
      expect(find.byTooltip('مشاركة عبر واتساب'), findsOneWidget);

      setCaptainStoreLookupForTesting(null);
    },
  );
}

class _FakeStoreLookup implements CaptainStoreLookup {
  final Map<String, String> phoneMap;
  _FakeStoreLookup(this.phoneMap);

  @override
  String? whatsappForStore(String name, {String? apiCategory}) => phoneMap[name];
}
