import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/models/internal_shipment.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/map_dio_error.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/internal_shipment_card.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/cancel_order_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_cubit.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_state.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';
import 'package:tawseel/features/customer_order_details/presentation/views/order_details_screen.dart';
import 'package:tawseel/features/customer_pricing/data/models/client_pricing_model.dart';
import 'package:tawseel/features/customer_pricing/domain/usecases/get_pricing_usecase.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/shipping_request_args.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/internal_shipping_screen.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/widgets/shipping_wizard_footer.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_screen.dart';

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('No real network in internal shipping tests');
}

/// Real checked-in images, without generating the private configuration bundle.
class _RepositoryAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (!key.startsWith('assets/') || key.split('/').contains('..')) {
      throw StateError('Unexpected test asset: $key');
    }
    return ByteData.sublistView(await File(key).readAsBytes());
  }
}

class _Profile extends Mock implements UserProfileService {}

class _Coverage extends Mock implements CoverageController {}

class _Api extends Mock implements ApiClient {}

class _Pricing extends Mock implements GetPricingUseCase {}

class _ListOrders extends Mock implements ListOrdersUseCase {}

class _CancelOrder extends Mock implements CancelOrderUseCase {}

class _CreateOrder extends Mock implements CreateOrderUseCase {}

class _Tours extends Mock implements AppTourService {}

class _Ads extends Mock implements AdsCubit {}

Map<String, dynamic> _child(int sequence, {bool completed = false}) => {
  'id': 700 + sequence,
  'sequence': sequence,
  'receiverName': 'مستلم $sequence',
  'receiverPhone': '01012345678',
  'receiverAddress': 'عنوان $sequence',
  'notes': 'وصف $sequence',
  'collectedPrice': '12.30',
  'status': completed ? 'COMPLETED' : 'PENDING',
  'deliveredAt': completed ? '2026-10-05T12:00:00.000Z' : null,
};

RemoteOrderSummary _summary(int id, {List<Map<String, dynamic>>? children}) =>
    OrderSummaryModel.fromJson({
      'id': id,
      'formattedOrderId': '#SHP-$id',
      'type': 'SHIPPING',
      'status': 'PENDING',
      'DeliveryCost': '27.14',
      'senderName': 'راسل',
      'senderPhone': '01012345678',
      'senderAddress': 'عنوان الاستلام',
      'ShippingType': 'INTERNAL',
      'vehicleType': children == null ? null : 'CAR',
      'shipments': children ?? [],
      'createdAt': '2026-10-05T12:00:00Z',
    }).toEntity();

class _Remote extends Fake implements OrderRemoteDataSource {
  ShippingVehicleCatalog catalog = const ShippingVehicleCatalog(
    enabled: true,
    vehicleTypes: ['CAR', 'TOKTOK'],
  );
  Object? catalogError;
  Object? createError;
  int catalogCalls = 0;
  int creates = 0;
  Map<String, dynamic>? payload;
  Completer<Map<String, dynamic>>? pendingCreate;
  Completer<ShippingVehicleCatalog>? pendingCatalog;
  int discount = 10;

  @override
  Future<ShippingVehicleCatalog> shippingVehicles() async {
    catalogCalls++;
    if (catalogError != null) throw catalogError!;
    return pendingCatalog == null ? catalog : await pendingCatalog!.future;
  }

  @override
  Future<int?> checkPromoCode(String code) async => discount;

  @override
  Future<Map<String, dynamic>> createOrderData(
    Map<String, dynamic> body,
  ) async {
    creates++;
    payload = body;
    if (createError != null) throw createError!;
    if (pendingCreate != null) return pendingCreate!.future;
    return response(body);
  }

  Map<String, dynamic> response(Map<String, dynamic> body) => {
    'orderId': 41,
    'shippingOrderId': 61,
    'type': 'SHIPPING',
    'DeliveryCost': '99.99',
    'workflowVersion': 2,
    'phase': 'PICKUP',
    'pickupRevision': 0,
    'originalDeliveryCost': '99.99',
    'pickupFinalizedAt': null,
    'returnsConfirmedAt': null,
    'vehicleType': body['vehicleType'],
    'shipments': (body['shipments'] as List).indexed
        .map(
          (entry) => {
            ...entry.$2 as Map<String, dynamic>,
            'id': 701 + entry.$1,
            'sequence': entry.$1 + 1,
            'status': 'PENDING',
            'deliveredAt': null,
          },
        )
        .toList(),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late StorageService storage;
  late OrdersHistoryStore store;
  late _Remote remote;
  late _Coverage coverage;
  late PricingCubit pricing;

  setUpAll(() async {
    HttpOverrides.global = _NoNetwork();
    registerFallbackValue(const CoverageDecision(CoverageStatus.disabled, 0));
    registerFallbackValue(<String, dynamic>{});
    // Keep real font metrics without building a bundle containing private .env.
    final font = FontLoader('Cairo')
      ..addFont(
        File(
          'assets/fonts/Cairo-Variable.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await font.load();
  });
  tearDownAll(() => HttpOverrides.global = null);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'راسل',
      phoneNumber: '01012345678',
      address: 'عنوان الاستلام',
    );
    store = OrdersHistoryStore(prefs);
    remote = _Remote();
    coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    final profile = _Profile();
    when(() => profile.refresh()).thenAnswer((_) async => false);
    final getPricing = _Pricing();
    when(() => getPricing()).thenAnswer(
      (_) async => Success(
        ClientPricingModel.fromJson({
          'shopping': [],
          'internal': [
            {'deliveryCost': '10.05'},
          ],
          'external': [],
        }).toEntity(),
      ),
    );
    pricing = PricingCubit(getPricing);
    getIt.registerSingleton<OrderRemoteDataSource>(remote);
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<OrdersHistoryStore>(store);
    getIt.registerSingleton<UserProfileService>(profile);
    getIt.registerSingleton<CoverageController>(coverage);
  });

