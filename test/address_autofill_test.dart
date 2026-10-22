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
import 'package:tawseel/core/widgets/section_card.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/domain/usecases/check_promo_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_pricing/domain/entities/client_pricing.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_state.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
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
          const ShippingRequestScreen(isOutsideType: true),
          size: size,
          scale: 2,
        );
        await select(
          tester,
          routeDropdown,
          '${longRoute.from} - ${longRoute.to}',
        );
        await select(tester, stringDropdowns.first, longRoute.to);
        expect(selection(tester, 0), longRoute.to);
        await select(tester, stringDropdowns.last, 'طرد');
        await tester.ensureVisible(field('أدخل كود الخصم'));
        await tester.enterText(field('أدخل كود الخصم'), 'SAVE');
        await tester.ensureVisible(find.text('تطبيق'));
        await tester.tap(find.text('تطبيق'));
        await tester.pumpAndSettle();
        expect(find.text('تم تطبيق كود الخصم بنجاح'), findsOneWidget);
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

  for (final screen in [
    const ShopCartScreen(),
    const ShippingRequestScreen(isOutsideType: true),
  ]) {
    testWidgets(
      '${screen.runtimeType} large-text pricing retry stays reachable',
      (tester) async {
        when(
          () => pricing.state,
        ).thenReturn(const PricingError('Test pricing error'));
        await mount(tester, screen, size: const Size(320, 568), scale: 2);
        final retry = find.widgetWithText(
          TextButton,
          screen is ShopCartScreen
              ? 'فشل التحميل، أعد المحاولة'
              : 'فشل تحميل الأسعار، أعد المحاولة',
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
      const ShippingRequestScreen(isOutsideType: false),
      'أدخل عنوان الاستلام',
      'تأكيد الشحن',
    ),
    (
      'external shipping',
      const ShippingRequestScreen(isOutsideType: true),
      'أدخل عنوان الراسل',
      'تأكيد الشحن',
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
        if (name == 'external shipping') {
          await select(tester, routeDropdown, 'City A - City B');
          await select(tester, stringDropdowns.first, 'City B');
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
        final submit = find.widgetWithText(
          name == 'internal shipping' ? FilledButton : ElevatedButton,
          submitLabel,
        );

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
          } else if (name == 'external shipping') {
            expect(selection(tester, 0), 'City B');
            expect(selection(tester, 1), 'City A');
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
      await tours.reset('external_shipping_request_screen_tour');
      final updates = StreamController<PricingState>();
      addTearDown(updates.close);
      whenListen(pricing, updates.stream, initialState: PricingLoading());
      await mount(
        tester,
        const ShippingRequestScreen(isOutsideType: true),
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
      expect(tooltip.step.title, 'بيانات المسار');
      expect(tooltip.stepCount, 7);
      expect(tours.isCompleted('shipping_request_screen_tour'), isTrue);
      expect(
        tours.isCompleted('external_shipping_request_screen_tour'),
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
      expect(
        tours.isCompleted('external_shipping_request_screen_tour'),
        isTrue,
      );
      verifyNever(() => create.call(any()));
      expect(tester.takeException(), isNull);
    },
  );

  for (final outside in [false, true]) {
    testWidgets(
      '${outside ? 'external' : 'internal'} shipping fills sender only and submits edited address',
      (tester) async {
        await mount(tester, ShippingRequestScreen(isOutsideType: outside));
        final senderHint = outside
            ? 'أدخل عنوان الراسل'
            : 'أدخل عنوان الاستلام';
        expect(text(tester, field(senderHint)), 'Saved address');
        expect(text(tester, field('أدخل اسم المستلم')), '');
        if (outside) {
          expect(find.text('اختر المسار'), findsOneWidget);
          tester
              .widget<DropdownButtonFormField<ShippingRoute>>(
                find.byType(DropdownButtonFormField<ShippingRoute>),
              )
              .onChanged!(route);
        } else {
          expect(text(tester, field('أدخل عنوان المستلم')), '');
          await tester.enterText(
            field('أدخل عنوان المستلم'),
            'Receiver address',
          );
        }
        await tester.enterText(field(senderHint), 'Edited sender');
        await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
        await tester.enterText(field('01xxxxxxxxx').last, '01100000000');
        await tester.enterText(field('صف محتوى الشحنة'), 'Package');
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byType(DropdownButtonFormField<String>).last,
            )
            .onChanged!(outside ? 'طرد' : 'CAR');
        await tester.pump();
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
        } else {
          expect(
            (body['shipments'] as List).single['receiverAddress'],
            'Receiver address',
          );
          expect(body['vehicleType'], 'CAR');
        }
        expect(body['from'], outside ? 'City A' : isNull);
        expect(body['to'], outside ? 'City B' : isNull);
        expect(storage.getAddress(), 'Saved address');
      },
    );

    testWidgets(
      '${outside ? 'external' : 'internal'} shipping refresh does not replace user edits',
      (tester) async {
        final pending = Completer<bool>();
        when(() => profile.refresh()).thenAnswer((_) => pending.future);
        await mount(tester, ShippingRequestScreen(isOutsideType: outside));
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
        const ShippingRequestScreen(isOutsideType: true),
        size: const Size(390, 844),
      );
      final cards = find.byType(SectionCard);
      expect(tester.widgetList<SectionCard>(cards).map((card) => card.title), [
        'بيانات المسار',
        'بيانات الراسل',
        'بيانات المستلم',
        'بيانات الشحنة',
      ]);
      expect(
        find.descendant(of: cards.first, matching: routeDropdown),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cards.at(2), matching: stringDropdowns),
        findsNothing,
      );
      for (var i = 0; i < 2; i++) {
        final dropdown = tester.widget<DropdownButtonFormField<String>>(
          stringDropdowns.at(i),
        );
        expect(dropdown.onChanged, isNull);
        expect(
          tester
              .widget<DropdownButton<String>>(
                find.descendant(
                  of: stringDropdowns.at(i),
                  matching: find.byType(DropdownButton<String>),
                ),
              )
              .items,
          isEmpty,
        );
        expect(selection(tester, i), isNull);
      }

      // First selection must not discard recipient data entered beforehand.
      await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
      await tester.enterText(field('01xxxxxxxxx').last, '01100000000');
      await select(tester, routeDropdown, 'City A - City B');
      expect(selection(tester, 0), 'City A');
      expect(selection(tester, 1), 'City B');
      expect(find.text('20.00 ج.م'), findsOneWidget);

      await select(tester, stringDropdowns.at(0), 'City B');
      expect(selection(tester, 0), 'City B');
      expect(selection(tester, 1), 'City A');
      expect(text(tester, field('أدخل اسم المستلم')), 'Receiver');
      expect(text(tester, field('01xxxxxxxxx').last), '01100000000');
      await select(tester, stringDropdowns.at(1), 'City B');
      expect(selection(tester, 0), 'City A');
      expect(selection(tester, 1), 'City B');
      await select(tester, stringDropdowns.at(1), 'City A');
      await select(tester, routeDropdown, 'City A - City B');
      expect(selection(tester, 0), 'City B');
      expect(selection(tester, 1), 'City A');
      expect(text(tester, field('أدخل اسم المستلم')), 'Receiver');
      expect(text(tester, field('01xxxxxxxxx').last), '01100000000');
      expect(find.text('20.00 ج.م'), findsOneWidget);

      await tester.enterText(field('صف محتوى الشحنة'), 'Package');
      await select(tester, stringDropdowns.last, 'طرد');
      await tester.tap(find.text('تأكيد الشحن'));
      await tester.pump();
      final body =
          verify(() => create.call(captureAny())).captured.single as Map;
      expect(body['from'], 'City B');
      expect(body['to'], 'City A');
      expect(body['deliveryCost'], '20.00');
      expect(body['receiverName'], 'Receiver');
      expect(body['receiverPhone'], '01100000000');
      expect(
        tester
            .widget<DropdownButtonFormField<ShippingRoute>>(routeDropdown)
            .onChanged,
        isNull,
      );
      for (var i = 0; i < 2; i++) {
        expect(
          tester
              .widget<DropdownButtonFormField<String>>(stringDropdowns.at(i))
              .onChanged,
          isNull,
        );
      }
      expect(selection(tester, 0), 'City B');
      expect(selection(tester, 1), 'City A');
      pending.complete(const Failure('Test submission'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<ShippingRoute>>(routeDropdown)
            .onChanged,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'different route clears recipient and errors only, restores endpoints and keeps applied promo',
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
        const ShippingRequestScreen(isOutsideType: true),
        size: const Size(390, 844),
      );
      await select(tester, routeDropdown, 'City A - City B');
      await tester.enterText(field('أدخل اسم الراسل'), '!');
      await tester.enterText(field('أدخل عنوان الراسل'), 'Edited sender');
      await tester.enterText(field('أدخل اسم المستلم'), '!');
      await tester.enterText(field('01xxxxxxxxx').last, '012');
      await tester.enterText(field('صف محتوى الشحنة'), 'Package');
      await tester.enterText(field('0.00'), '12.50');
      await select(tester, stringDropdowns.last, 'طرد');
      await tester.enterText(field('أدخل كود الخصم'), 'SAVE');
      await tester.ensureVisible(find.text('تطبيق'));
      await tester.tap(find.text('تطبيق'));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد الشحن'));
      await tester.pumpAndSettle();
      Color border(Finder finder) => tester
          .widget<TextField>(finder)
          .decoration!
          .enabledBorder!
          .borderSide
          .color;
      expect(border(field('أدخل اسم المستلم')), AppColors.error);
      expect(border(field('01xxxxxxxxx').last), AppColors.error);
      expect(border(field('أدخل اسم الراسل')), AppColors.error);

      await select(tester, stringDropdowns.at(0), 'City B');
      await select(tester, routeDropdown, 'City A - City B');
      expect(text(tester, field('أدخل اسم المستلم')), '!');
      expect(text(tester, field('01xxxxxxxxx').last), '012');
      expect(border(field('أدخل اسم المستلم')), AppColors.error);
      expect(border(field('01xxxxxxxxx').last), AppColors.error);
      expect(selection(tester, 0), 'City B');

      await select(tester, routeDropdown, 'City C - City D');
      expect(selection(tester, 0), 'City C');
      expect(selection(tester, 1), 'City D');
      expect(text(tester, field('أدخل اسم المستلم')), '');
      expect(text(tester, field('01xxxxxxxxx').last), '');
      expect(border(field('أدخل اسم المستلم')), AppColors.olive);
      expect(border(field('01xxxxxxxxx').last), AppColors.olive);
      expect(text(tester, field('أدخل اسم الراسل')), '!');
      expect(border(field('أدخل اسم الراسل')), AppColors.error);
      expect(text(tester, field('01xxxxxxxxx').first), '01000000000');
      expect(text(tester, field('أدخل عنوان الراسل')), 'Edited sender');
      expect(text(tester, field('صف محتوى الشحنة')), 'Package');
      expect(text(tester, field('0.00')), '12.50');
      expect(selection(tester, 2), 'طرد');
      expect(text(tester, field('أدخل كود الخصم')), 'SAVE');
      expect(find.text('تم تطبيق كود الخصم بنجاح'), findsOneWidget);
      expect(find.text('30.00 ج.م'), findsOneWidget);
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
      const ShippingRequestScreen(isOutsideType: true),
      size: const Size(390, 844),
    );
    await select(tester, routeDropdown, 'City A - City A');
    expect(selection(tester, 0), 'City A');
    expect(selection(tester, 1), 'City A');
    await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
    await tester.enterText(field('01xxxxxxxxx').last, '01100000000');
    await tester.enterText(field('صف محتوى الشحنة'), 'Package');
    await select(tester, stringDropdowns.last, 'طرد');
    await tester.tap(find.text('تأكيد الشحن'));
    await tester.pumpAndSettle();
    expect(find.text('المسار يجب أن يحتوي على مكانين مختلفين'), findsOneWidget);
    verifyNever(() => create.call(any()));
    expect(tester.takeException(), isNull);
  });

  for (final outside in [false, true]) {
    testWidgets('${outside ? 'external' : 'internal'} shipping tour targets', (
      tester,
    ) async {
      await mount(
        tester,
        ShippingRequestScreen(isOutsideType: outside),
        size: const Size(390, 844),
      );
      if (!outside) {
        expect(routeDropdown, findsNothing);
        expect(stringDropdowns, findsOneWidget);
        expect(find.text('بيانات المسار'), findsNothing);
        expect(find.text('مكان الراسل'), findsNothing);
        expect(find.text('مكان المستلم'), findsNothing);
        expect(find.byType(AppTourHelpButton), findsOneWidget);
        expect(find.text('بيانات الراسل'), findsOneWidget);
        expect(find.text('الشحنة ١'), findsOneWidget);
        expect(find.text('إضافة شحنة'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      final titles = [
        if (outside) ...['بيانات المسار', 'مكان الراسل', 'مكان المستلم'],
        'بيانات الراسل',
        if (outside) ...[
          'بيانات المستلم',
          'بيانات الشحنة',
        ] else ...[
          'الشحنة ١',
          'إضافة شحنة',
          'اختيار المركبة',
          'كود الخصم (اختياري)',
        ],
        'تأكيد الشحن',
      ];
      await tester.tap(find.byTooltip('إعادة عرض الإرشادات'));
      for (var i = 0; i < titles.length; i++) {
        // The tour pulses indefinitely, so do not use pumpAndSettle here.
        for (var frame = 0; frame < 25; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final tooltip = tester.widget<AppTourTooltip>(
          find.byType(AppTourTooltip),
        );
        expect(tooltip.stepIndex, i);
        expect(tooltip.stepCount, titles.length);
        expect(tooltip.step.title, titles[i]);
        final target = find.byKey(tooltip.step.targetKey);
        expect(target, findsOneWidget);
        expect(
          find.descendant(
            of: target,
            matching: find.text(
              titles[i] == 'اختيار المركبة'
                  ? 'اختار المركبة المناسبة للشحنة'
                  : titles[i],
            ),
          ),
          findsOneWidget,
        );
        if (outside && (i == 1 || i == 2)) {
          expect(tester.widget(target), isA<Column>());
          expect(
            find.descendant(of: target, matching: stringDropdowns.at(i - 1)),
            findsOneWidget,
          );
        }
        if (titles[i] == 'بيانات المستلم') {
          expect(
            tooltip.step.description,
            outside
                ? 'اكتب اسم ورقم اللي هيستلم الشحنة في المكان المختار في بيانات المسار.'
                : 'بيانات اللي هيستلم الشحنة، اسمه ورقمه وعنوانه.',
          );
        }
        if (i < titles.length - 1) {
          await tester.tap(find.text('التالي'));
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
