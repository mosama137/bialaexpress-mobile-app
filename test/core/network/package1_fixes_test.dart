import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_pricing/domain/usecases/get_pricing_usecase.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

class _FnAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  _FnAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _MockTokens extends Mock implements TokenStorage {}

class _MockCreateOrderUseCase extends Mock implements CreateOrderUseCase {}

class _MockGetPricingUseCase extends Mock implements GetPricingUseCase {}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'APP_TOKEN=test-token');
  });

  tearDown(() {
    dotenv.clean();
  });

  group('ApiClient.isBackendUp', () {
    test('uses public GET /auth/maintenance-status accurately', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      final tokens = _MockTokens();
      final client = ApiClient(tokens, storage);
      client.sessionDio.interceptors.clear();
      addTearDown(() {
        storage.dispose();
        client.dio.close(force: true);
        client.sessionDio.close(force: true);
      });

      var isMaintenance = true;
      final adapter = _FnAdapter((options) {
        expect(options.method, 'GET');
        expect(options.path, ApiEndpoints.maintenanceStatus);
        return _json({
          'success': true,
          'data': {'maintenance': isMaintenance},
        });
      });
      client.sessionDio.httpClientAdapter = adapter;

      expect(await client.isBackendUp(), isFalse);
      isMaintenance = false;
      expect(await client.isBackendUp(), isTrue);
    });

    test('falls back to protected probe when older server returns 404', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      final tokens = _MockTokens();
      when(() => tokens.getToken()).thenAnswer((_) async => 'access-token');
      final client = ApiClient(tokens, storage);
      client.sessionDio.interceptors.clear();
      addTearDown(() {
        storage.dispose();
        client.dio.close(force: true);
        client.sessionDio.close(force: true);
      });

      var fallbackStatus = 503;
      client.sessionDio.httpClientAdapter = _FnAdapter((options) {
        if (options.path == ApiEndpoints.maintenanceStatus) {
          return _json({'error': 'NOT_FOUND'}, 404);
        }
        expect(options.path, ApiEndpoints.clientBusyStatus);
        expect(options.headers['Authorization'], 'Bearer access-token');
        return _json({}, fallbackStatus);
      });

      expect(await client.isBackendUp(), isFalse);
      fallbackStatus = 200;
      expect(await client.isBackendUp(), isTrue);
    });
  });

  test('ShopCubit restores cart from disk after in-session role switch', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final historyStore = OrdersHistoryStore(prefs, storage);
    final shopCubit = ShopCubit(historyStore, _MockCreateOrderUseCase(), storage);
    addTearDown(() async {
      await shopCubit.close();
      historyStore.dispose();
      storage.dispose();
    });

    await storage.setUserRole('customer');
    shopCubit.addOrMergePlace('سوبرماركت', const [
      ShopItem(name: 'لبن', quantity: 2),
    ]);
    expect(shopCubit.state.cart, hasLength(1));

    // Role switch bumps sessionGeneration without clearing disk cart.
    storage.bumpSessionGeneration();
    expect(shopCubit.state.cart, isEmpty);
    expect(storage.getCartJson(), isNotNull);

    // Switching back to USER restores the persisted cart cleanly.
    shopCubit.restoreForCurrentSession();
    expect(shopCubit.state.cart, hasLength(1));
    expect(shopCubit.state.cart.first.name, 'سوبرماركت');
  });

  test('PricingCubit ignores in-flight failure after role switch to store', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.setUserRole('customer');
    final getPricing = _MockGetPricingUseCase();
    when(() => getPricing.call()).thenAnswer((_) async {
      await storage.setUserRole('store');
      storage.bumpSessionGeneration();
      return const Failure('Session ended');
    });

    final cubit = PricingCubit(getPricing, storage);
    addTearDown(() async {
      await cubit.close();
      storage.dispose();
    });

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cubit.state.runtimeType.toString(), 'PricingInitial');
  });

  test('OrderSummaryModel parses numeric DeliveryCost and preserves shop/item metadata', () {
    final model = OrderSummaryModel.fromJson({
      'id': 99,
      'formattedOrderId': 'SHP-99',
      'type': 'SHOPPING',
      'status': 'PENDING',
      'DeliveryCost': 25.5,
      'receiverPhone': '01000000000',
      'receiverName': 'Ahmed',
      'createdAt': '2026-12-10T10:00:00.000Z',
      'shops': [
        {
          'shopName': 'المتجر',
          'storeId': 7,
          'status': 'PENDING',
          'items': [
            {
              'itemName': 'عصير',
              'quantity': 2,
              'unit': 'علبة',
              'price': '15.00',
              'compareAtPrice': '20.00',
              'productId': 12,
            },
          ],
        },
      ],
    });

    expect(model.deliveryCost, 25.5);
    expect(model.shops.single.storeId, 7);
    expect(model.shops.single.items.single.price, '15.00');
    expect(model.shops.single.items.single.compareAtPrice, '20.00');
    expect(model.shops.single.items.single.productId, 12);
  });
}
