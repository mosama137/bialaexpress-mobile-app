import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/onboarding/presentation/views/onboarding_screen.dart';
import 'package:tawseel/features/onboarding/presentation/views/onboarding_screen_legacy.dart'
    as legacy;

void main() {
  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await font.load();
  });

  for (final old in [false, true]) {
    for (final size in [
      const Size(320, 568),
      const Size(568, 320),
      const Size(1024, 768),
    ]) {
      testWidgets('all onboarding pages fit at $size, 2x, legacy=$old', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.view.padding = const FakeViewPadding(
          left: 24,
          right: 24,
          top: 24,
          bottom: 20,
        );
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetPadding);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: old
                ? const legacy.OnboardingScreen()
                : const OnboardingScreen(),
          ),
        );
        const subtitles = [
          'نوصلك في أي مكان بسرعة وأمان',
          'اطلب من أي كشك أو متجر وإحنا نجيبهولك',
          'اعرف مكان طلبك لحظة بلحظة لحد ما يوصل',
        ];
        for (var page = 0; page < 3; page++) {
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.takeException(), isNull);
          final subtitle = find.text(subtitles[page]);
          await tester.ensureVisible(subtitle);
          await tester.pump();
          expect(subtitle.hitTestable(), findsOneWidget);
          final action = find.byType(ElevatedButton);
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).width, lessThanOrEqualTo(400));
          expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
          for (final image in tester.widgetList<Lottie>(find.byType(Lottie))) {
            expect(image.fit, BoxFit.contain);
          }
          if (page < 2) {
            await tester.tap(action);
            await tester.pump();
          } else {
            expect(find.text('ابدأ الآن').hitTestable(), findsOneWidget);
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