  tearDown(() async {
    await pricing.close();
    await getIt.reset();
  });

  Future<void> pumpForm(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    bool settle = true,
    ShippingPartyRole role = ShippingPartyRole.sender,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (!getIt.isRegistered<AppTourService>()) {
      final tours = AppTourService(prefs);
      await tours.markCompleted('internal_shipping_request_screen_tour');
      for (var step = 0; step < 4; step++) {
        await tours.markCompleted('internal_shipping_step_${step}_tour');
      }
      getIt.registerSingleton<AppTourService>(tours);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          fontFamily: 'Cairo',
          splashFactory: InkSplash.splashFactory,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: BlocProvider.value(
          value: pricing,
          child: InternalShippingScreen(args: ShippingRequestArgs(role: role)),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.byKey(ValueKey(label)),
    matching: find.byType(TextField),
    matchRoot: true,
  );

  Finder summaryRow(String label, String value) => find.byWidgetPredicate(
    (widget) =>
        widget is ShippingSummaryRow &&
        widget.label == label &&
        widget.value == value,
  );

  Finder footerSummaryRow(String label, String value) => find.descendant(
    of: find.byType(ShippingWizardFooter),
    matching: summaryRow(label, value),
  );

  Future<void> dismissSnackBar(WidgetTester tester) async {
    if (find.byType(SnackBar).evaluate().isNotEmpty) {
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }
  }

  Future<void> pressNext(WidgetTester tester) async {
    await dismissSnackBar(tester);
    final target = find.text('التالي').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> pressPrevious(WidgetTester tester) async {
    await dismissSnackBar(tester);
    final target = find.text('السابق').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> goToShipments(WidgetTester tester) async {
    if (find.text('اسم المستلم').evaluate().isNotEmpty) return;
    if (find.text('المراجعة').evaluate().isNotEmpty) {
      await pressPrevious(tester);
      return;
    }
    await pressNext(tester);
  }

  Future<void> goToReview(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      if (find.text('تأكيد الشحن').evaluate().isNotEmpty) return;
      await pressNext(tester);
    }
  }

  Future<void> enter(
    WidgetTester tester,
    String label,
    String text, {
    int index = 0,
  }) async {
    const shipmentLabels = {
      'اسم المستلم',
      'رقم المستلم',
      'عنوان المستلم',
      'وصف الشحنة وملاحظات التوصيل',
      'مبلغ التحصيل',
    };
    if (shipmentLabels.contains(label) && field(label).evaluate().isEmpty) {
      await goToShipments(tester);
    }
    final target = field(label).at(index);
    await tester.ensureVisible(target);
    await tester.enterText(target, text);
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    if (text == 'ابعت شحنة لعميل آخر' && find.text(text).evaluate().isEmpty) {
      await goToShipments(tester);
    }
    if (text == 'تأكيد الشحن' && find.text(text).evaluate().isEmpty) {
      await goToReview(tester);
      if (find.text(text).evaluate().isEmpty) return;
    }
    final target = text == 'اختر المركبة'
        ? find.byType(DropdownButtonFormField<String>)
        : text == 'حذف الشحنة'
        ? find.byTooltip(text).last
        : find.text(text).last;
    await tester.ensureVisible(target);
    // Scrolling invalidates the painted hit-test positions until the next frame.
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, {int count = 1}) async {
    await goToShipments(tester);
    for (var i = 0; i < count; i++) {
      await enter(tester, 'اسم المستلم', 'مستلم $i', index: i);
      await enter(tester, 'رقم المستلم', '01012345678', index: i);
      await enter(tester, 'عنوان المستلم', 'عنوان المستلم $i', index: i);
      await enter(
        tester,
        'وصف الشحنة وملاحظات التوصيل',
        'وصف الشحنة $i',
        index: i,
      );
      await enter(tester, 'مبلغ التحصيل', '12.30', index: i);
    }
    if (find.byType(DropdownButtonFormField<String>).evaluate().isEmpty) {
      await pressNext(tester);
    }
    await tapText(tester, 'اختر المركبة');
    await tapText(tester, 'سيارة');
  }

  Future<void> fillReceiver(WidgetTester tester) async {
    await goToShipments(tester);
    await enter(tester, 'اسم المستلم', 'مستلم');
    await enter(tester, 'رقم المستلم', '01012345678');
    await enter(tester, 'عنوان المستلم', 'عنوان المستلم');
    await enter(tester, 'وصف الشحنة وملاحظات التوصيل', 'وصف');
    await enter(tester, 'مبلغ التحصيل', '12.30');
  }

  test('integer cents and final-total half-up rounding match server', () {
    expect(moneyCents('10.05'), 1005);
    expect(centsMoney(internalDeliveryCents(1005, 3, discount: 10)), '27.14');
    expect(internalDeliveryCents(1, 1, discount: 50), 1);
    expect(internalDeliveryCents(1005, 6, discount: 100), 0);
    expect(moneyCents('99999999.99'), 9999999999);
    for (final invalid in [
      '01',
      '-1',
      '1e2',
      '1.234',
      '1,20',
      '',
      '100000000.00',
    ]) {
      expect(() => moneyCents(invalid), throwsFormatException);
    }
  });

  test(
    'catalog keeps only server options, deduplicates, rejects unknown types',
    () {
      final catalog = ShippingVehicleCatalog.fromJson({
        'enabled': true,
        'vehicleTypes': ['CAR', 'CAR'],
      });
      expect(catalog.vehicleTypes, ['CAR']);
      expect(shippingVehicleLabel('MOTORCYCLE'), 'موتوسيكل');
      expect(shippingVehicleLabel('TOKTOK'), 'توك توك');
      expect(
        () => ShippingVehicleCatalog.fromJson({
          'enabled': true,
          'vehicleTypes': ['VAN'],
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'wire and both caches retain fixed sequence, child status, money and sender',
    () async {
      final summary = _summary(
        41,
        children: [_child(2, completed: true), _child(1)],
      );
      expect(summary.shipments.map((s) => s.sequence), [1, 2]);
      final cachedSummary = RemoteOrderSummary.fromJson(summary.toJson());
      expect(cachedSummary, summary);
      final order = HistoryOrder.fromJson(
        cachedSummary.toHistoryOrder().toJson(),
      );
      final details = order.details as ShippingOrderDetails;
      expect(details.shipments[1].deliveredAt, DateTime.utc(2026, 10, 5, 12));
      expect(details.collectionTotalCents, 2460);
      expect(details.senderAddress, 'عنوان الاستلام');
      expect(details.vehicleType, 'CAR');
      expect(order.canCancel, isFalse);
      store.addOrder(
        orderId: 41,
        type: order.type,
        totalPrice: order.totalPrice,
        details: details,
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (OrdersHistoryStore(prefs).detailFor(41)!.details
                as ShippingOrderDetails)
            .shipments,
        details.shipments,
      );
    },
  );

  test('legacy shipping caches without children still decode', () {
    final details = ShippingOrderDetails.fromJson({
      'receiverName': 'قديم',
      'receiverPhone': '01012345678',
      'shipmentType': 'طرد',
      'collectionPrice': 10.5,
      'routeFrom': 'أ',
      'routeTo': 'ب',
    });
    expect(details.shipments, isEmpty);
    expect(details.vehicleType, isNull);
    expect(details.shipmentType, 'طرد');
    expect(
      RemoteOrderSummary.fromJson(
        _summary(1).toJson()..remove('shipments'),
      ).shipments,
      isEmpty,
    );
  });

  test(
    'history never replaces fresh child array with old local detail',
    () async {
      store.addOrder(
        orderId: 41,
        type: OrderType.shipping,
        totalPrice: 5,
        details: const ShippingOrderDetails(
          receiverName: 'قديم',
          receiverPhone: '123',
        ),
      );
      final list = _ListOrders();
      when(() => list(page: 1, limit: 20)).thenAnswer(
        (_) async => Success([
          _summary(41, children: [_child(1), _child(2)]),
        ]),
      );
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      final cubit = HistoryCubit(
        list,
        _CancelOrder(),
        store,
        CacheStore(prefs),
        connectivity,
      );
      await cubit.loadHistory();
      final details =
          (cubit.state as HistorySuccess).orders.single.details
              as ShippingOrderDetails;
      expect(details.shipments.length, 2);
      expect(details.senderName, 'راسل');
      await cubit.close();
      await connectivity.close();
    },
  );

  test('detail lookup pages existing endpoint beyond latest twenty', () async {
    final list = _ListOrders();
    when(() => list(page: 1, limit: 20)).thenAnswer(
      (_) async => Success(List.generate(20, (i) => _summary(i + 100))),
    );
    when(() => list(page: 2, limit: 20)).thenAnswer(
      (_) async => Success([
        _summary(41, children: [_child(1)]),
      ]),
    );
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    final cubit = OrderDetailsCubit(
      store,
      list,
      CacheStore(prefs),
      connectivity,
    );
    await cubit.loadOrderDetails('41');
    expect((cubit.state as OrderDetailsSuccess).order.orderId, '41');
    expect((cubit.state as OrderDetailsSuccess).cachedAt, isNull);
    verify(() => list(page: 2, limit: 20)).called(1);
    await cubit.close();
    await connectivity.close();
  });

  test(
    'datasource full creation preserves old ID return and fresh coverage per request',
    () async {
      final api = _Api();
      final dio = Dio();
      when(() => api.dio).thenReturn(dio);
      var checks = 0;
      when(() => coverage.checkForOrder()).thenAnswer(
        (_) async => CoverageDecision(CoverageStatus.available, 8, {
          'latitude': ++checks,
          'longitude': 0,
        }),
      );
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'success': true,
                  'data': {
                    'orderId': 41,
                    'shippingOrderId': 61,
                    'type': 'SHIPPING',
                    'DeliveryCost': '27.14',
                    'vehicleType': 'CAR',
                    'shipments': [_child(1)],
                  },
                },
              ),
            );
          },
        ),
      );
      final source = OrderRemoteDataSourceImpl(api, coverage);
      final original = <String, dynamic>{
        'orderType': 'SHIPPING',
        'location': {'latitude': -1},
      };
      final data = await source.createOrderData(original);
      expect(data['DeliveryCost'], '27.14');
      expect(await source.createOrder({'orderType': 'SHOPPING'}), 41);
      expect(checks, 2);
      expect((requests[0].data as Map)['location']['latitude'], 1);
      expect((requests[1].data as Map)['location']['latitude'], 2);
      expect(original['location'], {'latitude': -1});
      expect(requests.first.path, ApiEndpoints.orderClient);
      expect(requests.first.extra[ApiClient.sessionGenerationKey], 8);
      dio.close();
    },
  );

  test('coverage rejection never sends create request', () async {
    final api = _Api();
    when(
      () => coverage.checkForOrder(),
    ).thenThrow(const CoverageBlocked(CoverageStatus.outside));
    final source = OrderRemoteDataSourceImpl(api, coverage);
    await expectLater(
      source.createOrderData({}),
      throwsA(isA<CoverageBlocked>()),
    );
    verifyNever(() => api.dio);
  });

  test(
    'known shipment and promo errors use Arabic, unrelated errors retain fallback',
    () {
      String message(String code, String english) {
        final request = RequestOptions(path: ApiEndpoints.orderClient);
        return mapDioError(
          DioException(
            requestOptions: request,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: request,
              statusCode: 409,
              data: {'error': code, 'message': english},
            ),
          ),
        );
      }

      const translations = {
        'INTERNAL_SHIPMENTS_DISABLED': 'الشحن الداخلي الجديد غير متاح حاليًا',
        'UNAVAILABLE_VEHICLE':
            'المركبة المختارة لم تعد متاحة. حدّث قائمة المركبات واختر من جديد.',
        'PRICING_UNAVAILABLE': 'سعر الشحن الداخلي غير متاح حاليًا',
        'INVALID_BODY':
            'بيانات الطلب غير صالحة أو كبيرة جدًا. راجع البيانات واختصر العناوين والأوصاف.',
        'PROMO_USAGE_CONFLICT':
            'لا يمكن استخدام هذا الكود لهذا الحساب. راجع كود الخصم.',
        'INVALID_PROMOCODE': 'كود الخصم غير صالح أو لم يعد متاحًا للاستخدام',
        'PROMO_LIMIT_REACHED': 'وصلت للحد المسموح لاستخدام كود الخصم',
        'SHIPMENT_ALREADY_COMPLETED':
            'لا يمكن إلغاء الطلب أو تغيير الكابتن بعد توصيل إحدى الشحنات. حدّث حالة الطلب.',
      };
      for (final entry in translations.entries) {
        expect(message(entry.key, 'English backend detail'), entry.value);
      }
      expect(message('FORBIDDEN', 'Invalid Token'), 'Invalid Token');
      expect(message('FUTURE_ERROR', 'Unmapped detail'), 'Unmapped detail');
    },
  );

