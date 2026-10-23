import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_state.dart';
import 'package:tawseel/features/customer_shipping/presentation/shipping_request_args.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_scope_screen.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart';

/// Never actually called by the kept tests below — they only exercise the
/// type-toggle logic, which doesn't hit CreateOrderUseCase.
class FakeOrderRepository implements OrderRepository {
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) =>
      throw UnimplementedError();

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({
    int page = 1,
    int limit = 20,
    String? status,
  }) => throw UnimplementedError();

  @override
  Future<Result<void>> cancelOrder(int orderId) => throw UnimplementedError();

  @override
  Future<Result<int>> checkPromoCode(String promoCode) =>
      throw UnimplementedError();

  @override
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId) =>
      throw UnimplementedError();
}

late SharedPreferences _prefs;

class _AdsCubit extends MockCubit<List<Ad>> implements AdsCubit {}

class _Coverage extends Mock implements CoverageController {}

ShippingCubit _buildCubit() => ShippingCubit(
  OrdersHistoryStore(_prefs),
  CreateOrderUseCase(FakeOrderRepository()),
);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    final tours = AppTourService(_prefs);
    await tours.markCompleted('shipping_type_screen_tour');
    await tours.markCompleted('shipping_scope_tour');
    getIt.registerSingleton<AppTourService>(tours);
    final coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    getIt.registerSingleton<CoverageController>(coverage);
  });
  tearDownAll(() => getIt.reset());

  testWidgets(
    'service cards stay side by side and equal at 320px with large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final ads = _AdsCubit();
      whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
      addTearDown(ads.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: Scaffold(
            body: BlocProvider<AdsCubit>.value(
              value: ads,
              child: const ShippingTypeSelectionScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final senderCard = find
          .ancestor(of: find.text('ابعت شحنة'), matching: find.byType(InkWell))
          .first;
      final receiverCard = find
          .ancestor(
            of: find.text('عايز أستلم حاجة'),
            matching: find.byType(InkWell),
          )
          .first;
      final senderRect = tester.getRect(senderCard);
      final receiverRect = tester.getRect(receiverCard);
      expect(senderRect.width, closeTo(receiverRect.width, 0.01));
      expect(senderRect.height, closeTo(receiverRect.height, 0.01));
      expect(senderRect.top, closeTo(receiverRect.top, 0.01));
      expect(senderRect.width, greaterThanOrEqualTo(48));
      expect(senderRect.height, greaterThanOrEqualTo(190));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'shipping choices remain readable and reachable on small RTL viewport at scale 2',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final ads = _AdsCubit();
      whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
      addTearDown(ads.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: const ShippingScopeScreen(
            args: ShippingRequestArgs(role: ShippingPartyRole.sender),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final size in [
        const Size(320, 568),
        const Size(844, 390),
        const Size(1024, 768),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        for (final title in ['شحن داخل مدينة بيلا', 'شحن خارج مدينة بيلا']) {
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();
          expect(find.text(title).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('receiver scope uses pickup wording', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const ShippingScopeScreen(
          args: ShippingRequestArgs(role: ShippingPartyRole.receiver),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('استلام من مدينة بيلا'), findsOneWidget);
    expect(find.text('استلام من خارج مدينة بيلا'), findsOneWidget);
    expect(find.text('شحن داخل مدينة بيلا'), findsNothing);
    expect(find.text('شحن خارج مدينة بيلا'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('ShippingCubit Tests', () {
    test('initial state has isOutside as false', () {
      final cubit = _buildCubit();
      expect(cubit.state.isOutside, isFalse);
      expect(cubit.state, isA<ShippingInitial>());
    });

    test('toggleShippingType sets isOutside to true', () {
      final cubit = _buildCubit();
      cubit.toggleShippingType(true);
      expect(cubit.state.isOutside, isTrue);
      expect(cubit.state, isA<ShippingInitial>());
    });

    test('toggleShippingType sets isOutside to false', () {
      final cubit = _buildCubit();
      cubit.toggleShippingType(true);
      cubit.toggleShippingType(false);
      expect(cubit.state.isOutside, isFalse);
    });
  });
}
