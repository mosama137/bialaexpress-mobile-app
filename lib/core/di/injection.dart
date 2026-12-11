import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import '../../features/customer_history/data/orders_history_store.dart';
import '../../features/customer_home/data/offers_cache_store.dart';
import '../../features/customer_shop/presentation/cubit/shop_cubit.dart';
import '../../features/driver_home/data/active_order_store.dart';
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../features/store/data/datasources/store_remote_datasource.dart';
import '../../features/store/data/repositories/store_repository_impl.dart';
import '../../features/store/domain/repositories/store_repository.dart';
import '../../features/store/presentation/cubit/store_account_cubit.dart';
import '../../features/store/presentation/cubit/store_orders_cubit.dart';
import '../../features/store/presentation/cubit/store_products_cubit.dart';
import '../network/api_client.dart';
import '../router/app_router.dart';
import '../services/fcm_service.dart';
import '../services/order_pressure_controller.dart';
import '../services/role_switch_service.dart';
import '../services/session_lifecycle_hooks.dart';
import '../services/storage_service.dart';
import '../storage/token_storage.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_snackbar.dart';
import 'injection.config.dart';

final getIt = GetIt.instance;

@InjectableInit(
  initializerName: 'init',
  preferRelativeImports: true,
  asExtension: true,
)
Future<void> configureDependencies() async {
  await getIt.init();

  if (!getIt.isRegistered<SessionLifecycleHooks>()) {
    getIt.registerLazySingleton<SessionLifecycleHooks>(
      () => SessionLifecycleHooks(
        onResetDriverSession: () {
          if (getIt.isRegistered<DriverSessionCubit>()) {
            getIt<DriverSessionCubit>().reset();
          }
        },
        onClearActiveOrderStore: () {
          if (getIt.isRegistered<ActiveOrderStore>()) {
            return getIt<ActiveOrderStore>().clear();
          }
          return null;
        },
        onRefreshDriverSession: () async {
          if (getIt.isRegistered<DriverSessionCubit>()) {
            await getIt<DriverSessionCubit>().refreshNow();
          }
        },
        onRestoreCustomerSession: () {
          if (getIt.isRegistered<ShopCubit>()) {
            getIt<ShopCubit>().restoreForCurrentSession();
          }
          if (getIt.isRegistered<OrdersHistoryStore>()) {
            getIt<OrdersHistoryStore>().reloadFromDisk();
          }
        },
        onResetOrderPressure: () {
          if (getIt.isRegistered<OrderPressureController>()) {
            getIt<OrderPressureController>().reset();
          }
        },
        onNavigate: (route) => appRouter.go(route),
        onShowError: (message) {
          final context = rootNavigatorKey.currentContext;
          if (context != null && context.mounted) {
            AppSnackbar.error(context, message);
          }
        },
        onConfirmAction: ({
          required title,
          required message,
          required primaryLabel,
          required secondaryLabel,
        }) async {
          final context = rootNavigatorKey.currentContext;
          if (context == null || !context.mounted) return false;
          final confirmed = await AppDialog.confirm(
            context,
            title: title,
            message: message,
            primaryLabel: primaryLabel,
            secondaryLabel: secondaryLabel,
          );
          return confirmed == true;
        },
      ),
    );
  }

  if (!getIt.isRegistered<OffersCacheStore>()) {
    getIt.registerLazySingleton<OffersCacheStore>(
      () => OffersCacheStore(getIt<StorageService>()),
    );
  }

  if (!getIt.isRegistered<RoleSwitchService>()) {
    getIt.registerLazySingleton<RoleSwitchService>(
      () => RoleSwitchService(
        getIt<ApiClient>(),
        getIt<TokenStorage>(),
        getIt<StorageService>(),
      ),
    );
  }
  if (!getIt.isRegistered<StoreRemoteDataSource>()) {
    getIt.registerLazySingleton<StoreRemoteDataSource>(
      () => StoreRemoteDataSource(getIt<ApiClient>()),
    );
  }
  if (!getIt.isRegistered<StoreRepository>()) {
    getIt.registerLazySingleton<StoreRepository>(
      () => StoreRepositoryImpl(getIt<StoreRemoteDataSource>()),
    );
  }
  if (!getIt.isRegistered<StoreAccountCubit>()) {
    getIt.registerFactory<StoreAccountCubit>(
      () => StoreAccountCubit(
        getIt<StoreRepository>(),
        getIt<StorageService>(),
      ),
    );
  }
  if (!getIt.isRegistered<StoreOrdersCubit>()) {
    getIt.registerFactory<StoreOrdersCubit>(
      () => StoreOrdersCubit(
        getIt<StoreRepository>(),
        getIt<FcmService>(),
      ),
    );
  }
  if (!getIt.isRegistered<StoreProductsCubit>()) {
    getIt.registerFactory<StoreProductsCubit>(
      () => StoreProductsCubit(getIt<StoreRepository>()),
    );
  }
}