  testWidgets('receiver completion sheet opens for incomplete saved profile', (
    tester,
  ) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'راسل',
      phoneNumber: '123',
      address: '',
    );
    await pumpForm(tester, role: ShippingPartyRole.receiver);
    await tester.enterText(field('اسم الراسل'), 'مرسل');
    await tester.enterText(field('رقم الراسل'), '01098765432');
    await tester.enterText(field('عنوان الاستلام'), 'عنوان الراسل');
    await pressNext(tester);
    expect(find.text('استكمال بيانات الاستلام'), findsOneWidget);
    expect(find.text('تفاصيل الشحنة'), findsNothing);
  });

  testWidgets('receiver hides own data card and advances with saved profile', (
    tester,
  ) async {
    await pumpForm(tester, role: ShippingPartyRole.receiver);
    expect(find.text('تفاصيل الاستلام'), findsOneWidget);
    expect(find.text('بيانات الاستلام (أنت)'), findsNothing);
    expect(find.text('بيانات الراسل (الطرف الآخر)'), findsOneWidget);
    await tester.enterText(field('اسم الراسل'), 'مرسل');
    await tester.enterText(field('رقم الراسل'), '01098765432');
    await tester.enterText(field('عنوان الاستلام'), 'عنوان الراسل');
    await pressNext(tester);
    expect(find.text('تفاصيل الشحنة'), findsOneWidget);
    expect(find.text('استكمال بيانات الاستلام'), findsNothing);
  });

  testWidgets('receiver submits hidden collection amount as zero', (
    tester,
  ) async {
    await pumpForm(tester, role: ShippingPartyRole.receiver);
    await enter(tester, 'اسم الراسل', 'مرسل');
    await enter(tester, 'رقم الراسل', '01098765432');
    await enter(tester, 'عنوان الاستلام', 'عنوان الراسل');
    await pressNext(tester);
    await enter(tester, 'وصف الشحنة المطلوب جلبها', 'وصف الشحنة');
    await tapText(tester, 'اختر المركبة');
    await tapText(tester, 'سيارة');
    await tapText(tester, 'تأكيد الشحن');
    expect(find.text('راجع بيانات الشحنات'), findsNothing);
    expect(remote.creates, 1);
    expect(remote.payload!['shipments'], hasLength(1));
    expect(
      (remote.payload!['shipments'] as List).single,
      containsPair('collectedPrice', '0.00'),
    );
    expect(find.byType(InternalShipmentCard), findsOneWidget);
  });

  testWidgets(
    'home shows cents for child orders while legacy shipping and shopping stay rounded',
    (tester) async {
      final list = _ListOrders();
      when(() => list(page: 1, limit: 3)).thenAnswer(
        (_) async => Success([
          _summary(41, children: [_child(1)]),
          _summary(42),
          RemoteOrderSummary.fromJson(
            _summary(43).toJson()..['type'] = 'SHOPPING',
          ),
        ]),
      );
      final home = HomeCubit(list, store);
      final ads = _Ads();
      when(() => ads.state).thenReturn(const <Ad>[]);
      when(() => ads.stream).thenAnswer((_) => const Stream<List<Ad>>.empty());
      final tours = _Tours();
      when(() => tours.isCompleted(any())).thenReturn(true);
      getIt.registerSingleton<AppTourService>(tours);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(splashFactory: InkSplash.splashFactory),
          builder: (context, child) =>
              DefaultAssetBundle(bundle: _RepositoryAssets(), child: child!),
          home: MultiBlocProvider(
            providers: [
              BlocProvider<HomeCubit>.value(value: home),
              BlocProvider<AdsCubit>.value(value: ads),
            ],
            child: const Scaffold(body: HomeScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('27.14 ج.م'), findsOneWidget);
      expect(find.text('27 ج.م'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await home.close();
    },
  );

  test(
    'failed detail refresh labels creation snapshot without inventing a fresh timestamp',
    () async {
      store.addOrder(
        orderId: 41,
        type: OrderType.shipping,
        totalPrice: 27.14,
        details: _summary(41, children: [_child(1)]).toHistoryOrder().details!,
      );
      final list = _ListOrders();
      when(
        () => list(page: 1, limit: 20),
      ).thenAnswer((_) async => const Failure('offline'));
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      final cubit = OrderDetailsCubit(
        store,
        list,
        CacheStore(prefs),
        connectivity,
      );
      await cubit.loadOrderDetails('41');
      final state = cubit.state as OrderDetailsSuccess;
      expect(state.isLocalSnapshot, isTrue);
      expect(state.cachedAt, isNull);
      await cubit.close();
      await connectivity.close();
    },
  );

  test('external shipping keeps its existing flat payload and price', () async {
    final create = _CreateOrder();
    Map<String, dynamic>? body;
    when(() => create(any())).thenAnswer((invocation) async {
      body = invocation.positionalArguments.single as Map<String, dynamic>;
      return const Success(42);
    });
    final cubit = ShippingCubit(store, create)..init(true);
    await cubit.submitShippingRequest(
      receiverName: 'مستلم',
      receiverPhone: '01012345678',
      senderName: 'راسل',
      senderPhone: '01012345678',
      senderAddress: 'عنوان',
      routeFrom: 'بيلا',
      routeTo: 'المنصورة',
      shipmentType: 'طرد',
      notes: 'وصف',
      deliveryCost: 20.50,
      collectedPrice: 12.30,
    );
    expect(body, {
      'orderType': 'SHIPPING',
      'ShippingType': 'EXTERNAL',
      'ShipmentType': 'طرد',
      'deliveryCost': '20.50',
      'collectedPrice': '12.30',
      'from': 'بيلا',
      'to': 'المنصورة',
      'receiverName': 'مستلم',
      'receiverPhone': '01012345678',
      'senderName': 'راسل',
      'senderPhone': '01012345678',
      'senderAddress': 'عنوان',
      'notes': 'وصف',
    });
    await cubit.close();
  });

  for (final pending in [true, false]) {
    testWidgets('detail reminder only while pending: $pending', (tester) async {
      final list = _ListOrders();
      final summary = _summary(41, children: [_child(2), _child(1)]);
      final json = summary.toJson()
        ..['status'] = pending ? 'PENDING' : 'IN_PROGRESS';
      when(
        () => list(page: 1, limit: 20),
      ).thenAnswer((_) async => Success([RemoteOrderSummary.fromJson(json)]));
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      final cubit = OrderDetailsCubit(
        store,
        list,
        CacheStore(prefs),
        connectivity,
      );
      final tours = _Tours();
      when(() => tours.isCompleted(any())).thenReturn(true);
      getIt.registerSingleton<AppTourService>(tours);
      await cubit.loadOrderDetails('41');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(splashFactory: InkSplash.splashFactory),
          home: BlocProvider.value(
            value: cubit,
            child: const OrderDetailsScreen(orderId: '41'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(shipmentReminderTitle),
        pending ? findsOneWidget : findsNothing,
      );
      expect(find.text('الشحنة ١'), findsOneWidget);
      expect(find.text('الشحنة ٢'), findsOneWidget);
      expect(find.text('24.60 ج.م'), findsOneWidget);
      expect(find.text('سيارة'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
      await connectivity.close();
    });
  }

  testWidgets(
    'vehicle is required and catalog refresh clears an unavailable selection',
    (tester) async {
      await pumpForm(tester);
      await fill(tester);
      remote.catalog = const ShippingVehicleCatalog(
        enabled: true,
        vehicleTypes: ['TOKTOK'],
      );
      await pricing.load(force: true);
      await tester.pumpAndSettle();
      await tapText(tester, 'تأكيد الشحن');
      expect(remote.creates, 0);
      expect(find.text('اختيار المركبة مطلوب'), findsOneWidget);
      expect(find.text('اختار المركبة المناسبة للشحنة'), findsOneWidget);
      expect(find.text('سيارة'), findsNothing);
    },
  );

  testWidgets(
    'Cairo inputs are compact and addresses and notes grow from one to two lines',
    (tester) async {
      await pumpForm(tester);
      Future<void> checkInputs() async {
        for (final input in [
          find.byType(TextField),
          find.byType(DropdownButtonFormField<String>),
        ]) {
          for (var i = 0; i < input.evaluate().length; i++) {
            expect(
              tester.getSize(input.at(i)).height,
              inInclusiveRange(48, 60),
            );
          }
        }
      }

      Future<void> checkMultiline(String label) async {
        final input = field(label);
        final widget = tester.widget<TextField>(input);
        expect(widget.minLines, 1);
        expect(widget.maxLines, 2);
        await enter(tester, label, 'عنوان');
        final oneLineHeight = tester.getSize(input).height;
        await enter(
          tester,
          label,
          List.filled(8, 'تفاصيل المبنى والشارع').join(' '),
        );
        final twoLineHeight = tester.getSize(input).height;
        expect(twoLineHeight, greaterThan(oneLineHeight));
        await enter(tester, label, 'عنوان أول\nعنوان ثان\nعنوان ثالث');
        expect(tester.getSize(input).height, closeTo(twoLineHeight, 1));
        await enter(tester, label, 'عنوان');
        expect(tester.getSize(input).height, closeTo(oneLineHeight, 1));
      }

      await checkInputs();
      expect(
        tester.widget<TextField>(field('رقم الراسل')).textDirection,
        TextDirection.ltr,
      );
      await checkMultiline('عنوان الاستلام');

      await goToShipments(tester);
      await checkInputs();
      for (final label in ['رقم المستلم', 'مبلغ التحصيل']) {
        expect(
          tester.widget<TextField>(field(label)).textDirection,
          TextDirection.ltr,
        );
      }
      for (final label in ['عنوان المستلم', 'وصف الشحنة وملاحظات التوصيل']) {
        await checkMultiline(label);
      }

      await enter(tester, 'اسم المستلم', 'مستلم');
      await enter(tester, 'رقم المستلم', '01012345678');
      await enter(tester, 'مبلغ التحصيل', '12.30');
      await checkInputs();
      final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(dropdown.isDense, isTrue);
      expect(dropdown.itemHeight, isNull);
      expect(
        tester.widget<TextField>(field('كود الخصم')).textDirection,
        TextDirection.ltr,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small form keeps the sender label and red header-only delete down to one draft',
    (tester) async {
      await pumpForm(tester, size: const Size(320, 568));
      expect(find.text('الراسل'), findsOneWidget);
      await goToShipments(tester);
      expect(summaryRow('عدد الشحنات', '1'), findsNothing);
      expect(find.byTooltip('حذف الشحنة'), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      await fill(tester, count: 3);
      expect(find.text('التالي').hitTestable(), findsOneWidget);
      expect(summaryRow('عدد الشحنات', '3'), findsNothing);
      expect(find.text('حذف الشحنة'), findsNothing);
      expect(find.byTooltip('حذف الشحنة'), findsNWidgets(3));
      final deletes = find.widgetWithIcon(IconButton, Icons.delete_outline);
      for (var i = 0; i < 3; i++) {
        final title = find.text('الشحنة ${shipmentNumber(i + 1)}');
        final row = find.ancestor(of: title, matching: find.byType(Row)).first;
        final button = deletes.at(i);
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expect(find.descendant(of: row, matching: button), findsOneWidget);
        expect(
          tester.getCenter(button).dy,
          closeTo(tester.getCenter(title).dy, 1),
        );
        expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        expect(tester.widget<IconButton>(button).color, AppColors.error);
        expect(tester.widget<IconButton>(button).tooltip, 'حذف الشحنة');
        expect(button.hitTestable(), findsOneWidget);
      }
      final retained = <String, TextEditingController>{
        for (final label in [
          'اسم المستلم',
          'رقم المستلم',
          'عنوان المستلم',
          'وصف الشحنة وملاحظات التوصيل',
          'مبلغ التحصيل',
        ])
          label: tester.widget<TextField>(field(label).last).controller!,
      };
      final values = retained.map(
        (label, controller) => MapEntry(label, controller.text),
      );
      await tester.ensureVisible(deletes.at(1));
      await tester.pumpAndSettle();
      await tester.tap(deletes.at(1));
      await tester.pumpAndSettle();
      for (final entry in retained.entries) {
        final controller = tester
            .widget<TextField>(field(entry.key).last)
            .controller!;
        expect(controller, same(entry.value));
        expect(controller.text, values[entry.key]);
      }
      expect(summaryRow('عدد الشحنات', '2'), findsNothing);
      await tapText(tester, 'حذف الشحنة');
      expect(field('اسم المستلم'), findsOneWidget);
      expect(
        tester.widget<TextField>(field('اسم المستلم')).controller!.text,
        'مستلم 0',
      );
      expect(find.text('الشحنة ١'), findsOneWidget);
      expect(summaryRow('عدد الشحنات', '1'), findsNothing);
      expect(find.byTooltip('حذف الشحنة'), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      await pressPrevious(tester);
      expect(
        tester.widget<TextField>(field('اسم الراسل')).controller!.text,
        'راسل',
      );
      expect(
        tester.widget<TextField>(field('عنوان الاستلام')).controller!.text,
        'عنوان الاستلام',
      );
      expect(find.text('الراسل').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'one card initially, seventh attempt retains data, removal allows another',
    (tester) async {
      await pumpForm(tester);
      await goToShipments(tester);
      expect(find.text('الشحنة ١'), findsOneWidget);
      expect(find.text('نوع الشحنة'), findsNothing);
      expect(find.text(shipmentReminderTitle), findsNothing);
      await enter(tester, 'اسم المستلم', 'لا تفقد البيانات');
      for (var i = 0; i < 5; i++) {
        await tapText(tester, 'ابعت شحنة لعميل آخر');
      }
      expect(find.text('الشحنة ٦'), findsOneWidget);
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      expect(find.text(shipmentLimitMessage), findsOneWidget);
      expect(field('اسم المستلم'), findsNWidgets(6));
      expect(
        tester.widget<TextField>(field('اسم المستلم').first).controller!.text,
        'لا تفقد البيانات',
      );
      await tapText(tester, 'حذف الشحنة');
      expect(field('اسم المستلم'), findsNWidgets(5));
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      expect(field('اسم المستلم'), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['disabled', 'empty', 'absent', 'network']) {
    testWidgets('$mode catalog blocks new internal submit without fallback', (
      tester,
    ) async {
      if (mode == 'disabled') {
        remote.catalog = const ShippingVehicleCatalog(
          enabled: false,
          vehicleTypes: [],
        );
      }
      if (mode == 'empty') {
        remote.catalog = const ShippingVehicleCatalog(
          enabled: true,
          vehicleTypes: [],
        );
      }
      if (mode == 'absent' || mode == 'network') {
        final request = RequestOptions(
          path: ApiEndpoints.clientShippingVehicles,
        );
        remote.catalogError = DioException(
          requestOptions: request,
          type: mode == 'network'
              ? DioExceptionType.connectionError
              : DioExceptionType.badResponse,
          response: mode == 'absent'
              ? Response(requestOptions: request, statusCode: 404)
              : null,
        );
      }
      await pumpForm(tester);
      await fillReceiver(tester);
      expect(remote.creates, 0);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      if (mode == 'disabled') {
        expect(
          find.text('الشحن الداخلي الجديد غير متاح حاليًا'),
          findsOneWidget,
        );
      }
      if (mode == 'empty') {
        expect(
          find.text('لا توجد مركبات متاحة للشحن الداخلي حاليًا'),
          findsOneWidget,
        );
      }
      await tapText(tester, 'التالي');
      expect(find.text('المراجعة'), findsNothing);
      expect(remote.creates, 0);
    });
  }

  testWidgets('loading catalog is distinct and blocks submission', (
    tester,
  ) async {
    remote.pendingCatalog = Completer<ShippingVehicleCatalog>();
    await pumpForm(tester, settle: false);
    await tester.pump();
    Future<void> next() async {
      await tester.tap(find.text('التالي').last);
      await tester.pump();
    }

    await next();
    await enter(tester, 'اسم المستلم', 'مستلم');
    await enter(tester, 'رقم المستلم', '01012345678');
    await enter(tester, 'عنوان المستلم', 'عنوان المستلم');
    await enter(tester, 'وصف الشحنة وملاحظات التوصيل', 'وصف');
    await enter(tester, 'مبلغ التحصيل', '12.30');
    await next();
    expect(
      tester
          .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'التالي'))
          .onPressed,
      isNotNull,
    );
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(remote.creates, 0);
    remote.pendingCatalog!.complete(remote.catalog);
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  testWidgets(
    'required pickup, description, exact vehicle and collection validation',
    (tester) async {
      await pumpForm(tester);
      await enter(tester, 'عنوان الاستلام', '');
      await pressNext(tester);
      expect(find.text('هذا الحقل مطلوب'), findsWidgets);
      await enter(tester, 'عنوان الاستلام', 'عنوان الاستلام');
      await goToShipments(tester);
      await enter(tester, 'اسم المستلم', 'مستلم');
      await enter(tester, 'رقم المستلم', '01012345678');
      await enter(tester, 'عنوان المستلم', 'عنوان المستلم');
      await enter(tester, 'مبلغ التحصيل', '1.234');
      await enter(tester, 'وصف الشحنة وملاحظات التوصيل', '');
      await pressNext(tester);
      expect(find.text('هذا الحقل مطلوب'), findsOneWidget);
      expect(
        find.text('أدخل مبلغًا صحيحًا بحد أقصى منزلتين عشريتين'),
        findsOneWidget,
      );
      await tapText(tester, 'تأكيد الشحن');
      expect(remote.creates, 0);
    },
  );

  testWidgets(
    'six large-text drafts survive IME resize and long validation errors wrap',
    (tester) async {
      await pumpForm(tester, size: const Size(320, 568), scale: 2);
      addTearDown(tester.view.resetViewInsets);
      for (var i = 1; i < 6; i++) {
        await tapText(tester, 'ابعت شحنة لعميل آخر');
      }
      await fill(tester, count: 6);
      final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(dropdown.isDense, isTrue);
      expect(dropdown.itemHeight, isNull);
      await enter(
        tester,
        'عنوان المستلم',
        'عنوان طويل للمستلم مع تفاصيل المبنى والشارع ومكان التسليم',
        index: 5,
      );
      await enter(tester, 'مبلغ التحصيل', '1.234', index: 5);
      await tapText(tester, 'تأكيد الشحن');
      final error = find.text('أدخل مبلغًا صحيحًا بحد أقصى منزلتين عشريتين');
      await tester.ensureVisible(error);
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(remote.creates, 0);
      // Settling frames does not expire the earlier validation snackbar's timer.
      // Test checkout reachability after that transient overlay has gone away.
      final snackbar = find.byType(SnackBar);
      expect(snackbar, findsOneWidget);
      await tester.pump(tester.widget<SnackBar>(snackbar).duration);
      await tester.pumpAndSettle();
      expect(snackbar, findsNothing);
      await enter(tester, 'مبلغ التحصيل', '12.30', index: 5);
      final controller = tester
          .widget<TextField>(field('مبلغ التحصيل').last)
          .controller;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('مبلغ التحصيل').last).controller,
        same(controller),
      );
      expect(controller!.text, '12.30');
      await goToReview(tester);
      final submit = find.widgetWithText(ElevatedButton, 'تأكيد الشحن');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      expect(submit.hitTestable(), findsOneWidget);
      expect(tester.getRect(submit).bottom, lessThanOrEqualTo(390 - 140));
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tapText(tester, 'تأكيد الشحن');
      expect(find.byType(InternalShipmentCard), findsNWidgets(6));
      await tester.ensureVisible(find.byType(InternalShipmentCard).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final history = find.widgetWithText(FilledButton, 'سجل الطلبات');
      await tester.ensureVisible(history);
      await tester.pumpAndSettle();
      expect(history.hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'internal auto tour waits for catalog and replays after first child removal',
    (tester) async {
      final tours = AppTourService(prefs);
      getIt.registerSingleton<AppTourService>(tours);
      remote.pendingCatalog = Completer<ShippingVehicleCatalog>();
      await pumpForm(tester, settle: false);
      Future<void> pumpTour() async {
        for (var i = 0; i < 25; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await pumpTour();
      expect(find.byType(AppTourTooltip), findsNothing);
      remote.pendingCatalog!.complete(remote.catalog);
      await pumpTour();
      expect(
        tester.widget<AppTourTooltip>(find.byType(AppTourTooltip)).step.title,
        'بياناتك',
      );
      await tester.tap(find.text('تخطي'));
      await tester.pumpAndSettle();
      expect(tours.isCompleted('internal_shipping_step_0_tour'), isTrue);
      await goToShipments(tester);
      await pumpTour();
      await tester.tap(find.text('تخطي'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tapText(tester, 'ابعت شحنة لعميل آخر');
      }
      final remove = find.byTooltip('حذف الشحنة').first;
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await enter(tester, 'اسم المستلم', 'المستلم المتبقي');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppTourHelpButton));
      const tourTitles = ['الشحنة ١', 'المركبة', 'كود الخصم'];
      for (var i = 0; i < tourTitles.length; i++) {
        await pumpTour();
        final tooltip = tester.widget<AppTourTooltip>(
          find.byType(AppTourTooltip),
        );
        expect(tooltip.stepIndex, i);
        expect(tooltip.stepCount, tourTitles.length);
        expect(find.byKey(tooltip.step.targetKey), findsOneWidget);
        expect(tooltip.step.title, tourTitles[i]);
        if (i == 0) {
          expect(
            find.descendant(
              of: find.byKey(tooltip.step.targetKey),
              matching: find.text('المستلم المتبقي'),
            ),
            findsOneWidget,
          );
        }
        await tester.tap(
          find.descendant(
            of: find.byType(AppTourTooltip),
            matching: find.text(
              i == tourTitles.length - 1 ? 'إنهاء' : 'التالي',
            ),
          ),
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(field('اسم المستلم'), findsNWidgets(5));
      expect(remote.creates, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'three children price and promo once; authoritative confirmation cached with fixed numbers',
    (tester) async {
      await pumpForm(tester);
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      await fill(tester, count: 3);
      await enter(tester, 'كود الخصم', 'save');
      await tapText(tester, 'تطبيق');
      await goToReview(tester);
      expect(
        summaryRow('إجمالي التوصيل بعد الخصم', '27.14 ج.م'),
        findsOneWidget,
      );
      expect(summaryRow('إجمالي التحصيل', '36.90 ج.م'), findsWidgets);
      await tapText(tester, 'تأكيد الشحن');
      expect(remote.creates, 1);
      expect(remote.payload!.keys.toSet(), {
        'orderType',
        'ShippingType',
        'senderName',
        'senderPhone',
        'senderAddress',
        'vehicleType',
        'shipments',
        'promoCode',
      });
      expect(remote.payload!['promoCode'], 'SAVE');
      expect((remote.payload!['shipments'] as List).first.keys.toSet(), {
        'receiverName',
        'receiverPhone',
        'receiverAddress',
        'notes',
        'collectedPrice',
      });
      expect(find.text(shipmentReminderTitle), findsOneWidget);
      expect(find.text(shipmentReminderText), findsOneWidget);
      expect(find.text('إجمالي التوصيل: 99.99 ج.م'), findsOneWidget);
      expect(
        find.text('إجمالي مبالغ التحصيل المطلوبة: 36.90 ج.م'),
        findsOneWidget,
      );
      final order = store.detailFor(41)!;
      expect(order.totalPrice, 99.99);
      final details = order.details as ShippingOrderDetails;
      expect(details.workflow.version, 2);
      expect(details.workflow.pickupRevision, 0);
      expect(details.workflow.phase, 'PICKUP');
      expect(details.workflow.originalDeliveryCost, '99.99');
      expect(details.parentStatus, 'PENDING');
      expect(details.shippingOrderId, 61);
      expect(details.senderName, 'راسل');
      expect(details.shipments.map((s) => s.id), [701, 702, 703]);
      expect(details.shipments.map((s) => s.sequence), [1, 2, 3]);
      expect(find.text('ابعت شحنة لعميل آخر'), findsNothing);
      expect(find.byTooltip('حذف الشحنة'), findsNothing);
      expect(find.byType(AppTourHelpButton), findsNothing);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(
        (OrdersHistoryStore(prefs).detailFor(41)!.details
                as ShippingOrderDetails)
            .shipments,
        details.shipments,
      );
    },
  );

  testWidgets('footer omits delivery and collection summaries while editing', (
    tester,
  ) async {
    await pumpForm(tester);
    await tapText(tester, 'ابعت شحنة لعميل آخر');
    await enter(tester, 'مبلغ التحصيل', '12.30');
    await enter(tester, 'مبلغ التحصيل', '5.55', index: 1);
    expect(footerSummaryRow('إجمالي التحصيل', '17.85 ج.م'), findsNothing);
    expect(footerSummaryRow('إجمالي التوصيل', '20.10 ج.م'), findsNothing);
    expect(footerSummaryRow('سعر الشحنة', '10.05 ج.م'), findsNothing);
    expect(footerSummaryRow('عدد الشحنات', '2'), findsNothing);
    expect(find.text('نوع الشحنة'), findsNothing);
    expect(remote.creates, 0);
  });

  testWidgets('failed submission does not retry or lose draft', (tester) async {
    remote.createError = const CoverageBlocked(CoverageStatus.outside);
    when(() => coverage.status).thenReturn(CoverageStatus.outside);
    await pumpForm(tester);
    await fill(tester);
    await tapText(tester, 'تأكيد الشحن');
    expect(remote.creates, 1);
    expect(store.detailFor(41), isNull);
    await goToShipments(tester);
    expect(
      tester.widget<TextField>(field('اسم المستلم')).controller!.text,
      'مستلم 0',
    );
    expect(find.text(shipmentReminderTitle), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(remote.creates, 1);
  });

  testWidgets(
    'in-flight deletion, double submit and old-session confirmation are fenced',
    (tester) async {
      remote.pendingCreate = Completer<Map<String, dynamic>>();
      await pumpForm(tester);
      await tapText(tester, 'ابعت شحنة لعميل آخر');
      await fill(tester, count: 2);
      final deletes = find.widgetWithIcon(IconButton, Icons.delete_outline);
      expect(deletes, findsNWidgets(2));
      final remove = tester.widget<IconButton>(deletes.first).onPressed!;
      await goToReview(tester);
      final button = find.widgetWithText(ElevatedButton, 'تأكيد الشحن');
      final submit = tester.widget<ElevatedButton>(button).onPressed!;
      submit();
      submit();
      await tester.pump();
      expect(remote.creates, 1);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      remove();
      await tester.pump();
      storage.beginLogout();
      remote.pendingCreate!.complete(remote.response(remote.payload!));
      await tester.pump();
      expect(store.detailFor(41), isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets('responsive RTL form and reminder at $size with large text', (
      tester,
    ) async {
      await pumpForm(tester, size: size, scale: 2);
      await fill(tester);
      await tapText(tester, 'تأكيد الشحن');
      expect(find.text(shipmentReminderTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byType(InternalShipmentCard));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
