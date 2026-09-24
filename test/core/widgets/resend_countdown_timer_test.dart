import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/resend_countdown_timer.dart';

void main() {
  Future<void> pumpTimer(
    WidgetTester tester, {
    required DateTime? retryAt,
    required VoidCallback onResend,
    bool enabled = true,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ResendCountdownTimer(
          retryAt: retryAt,
          onResend: onResend,
          enabled: enabled,
        ),
      ),
    ),
  );

  testWidgets('resend becomes available at 120 seconds, not 119', (
    tester,
  ) async {
    await withClock(Clock(tester.binding.clock.now), () async {
      var sends = 0;
      await pumpTimer(
        tester,
        retryAt: clock.now().add(const Duration(seconds: 120)),
        onResend: () => sends++,
      );
      expect(find.text('02:00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 119));
      expect(find.text('00:01'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(sends, 0);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('إعادة الإرسال'), findsOneWidget);
      await tester.tap(find.byType(TextButton));
      await tester.pump();
      expect(sends, 1);
      // Only a new parent-provided deadline can restart the countdown.
      expect(find.text('إعادة الإرسال'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('إعادة الإرسال'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('null and past deadlines allow resend without self-restarting', (
    tester,
  ) async {
    await withClock(Clock(tester.binding.clock.now), () async {
      var sends = 0;
      for (final deadline in <DateTime?>[
        null,
        clock.now().subtract(const Duration(seconds: 1)),
      ]) {
        await pumpTimer(tester, retryAt: deadline, onResend: () => sends++);
        expect(
          tester.widget<TextButton>(find.byType(TextButton)).onPressed,
          isNotNull,
        );
        await tester.tap(find.byType(TextButton));
        await tester.pump();
        expect(find.text('إعادة الإرسال'), findsOneWidget);
      }
      expect(sends, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets(
    'same deadline survives rebuild and server correction replaces it',
    (tester) async {
      await withClock(Clock(tester.binding.clock.now), () async {
        var sends = 0;
        final originalDeadline = clock.now().add(const Duration(seconds: 120));
        await pumpTimer(
          tester,
          retryAt: originalDeadline,
          onResend: () => sends++,
        );
        final state = tester.state(find.byType(ResendCountdownTimer));
        await tester.pump(const Duration(seconds: 30));
        await pumpTimer(
          tester,
          retryAt: originalDeadline,
          onResend: () => sends++,
        );
        expect(tester.state(find.byType(ResendCountdownTimer)), same(state));
        expect(find.text('01:30'), findsOneWidget);

        final correctedDeadline = clock.now().add(const Duration(seconds: 180));
        await pumpTimer(
          tester,
          retryAt: correctedDeadline,
          onResend: () => sends++,
        );
        expect(find.text('03:00'), findsOneWidget);
        await tester.pump(const Duration(seconds: 179));
        expect(find.text('00:01'), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(TextButton), findsOneWidget);

        await pumpTimer(
          tester,
          retryAt: clock.now().add(const Duration(seconds: 10)),
          onResend: () => sends++,
        );
        expect(find.text('00:10'), findsOneWidget);
        expect(sends, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );

  testWidgets('fractional remaining second rounds up', (tester) async {
    await withClock(Clock(tester.binding.clock.now), () async {
      await pumpTimer(
        tester,
        retryAt: clock.now().add(const Duration(milliseconds: 120001)),
        onResend: () {},
      );
      expect(find.text('02:01'), findsOneWidget);
      await tester.pump(const Duration(seconds: 120));
      expect(find.text('00:01'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TextButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('resume recomputes deadline when periodic ticks were missed', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 9, 12, 12);
    await withClock(Clock(() => now), () async {
      await pumpTimer(
        tester,
        retryAt: now.add(const Duration(seconds: 120)),
        onResend: () {},
      );
      expect(find.text('02:00'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // Advance wall time only, without pumping the periodic timer.
      now = now.add(const Duration(seconds: 119));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('00:01'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(TextButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets(
    'waiting remains disabled after expiry until parent enables resend',
    (tester) async {
      await withClock(Clock(tester.binding.clock.now), () async {
        var sends = 0;
        final deadline = clock.now().add(const Duration(seconds: 120));
        await pumpTimer(
          tester,
          retryAt: deadline,
          enabled: false,
          onResend: () => sends++,
        );
        await tester.pump(const Duration(seconds: 120));
        expect(
          tester.widget<TextButton>(find.byType(TextButton)).onPressed,
          isNull,
        );
        await tester.tap(find.byType(TextButton));
        expect(sends, 0);

        await pumpTimer(tester, retryAt: deadline, onResend: () => sends++);
        expect(
          tester.widget<TextButton>(find.byType(TextButton)).onPressed,
          isNotNull,
        );
        await tester.tap(find.byType(TextButton));
        expect(sends, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );

  testWidgets('disposal cancels ticks and removes lifecycle observer', (
    tester,
  ) async {
    await withClock(Clock(tester.binding.clock.now), () async {
      var sends = 0;
      await pumpTimer(
        tester,
        retryAt: clock.now().add(const Duration(seconds: 120)),
        onResend: () => sends++,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 121));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(sends, 0);
    });
  });
}
