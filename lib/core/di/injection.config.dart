// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as _i558;
import 'package:get_it/get_it.dart' as _i174;
import 'package:injectable/injectable.dart' as _i526;
import 'package:shared_preferences/shared_preferences.dart' as _i460;

import '../../features/auth/data/datasources/auth_remote_datasource.dart'
    as _i161;
import '../../features/auth/data/repositories/auth_repository_impl.dart'
    as _i153;
import '../../features/auth/domain/repositories/auth_repository.dart' as _i787;
import '../../features/auth/domain/usecases/complete_registration_usecase.dart'
    as _i793;
import '../../features/auth/domain/usecases/delete_account_usecase.dart'
    as _i914;
import '../../features/auth/domain/usecases/request_otp_usecase.dart' as _i29;
import '../../features/auth/domain/usecases/verify_otp_usecase.dart' as _i503;
import '../../features/auth/presentation/cubit/auth_cubit.dart' as _i117;
import '../../features/customer_history/data/datasources/order_remote_datasource.dart'
    as _i70;
import '../../features/customer_history/data/orders_history_store.dart' as _i95;
import '../../features/customer_history/data/repositories/order_repository_impl.dart'
    as _i933;
import '../../features/customer_history/domain/repositories/order_repository.dart'
    as _i278;
import '../../features/customer_history/domain/usecases/cancel_order_usecase.dart'
    as _i850;
import '../../features/customer_history/domain/usecases/check_promo_usecase.dart'
    as _i372;
import '../../features/customer_history/domain/usecases/create_order_usecase.dart'
    as _i914;
import '../../features/customer_history/domain/usecases/list_orders_usecase.dart'
    as _i24;
import '../../features/customer_history/presentation/cubit/history_cubit.dart'
    as _i811;
import '../../features/customer_home/data/datasources/ads_remote_datasource.dart'
    as _i705;
import '../../features/customer_home/data/repositories/ads_repository_impl.dart'
    as _i222;
import '../../features/customer_home/domain/repositories/ads_repository.dart'
    as _i726;
import '../../features/customer_home/domain/usecases/get_ads_usecase.dart'
    as _i628;
import '../../features/customer_home/presentation/cubit/ads_cubit.dart'
    as _i670;
import '../../features/customer_home/presentation/cubit/home_cubit.dart'
    as _i486;
import '../../features/customer_order_details/domain/usecases/get_shop_status_usecase.dart'
    as _i432;
import '../../features/customer_order_details/presentation/cubit/order_details_cubit.dart'
    as _i975;
import '../../features/customer_pricing/data/datasources/pricing_remote_datasource.dart'
    as _i760;
import '../../features/customer_pricing/data/repositories/pricing_repository_impl.dart'
    as _i54;
import '../../features/customer_pricing/domain/repositories/pricing_repository.dart'
    as _i899;
import '../../features/customer_pricing/domain/usecases/get_pricing_usecase.dart'
    as _i309;
import '../../features/customer_pricing/presentation/cubit/pricing_cubit.dart'
    as _i1053;
import '../../features/customer_products/data/datasources/products_remote_datasource.dart'
    as _i96;
import '../../features/customer_products/data/repositories/products_repository_impl.dart'
    as _i992;
import '../../features/customer_products/domain/repositories/products_repository.dart'
    as _i30;
import '../../features/customer_profile/presentation/cubit/profile_cubit.dart'
    as _i44;
import '../../features/customer_shipping/presentation/cubit/shipping_cubit.dart'
    as _i941;
import '../../features/customer_shop/presentation/cubit/shop_cubit.dart'
    as _i1011;
import '../../features/customer_stores/data/datasources/stores_remote_datasource.dart'
    as _i37;
import '../../features/customer_stores/data/repositories/stores_repository_impl.dart'
    as _i495;
import '../../features/customer_stores/domain/repositories/stores_repository.dart'
    as _i134;
import '../../features/customer_stores/domain/usecases/get_stores_usecase.dart'
    as _i456;
import '../../features/customer_stores/presentation/cubit/shop_stores_cubit.dart'
    as _i965;
import '../../features/driver_earnings/data/datasources/captain_stats_remote_datasource.dart'
    as _i809;
import '../../features/driver_earnings/data/repositories/captain_stats_repository_impl.dart'
    as _i631;
import '../../features/driver_earnings/domain/repositories/captain_stats_repository.dart'
    as _i234;
import '../../features/driver_earnings/domain/usecases/get_captain_stats_usecase.dart'
    as _i770;
import '../../features/driver_earnings/presentation/cubit/driver_stats_cubit.dart'
    as _i399;
