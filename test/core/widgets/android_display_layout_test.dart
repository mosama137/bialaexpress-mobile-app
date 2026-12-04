import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/core/widgets/app_dialog.dart';
import 'package:tawseel/core/widgets/gradient_scaffold.dart';
import 'package:tawseel/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';
import 'package:tawseel/features/onboarding/presentation/views/onboarding_screen.dart';

class _MockDriverSessionCubit extends MockCubit<DriverSessionState>
    implements DriverSessionCubit {}

const _insets = EdgeInsets.fromLTRB(28, 24, 16, 32);

Widget _app(Widget home, {EdgeInsets insets = _insets, double textScale = 1}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        padding: insets,
        viewPadding: insets,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: home,
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'))).load();
  });

  testWidgets(
    'GradientScaffold consumes insets once and caps tablet content at 840',
    (tester) async {
      _setViewport(tester, const Size(800, 400));
      const contentKey = ValueKey('content');
      for (final size in [const Size(800, 400), const Size(1200, 800)]) {
        tester.view.physicalSize = size;
        for (final hasAppBar in [false, true]) {
          for (final nestedSafeArea in [false, true]) {
            EdgeInsets? remainingInsets;
            final content = Builder(
              builder: (context) {
                remainingInsets = MediaQuery.paddingOf(context);
                return const SizedBox.expand(key: contentKey);
              },
            );
            await tester.pumpWidget(
              _app(
                GradientScaffold(
                  appBar: hasAppBar ? AppBar() : null,
                  body: nestedSafeArea ? SafeArea(child: content) : content,
                ),
              ),
            );

            final availableWidth = size.width - _insets.horizontal;
            final width = availableWidth > 840 ? 840.0 : availableWidth;
            final left = _insets.left + (availableWidth - width) / 2;
            final top = _insets.top + (hasAppBar ? kToolbarHeight : 0);
            expect(
              tester.getRect(find.byKey(contentKey)),
              Rect.fromLTWH(
                left,
                top,
                width,
                size.height - top - _insets.bottom,
              ),
            );
            expect(remainingInsets, EdgeInsets.zero);
            expect(tester.takeException(), isNull);
          }
        }
      }
    },
  );

  testWidgets('shell leaves the bottom inset to BottomNavigationBar', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    const bodyKey = ValueKey('shell-body');
    double? unpaddedNavigationHeight;
    for (final bottom in [0.0, 32.0]) {
      await tester.pumpWidget(
        _app(
          Scaffold(
            appBar: AppBar(),
            body: const AppContent(
              bottom: false,
              child: SizedBox.expand(key: bodyKey),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              bottom: false,
              child: BottomNavigationBar(
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.home),
                    label: 'الرئيسية',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.person),
                    label: 'حسابي',
                  ),
                ],
              ),
            ),
          ),
          insets: _insets.copyWith(bottom: bottom),
        ),
      );

      final body = tester.getRect(find.byKey(bodyKey));
      final navigation = tester.getRect(find.byType(BottomNavigationBar));
      unpaddedNavigationHeight ??= navigation.height;
      expect(
        navigation.height,
        closeTo(unpaddedNavigationHeight + bottom, 0.001),
      );
      expect(navigation.bottom, 800);
      expect(body.bottom, navigation.top);
      expect(body.left, _insets.left);
      expect(body.right, 400 - _insets.right);
      expect(navigation.left, _insets.left);
      expect(navigation.right, 400 - _insets.right);
      for (final label in ['الرئيسية', 'حسابي']) {
        expect(find.text(label).hitTestable(), findsOneWidget);
        expect(
          tester.getRect(find.text(label)).bottom,
          lessThanOrEqualTo(800 - bottom),
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'onboarding keeps its page and reachable controls after large-text resizing',
    (tester) async {
      _setViewport(tester, const Size(390, 844));
      await tester.pumpWidget(_app(const OnboardingScreen(), textScale: 2));
      final screenState = tester.state(find.byType(OnboardingScreen));

      // Advance only to page two: skip/final-next would access storage/router.
      await tester.tap(find.text('التالي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 300));

      for (final size in [
        const Size(844, 390),
        const Size(1024, 768),
        const Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        // Lottie repeats indefinitely, so do not use pumpAndSettle here.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.state(find.byType(OnboardingScreen)), same(screenState));
        final pageView = tester.widget<PageView>(find.byType(PageView));
        expect(pageView.controller!.page, closeTo(1, 0.001));
        expect(
          tester.getSize(find.byType(PageView)).width,
          lessThanOrEqualTo(600),
        );
        expect(find.text('التالي').hitTestable(), findsOneWidget);
        expect(find.text('تخطي').hitTestable(), findsOneWidget);
        final nextButton = tester.getRect(find.byType(ElevatedButton));
        expect(nextButton.width, lessThanOrEqualTo(400));
        expect(
          nextButton.bottom,
          lessThanOrEqualTo(size.height - _insets.bottom),
        );
        expect(nextButton.left, greaterThanOrEqualTo(_insets.left));
        expect(nextButton.right, lessThanOrEqualTo(size.width - _insets.right));

        final subtitle = find.text(
          'اطلب كابتن لمشاويرك أو ابعت شحنة أو أكتر في نفس الطلب بأسعار واضحة قبل التأكيد.',
        );
        await tester.ensureVisible(subtitle);
        await tester.pump();
        expect(subtitle.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  final shippingOffer = CaptainOrderEntity(
    id: 42,
    formattedOrderId: 'TEST-42',
    type: CaptainOrderType.shipping,
    status: 'PENDING',
    deliveryCost: 25,
    shippingType: 'EXTERNAL',
    from: 'بيلا - شارع المحطة بجوار المكتب الرئيسي',
    to: 'كفر الشيخ - مكتب الشحن في وسط المدينة',
    receiverPhone: 'test-phone',
    receiverName: 'مستلم تجريبي',
    createdAt: DateTime.utc(2026),
  );
  for (final scenario in [
    (
      name: 'idle',
      state: const DriverSessionReady(
        completedOrders: [],
        isAvailable: true,
        availabilitySync: AvailabilitySync.confirmed,
      ),
      status: 'متاح',
      actions: <String>[],
    ),
    (
      name: 'shipping offer',
      state: DriverSessionReady(
        completedOrders: const [],
        isAvailable: true,
        availabilitySync: AvailabilitySync.confirmed,
        availableOffer: shippingOffer,
      ),
      status: 'طلب جديد',
      actions: ['رفض', 'قبول'],
    ),
    (
      name: 'active shipping',
      state: DriverSessionReady(
        completedOrders: const [],
        isAvailable: false,
        availabilitySync: AvailabilitySync.confirmed,
        activeOrder: shippingOffer.copyWith(status: 'IN_PROGRESS'),
      ),
      status: 'في اوردر',
      actions: ['تم التسليم للمكتب'],
    ),
  ]) {
    testWidgets(
      'driver dashboard ${scenario.name} stays reachable with 2x text after resizing',
      (tester) async {
        _setViewport(tester, const Size(640, 360));
        final cubit = _MockDriverSessionCubit();
        whenListen(
          cubit,
          const Stream<DriverSessionState>.empty(),
          initialState: scenario.state,
        );
        addTearDown(cubit.close);
        await tester.pumpWidget(
          _app(
            BlocProvider<DriverSessionCubit>.value(
              value: cubit,
              child: Scaffold(
                appBar: AppBar(),
                body: const AppContent(child: DriverDashboardScreen()),
              ),
            ),
            textScale: 2,
          ),
        );

        final scrollable = find.descendant(
          of: find.byType(DriverDashboardScreen),
          matching: find.byType(Scrollable),
        );
        for (final size in [
          const Size(640, 360),
          const Size(1200, 800),
          const Size(320, 568),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(DriverDashboardScreen)).width,
            lessThanOrEqualTo(840),
          );

          await tester.scrollUntilVisible(
            // Reveal the whole wrapping group, including controls that can be
            // taller than the heading, rather than aligning a single text row.
            find.ancestor(of: find.text('الحالة'), matching: find.byType(Wrap)),
            -100,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          expect(find.text('الحالة').hitTestable(), findsOneWidget);
          expect(find.text(scenario.status).hitTestable(), findsOneWidget);
          expect(find.byType(Switch).hitTestable(), findsOneWidget);
          for (final target in [
            find.text('الحالة'),
            find.text(scenario.status),
            find.byType(Switch),
          ]) {
            final rect = tester.getRect(target);
            expect(rect.left, greaterThanOrEqualTo(_insets.left));
            expect(rect.right, lessThanOrEqualTo(size.width - _insets.right));
            expect(
              rect.top,
              greaterThanOrEqualTo(_insets.top + kToolbarHeight),
            );
            expect(
              rect.bottom,
              lessThanOrEqualTo(size.height - _insets.bottom),
            );
          }
          final toggle = tester.widget<Switch>(find.byType(Switch));
          expect(toggle.value, isTrue);
          expect(
            toggle.onChanged,
            scenario.state.activeOrder == null ? isNotNull : isNull,
          );
          expect(tester.takeException(), isNull);

          final targets = [
            if (scenario.actions.isEmpty)
              find.text('لا توجد فرص توصيل حالياً')
            else
              find.text(shippingOffer.formattedOrderId),
            for (final label in scenario.actions)
              find.ancestor(
                of: find.text(label),
                matching: find.byWidgetPredicate(
                  (widget) => widget is ButtonStyleButton,
                ),
              ),
          ];
          for (final target in targets) {
            await tester.scrollUntilVisible(
              target,
              100,
              scrollable: scrollable,
            );
            await tester.pumpAndSettle();
            expect(target.hitTestable(), findsOneWidget);
            final rect = tester.getRect(target);
            expect(rect.left, greaterThanOrEqualTo(_insets.left));
            expect(rect.right, lessThanOrEqualTo(size.width - _insets.right));
            expect(
              rect.top,
              greaterThanOrEqualTo(_insets.top + kToolbarHeight),
            );
            expect(
              rect.bottom,
              lessThanOrEqualTo(size.height - _insets.bottom),
            );
            expect(tester.takeException(), isNull);
          }
          if (size.height == 360) {
            expect(
              tester.state<ScrollableState>(scrollable).position.pixels,
              greaterThan(0),
            );
          }
        }
        verifyNever(() => cubit.toggleAvailability());
        verifyNever(() => cubit.refreshNow());
        verifyNever(() => cubit.acceptCurrentOffer());
        verifyNever(() => cubit.declineCurrentOffer());
        verifyNever(() => cubit.completeActiveOrder());
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final size in [const Size(320, 568), const Size(640, 360)]) {
    testWidgets(
      'AppDialog Arabic actions remain reachable at 2x text on $size',
      (tester) async {
        _setViewport(tester, size);
        bool? result;
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await AppDialog.confirm(
                      context,
                      title: 'الخروج من التطبيق',
                      message: 'هل تريد إغلاق التطبيق والعودة لاحقاً؟ ' * 8,
                      primaryLabel: 'تأكيد الخروج',
                      secondaryLabel: 'البقاء هنا',
                    );
                  },
                  child: const Text('فتح الحوار'),
                ),
              ),
            ),
            textScale: 2,
          ),
        );

        for (final confirm in [false, true]) {
          result = null;
          await tester.tap(find.text('فتح الحوار'));
          await tester.pumpAndSettle();
          final scrollable = find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(Scrollable),
          );
          expect(
            tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
            greaterThan(0),
          );
          for (final label in ['تأكيد الخروج', 'البقاء هنا']) {
            final action = find.ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            );
            expect(action.hitTestable(), findsOneWidget);
            final rect = tester.getRect(action);
            expect(rect.left, greaterThanOrEqualTo(_insets.left));
            expect(rect.right, lessThanOrEqualTo(size.width - _insets.right));
            expect(rect.top, greaterThanOrEqualTo(_insets.top));
            expect(
              rect.bottom,
              lessThanOrEqualTo(size.height - _insets.bottom),
            );
          }
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(confirm ? 'تأكيد الخروج' : 'البقاء هنا'));
          await tester.pumpAndSettle();
          expect(result, confirm);
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
