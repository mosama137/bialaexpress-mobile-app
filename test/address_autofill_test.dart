import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/models/internal_shipment.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/core/widgets/checkout_layout.dart';
import 'package:tawseel/core/widgets/coverage_banner.dart';
import 'package:tawseel/core/widgets/gradient_scaffold.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/domain/usecases/check_promo_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_pricing/domain/entities/client_pricing.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_state.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/shipping_request_args.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_request_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_cart_screen.dart';

class MockProfile extends Mock implements UserProfileService {}

class MockCreate extends Mock implements CreateOrderUseCase {}

class MockPromo extends Mock implements CheckPromoUseCase {}

class MockPricing extends MockCubit<PricingState> implements PricingCubit {}

class MockInternalRemote extends Mock implements OrderRemoteDataSource {}

class MockCoverage extends Mock implements CoverageController {}

void main() {
  late StorageService storage;
  late MockProfile profile;
  late MockCreate create;
  late MockPricing pricing;
  late ShopCubit shop;
  late ShippingCubit shipping;
  const route = ShippingRoute(from: 'City A', to: 'City B', deliveryCost: 20);
  setUp(() async {
    await getIt.reset();
    SharedPreferences.setMockInitialValues({
      'tour_completed_shipping_request_screen_tour': true,
      'tour_completed_external_shipping_request_screen_tour': true,
      'tour_completed_internal_shipping_request_screen_tour': true,
      'tour_completed_shop_cart_screen_tour': true,
      for (var step = 0; step < 4; step++) ...{
        'tour_completed_external_shipping_step_${step}_tour': true,
        'tour_completed_internal_shipping_step_${step}_tour': true,
      },
    });
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
      address: 'Saved address',
    );
    await storage.setUserRole('customer');
    profile = MockProfile();
    create = MockCreate();
    pricing = MockPricing();
    when(() => profile.refresh()).thenAnswer((_) async => false);
    when(() => pricing.load(force: true)).thenAnswer((_) async {});
    when(
      () => create.call(any()),
    ).thenAnswer((_) async => const Failure('Test submission'));
    when(() => pricing.state).thenReturn(
      const PricingLoaded(
        ClientPricing(
          shopping: [ShopPricingTier(shopCount: 1, deliveryCost: 10)],
          internal: ShippingPrice(deliveryCost: 10, deliveryCostCents: 1000),
          external: [route],
        ),
      ),
    );
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<UserProfileService>(profile);
    getIt.registerSingleton<CheckPromoUseCase>(MockPromo());
    getIt.registerSingleton<AppTourService>(AppTourService(prefs));
    final coverage = MockCoverage();
    when(() => coverage.isCustomer).thenReturn(false);
    when(() => coverage.status).thenReturn(CoverageStatus.disabled);
    getIt.registerSingleton<CoverageController>(coverage);
    final remote = MockInternalRemote();
    when(() => remote.shippingVehicles()).thenAnswer(
      (_) async =>
          const ShippingVehicleCatalog(enabled: true, vehicleTypes: ['CAR']),
    );
    // Retain the submission spy while exercising the numbered-shipment endpoint.
    when(() => remote.createOrderData(any())).thenAnswer((invocation) async {
      await create(
        invocation.positionalArguments.single as Map<String, dynamic>,
      );
      throw StateError('Test submission');
    });
    getIt.registerSingleton<OrderRemoteDataSource>(remote);
    getIt.registerSingleton<OrdersHistoryStore>(OrdersHistoryStore(prefs));
    shop = ShopCubit(OrdersHistoryStore(prefs), create, storage);
    shop.addOrMergePlace('Store', const [ShopItem(name: 'Item', quantity: 1)]);
    shipping = ShippingCubit(OrdersHistoryStore(prefs), create);
  });
  tearDown(() async {
    await shop.close();
    await shipping.close();
    await pricing.close();
    await getIt.reset();
  });

  Finder field(String hint) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == hint,
  );
  String text(WidgetTester tester, Finder finder) =>
      tester.widget<TextField>(finder).controller!.text;
  Future<void> mount(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(430, 2400),
    double scale = 1,
    bool settle = true,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: shop),
            BlocProvider.value(value: shipping),
            BlocProvider<PricingCubit>.value(value: pricing),
          ],
          child: screen,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  final routeDropdown = find.byType(DropdownButtonFormField<ShippingRoute>);
  final stringDropdowns = find.byType(DropdownButtonFormField<String>);
  Future<void> select(
    WidgetTester tester,
    Finder dropdown,
    String option,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(option).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  String? selection(WidgetTester tester, int index) =>
      tester.state<FormFieldState<String>>(stringDropdowns.at(index)).value;

  Future<void> next(WidgetTester tester) async {
    if (find.byType(SnackBar).evaluate().isNotEmpty) {
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }
    final target = find.text('التالي').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> previous(WidgetTester tester) async {
    final target = find.text('السابق').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> fillExternalParties(
    WidgetTester tester, {
    bool outside = true,
    String name = 'Receiver',
    String phone = '01100000000',
    String address = 'Receiver address',
  }) async {
    await tester.enterText(field('أدخل اسم المستلم'), name);
    await tester.enterText(field('01xxxxxxxxx').last, phone);
    if (!outside) {
      await tester.enterText(field('أدخل العنوان'), address);
    }
    await tester.pumpAndSettle();
    await next(tester);
  }

  Future<void> fillExternalShipment(
    WidgetTester tester, {
    String type = 'طرد',
    String description = 'Package',
  }) async {
    await select(tester, stringDropdowns.last, type);
    await tester.enterText(field('صف محتوى الشحنة'), description);
    await tester.pumpAndSettle();
    await next(tester);
  }

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets(
      'external long route and promo/footer fit RTL scale 2 at $size',
      (tester) async {
        const longRoute = ShippingRoute(
          from: 'مدينة بيلا ومركز الاستلام الرئيسي',
          to: 'مدينة المنصورة ومركز التسليم الرئيسي',
          deliveryCost: 99999,
        );
        when(() => pricing.state).thenReturn(
          const PricingLoaded(
            ClientPricing(shopping: [], internal: null, external: [longRoute]),
          ),
        );
        when(
          () => getIt<CheckPromoUseCase>().call('SAVE'),
        ).thenAnswer((_) async => const Success(25));
        await mount(
          tester,
          const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
          size: size,
          scale: 2,
        );
        await fillExternalParties(tester);
        await select(tester, stringDropdowns.last, 'طرد');
        await tester.enterText(field('صف محتوى الشحنة'), 'Package');
        await tester.enterText(field('أدخل كود الخصم'), 'SAVE');
        await tester.ensureVisible(find.text('تطبيق'));
        await tester.tap(find.text('تطبيق'));
        await tester.pumpAndSettle();
        expect(find.text('تم تطبيق كود الخصم بنجاح'), findsOneWidget);
        await next(tester);
        await select(
          tester,
          routeDropdown,
          '${longRoute.from} - ${longRoute.to}',
        );
        expect(selection(tester, 0), longRoute.from);
        expect(selection(tester, 1), longRoute.to);
        final nextButton = find.widgetWithText(ElevatedButton, 'التالي');
        await tester.ensureVisible(nextButton);
        await tester.pumpAndSettle();
        expect(nextButton.hitTestable(), findsOneWidget);
        await tester.tap(nextButton);
        await tester.pumpAndSettle();
        final footer = find.widgetWithText(ElevatedButton, 'تأكيد الشحن');
        await tester.ensureVisible(footer);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        verifyNever(() => create.call(any()));
      },
    );

    testWidgets(
      'cart empty, long items and discounted footer fit RTL scale 2 at $size',
      (tester) async {
        shop.removePlace(0);
        await mount(tester, const ShopCartScreen(), size: size, scale: 2);
        final emptyAction = find.widgetWithText(ElevatedButton, 'تسوق الآن');
        await tester.ensureVisible(emptyAction);
        await tester.pumpAndSettle();
        expect(emptyAction.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        shop.addOrMergePlace(
          'اسم متجر طويل لاختبار عرض جميع تفاصيل المكان',
          const [
            ShopItem(
              name: 'منتج طويل الاسم مع تفاصيل إضافية للمشتريات',
              quantity: 999,
              unit: 'حزمة/ربطة',
            ),
          ],
        );
        await tester.pumpAndSettle();
        final increment = find.widgetWithIcon(IconButton, Icons.add_rounded);
        await tester.ensureVisible(increment);
        await tester.pumpAndSettle();
        expect(tester.getSize(increment).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(increment).height, greaterThanOrEqualTo(48));
        await tester.tap(increment);
        await tester.pumpAndSettle();
        expect(shop.state.cart.single.items.single.quantity, 1000);
        when(
          () => getIt<CheckPromoUseCase>().call('SAVE'),
        ).thenAnswer((_) async => const Success(25));
        await tester.ensureVisible(field('أدخل كود الخصم'));
        await tester.enterText(field('أدخل كود الخصم'), 'SAVE');
        await tester.ensureVisible(find.text('تطبيق'));
        await tester.tap(find.text('تطبيق'));
        await tester.pumpAndSettle();
        final footer = find.widgetWithText(ElevatedButton, 'تأكيد الطلب');
        await tester.ensureVisible(footer);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget);
        expect(find.text('10.00 ج.م'), findsOneWidget);
        expect(find.text('8.00 ج.م'), findsOneWidget);
        expect(tester.takeException(), isNull);
        verifyNever(() => create.call(any()));
      },
    );
  }

  testWidgets(
    'cart places the captain note first and matches promo action styling',
    (tester) async {
      shop.addOrMergePlace('Second store', const [
        ShopItem(name: 'Second item', quantity: 1),
      ]);
      await mount(tester, const ShopCartScreen(), size: const Size(430, 2400));

      final note = find.text(
        'سيقوم الكابتن بالتواصل معك لتأكيد إجمالي المبلغ قبل الشراء',
      );
      final firstPlace = find.text('Store');
      expect(
        tester.getTopLeft(note).dy,
        lessThan(tester.getTopLeft(firstPlace).dy),
      );

      final promoField = field('أدخل كود الخصم');
      final apply = find.widgetWithText(ElevatedButton, 'تطبيق');
      expect(tester.getSize(apply).height, tester.getSize(promoField).height);
      expect(
        tester
            .widget<ElevatedButton>(apply)
            .style!
            .backgroundColor!
            .resolve({}),
        AppColors.primaryDark,
      );
      expect(
        tester
            .widget<ElevatedButton>(apply)
            .style!
            .foregroundColor!
            .resolve({}),
        AppColors.white,
      );

      final confirm = find.widgetWithText(ElevatedButton, 'تأكيد الطلب');
      expect(
        tester
            .widget<ElevatedButton>(confirm)
            .style!
            .backgroundColor!
            .resolve({}),
        AppColors.primaryDark,
      );
      expect(
        tester
            .widget<ElevatedButton>(confirm)
            .style!
            .foregroundColor!
            .resolve({}),
        AppColors.white,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final screen in [const ShopCartScreen()]) {
    testWidgets(
      '${screen.runtimeType} large-text pricing retry stays reachable',
      (tester) async {
        when(
          () => pricing.state,
        ).thenReturn(const PricingError('Test pricing error'));
        await mount(tester, screen, size: const Size(320, 568), scale: 2);
        final retry = find.widgetWithText(
          TextButton,
          'فشل التحميل، أعد المحاولة',
        );
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        expect(retry.hitTestable(), findsOneWidget);
        expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (name, screen, addressHint, submitLabel) in [
    (
      'internal shipping',
      const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: false)),
      'أدخل عنوان الاستلام',
      'التالي',
    ),
    (
      'external shipping',
      const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
      'أدخل عنوان الراسل',
      'التالي',
    ),
    ('cart', const ShopCartScreen(), 'أضف ملاحظة إن وجدت', 'تأكيد الطلب'),
  ]) {
    testWidgets(
      '$name resize and IME preserve draft with inset-safe reachable checkout',
      (tester) async {
        const insets = FakeViewPadding(
          left: 28,
          top: 24,
          right: 16,
          bottom: 32,
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.viewPadding = insets;
        tester.view.padding = insets;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewInsets);
        // Mount once: rebuilding the route would hide resize-related state loss.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MultiBlocProvider(
              providers: [
                BlocProvider.value(value: shop),
                BlocProvider.value(value: shipping),
                BlocProvider<PricingCubit>.value(value: pricing),
              ],
              child: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        if (screen is ShippingRequestScreen) {
          expect(find.byType(CoverageBanner), findsNothing);
        }
        final address = field(addressHint);
        await tester.ensureVisible(address);
        await tester.enterText(address, 'Resize draft address');
        await tester.pumpAndSettle();
        final checkoutState = tester.state(find.byType(CheckoutLayout));
        final fieldState = tester.state(address);
        final editable = find.descendant(
          of: address,
          matching: find.byType(EditableText),
        );
        final editableState = tester.state<EditableTextState>(editable);
        final controller = tester.widget<TextField>(address).controller!;
        final checkout = find.byType(CheckoutLayout);
        final submit = find.widgetWithText(ElevatedButton, submitLabel);

        for (final (size, keyboardHeight) in [
          (const Size(390, 844), 0.0),
          (const Size(844, 390), 0.0),
          (const Size(844, 390), 180.0),
          (const Size(1200, 1000), 0.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
          tester.view.padding = FakeViewPadding(
            left: insets.left,
            top: insets.top,
            right: insets.right,
            bottom: keyboardHeight == 0 ? insets.bottom : 0,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.state(checkout), same(checkoutState));
          expect(tester.state(address), same(fieldState));
          expect(
            tester.state<EditableTextState>(editable),
            same(editableState),
          );
          expect(
            tester.widget<TextField>(address).controller,
            same(controller),
          );
          expect(controller.text, 'Resize draft address');
          expect(editableState.widget.focusNode.hasFocus, isTrue);
          if (name == 'cart') {
            expect(storage.getCartNotes(), 'Resize draft address');
          }

          expect(find.byType(GradientScaffold), findsOneWidget);
          expect(
            find.ancestor(of: checkout, matching: find.byType(AppContent)),
            findsOneWidget,
          );
          final availableWidth = size.width - insets.left - insets.right;
          final width = availableWidth > 840 ? 840.0 : availableWidth;
          final top = insets.top + kToolbarHeight;
          final bottom =
              size.height -
              (keyboardHeight == 0 ? insets.bottom : keyboardHeight);
          final viewport = Rect.fromLTWH(
            insets.left + (availableWidth - width) / 2,
            top,
            width,
            bottom - top,
          );
          expect(tester.getRect(checkout), viewport);
          expect(
            MediaQuery.paddingOf(tester.element(checkout)),
            EdgeInsets.zero,
          );

          final layout = tester.widget<CheckoutLayout>(checkout);
          final footer = find.byWidget(layout.footer);
          final scrollViews = find.descendant(
            of: checkout,
            matching: find.byType(SingleChildScrollView),
          );
          final shortWindow = size.height == 390;
          final activeScroll = tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: scrollViews.at(shortWindow ? 0 : 1),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
          if (name == 'cart') {
            expect(layout.controller!.positions, hasLength(1));
            expect(layout.controller!.position, same(activeScroll));
          }
          activeScroll.jumpTo(0);
          await tester.pumpAndSettle();
          if (shortWindow) {
            expect(submit.hitTestable(), findsNothing);
            expect(activeScroll.maxScrollExtent, greaterThan(0));
          } else {
            expect(submit.hitTestable(), findsOneWidget);
            expect(tester.getRect(footer).bottom, closeTo(bottom, 0.001));
          }

          await tester.ensureVisible(submit);
          await tester.pumpAndSettle();
          expect(submit.hitTestable(), findsOneWidget);
          final buttonRect = tester.getRect(submit);
          expect(buttonRect.left, greaterThanOrEqualTo(viewport.left));
          expect(buttonRect.right, lessThanOrEqualTo(viewport.right));
          expect(buttonRect.top, greaterThanOrEqualTo(viewport.top));
          expect(buttonRect.bottom, lessThanOrEqualTo(viewport.bottom));
          if (shortWindow) {
            expect(activeScroll.pixels, greaterThan(0));
          } else {
            activeScroll.jumpTo(activeScroll.maxScrollExtent);
            await tester.pumpAndSettle();
            expect(tester.getRect(footer).bottom, closeTo(bottom, 0.001));
            expect(submit.hitTestable(), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        }
        expect(controller.text, 'Resize draft address');
        expect(storage.getAddress(), 'Saved address');
        verifyNever(() => create.call(any()));
        verifyZeroInteractions(getIt<CheckPromoUseCase>());
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('cart submits saved profile recipient without a reception card', (
    tester,
  ) async {
    await mount(tester, const ShopCartScreen());
    expect(find.text('بيانات الاستلام'), findsNothing);
    expect(find.text('اسم المستلم'), findsNothing);
    expect(find.text('أدخل العنوان'), findsNothing);
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    final body = verify(() => create.call(captureAny())).captured.single as Map;
    expect(body['receiverName'], 'Sender');
    expect(body['receiverPhone'], '01000000000');
    expect(body['receiverAddress'], 'Saved address');
    expect(storage.getCartRecipientAddress(), isNull);
  });

  testWidgets('cart legacy recipient draft does not override the profile', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shop_cart_recipient_name', 'Other Recipient');
    await prefs.setString('shop_cart_recipient_phone', '01100000000');
    await prefs.setString('shop_cart_recipient_address', 'Draft address');
    await prefs.setString('shop_cart_recipient_notes', 'Note');
    expect(storage.getCartRecipientAddress(), isNull);
    await mount(tester, const ShopCartScreen());
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    final body = verify(() => create.call(captureAny())).captured.single as Map;
    expect(body['receiverName'], 'Sender');
    expect(body['receiverPhone'], '01000000000');
    expect(body['receiverAddress'], 'Saved address');
  });

  testWidgets('cart legacy recipient draft cannot bypass the fallback sheet', (
    tester,
  ) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shop_cart_recipient_name', 'Other Recipient');
    await prefs.setString('shop_cart_recipient_phone', '01100000000');
    await prefs.setString('shop_cart_recipient_address', 'Draft address');
    await mount(tester, const ShopCartScreen());
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    expect(find.text('استكمال بيانات الاستلام'), findsOneWidget);
    expect(text(tester, field('أدخل اسم المستلم')), 'Sender');
    expect(text(tester, field('01xxxxxxxxx')), '01000000000');
    expect(text(tester, field('أدخل العنوان')), isEmpty);
    verifyNever(() => create.call(any()));
  });

  testWidgets('cart asks for missing profile details in a compact sheet', (
    tester,
  ) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
    );
    await mount(tester, const ShopCartScreen());
    expect(find.text('استكمال بيانات الاستلام'), findsNothing);
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    expect(find.text('استكمال بيانات الاستلام'), findsOneWidget);
    expect(text(tester, field('أدخل اسم المستلم')), 'Sender');
    expect(text(tester, field('01xxxxxxxxx')), '01000000000');
    await tester.enterText(field('أدخل العنوان'), 'Corrected address');
    await tester.ensureVisible(find.text('متابعة وتأكيد الطلب'));
    await tester.tap(find.text('متابعة وتأكيد الطلب'));
    await tester.pumpAndSettle();
    final body = verify(() => create.call(captureAny())).captured.single as Map;
    expect(body['receiverName'], 'Sender');
    expect(body['receiverPhone'], '01000000000');
    expect(body['receiverAddress'], 'Corrected address');
    expect(storage.getCartRecipientAddress(), 'Corrected address');
  });

  testWidgets('dismissing the recipient sheet does not submit', (tester) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
    );
    await mount(tester, const ShopCartScreen());
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    expect(find.text('استكمال بيانات الاستلام'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('استكمال بيانات الاستلام'), findsNothing);
    verifyNever(() => create.call(any()));
  });

  testWidgets('cart submit uses a refreshed profile address', (tester) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
    );
    final pending = Completer<bool>();
    when(() => profile.refresh()).thenAnswer((_) => pending.future);
    await mount(tester, const ShopCartScreen());
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
      address: 'Refreshed address',
    );
    pending.complete(true);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('تأكيد الطلب'));
    await tester.tap(find.text('تأكيد الطلب'));
    await tester.pumpAndSettle();
    expect(find.text('استكمال بيانات الاستلام'), findsNothing);
    final body = verify(() => create.call(captureAny())).captured.single as Map;
    expect(body['receiverAddress'], 'Refreshed address');
  });

  testWidgets(
    'external auto tour waits for pricing despite legacy completion',
    (tester) async {
      final tours = getIt<AppTourService>();
      await tours.reset('external_shipping_step_0_tour');
      final updates = StreamController<PricingState>();
      addTearDown(updates.close);
      whenListen(pricing, updates.stream, initialState: PricingLoading());
      await mount(
        tester,
        const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
        size: const Size(390, 844),
        settle: false,
      );
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(AppTourTooltip), findsNothing);
      updates.add(const PricingError('offline'));
      await tester.pump();
      updates.add(
        const PricingLoaded(
          ClientPricing(shopping: [], internal: null, external: [route]),
        ),
      );
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final tooltip = tester.widget<AppTourTooltip>(
        find.byType(AppTourTooltip),
      );
      expect(tooltip.step.title, 'بياناتك كراسل');
      expect(tooltip.stepCount, 2);
      expect(tours.isCompleted('shipping_request_screen_tour'), isTrue);
      expect(
        tours.isCompleted('external_shipping_step_0_tour'),
        isFalse,
      );
      // Spotlight taps must not bypass Next's scroll/measurement path.
      await tester.tapAt(
        tester.getTopLeft(find.byKey(tooltip.step.targetKey)) +
            const Offset(20, 20),
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        tester.widget<AppTourTooltip>(find.byType(AppTourTooltip)).stepIndex,
        0,
      );
      await tester.tap(find.text('تخطي'));
      await tester.pumpAndSettle();
      expect(tours.isCompleted('external_shipping_step_0_tour'), isTrue);
      verifyNever(() => create.call(any()));
      expect(tester.takeException(), isNull);
    },
  );

  for (final outside in [false, true]) {
    testWidgets(
      '${outside ? 'external' : 'internal'} shipping fills sender only and submits edited address',
      (tester) async {
        await mount(
          tester,
          ShippingRequestScreen(
            args: ShippingRequestArgs(isOutside: outside),
          ),
        );
        final senderHint = outside
            ? 'أدخل عنوان الراسل'
            : 'أدخل عنوان الاستلام';
        expect(text(tester, field(senderHint)), 'Saved address');
        if (outside) {
          expect(text(tester, field('أدخل اسم المستلم')), '');
        }
        await tester.enterText(field(senderHint), 'Edited sender');
        if (outside) {
          await fillExternalParties(tester);
          await select(tester, stringDropdowns.last, 'طرد');
          await tester.enterText(field('صف محتوى الشحنة'), 'Package');
          await next(tester);
          await select(tester, routeDropdown, 'City A - City B');
          await next(tester);
        } else {
          await next(tester);
          await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
          await tester.enterText(field('01xxxxxxxxx').last, '01100000000');
          await tester.enterText(
            field('أدخل عنوان المستلم'),
            'Receiver address',
          );
          await tester.enterText(field('صف محتوى الشحنة'), 'Package');
          await tester.enterText(field('0.00'), '0');
          await next(tester);
          await select(tester, stringDropdowns.first, 'سيارة');
          await next(tester);
        }
        await tester.ensureVisible(find.text('تأكيد الشحن'));
        await tester.pumpAndSettle();
        expect(find.text('تأكيد الشحن').hitTestable(), findsOneWidget);
        await tester.tap(find.text('تأكيد الشحن'));
        await tester.pumpAndSettle();
        final body =
            verify(() => create.call(captureAny())).captured.single as Map;
        expect(body['senderAddress'], 'Edited sender');
        expect(body['ShippingType'], outside ? 'EXTERNAL' : 'INTERNAL');
        if (outside) {
          expect(body['receiverAddress'], isNull);
          expect(body['from'], 'City A');
          expect(body['to'], 'City B');
        } else {
          expect(
            (body['shipments'] as List).single['receiverAddress'],
            'Receiver address',
          );
          expect(body['vehicleType'], 'CAR');
        }
        expect(storage.getAddress(), 'Saved address');
      },
    );

    testWidgets(
      '${outside ? 'external' : 'internal'} shipping refresh does not replace user edits',
      (tester) async {
        final pending = Completer<bool>();
        when(() => profile.refresh()).thenAnswer((_) => pending.future);
        await mount(tester, ShippingRequestScreen(args: ShippingRequestArgs(isOutside: outside)));
        final senderHint = outside
            ? 'أدخل عنوان الراسل'
            : 'أدخل عنوان الاستلام';
        await tester.enterText(field(senderHint), 'Edited sender');
        await storage.saveUserProfile(
          userId: 1,
          fullName: 'Sender',
          phoneNumber: '01000000000',
          address: 'New saved address',
        );
        pending.complete(true);
        await tester.pumpAndSettle();
        expect(text(tester, field(senderHint)), 'Edited sender');
      },
    );
  }

  testWidgets(
    'external mobile route defaults, popup swaps and reselect preserve recipient; reversed submission locks locations',
    (tester) async {
      final pending = Completer<Result<int>>();
      when(() => create.call(any())).thenAnswer((_) => pending.future);
      await mount(
        tester,
        const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
        size: const Size(390, 844),
      );
      await fillExternalParties(tester);
      await fillExternalShipment(tester);
      await select(tester, routeDropdown, 'City A - City B');
      expect(selection(tester, 0), 'City A');
      expect(selection(tester, 1), 'City B');

      await select(tester, stringDropdowns.at(0), 'City B');
      expect(selection(tester, 0), 'City B');
      expect(selection(tester, 1), 'City A');
      await select(tester, stringDropdowns.at(0), 'City A');
      expect(selection(tester, 0), 'City A');
      expect(selection(tester, 1), 'City B');
      await select(tester, stringDropdowns.at(0), 'City B');
      expect(selection(tester, 0), 'City B');
      expect(selection(tester, 1), 'City A');

      await next(tester);
      await tester.ensureVisible(find.text('تأكيد الشحن'));
      await tester.tap(find.text('تأكيد الشحن'));
      await tester.pump();
      final body =
          verify(() => create.call(captureAny())).captured.single as Map;
      expect(body['from'], 'City B');
      expect(body['to'], 'City A');
      expect(body['deliveryCost'], '20.00');
      expect(body['receiverName'], 'Receiver');
      expect(body['receiverPhone'], '01100000000');
      pending.complete(const Failure('Test submission'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'different route clears recipient and restores endpoints while keeping applied promo',
    (tester) async {
      const second = ShippingRoute(
        from: 'City C',
        to: 'City D',
        deliveryCost: 40,
      );
      when(() => pricing.state).thenReturn(
        const PricingLoaded(
          ClientPricing(
            shopping: [],
            internal: null,
            external: [route, second],
          ),
        ),
      );
      when(
        () => getIt<CheckPromoUseCase>().call('SAVE'),
      ).thenAnswer((_) async => const Success(25));
      await mount(
        tester,
        const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
        size: const Size(390, 844),
      );
      await tester.enterText(field('أدخل اسم الراسل'), 'Edited sender');
      await tester.enterText(field('أدخل عنوان الراسل'), 'Edited address');
      await fillExternalParties(tester);
      await select(tester, stringDropdowns.last, 'طرد');
      await tester.enterText(field('صف محتوى الشحنة'), 'Package');
      await tester.enterText(field('أدخل كود الخصم'), 'SAVE');
      await tester.ensureVisible(find.text('تطبيق'));
      await tester.tap(find.text('تطبيق'));
      await tester.pumpAndSettle();
      expect(find.text('تم تطبيق كود الخصم بنجاح'), findsOneWidget);
      await next(tester);

      await select(tester, routeDropdown, 'City A - City B');
      expect(selection(tester, 0), 'City A');
      expect(selection(tester, 1), 'City B');
      await select(tester, routeDropdown, 'City C - City D');
      expect(selection(tester, 0), 'City C');
      expect(selection(tester, 1), 'City D');

      await previous(tester);
      expect(text(tester, field('أدخل كود الخصم')), 'SAVE');
      await previous(tester);
      expect(text(tester, field('أدخل اسم الراسل')), 'Edited sender');
      expect(text(tester, field('أدخل عنوان الراسل')), 'Edited address');
      expect(text(tester, field('أدخل اسم المستلم')), '');
      expect(text(tester, field('01xxxxxxxxx').last), '');
      verifyNever(() => create.call(any()));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('same-endpoint route renders safely but cannot submit', (
    tester,
  ) async {
    when(() => pricing.state).thenReturn(
      const PricingLoaded(
        ClientPricing(
          shopping: [],
          internal: null,
          external: [
            ShippingRoute(from: 'City A', to: 'City A', deliveryCost: 20),
          ],
        ),
      ),
    );
    await mount(
      tester,
      const ShippingRequestScreen(args: ShippingRequestArgs(isOutside: true)),
      size: const Size(390, 844),
    );
    await fillExternalParties(tester);
    await fillExternalShipment(tester);
    await select(tester, routeDropdown, 'City A - City A');
    expect(selection(tester, 0), 'City A');
    expect(selection(tester, 1), 'City A');
    await next(tester);
    expect(find.text('المسار يجب أن يحتوي على مكانين مختلفين'), findsOneWidget);
    expect(find.text('تأكيد الشحن'), findsNothing);
    verifyNever(() => create.call(any()));
    expect(tester.takeException(), isNull);
  });

  for (final outside in [false, true]) {
    testWidgets('${outside ? 'external' : 'internal'} shipping tour targets', (
      tester,
    ) async {
      await mount(
        tester,
        ShippingRequestScreen(args: ShippingRequestArgs(isOutside: outside)),
        size: const Size(390, 844),
      );
      expect(find.text(outside ? 'الطرفان' : 'الراسل'), findsOneWidget);
      expect(find.byType(AppTourHelpButton), findsOneWidget);
      await tester.tap(find.byTooltip('إعادة عرض الإرشادات'));
      final expectedSteps = outside ? 2 : 1;
      for (var i = 0; i < expectedSteps; i++) {
        for (var frame = 0; frame < 25; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final tooltip = tester.widget<AppTourTooltip>(
          find.byType(AppTourTooltip),
        );
        expect(tooltip.stepIndex, i);
        expect(tooltip.stepCount, expectedSteps);
        if (i == 0) {
          expect(
            tooltip.step.title,
            outside ? 'بياناتك كراسل' : 'بياناتك',
          );
        } else {
          expect(tooltip.step.title, 'بيانات المستلم');
        }
        final target = find.byKey(tooltip.step.targetKey);
        expect(target, findsOneWidget);
        if (i < expectedSteps - 1) {
          await tester.tap(
            find.descendant(
              of: find.byType(AppTourTooltip),
              matching: find.text('التالي'),
            ),
          );
        }
      }
      tester
          .widget<AppTourHelpButton>(find.byType(AppTourHelpButton))
          .controller!
          .onCancel!();
      await tester.pumpAndSettle();
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mounted old cart cannot save notes after session clear', (
    tester,
  ) async {
    await mount(tester, const ShopCartScreen());
    await storage.clearSession();
    await tester.enterText(field('أضف ملاحظة إن وجدت'), 'Old account notes');
    await tester.pump();
    expect(storage.getCartNotes(), isNull);
  });
}