import '../../features/driver_home/data/active_order_store.dart' as _i766;
import '../../features/driver_home/data/collected_shops_store.dart' as _i574;
import '../../features/driver_home/data/datasources/captain_order_remote_datasource.dart'
    as _i602;
import '../../features/driver_home/data/repositories/captain_order_repository_impl.dart'
    as _i612;
import '../../features/driver_home/domain/repositories/captain_order_repository.dart'
    as _i521;
import '../../features/driver_home/domain/usecases/accept_order_usecase.dart'
    as _i74;
import '../../features/driver_home/domain/usecases/confirm_shop_collected_usecase.dart'
    as _i120;
import '../../features/driver_home/domain/usecases/deliver_order_usecase.dart'
    as _i412;
import '../../features/driver_home/domain/usecases/get_available_order_usecase.dart'
    as _i629;
import '../../features/driver_home/domain/usecases/get_captain_status_usecase.dart'
    as _i718;
import '../../features/driver_home/domain/usecases/mark_order_on_the_way_usecase.dart'
    as _i72;
import '../../features/driver_home/domain/usecases/reject_order_usecase.dart'
    as _i516;
import '../../features/driver_home/domain/usecases/update_status_usecase.dart'
    as _i845;
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart'
    as _i858;
import '../../features/driver_profile/presentation/cubit/driver_profile_cubit.dart'
    as _i287;
