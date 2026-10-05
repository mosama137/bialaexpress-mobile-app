import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/splash/presentation/views/splash_screen.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await font.load();
  });

  for (final size in [
    const Size(320, 568),
    const Size(568, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('splash scrolls without shrinking 2x text at $size', (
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
          home: const SplashScreen(),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
      expect(tester.getSize(find.byType(Image)), const Size(96, 96));
      expect(
        tester.getSize(find.byType(SingleChildScrollView)).width,
        lessThanOrEqualTo(600),
      );
      await tester.ensureVisible(find.text('الوجهة المستقبلية'));
      await tester.pump();
      expect(find.text('الوجهة المستقبلية').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      // Drain the existing navigation delay after disposal, without routing.
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
