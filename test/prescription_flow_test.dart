import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/full_screen_image_viewer.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_item_entry_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/widgets/shop_item_tile.dart';
import 'package:tawseel/features/customer_stores/domain/entities/shop_store.dart';
import 'package:tawseel/features/customer_stores/domain/repositories/stores_repository.dart';
import 'package:tawseel/features/customer_stores/domain/usecases/get_stores_usecase.dart';
import 'package:tawseel/features/customer_stores/presentation/cubit/shop_stores_cubit.dart';
import 'package:tawseel/features/driver_home/data/collected_shops_store.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/domain/usecases/confirm_shop_collected_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/mark_order_on_the_way_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';
import 'package:tawseel/features/driver_order_details/presentation/views/active_order_details_screen.dart';

class _FakeOrderRepository implements OrderRepository {
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) async => const Success(1);

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({
    int page = 1,
    int limit = 20,
    String? status,
  }) async => const Success([]);

  @override
  Future<Result<void>> cancelOrder(int orderId) async => const Success(null);

  @override
  Future<Result<int>> checkPromoCode(String promoCode) async => const Success(0);

  @override
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId) async =>
      const Success([]);
}

class _FakeStoresRepository implements StoresRepository {
  final List<ShopStore> stores;
  _FakeStoresRepository(this.stores);

  @override
  Future<Result<List<ShopStore>>> getStores() async => Success(stores);
}

class _MockApiClient extends Mock implements ApiClient {}

class _MockDio extends Mock implements Dio {}

class _MockDriverSessionCubit extends MockCubit<DriverSessionState>
    implements DriverSessionCubit {}

class _MockConfirmShopCollectedUseCase extends Mock
    implements ConfirmShopCollectedUseCase {}

class _MockMarkOrderOnTheWayUseCase extends Mock
    implements MarkOrderOnTheWayUseCase {}

