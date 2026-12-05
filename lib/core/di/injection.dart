import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import '../../features/store/data/datasources/store_remote_datasource.dart';
import '../../features/store/presentation/cubit/store_orders_cubit.dart';
import '../../features/store/presentation/cubit/store_products_cubit.dart';
import '../network/api_client.dart';
import '../services/fcm_service.dart';
import '../services/role_switch_service.dart';
import '../services/storage_service.dart';
import '../storage/token_storage.dart';
import 'injection.config.dart';

final getIt = GetIt.instance;

@InjectableInit(
  initializerName: 'init',
  preferRelativeImports: true,
  asExtension: true,
)
Future<void> configureDependencies() async {
  await getIt.init();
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
  if (!getIt.isRegistered<StoreOrdersCubit>()) {
    getIt.registerFactory<StoreOrdersCubit>(
      () => StoreOrdersCubit(
        getIt<StoreRemoteDataSource>(),
        getIt<FcmService>(),
      ),
    );
  }
  if (!getIt.isRegistered<StoreProductsCubit>()) {
    getIt.registerFactory<StoreProductsCubit>(
      () => StoreProductsCubit(getIt<StoreRemoteDataSource>()),
    );
  }
}
