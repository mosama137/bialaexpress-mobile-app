import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';

void main() {
  group('ConnectivityCubit', () {
    blocTest<ConnectivityCubit, ConnectivityState>(
      'emits ConnectivityOffline when the stream reports none',
      build: () => ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: Stream.fromIterable([
          [ConnectivityResult.none],
        ]),
      ),
      expect: () => [isA<ConnectivityOffline>()],
    );

    blocTest<ConnectivityCubit, ConnectivityState>(
      'emits ConnectivityOnline when the stream reports wifi after none',
      build: () => ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: Stream.fromIterable([
          [ConnectivityResult.wifi],
        ]),
      ),
      expect: () => [isA<ConnectivityOnline>()],
    );

    test('isOffline reflects state', () {
      final cubit = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      expect(cubit.isOffline, isTrue);
      cubit.close();
    });
  });
}
