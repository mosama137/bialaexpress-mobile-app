import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/core/widgets/checkout_layout.dart';
import 'package:tawseel/core/widgets/gradient_scaffold.dart';
import 'package:tawseel/core/widgets/section_card.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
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
    when(
      () => create.call(any()),
    ).thenAnswer((_) async => const Failure('Test submission'));
    when(() => pricing.state).thenReturn(
      const PricingLoaded(
        ClientPricing(
          shopping: [ShopPricingTier(shopCount: 1, deliveryCost: 10)],
          internal: ShippingPrice(deliveryCost: 10),
          external: [route],
        ),
      ),
    );
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<UserProfileService>(profile);
    getIt.registerSingleton<CheckPromoUseCase>(MockPromo());
    getIt.registerSingleton<AppTourService>(AppTourService(prefs));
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
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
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
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  String? selection(WidgetTester tester, int index) =>
      tester.state<FormFieldState<String>>(stringDropdowns.at(index)).value;

  for (final (name, screen, addressHint, submitLabel) in [
    (
      'internal shipping',
      const ShippingRequestScreen(isOutsideType: false),
      'أدخل عنوان الراسل',
      'تأكيد الشحن',
    ),
    (
      'external shipping',
      const ShippingRequestScreen(isOutsideType: true),
      'أدخل عنوان الراسل',
      'تأكيد الشحن',
    ),
    ('cart', const ShopCartScreen(), 'أدخل العنوان', 'تأكيد الطلب'),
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

        if (name == 'external shipping') {
          await select(tester, routeDropdown, 'City A - City B');
          await select(tester, stringDropdowns.first, 'City B');
        }
        final address = field(addressHint);
        await tester.ensureVisible(address);
        await tester.enterText(address, 'Resize draft address');
        await tester.pumpAndSettle();
        final screenState = tester.state(find.byType(screen.runtimeType));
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
          expect(
            tester.state(find.byType(screen.runtimeType)),
            same(screenState),
          );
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
            expect(storage.getCartRecipientAddress(), 'Resize draft address');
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

  for (final draft in [null, 'Draft address', '']) {
    testWidgets(
      'cart saved draft ($draft) takes precedence, edits reach submitted payload',
      (tester) async {
        if (draft != null) {
          await storage.saveCartRecipientInfo(
            name: 'Recipient',
            phone: '01100000000',
            address: draft,
            notes: 'Note',
          );
        }
        await mount(tester, const ShopCartScreen());
        expect(text(tester, field('أدخل العنوان')), draft ?? 'Saved address');
        await tester.enterText(field('أدخل العنوان'), 'Edited recipient');
        await tester.pump();
        expect(storage.getCartRecipientAddress(), 'Edited recipient');
        await tester.ensureVisible(find.text('تأكيد الطلب'));
        await tester.tap(find.text('تأكيد الطلب'));
        await tester.pumpAndSettle();
        final body =
            verify(() => create.call(captureAny())).captured.single as Map;
        expect(body['receiverAddress'], 'Edited recipient');
        expect(storage.getAddress(), 'Saved address');
      },
    );
  }

  testWidgets(
    'late cart profile refresh fills missing address but never replaces edits',
    (tester) async {
      final pending = Completer<bool>();
      when(() => profile.refresh()).thenAnswer((_) => pending.future);
      await mount(tester, const ShopCartScreen());
      await tester.enterText(field('أدخل العنوان'), 'Edited recipient');
      await storage.saveUserProfile(
        userId: 1,
        fullName: 'Sender',
        phoneNumber: '01000000000',
        address: 'Refreshed address',
      );
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(text(tester, field('أدخل العنوان')), 'Edited recipient');
    },
  );

  testWidgets('cart refresh fills an untouched legacy profile address', (
    tester,
  ) async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
    );
    final pending = Completer<bool>();
    when(() => profile.refresh()).thenAnswer((_) => pending.future);
    await mount(tester, const ShopCartScreen());
    expect(text(tester, field('أدخل العنوان')), '');
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Sender',
      phoneNumber: '01000000000',
      address: 'Refreshed address',
    );
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(text(tester, field('أدخل العنوان')), 'Refreshed address');
  });

  for (final outside in [false, true]) {
    testWidgets(
      '${outside ? 'external' : 'internal'} shipping fills sender only and submits edited address',
      (tester) async {
        await mount(tester, ShippingRequestScreen(isOutsideType: outside));
        expect(text(tester, field('أدخل عنوان الراسل')), 'Saved address');
        expect(text(tester, field('أدخل اسم المستلم')), '');
        if (outside) {
          expect(find.text('اختر المسار'), findsOneWidget);
          tester
              .widget<DropdownButtonFormField<ShippingRoute>>(
                find.byType(DropdownButtonFormField<ShippingRoute>),
              )
              .onChanged!(route);
        } else {
          expect(text(tester, field('أدخل العنوان')), '');
          await tester.enterText(field('أدخل العنوان'), 'Receiver address');
        }
        await tester.enterText(field('أدخل عنوان الراسل'), 'Edited sender');
        await tester.enterText(field('أدخل اسم المستلم'), 'Receiver');
        await tester.enterText(field('01xxxxxxxxx').last, '01100000000');
        await tester.enterText(field('صف محتوى الشحنة'), 'Package');
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byType(DropdownButtonFormField<String>).last,
            )
            .onChanged!('طرد');
        await tester.pump();
        await tester.ensureVisible(find.text('تأكيد الشحن'));
        await tester.tap(find.text('تأكيد الشحن'));
        await tester.pumpAndSettle();
        final body =
            verify(() => create.call(captureAny())).captured.single as Map;
        expect(body['senderAddress'], 'Edited sender');
        expect(body['ShippingType'], outside ? 'EXTERNAL' : 'INTERNAL');
        expect(body['receiverAddress'], outside ? isNull : 'Receiver address');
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
        await tester.enterText(field('أدخل عنوان الراسل'), 'Edited sender');
        await storage.saveUserProfile(
          userId: 1,
          fullName: 'Sender',
          phoneNumber: '01000000000',
          address: 'New saved address',
        );
        pending.complete(true);
        await tester.pumpAndSettle();
        expect(text(tester, field('أدخل عنوان الراسل')), 'Edited sender');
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
      expect(border(field('أدخل اسم المستلم')), AppColors.errorBorder);
      expect(border(field('01xxxxxxxxx').last), AppColors.errorBorder);
      expect(border(field('أدخل اسم الراسل')), AppColors.errorBorder);

      await select(tester, stringDropdowns.at(0), 'City B');
      await select(tester, routeDropdown, 'City A - City B');
      expect(text(tester, field('أدخل اسم المستلم')), '!');
      expect(text(tester, field('01xxxxxxxxx').last), '012');
      expect(border(field('أدخل اسم المستلم')), AppColors.errorBorder);
      expect(border(field('01xxxxxxxxx').last), AppColors.errorBorder);
      expect(selection(tester, 0), 'City B');

      await select(tester, routeDropdown, 'City C - City D');
      expect(selection(tester, 0), 'City C');
      expect(selection(tester, 1), 'City D');
      expect(text(tester, field('أدخل اسم المستلم')), '');
      expect(text(tester, field('01xxxxxxxxx').last), '');
      expect(border(field('أدخل اسم المستلم')), AppColors.primaryMuted);
      expect(border(field('01xxxxxxxxx').last), AppColors.primaryMuted);
      expect(text(tester, field('أدخل اسم الراسل')), '!');
      expect(border(field('أدخل اسم الراسل')), AppColors.errorBorder);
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
      }
      final titles = [
        if (outside) ...['بيانات المسار', 'مكان الراسل', 'مكان المستلم'],
        'بيانات الراسل',
        'بيانات المستلم',
        'بيانات الشحنة',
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
          find.descendant(of: target, matching: find.text(titles[i])),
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

  testWidgets(
    'mounted old cart cannot save recipient data after session clear',
    (tester) async {
      await mount(tester, const ShopCartScreen());
      await storage.clearSession();
      await tester.enterText(field('أدخل العنوان'), 'Old account draft');
      await tester.pump();
      expect(storage.getCartRecipientAddress(), isNull);
    },
  );
}
