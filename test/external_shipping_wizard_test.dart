import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/models/internal_shipment.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/usecases/check_promo_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_pricing/domain/entities/client_pricing.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_state.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/shipping_request_args.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/internal_shipping_screen.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_request_screen.dart';

class _MockProfile extends Mock implements UserProfileService {}

class _MockCreate extends Mock implements CreateOrderUseCase {}

class _MockPromo extends Mock implements CheckPromoUseCase {}

class _MockPricing extends MockCubit<PricingState> implements PricingCubit {}

class _MockInternalRemote extends Mock implements OrderRemoteDataSource {}

class _MockCoverage extends Mock implements CoverageController {}

void main() {
  late _MockPricing pricing;
  late ShippingCubit shipping;
  const route = ShippingRoute(from: 'City A', to: 'City B', deliveryCost: 20);

  setUp(() async {
    await getIt.reset();
    SharedPreferences.setMockInitialValues({
      for (var step = 0; step < 4; step++) ...{
        'tour_completed_external_shipping_step_${step}_tour': true,
        'tour_completed_internal_shipping_step_${step}_tour': true,
      },
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
      address: 'Saved address',
    );
    await storage.setUserRole('customer');
    final profile = _MockProfile();
    when(() => profile.refresh()).thenAnswer((_) async => false);
    final create = _MockCreate();
    when(
      () => create.call(any()),
    ).thenAnswer((_) async => const Failure('Test submission'));
    pricing = _MockPricing();
    when(() => pricing.load(force: true)).thenAnswer((_) async {});
    when(() => pricing.state).thenReturn(
      const PricingLoaded(
        ClientPricing(shopping: [], internal: null, external: [route]),
      ),
    );
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<UserProfileService>(profile);
    getIt.registerSingleton<CheckPromoUseCase>(_MockPromo());
    getIt.registerSingleton<AppTourService>(AppTourService(prefs));
    final coverage = _MockCoverage();
    when(() => coverage.isCustomer).thenReturn(false);
    when(() => coverage.status).thenReturn(CoverageStatus.disabled);
    getIt.registerSingleton<CoverageController>(coverage);
    final remote = _MockInternalRemote();
    when(() => remote.shippingVehicles()).thenAnswer(
      (_) async =>
          const ShippingVehicleCatalog(enabled: true, vehicleTypes: ['CAR']),
    );
    getIt.registerSingleton<OrderRemoteDataSource>(remote);
    final store = OrdersHistoryStore(prefs);
    getIt.registerSingleton<OrdersHistoryStore>(store);
    shipping = ShippingCubit(store, create);
  });

  tearDown(() async {
    await shipping.close();
    await getIt.reset();
  });

  Future<void> mount(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: shipping),
            BlocProvider<PricingCubit>.value(value: pricing),
          ],
          child: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String hint) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.hintText == hint,
  );

  Future<void> next(WidgetTester tester) async {
    final target = find.text('التالي').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> goToExternalShipmentStep(WidgetTester tester) async {
    await mount(
      tester,
      const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
    );
    await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
    await tester.enterText(field('01xxxxxxxxx'), '01100000000');
    await tester.pumpAndSettle();
    await next(tester);
  }

  testWidgets(
    'shipment type is selection-only while the place menu stays searchable',
    (tester) async {
      await goToExternalShipmentStep(tester);
      final typeMenu = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownMenu<String> &&
            widget.hintText == 'اختر نوع الشحنة',
      );
      final placeMenu = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownMenu<String> &&
            widget.hintText == 'ابحث عن المكان',
      );
      expect(typeMenu, findsOneWidget);
      expect(placeMenu, findsOneWidget);

      for (final finder in [typeMenu, placeMenu]) {
        final menu = tester.widget<DropdownMenu<String>>(finder);
        expect(menu.menuHeight, 240);
        final theme = menu.inputDecorationTheme!;
        expect(theme.fillColor, AppColors.white);
        final border = theme.enabledBorder! as OutlineInputBorder;
        expect(border.borderRadius, BorderRadius.circular(12));
      }

      final typeMenuWidget = tester.widget<DropdownMenu<String>>(typeMenu);
      expect(typeMenuWidget.selectOnly, isTrue);
      expect(typeMenuWidget.enableFilter, isFalse);
      final placeMenuWidget = tester.widget<DropdownMenu<String>>(placeMenu);
      expect(placeMenuWidget.selectOnly, isFalse);
      expect(placeMenuWidget.enableFilter, isTrue);

      await tester.tap(typeMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('طرد').last);
      await tester.pumpAndSettle();
      final typeField = tester.widget<TextField>(
        find.descendant(of: typeMenu, matching: find.byType(TextField)),
      );
      expect(typeField.controller!.text, 'طرد');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('external phone back moves from shipment step to parties step', (
    tester,
  ) async {
    await goToExternalShipmentStep(tester);
    expect(find.text('نوع الشحنة'), findsOneWidget);
    expect(
      tester.widget<PopScope>(find.byType(PopScope<Object>).first).canPop,
      isFalse,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ShippingRequestScreen), findsOneWidget);
    expect(find.text('بيانات المستلم'), findsWidgets);
    expect(find.text('نوع الشحنة'), findsNothing);
    expect(
      tester.widget<PopScope>(find.byType(PopScope<Object>)).canPop,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('internal phone back moves from shipment step to parties step', (
    tester,
  ) async {
    await mount(
      tester,
      const InternalShippingScreen(
        args: ShippingRequestArgs(role: ShippingPartyRole.sender),
      ),
    );
    await next(tester);
    expect(find.text('الشحنات والتوصيل'), findsOneWidget);
    expect(
      tester.widget<PopScope>(find.byType(PopScope<Object>).first).canPop,
      isFalse,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(InternalShippingScreen), findsOneWidget);
    expect(find.text('الراسل'), findsOneWidget);
    expect(find.text('الشحنات والتوصيل'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
