import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/utils/price_formatter.dart';
import 'package:tawseel/core/utils/retry_scheduler.dart';

void main() {
  group('RetryScheduler', () {
    test('uses exponential backoff and stops after maxAttempts', () async {
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      addTearDown(connectivity.close);

      final scheduler = RetryScheduler(
        initialDelay: const Duration(milliseconds: 20),
        maxDelay: const Duration(milliseconds: 80),
        maxAttempts: 3,
        connectivity: connectivity,
      );
      addTearDown(scheduler.dispose);

      var attempts = 0;
      void trigger() {
        attempts++;
        scheduler.schedule(trigger);
      }

      scheduler.schedule(trigger);
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(attempts, 3);
    });

    test('pauses retries while offline and triggers once back online', () async {
      final streamController =
          StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(streamController.close);

      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: streamController.stream,
      );
      addTearDown(connectivity.close);

      final scheduler = RetryScheduler(
        initialDelay: const Duration(milliseconds: 10),
        maxAttempts: 3,
        connectivity: connectivity,
      );
      addTearDown(scheduler.dispose);

      var attempts = 0;
      scheduler.schedule(() => attempts++);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(attempts, 0);

      streamController.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(attempts, 1);
    });

    test('dispose cancels pending retry', () async {
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      addTearDown(connectivity.close);

      final scheduler = RetryScheduler(
        initialDelay: const Duration(milliseconds: 40),
        connectivity: connectivity,
      );

      var attempts = 0;
      scheduler.schedule(() => attempts++);
      scheduler.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(attempts, 0);
    });
  });

  group('PriceFormatter', () {
    test('formats integer and decimal prices and quantities', () {
      expect(formatPriceValue(null), '');
      expect(formatPriceValue(''), '');
      expect(formatPriceValue('25.00'), '25');
      expect(formatPriceValue('25.5'), '25.50');
      expect(formatPriceValue('abc'), 'abc');

      expect(formatQuantityValue(2.0), '2');
      expect(formatQuantityValue(1.5), '1.5');
    });
  });
}
