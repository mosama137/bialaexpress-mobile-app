import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/app_image_cache_manager.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/widgets/network_state_view.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_stores/domain/entities/shop_store.dart';
import 'package:tawseel/features/customer_stores/domain/repositories/stores_repository.dart';
import 'package:tawseel/features/customer_stores/domain/usecases/get_stores_usecase.dart';
import 'package:tawseel/features/customer_stores/presentation/cubit/shop_stores_cubit.dart';
import 'package:tawseel/features/customer_stores/presentation/cubit/shop_stores_state.dart';
import 'package:tawseel/features/customer_stores/presentation/views/store_selection_screen.dart';

class _QueuedStoresRepository implements StoresRepository {
  _QueuedStoresRepository(this._responses);
  final List<Result<List<ShopStore>>> _responses;
  int calls = 0;

  @override
  Future<Result<List<ShopStore>>> getStores() async {
    final index = calls < _responses.length ? calls : _responses.length - 1;
    calls++;
    return _responses[index];
  }
}

class _StubShopCubit extends Cubit<ShopState> implements ShopCubit {
  _StubShopCubit() : super(const ShopUpdated(cart: []));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(() async {
    await getIt.reset();
  });

  test('AppImageCacheManager detects immutable UUID WebP URLs accurately', () {
    expect(
      AppImageCacheManager.isImmutableImageUrl(
        'https://api.example.com/img/products/550e8400-e29b-41d4-a716-446655440000.webp',
      ),
      isTrue,
    );
    expect(
      AppImageCacheManager.isImmutableImageUrl(
        'https://api.example.com/img/stores/9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d.webp',
      ),
      isTrue,
    );
    expect(
      AppImageCacheManager.isImmutableImageUrl(
        'https://api.example.com/img/logo.png',
      ),
      isFalse,
    );
  });

  test('ShopStoresCubit caches stores locally and keeps them on refresh failure', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    const store = ShopStore(
      id: 1,
      category: 'SUPERMARKET',
      name: 'ماركت الأمل',
      isOpen: true,
    );

    final firstRepo = _QueuedStoresRepository([const Success([store])]);
    final firstCubit = ShopStoresCubit(GetStoresUseCase(firstRepo), storage);
    await firstCubit.load();
    expect(firstCubit.state.status, ShopStoresStatus.loaded);
    expect(firstCubit.state.stores, [store]);
    await firstCubit.close();

    // New cubit instance hydrates from cache immediately and retains stores
    // even when background network refresh fails.
    final failingRepo = _QueuedStoresRepository([
      const Failure('انتهت مهلة الاتصال'),
    ]);
    final secondCubit = ShopStoresCubit(GetStoresUseCase(failingRepo), storage);
    expect(secondCubit.state.status, ShopStoresStatus.loaded);
    expect(secondCubit.state.stores, [store]);

    await secondCubit.load();
    expect(secondCubit.state.status, ShopStoresStatus.loaded);
    expect(secondCubit.state.stores, [store]);
    await secondCubit.close();
  });

  testWidgets(
    'StoreSelectionScreen shows error state and retries on timeout failure',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'tour_completed_store_selection_screen_tour': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      getIt.registerSingleton<StorageService>(storage);
      getIt.registerSingleton<AppTourService>(AppTourService(prefs));

      const store = ShopStore(
        id: 2,
        category: 'SUPERMARKET',
        name: 'سوبرماركت الخير',
        isOpen: true,
      );
      final repo = _QueuedStoresRepository([
        const Failure('انتهت مهلة الاتصال بالسيرفر'),
        const Success([store]),
      ]);
      final storesCubit = ShopStoresCubit(GetStoresUseCase(repo), storage);
      final shopCubit = _StubShopCubit();
      addTearDown(storesCubit.close);
      addTearDown(shopCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider<ShopStoresCubit>.value(value: storesCubit),
              BlocProvider<ShopCubit>.value(value: shopCubit),
            ],
            child: const StoreSelectionScreen(categoryTitle: 'سوبرماركت'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NetworkStateView), findsOneWidget);
      expect(find.text('انتهت مهلة الاتصال بالسيرفر'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);

      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();

      expect(find.byType(NetworkStateView), findsNothing);
      expect(find.text('سوبرماركت الخير'), findsOneWidget);
    },
  );
}