import '../cache/cache_store.dart' as _i457;
import '../network/api_client.dart' as _i557;
import '../network/connectivity_cubit.dart' as _i838;
import '../services/app_rating_service.dart' as _i406;
import '../services/app_tour_service.dart' as _i821;
import '../services/coverage_controller.dart' as _i806;
import '../services/fcm_service.dart' as _i928;
import '../services/notification_store.dart' as _i984;
import '../services/order_pressure_controller.dart' as _i1007;
import '../services/storage_service.dart' as _i306;
import '../services/user_profile_service.dart' as _i442;
import '../storage/token_storage.dart' as _i973;
import 'register_module.dart' as _i291;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  Future<_i174.GetIt> init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) async {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    final registerModule = _$RegisterModule();
    await gh.factoryAsync<_i460.SharedPreferences>(
      () => registerModule.prefs,
      preResolve: true,
    );
    gh.lazySingleton<_i558.FlutterSecureStorage>(
      () => registerModule.secureStorage,
    );
    gh.lazySingleton<_i838.ConnectivityCubit>(() => _i838.ConnectivityCubit());
    gh.lazySingleton<_i806.ForegroundLocation>(
      () => _i806.ForegroundLocation(),
    );
    gh.lazySingleton<_i973.TokenStorage>(
      () => _i973.TokenStorage(gh<_i558.FlutterSecureStorage>()),
    );
    gh.lazySingleton<_i457.CacheStore>(
      () => _i457.CacheStore(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i406.AppRatingService>(
      () => _i406.AppRatingService(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i821.AppTourService>(
      () => _i821.AppTourService(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i984.NotificationStore>(
      () => _i984.NotificationStore(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i306.StorageService>(
      () => _i306.StorageService(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i95.OrdersHistoryStore>(
      () => _i95.OrdersHistoryStore(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i766.ActiveOrderStore>(
      () => _i766.ActiveOrderStore(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i574.CollectedShopsStore>(
      () => _i574.CollectedShopsStore(gh<_i460.SharedPreferences>()),
    );
    gh.lazySingleton<_i557.ApiClient>(
      () =>
          _i557.ApiClient(gh<_i973.TokenStorage>(), gh<_i306.StorageService>()),
    );
    gh.lazySingleton<_i928.FcmService>(
      () => _i928.FcmService(
        gh<_i557.ApiClient>(),
        gh<_i984.NotificationStore>(),
        gh<_i95.OrdersHistoryStore>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.lazySingleton<_i1007.OrderPressureController>(
      () => _i1007.OrderPressureController(
        gh<_i557.ApiClient>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.lazySingleton<_i806.CoverageController>(
      () => _i806.CoverageController(
        gh<_i557.ApiClient>(),
        gh<_i306.StorageService>(),
        gh<_i806.ForegroundLocation>(),
      ),
    );
    gh.lazySingleton<_i705.AdsRemoteDataSource>(
      () => _i705.AdsRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i161.AuthRemoteDataSource>(
      () => _i161.AuthRemoteDataSourceImpl(
        gh<_i557.ApiClient>(),
        gh<_i928.FcmService>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.lazySingleton<_i602.CaptainOrderRemoteDataSource>(
      () => _i602.CaptainOrderRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i809.CaptainStatsRemoteDataSource>(
      () => _i809.CaptainStatsRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i442.UserProfileService>(
      () => _i442.UserProfileService(
        gh<_i557.ApiClient>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.lazySingleton<_i96.ProductsRemoteDataSource>(
      () => _i96.ProductsRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i760.PricingRemoteDataSource>(
      () => _i760.PricingRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i37.StoresRemoteDataSource>(
      () => _i37.StoresRemoteDataSourceImpl(gh<_i557.ApiClient>()),
    );
    gh.lazySingleton<_i726.AdsRepository>(
      () => _i222.AdsRepositoryImpl(gh<_i705.AdsRemoteDataSource>()),
    );
    gh.lazySingleton<_i30.ProductsRepository>(
      () => _i992.ProductsRepositoryImpl(gh<_i96.ProductsRemoteDataSource>()),
    );
    gh.lazySingleton<_i70.OrderRemoteDataSource>(
      () => _i70.OrderRemoteDataSourceImpl(
        gh<_i557.ApiClient>(),
        gh<_i806.CoverageController>(),
      ),
    );
    gh.lazySingleton<_i787.AuthRepository>(
      () => _i153.AuthRepositoryImpl(gh<_i161.AuthRemoteDataSource>()),
    );
    gh.lazySingleton<_i899.PricingRepository>(
      () => _i54.PricingRepositoryImpl(gh<_i760.PricingRemoteDataSource>()),
    );
    gh.lazySingleton<_i134.StoresRepository>(
      () => _i495.StoresRepositoryImpl(gh<_i37.StoresRemoteDataSource>()),
    );
    gh.lazySingleton<_i278.OrderRepository>(
      () => _i933.OrderRepositoryImpl(
        gh<_i70.OrderRemoteDataSource>(),
        gh<_i457.CacheStore>(),
        gh<_i838.ConnectivityCubit>(),
        gh<_i95.OrdersHistoryStore>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.lazySingleton<_i234.CaptainStatsRepository>(
      () => _i631.CaptainStatsRepositoryImpl(
        gh<_i809.CaptainStatsRemoteDataSource>(),
        gh<_i457.CacheStore>(),
        gh<_i838.ConnectivityCubit>(),
      ),
    );
    gh.lazySingleton<_i521.CaptainOrderRepository>(
      () => _i612.CaptainOrderRepositoryImpl(
        gh<_i602.CaptainOrderRemoteDataSource>(),
      ),
    );
    gh.factory<_i309.GetPricingUseCase>(
      () => _i309.GetPricingUseCase(gh<_i899.PricingRepository>()),
    );
    gh.lazySingleton<_i1053.PricingCubit>(
      () => _i1053.PricingCubit(gh<_i309.GetPricingUseCase>()),
    );
    gh.factory<_i287.DriverProfileCubit>(
      () => _i287.DriverProfileCubit(
        gh<_i306.StorageService>(),
        gh<_i557.ApiClient>(),
        gh<_i442.UserProfileService>(),
      ),
    );
    gh.factory<_i850.CancelOrderUseCase>(
      () => _i850.CancelOrderUseCase(gh<_i278.OrderRepository>()),
    );
    gh.factory<_i372.CheckPromoUseCase>(
      () => _i372.CheckPromoUseCase(gh<_i278.OrderRepository>()),
    );
    gh.factory<_i914.CreateOrderUseCase>(
      () => _i914.CreateOrderUseCase(gh<_i278.OrderRepository>()),
    );
    gh.factory<_i24.ListOrdersUseCase>(
      () => _i24.ListOrdersUseCase(gh<_i278.OrderRepository>()),
    );
    gh.factory<_i432.GetShopStatusUseCase>(
      () => _i432.GetShopStatusUseCase(gh<_i278.OrderRepository>()),
    );
    gh.factory<_i770.GetCaptainStatsUseCase>(
      () => _i770.GetCaptainStatsUseCase(gh<_i234.CaptainStatsRepository>()),
    );
    gh.factory<_i628.GetAdsUseCase>(
      () => _i628.GetAdsUseCase(gh<_i726.AdsRepository>()),
    );
    gh.factory<_i793.CompleteRegistrationUseCase>(
      () => _i793.CompleteRegistrationUseCase(gh<_i787.AuthRepository>()),
    );
    gh.factory<_i914.DeleteAccountUseCase>(
      () => _i914.DeleteAccountUseCase(gh<_i787.AuthRepository>()),
    );
    gh.factory<_i29.RequestOtpUseCase>(
      () => _i29.RequestOtpUseCase(gh<_i787.AuthRepository>()),
    );
    gh.factory<_i503.VerifyOtpUseCase>(
      () => _i503.VerifyOtpUseCase(gh<_i787.AuthRepository>()),
    );
    gh.factory<_i117.AuthCubit>(
      () => _i117.AuthCubit(
        gh<_i793.CompleteRegistrationUseCase>(),
        gh<_i503.VerifyOtpUseCase>(),
        gh<_i29.RequestOtpUseCase>(),
        gh<_i973.TokenStorage>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.factory<_i975.OrderDetailsCubit>(
      () => _i975.OrderDetailsCubit(
        gh<_i95.OrdersHistoryStore>(),
        gh<_i24.ListOrdersUseCase>(),
        gh<_i457.CacheStore>(),
        gh<_i838.ConnectivityCubit>(),
      ),
    );
    gh.factory<_i456.GetStoresUseCase>(
      () => _i456.GetStoresUseCase(gh<_i134.StoresRepository>()),
    );
    gh.lazySingleton<_i965.ShopStoresCubit>(
      () => _i965.ShopStoresCubit(gh<_i456.GetStoresUseCase>()),
    );
    gh.factory<_i811.HistoryCubit>(
      () => _i811.HistoryCubit(
        gh<_i24.ListOrdersUseCase>(),
        gh<_i850.CancelOrderUseCase>(),
        gh<_i95.OrdersHistoryStore>(),
        gh<_i457.CacheStore>(),
        gh<_i838.ConnectivityCubit>(),
      ),
    );
    gh.factory<_i399.DriverStatsCubit>(
      () => _i399.DriverStatsCubit(
        gh<_i770.GetCaptainStatsUseCase>(),
        gh<_i457.CacheStore>(),
        gh<_i838.ConnectivityCubit>(),
      ),
    );
    gh.factory<_i74.AcceptOrderUseCase>(
      () => _i74.AcceptOrderUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i120.ConfirmShopCollectedUseCase>(
      () =>
          _i120.ConfirmShopCollectedUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i412.DeliverOrderUseCase>(
      () => _i412.DeliverOrderUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i629.GetAvailableOrderUseCase>(
      () => _i629.GetAvailableOrderUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i718.GetCaptainStatusUseCase>(
      () => _i718.GetCaptainStatusUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i72.MarkOrderOnTheWayUseCase>(
      () => _i72.MarkOrderOnTheWayUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i516.RejectOrderUseCase>(
      () => _i516.RejectOrderUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i845.UpdateStatusUseCase>(
      () => _i845.UpdateStatusUseCase(gh<_i521.CaptainOrderRepository>()),
    );
    gh.factory<_i670.AdsCubit>(
      () => _i670.AdsCubit(gh<_i628.GetAdsUseCase>(), gh<_i457.CacheStore>()),
    );
    gh.factory<_i941.ShippingCubit>(
      () => _i941.ShippingCubit(
        gh<_i95.OrdersHistoryStore>(),
        gh<_i914.CreateOrderUseCase>(),
      ),
    );
    gh.lazySingleton<_i1011.ShopCubit>(
      () => _i1011.ShopCubit(
        gh<_i95.OrdersHistoryStore>(),
        gh<_i914.CreateOrderUseCase>(),
        gh<_i306.StorageService>(),
      ),
    );
    gh.factory<_i486.HomeCubit>(
      () => _i486.HomeCubit(
        gh<_i24.ListOrdersUseCase>(),
        gh<_i95.OrdersHistoryStore>(),
      ),
    );
    gh.factory<_i44.ProfileCubit>(
      () => _i44.ProfileCubit(
        gh<_i306.StorageService>(),
        gh<_i557.ApiClient>(),
        gh<_i914.DeleteAccountUseCase>(),
        gh<_i442.UserProfileService>(),
      ),
    );
    gh.lazySingleton<_i858.DriverSessionCubit>(
      () => _i858.DriverSessionCubit(
        gh<_i629.GetAvailableOrderUseCase>(),
        gh<_i74.AcceptOrderUseCase>(),
        gh<_i516.RejectOrderUseCase>(),
        gh<_i412.DeliverOrderUseCase>(),
        gh<_i845.UpdateStatusUseCase>(),
        gh<_i718.GetCaptainStatusUseCase>(),
        gh<_i766.ActiveOrderStore>(),
        gh<_i838.ConnectivityCubit>(),
        gh<_i306.StorageService>(),
      ),
    );
    return this;
  }
}

class _$RegisterModule extends _i291.RegisterModule {}