void main() {
  const rxUrl = 'https://130.110.247.98/img/temp-prescriptions/11111111-1111-4111-8111-111111111111.webp';

  setUpAll(() async {
    registerFallbackValue(RequestOptions(path: ''));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tours = AppTourService(prefs);
    await tours.markCompleted('shop_item_entry_screen_tour');
    if (getIt.isRegistered<AppTourService>()) {
      await getIt.unregister<AppTourService>();
    }
    getIt.registerSingleton<AppTourService>(tours);
  });

  test('StorageService saves, restores, and clears prescription draft per session', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);

    expect(storage.getPrescriptionDraftUrl(), isNull);
    await storage.savePrescriptionDraft(rxUrl);
    expect(storage.getPrescriptionDraftUrl(), rxUrl);

    await storage.clearSession();
    expect(storage.getPrescriptionDraftUrl(), isNull);
  });

  test('ShopCubit persists prescription in cart across simulated app restart', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final history = OrdersHistoryStore(prefs);
    final createOrder = CreateOrderUseCase(_FakeOrderRepository());

    final firstCubit = ShopCubit(history, createOrder, storage);
    firstCubit.setPrescriptionForPlace(
      'صيدلية النور',
      rxUrl,
      category: 'صيدلية',
    );
    await Future<void>.delayed(Duration.zero);
    expect(firstCubit.state.cart.length, 1);
    expect(firstCubit.state.cart.first.items.single.isPrescription, isTrue);
    expect(firstCubit.state.cart.first.items.single.imgUrl, rxUrl);
    await firstCubit.close();

    // Simulate closing and reopening the app with a fresh ShopCubit
    final reopenedCubit = ShopCubit(history, createOrder, storage);
    expect(reopenedCubit.state.cart.length, 1);
    expect(reopenedCubit.state.cart.first.name, 'صيدلية النور');
    expect(reopenedCubit.state.cart.first.items.single.imgUrl, rxUrl);
    expect(reopenedCubit.state.cart.first.items.single.isPrescription, isTrue);

    // Replacing prescription updates URL without duplicating
    const rxUrl2 = 'https://130.110.247.98/img/temp-prescriptions/22222222-2222-4222-8222-222222222222.webp';
    reopenedCubit.setPrescriptionForPlace(
      'صيدلية النور',
      rxUrl2,
      category: 'صيدلية',
    );
    expect(reopenedCubit.state.cart.first.items.length, 1);
    expect(reopenedCubit.state.cart.first.items.single.imgUrl, rxUrl2);

    reopenedCubit.removePrescriptionForPlace('صيدلية النور', category: 'صيدلية');
    expect(reopenedCubit.state.cart, isEmpty);
    await reopenedCubit.close();
  });

  test('ShopCubit.uploadPrescriptionImage uploads multipart image and returns temp-prescriptions URL', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cubit = ShopCubit(
      OrdersHistoryStore(prefs),
      CreateOrderUseCase(_FakeOrderRepository()),
      StorageService(prefs),
    );

    final tempDir = await Directory.systemTemp.createTemp('rx_upload_test_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/rx.jpg');
    await file.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0]);

    final apiClient = _MockApiClient();
    final mockDio = _MockDio();
    when(() => apiClient.dio).thenReturn(mockDio);
    when(
      () => mockDio.post<dynamic>(
        any(),
        data: any(named: 'data'),
        options: any(named: 'options'),
      ),
    ).thenAnswer(
      (_) async => Response<dynamic>(
        requestOptions: RequestOptions(path: '/client/upload-prescription'),
        statusCode: 201,
        data: {
          'success': true,
          'data': {'imgUrl': rxUrl},
        },
      ),
    );

    final result = await cubit.uploadPrescriptionImage(file.path, apiClient: apiClient);
    expect(result, isA<Success<String>>());
    expect((result as Success<String>).data, rxUrl);
    await cubit.close();
  });

  testWidgets('Pharmacy free order shows persisted prescription and opens FullScreenImageViewer on tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final shopCubit = ShopCubit(
      OrdersHistoryStore(prefs),
      CreateOrderUseCase(_FakeOrderRepository()),
      storage,
    );
    shopCubit.setPrescriptionForPlace(
      'صيدلية الشفاء',
      rxUrl,
      category: 'صيدلية',
    );

    final storesCubit = ShopStoresCubit(
      GetStoresUseCase(
        _FakeStoresRepository([
          const ShopStore(
            id: 1,
            name: 'صيدلية الشفاء',
            category: 'PHARMACY',
            isOpen: true,
          ),
        ]),
      ),
    );
    await storesCubit.load();

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider<ShopCubit>.value(value: shopCubit),
              BlocProvider<ShopStoresCubit>.value(value: storesCubit),
            ],
            child: const ShopItemEntryScreen(
              category: 'صيدلية',
              existingPlaceName: 'صيدلية الشفاء',
              existingPlaceCategory: 'صيدلية',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Reopening pharmacy with a saved prescription automatically opens Free Order and displays the preview card
    expect(find.byKey(const Key('prescription_preview_image')), findsOneWidget);
    expect(find.text('تغيير الصورة'), findsOneWidget);
    expect(find.text('حذف الروشتة'), findsOneWidget);

    await tester.tap(find.byKey(const Key('prescription_preview_image')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FullScreenImageViewer), findsOneWidget);

    await shopCubit.close();
    await storesCubit.close();
  });

  testWidgets('ShopItemTile opens FullScreenImageViewer when prescription thumbnail is tapped', (tester) async {
    const rxItem = ShopItem(
      name: kPrescriptionItemName,
      quantity: 1,
      unit: kPrescriptionItemUnit,
      imgUrl: rxUrl,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ShopItemTile(
            item: rxItem,
            category: 'صيدلية',
            onIncrement: () {},
            onDecrement: () {},
            onDelete: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(kPrescriptionItemName), findsOneWidget);
    expect(find.text('(اضغط على الصورة للتكبير)'), findsOneWidget);
    // Quantity increment/decrement controls are hidden for prescriptions
    expect(find.byIcon(Icons.add_rounded), findsNothing);

    await tester.tap(find.byType(ClipRRect).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FullScreenImageViewer), findsOneWidget);
  });

  testWidgets('Captain ActiveOrderDetailsScreen opens FullScreenImageViewer when prescription image is tapped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    if (getIt.isRegistered<CollectedShopsStore>()) {
      await getIt.unregister<CollectedShopsStore>();
    }
    if (getIt.isRegistered<ConfirmShopCollectedUseCase>()) {
      await getIt.unregister<ConfirmShopCollectedUseCase>();
    }
    if (getIt.isRegistered<MarkOrderOnTheWayUseCase>()) {
      await getIt.unregister<MarkOrderOnTheWayUseCase>();
    }
    getIt.registerSingleton<CollectedShopsStore>(CollectedShopsStore(prefs));
    getIt.registerSingleton<ConfirmShopCollectedUseCase>(_MockConfirmShopCollectedUseCase());
    getIt.registerSingleton<MarkOrderOnTheWayUseCase>(_MockMarkOrderOnTheWayUseCase());

    final sessionCubit = _MockDriverSessionCubit();
    final rxOrder = CaptainOrderEntity(
      id: 99,
      formattedOrderId: '#ORD-1099',
      type: CaptainOrderType.shopping,
      status: 'IN_PROGRESS',
      deliveryCost: 20,
      receiverName: 'عميل',
      receiverPhone: '01012345678',
      address: 'شارع النيل',
      createdAt: DateTime(2026, 12, 1),
      shoppingDetails: const CaptainShoppingDetails(
        id: 50,
        shopCount: 1,
        shops: [
          CaptainShopDetail(
            id: 10,
            shopSequence: 1,
            shopName: 'صيدلية الشفاء',
            status: 'PENDING',
            items: [
              CaptainShopItem(
                itemName: kPrescriptionItemName,
                quantity: 1,
                unit: kPrescriptionItemUnit,
                imgUrl: rxUrl,
              ),
            ],
          ),
        ],
      ),
    );
    final readyState = DriverSessionReady(
      activeOrder: rxOrder,
      activeOrders: [rxOrder],
      completedOrders: const [],
      isAvailable: true,
    );
    when(() => sessionCubit.state).thenReturn(readyState);
    when(() => sessionCubit.getOrderById('99')).thenReturn(rxOrder);
    whenListen(sessionCubit, Stream.value(readyState), initialState: readyState);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: BlocProvider<DriverSessionCubit>.value(
          value: sessionCubit,
          child: const ActiveOrderDetailsScreen(orderId: '99'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('اضغط على صورة الروشتة للتكبير'), findsOneWidget);
    await tester.tap(find.byType(ClipRRect).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FullScreenImageViewer), findsOneWidget);
    await sessionCubit.close();
  });
}
