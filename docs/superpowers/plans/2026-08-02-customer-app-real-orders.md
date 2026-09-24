# Customer App Real Orders/Pricing/Ads Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace all mock data in the customer app (`Tawseel-Management-System`) with real calls to the live backend for ads, pricing, order creation (shop/ship-internal/ship-external), order history, and order cancellation.

**Architecture:** `Cubit → UseCase → Repository → DataSource` per feature, matching the existing `auth` feature exactly. Repositories return `Result<T>` (`Success<T>`/`Failure<T>` from `core/network/result.dart`) — no `dartz`, no `Either`. `OrdersHistoryStore` is repurposed from "list source of truth" to a session-local rich-detail cache only.

**Tech Stack:** Flutter, `flutter_bloc` (Cubit), `dio` via existing `ApiClient`, `get_it`/`injectable` (codegen), `equatable`. No new dependencies.

## Global Constraints

- No automated tests this pass (explicit instruction) — verify via `flutter analyze` + manual run instead of TDD steps.
- No `dartz`/`Either` — use `Result<T>` from `core/network/result.dart`.
- No `Co-Authored-By` trailer on any commit in this workspace.
- Base URL / auth headers already wired in `core/network/api_client.dart` — do not touch.
- Follow existing datasource/repository/usecase file layout from `lib/features/auth/data/` and `lib/features/auth/domain/`.
- After adding any `@injectable`/`@LazySingleton` class, regenerate DI: `dart run build_runner build --delete-conflicting-outputs`.
- Arabic RTL UI, `Cairo` font, `AppColors` — match existing screen styling exactly when adding new fields/widgets.

---

### Task 1: Shared entities — nullable order detail + status mapping

**Files:**
- Modify: `lib/features/customer_history/domain/entities/history_order.dart`
- Create: `lib/features/customer_history/domain/entities/order_status_mapper.dart`

**Interfaces:**
- Produces: `HistoryOrder` gains `String? formattedOrderId` and `String get displayLabel`; `details` becomes optional (`Object? details`, no longer `required`).
- Produces: `OrderStatusInfo(String label, bool isActive)` and `OrderStatusInfo mapOrderStatus(String raw)`.

- [ ] **Step 1: Add status mapper**

```dart
// lib/features/customer_history/domain/entities/order_status_mapper.dart
class OrderStatusInfo {
  final String label;
  final bool isActive;
  const OrderStatusInfo(this.label, this.isActive);
}

const _statusMap = {
  'PENDING': OrderStatusInfo('قيد الانتظار', true),
  'CANCELLED': OrderStatusInfo('ملغي', false),
};

/// Unknown backend statuses fall back to showing the raw string rather than guessing.
OrderStatusInfo mapOrderStatus(String raw) =>
    _statusMap[raw] ?? OrderStatusInfo(raw, false);
```

- [ ] **Step 2: Make `HistoryOrder.details` optional, add `formattedOrderId`/`displayLabel`**

Replace the `HistoryOrder` class in `history_order.dart`:

```dart
class HistoryOrder extends Equatable {
  final String orderId;
  final String? formattedOrderId;
  final OrderType type;
  final String status;
  final String date;
  final double totalPrice;
  final bool isActive; // e.g. true for 'قيد التنفيذ'/'قيد الانتظار', false for 'تم التوصيل'
  final Object? details; // ShippingOrderDetails | ShoppingOrderDetails | null (no local cache / not this session)

  const HistoryOrder({
    required this.orderId,
    this.formattedOrderId,
    required this.type,
    required this.status,
    required this.date,
    required this.totalPrice,
    required this.isActive,
    this.details,
  });

  /// `formattedOrderId` already includes the leading '#' when present (e.g. "#SHP-202608022874").
  String get displayLabel => formattedOrderId ?? '#$orderId';

  @override
  List<Object?> get props =>
      [orderId, formattedOrderId, type, status, date, totalPrice, isActive, details];
}
```

- [ ] **Step 3: Update the two call sites that display the raw id**

In `lib/features/customer_history/presentation/views/history_screen.dart` line 84, replace:
```dart
'رقم الطلب #${order.orderId}',
```
with:
```dart
'رقم الطلب ${order.displayLabel}',
```

In `lib/features/customer_order_details/presentation/views/order_details_screen.dart` line 116, replace:
```dart
'#${order.orderId}',
```
with:
```dart
order.displayLabel,
```

- [ ] **Step 4: Verify**

Run: `flutter analyze lib/features/customer_history lib/features/customer_order_details`
Expected: no new errors (existing `ShopCubit`/`ShippingCubit`/`OrdersHistoryStore` call sites that construct `HistoryOrder` without `details:` now compile fine since it's optional; ones that do pass it still work).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_history/domain/entities/history_order.dart lib/features/customer_history/domain/entities/order_status_mapper.dart lib/features/customer_history/presentation/views/history_screen.dart lib/features/customer_order_details/presentation/views/order_details_screen.dart
git commit -m "refactor(history): make HistoryOrder.details optional, add status mapper and displayLabel"
```

---

### Task 2: Ads — real data

**Files:**
- Create: `lib/features/customer_home/data/models/ad_model.dart`
- Create: `lib/features/customer_home/data/datasources/ads_remote_datasource.dart`
- Create: `lib/features/customer_home/domain/repositories/ads_repository.dart`
- Create: `lib/features/customer_home/data/repositories/ads_repository_impl.dart`
- Create: `lib/features/customer_home/domain/usecases/get_ads_usecase.dart`
- Modify: `lib/features/customer_home/presentation/cubit/ads_cubit.dart`
- Modify: `lib/features/customer_home/presentation/views/home_screen.dart:139-143`

**Interfaces:**
- Produces: `AdsRemoteDataSource.getAds() -> Future<List<AdModel>>`, `AdsRepository.getAds() -> Future<Result<List<Ad>>>`, `GetAdsUseCase.call() -> Future<Result<List<Ad>>>`.
- Consumes: `ApiClient` (existing), `Result<T>` (existing).

- [ ] **Step 1: Model**

```dart
// lib/features/customer_home/data/models/ad_model.dart
class AdModel {
  final int id;
  final String imgUrl;
  final bool isActive;

  const AdModel({required this.id, required this.imgUrl, required this.isActive});

  factory AdModel.fromJson(Map<String, dynamic> json) => AdModel(
        id: json['id'] as int,
        imgUrl: json['imgUrl'] as String,
        isActive: json['isActive'] as bool,
      );
}
```

- [ ] **Step 2: DataSource**

```dart
// lib/features/customer_home/data/datasources/ads_remote_datasource.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../models/ad_model.dart';

abstract class AdsRemoteDataSource {
  Future<List<AdModel>> getAds();
}

@LazySingleton(as: AdsRemoteDataSource)
class AdsRemoteDataSourceImpl implements AdsRemoteDataSource {
  final ApiClient _apiClient;
  AdsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<AdModel>> getAds() async {
    final response = await _apiClient.dio.get('/client/ads');
    final list = response.data['data'] as List;
    return list.map((e) => AdModel.fromJson(e as Map<String, dynamic>)).toList();
  }
}
```

- [ ] **Step 3: Repository interface + impl**

```dart
// lib/features/customer_home/domain/repositories/ads_repository.dart
import '../../../../core/network/result.dart';
import '../../presentation/cubit/ads_cubit.dart' show Ad;

abstract class AdsRepository {
  Future<Result<List<Ad>>> getAds();
}
```

```dart
// lib/features/customer_home/data/repositories/ads_repository_impl.dart
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/repositories/ads_repository.dart';
import '../../presentation/cubit/ads_cubit.dart' show Ad;
import '../datasources/ads_remote_datasource.dart';

@LazySingleton(as: AdsRepository)
class AdsRepositoryImpl implements AdsRepository {
  final AdsRemoteDataSource _remote;
  AdsRepositoryImpl(this._remote);

  @override
  Future<Result<List<Ad>>> getAds() async {
    try {
      final models = await _remote.getAds();
      final ads = models.where((m) => m.isActive).map((m) => Ad(imgUrl: m.imgUrl)).toList();
      return Success(ads);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
    }
    return 'تعذر تحميل الإعلانات';
  }
}
```

- [ ] **Step 4: UseCase**

```dart
// lib/features/customer_home/domain/usecases/get_ads_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/ads_repository.dart';
import '../../presentation/cubit/ads_cubit.dart' show Ad;

@injectable
class GetAdsUseCase {
  final AdsRepository _repository;
  GetAdsUseCase(this._repository);

  Future<Result<List<Ad>>> call() => _repository.getAds();
}
```

- [ ] **Step 5: Rewrite `AdsCubit`**

Replace `ads_cubit.dart` entirely:

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/usecases/get_ads_usecase.dart';

class Ad {
  final String imgUrl;
  const Ad({required this.imgUrl});
}

@injectable
class AdsCubit extends Cubit<List<Ad>> {
  final GetAdsUseCase _getAdsUseCase;

  AdsCubit(this._getAdsUseCase) : super(const []) {
    _load();
  }

  Future<void> _load() async {
    final result = await _getAdsUseCase.call();
    switch (result) {
      case Success(data: final ads):
        emit(ads);
      case Failure():
        emit(const []); // carousel already hides when empty — matches existing UX
    }
  }
}
```

- [ ] **Step 6: Swap `Image.asset` for `Image.network`**

In `home_screen.dart`, replace lines 139-143:
```dart
                    return Image.asset(
                      ads[index].imageAsset,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    );
```
with:
```dart
                    return Image.network(
                      ads[index].imgUrl,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                    );
```

- [ ] **Step 7: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_home
```
Expected: no errors; `injection.config.dart` now registers `AdsRemoteDataSource`, `AdsRepository`, `GetAdsUseCase`.

- [ ] **Step 8: Commit**

```bash
git add lib/features/customer_home lib/core/di/injection.config.dart
git commit -m "feat(ads): wire AdsCubit to GET /client/ads, drop mock asset carousel"
```

---

### Task 3: Pricing — real data (shared by shop + shipping)

**Files:**
- Create: `lib/features/customer_pricing/data/models/client_pricing_model.dart`
- Create: `lib/features/customer_pricing/data/datasources/pricing_remote_datasource.dart`
- Create: `lib/features/customer_pricing/domain/entities/client_pricing.dart`
- Create: `lib/features/customer_pricing/domain/repositories/pricing_repository.dart`
- Create: `lib/features/customer_pricing/data/repositories/pricing_repository_impl.dart`
- Create: `lib/features/customer_pricing/domain/usecases/get_pricing_usecase.dart`
- Create: `lib/features/customer_pricing/presentation/cubit/pricing_cubit.dart`
- Create: `lib/features/customer_pricing/presentation/cubit/pricing_state.dart`

**Interfaces:**
- Produces: `ClientPricing { List<ShopPricingTier> shopping; ShippingPrice? internal; List<ShippingRoute> external; }`, `ShopPricingTier { int shopCount; double deliveryCost; }`, `ShippingPrice { double deliveryCost; }`, `ShippingRoute { String from; String to; double deliveryCost; }`.
- Produces: `PricingCubit extends Cubit<PricingState>` with `PricingInitial`, `PricingLoading`, `PricingLoaded(ClientPricing)`, `PricingError(String message)`; auto-loads on construction.
- Consumed by: Task 4 (`ShopCubit`), Task 5 (`ShippingCubit`).

- [ ] **Step 1: Entities**

```dart
// lib/features/customer_pricing/domain/entities/client_pricing.dart
import 'package:equatable/equatable.dart';

class ShopPricingTier extends Equatable {
  final int shopCount;
  final double deliveryCost;
  const ShopPricingTier({required this.shopCount, required this.deliveryCost});
  @override
  List<Object?> get props => [shopCount, deliveryCost];
}

class ShippingPrice extends Equatable {
  final double deliveryCost;
  const ShippingPrice({required this.deliveryCost});
  @override
  List<Object?> get props => [deliveryCost];
}

class ShippingRoute extends Equatable {
  final String from;
  final String to;
  final double deliveryCost;
  const ShippingRoute({required this.from, required this.to, required this.deliveryCost});
  @override
  List<Object?> get props => [from, to, deliveryCost];
}

class ClientPricing extends Equatable {
  final List<ShopPricingTier> shopping;
  final ShippingPrice? internal; // DB singleton — null when unseeded
  final List<ShippingRoute> external;

  const ClientPricing({required this.shopping, required this.internal, required this.external});

  /// Exact shopCount match — real seed data is discrete tiers (5, 6), not ranges.
  ShopPricingTier? tierForPlaceCount(int count) {
    for (final tier in shopping) {
      if (tier.shopCount == count) return tier;
    }
    return null;
  }

  @override
  List<Object?> get props => [shopping, internal, external];
}
```

- [ ] **Step 2: Model + fromJson**

```dart
// lib/features/customer_pricing/data/models/client_pricing_model.dart
import '../../domain/entities/client_pricing.dart';

class ClientPricingModel {
  final List<ShopPricingTier> shopping;
  final ShippingPrice? internal;
  final List<ShippingRoute> external;

  const ClientPricingModel({required this.shopping, required this.internal, required this.external});

  factory ClientPricingModel.fromJson(Map<String, dynamic> json) {
    final shoppingJson = json['shopping'] as List;
    final internalJson = json['internal'] as List;
    final externalJson = json['external'] as List;

    return ClientPricingModel(
      shopping: shoppingJson
          .map((e) => ShopPricingTier(
                shopCount: e['shopCount'] as int,
                deliveryCost: double.parse(e['deliveryCost'] as String),
              ))
          .toList(),
      internal: internalJson.isEmpty
          ? null
          : ShippingPrice(deliveryCost: double.parse(internalJson.first['deliveryCost'] as String)),
      external: externalJson
          .map((e) => ShippingRoute(
                from: e['from'] as String,
                to: e['to'] as String,
                deliveryCost: double.parse(e['deliveryCost'] as String),
              ))
          .toList(),
    );
  }

  ClientPricing toEntity() => ClientPricing(shopping: shopping, internal: internal, external: external);
}
```

- [ ] **Step 3: DataSource**

```dart
// lib/features/customer_pricing/data/datasources/pricing_remote_datasource.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../models/client_pricing_model.dart';

abstract class PricingRemoteDataSource {
  Future<ClientPricingModel> getPricing();
}

@LazySingleton(as: PricingRemoteDataSource)
class PricingRemoteDataSourceImpl implements PricingRemoteDataSource {
  final ApiClient _apiClient;
  PricingRemoteDataSourceImpl(this._apiClient);

  @override
  Future<ClientPricingModel> getPricing() async {
    final response = await _apiClient.dio.get('/client/pricing');
    return ClientPricingModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }
}
```

- [ ] **Step 4: Repository**

```dart
// lib/features/customer_pricing/domain/repositories/pricing_repository.dart
import '../../../../core/network/result.dart';
import '../entities/client_pricing.dart';

abstract class PricingRepository {
  Future<Result<ClientPricing>> getPricing();
}
```

```dart
// lib/features/customer_pricing/data/repositories/pricing_repository_impl.dart
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/client_pricing.dart';
import '../../domain/repositories/pricing_repository.dart';
import '../datasources/pricing_remote_datasource.dart';

@LazySingleton(as: PricingRepository)
class PricingRepositoryImpl implements PricingRepository {
  final PricingRemoteDataSource _remote;
  PricingRepositoryImpl(this._remote);

  @override
  Future<Result<ClientPricing>> getPricing() async {
    try {
      final model = await _remote.getPricing();
      return Success(model.toEntity());
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
    }
    return 'تعذر تحميل الأسعار';
  }
}
```

- [ ] **Step 5: UseCase**

```dart
// lib/features/customer_pricing/domain/usecases/get_pricing_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/client_pricing.dart';
import '../repositories/pricing_repository.dart';

@injectable
class GetPricingUseCase {
  final PricingRepository _repository;
  GetPricingUseCase(this._repository);

  Future<Result<ClientPricing>> call() => _repository.getPricing();
}
```

- [ ] **Step 6: State + Cubit**

```dart
// lib/features/customer_pricing/presentation/cubit/pricing_state.dart
import 'package:equatable/equatable.dart';
import '../../domain/entities/client_pricing.dart';

sealed class PricingState extends Equatable {
  const PricingState();
  @override
  List<Object?> get props => [];
}

class PricingInitial extends PricingState {}

class PricingLoading extends PricingState {}

class PricingLoaded extends PricingState {
  final ClientPricing pricing;
  const PricingLoaded(this.pricing);
  @override
  List<Object?> get props => [pricing];
}

class PricingError extends PricingState {
  final String message;
  const PricingError(this.message);
  @override
  List<Object?> get props => [message];
}
```

```dart
// lib/features/customer_pricing/presentation/cubit/pricing_cubit.dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/usecases/get_pricing_usecase.dart';
import 'pricing_state.dart';

/// Shared by the shop and shipping screens — one fetch, cached for the cubit's lifetime.
@lazySingleton
class PricingCubit extends Cubit<PricingState> {
  final GetPricingUseCase _getPricingUseCase;

  PricingCubit(this._getPricingUseCase) : super(PricingInitial()) {
    load();
  }

  Future<void> load() async {
    if (state is PricingLoaded) return; // memoized — already have it this session
    emit(PricingLoading());
    final result = await _getPricingUseCase.call();
    switch (result) {
      case Success(data: final pricing):
        emit(PricingLoaded(pricing));
      case Failure(message: final message):
        emit(PricingError(message));
    }
  }
}
```

- [ ] **Step 7: Provide `PricingCubit` in the router**

`context.watch<PricingCubit>()`/`context.read<PricingCubit>()` (used by Tasks 4 and 5) require a `BlocProvider<PricingCubit>` ancestor — being `@lazySingleton` in GetIt alone does not expose it to `context.watch`. In `lib/core/router/app_router.dart`, wrap the two routes that need it with `MultiBlocProvider`, adding `BlocProvider.value(value: getIt<PricingCubit>())` alongside the cubit each already provides:

Replace the `/customer/shop/cart` route (around line 140-147):
```dart
    GoRoute(
      path: '/customer/shop/cart',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: getIt<ShopCubit>()),
          BlocProvider.value(value: getIt<PricingCubit>()),
        ],
        child: const ShopCartScreen(),
      ),
    ),
```

Replace the `/customer/shipping_request` route (around line 107-116):
```dart
    GoRoute(
      path: '/customer/shipping_request',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final bool isOutside = state.extra as bool? ?? false;
        return MultiBlocProvider(
          providers: [
            BlocProvider(create: (context) => getIt<ShippingCubit>()..init(isOutside)),
            BlocProvider.value(value: getIt<PricingCubit>()),
          ],
          child: ShippingRequestScreen(isOutsideType: isOutside),
        );
      },
    ),
```

Add the import at the top of `app_router.dart`: `import '../../features/customer_pricing/presentation/cubit/pricing_cubit.dart';`

- [ ] **Step 8: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_pricing lib/core/router
```
Expected: no errors.

- [ ] **Step 9: Commit**

```bash
git add lib/features/customer_pricing lib/core/router/app_router.dart lib/core/di/injection.config.dart
git commit -m "feat(pricing): add PricingCubit backed by GET /client/pricing, provide it on shop/shipping routes"
```

---

### Task 4: Shop order — real create + add notes field

**Files:**
- Create: `lib/features/customer_history/data/models/order_summary_model.dart`
- Create: `lib/features/customer_history/data/models/order_list_response_model.dart`
- Create: `lib/features/customer_history/data/datasources/order_remote_datasource.dart`
- Create: `lib/features/customer_history/domain/entities/remote_order_summary.dart`
- Create: `lib/features/customer_history/domain/repositories/order_repository.dart`
- Create: `lib/features/customer_history/data/repositories/order_repository_impl.dart`
- Create: `lib/features/customer_history/domain/usecases/create_order_usecase.dart`
- Create: `lib/features/customer_history/domain/usecases/list_orders_usecase.dart`
- Create: `lib/features/customer_history/domain/usecases/cancel_order_usecase.dart`
- Modify: `lib/features/customer_shop/presentation/cubit/shop_cubit.dart`
- Modify: `lib/features/customer_shop/presentation/views/shop_cart_screen.dart`

**Interfaces:**
- Produces: `OrderRepository { createOrder(Map body) -> Result<int>; listOrders({page,limit}) -> Result<List<RemoteOrderSummary>>; cancelOrder(int id) -> Result<void>; }` — used by this task (create) and Task 6 (list/cancel).
- Produces: `RemoteOrderSummary { id, formattedOrderId, type, status, deliveryCost, address, from, to, receiverPhone, receiverName, notes, createdAt }` with `HistoryOrder toHistoryOrder()`.
- Consumes: `PricingCubit` (Task 3) for `deliveryCost`; `Result<T>` (existing).

- [ ] **Step 1: Order summary entity + mapper**

```dart
// lib/features/customer_history/domain/entities/remote_order_summary.dart
import 'package:equatable/equatable.dart';
import 'history_order.dart';
import 'order_status_mapper.dart';

class RemoteOrderSummary extends Equatable {
  final int id;
  final String formattedOrderId;
  final String type; // 'SHOPPING' | 'SHIPPING'
  final String status;
  final double deliveryCost;
  final String? address;
  final String? from;
  final String? to;
  final String receiverPhone;
  final String receiverName;
  final String? notes;
  final DateTime createdAt;

  const RemoteOrderSummary({
    required this.id,
    required this.formattedOrderId,
    required this.type,
    required this.status,
    required this.deliveryCost,
    this.address,
    this.from,
    this.to,
    required this.receiverPhone,
    required this.receiverName,
    this.notes,
    required this.createdAt,
  });

  HistoryOrder toHistoryOrder() {
    final statusInfo = mapOrderStatus(status);
    return HistoryOrder(
      orderId: id.toString(),
      formattedOrderId: formattedOrderId,
      type: type == 'SHIPPING' ? OrderType.shipping : OrderType.shopping,
      status: statusInfo.label,
      date: '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}',
      totalPrice: deliveryCost,
      isActive: statusInfo.isActive,
      details: null,
    );
  }

  @override
  List<Object?> get props =>
      [id, formattedOrderId, type, status, deliveryCost, address, from, to, receiverPhone, receiverName, notes, createdAt];
}
```

- [ ] **Step 2: Models**

```dart
// lib/features/customer_history/data/models/order_summary_model.dart
import '../../domain/entities/remote_order_summary.dart';

class OrderSummaryModel {
  final int id;
  final String formattedOrderId;
  final String type;
  final String status;
  final double deliveryCost;
  final String? address;
  final String? from;
  final String? to;
  final String receiverPhone;
  final String receiverName;
  final String? notes;
  final DateTime createdAt;

  const OrderSummaryModel({
    required this.id,
    required this.formattedOrderId,
    required this.type,
    required this.status,
    required this.deliveryCost,
    this.address,
    this.from,
    this.to,
    required this.receiverPhone,
    required this.receiverName,
    this.notes,
    required this.createdAt,
  });

  factory OrderSummaryModel.fromJson(Map<String, dynamic> json) => OrderSummaryModel(
        id: json['id'] as int,
        formattedOrderId: json['formattedOrderId'] as String,
        type: json['type'] as String,
        status: json['status'] as String,
        deliveryCost: double.parse(json['DeliveryCost'] as String),
        address: json['address'] as String?,
        from: json['from'] as String?,
        to: json['to'] as String?,
        receiverPhone: json['receiverPhone'] as String,
        receiverName: json['receiverName'] as String,
        notes: json['notes'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  RemoteOrderSummary toEntity() => RemoteOrderSummary(
        id: id,
        formattedOrderId: formattedOrderId,
        type: type,
        status: status,
        deliveryCost: deliveryCost,
        address: address,
        from: from,
        to: to,
        receiverPhone: receiverPhone,
        receiverName: receiverName,
        notes: notes,
        createdAt: createdAt,
      );
}
```

```dart
// lib/features/customer_history/data/models/order_list_response_model.dart
import 'order_summary_model.dart';

class OrderListResponseModel {
  final List<OrderSummaryModel> orders;
  final int totalPages;

  const OrderListResponseModel({required this.orders, required this.totalPages});

  factory OrderListResponseModel.fromJson(Map<String, dynamic> json) {
    final ordersJson = json['orders'] as List;
    final pagination = json['pagination'] as Map<String, dynamic>;
    return OrderListResponseModel(
      orders: ordersJson.map((o) => OrderSummaryModel.fromJson(o as Map<String, dynamic>)).toList(),
      totalPages: pagination['totalPages'] as int,
    );
  }
}
```

- [ ] **Step 3: DataSource**

```dart
// lib/features/customer_history/data/datasources/order_remote_datasource.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../models/order_list_response_model.dart';

abstract class OrderRemoteDataSource {
  Future<int> createOrder(Map<String, dynamic> body);
  Future<OrderListResponseModel> listOrders({int page, int limit});
  Future<void> cancelOrder(int orderId);
}

@LazySingleton(as: OrderRemoteDataSource)
class OrderRemoteDataSourceImpl implements OrderRemoteDataSource {
  final ApiClient _apiClient;
  OrderRemoteDataSourceImpl(this._apiClient);

  @override
  Future<int> createOrder(Map<String, dynamic> body) async {
    final response = await _apiClient.dio.post('/order/client', data: body);
    final data = response.data['data'] as Map<String, dynamic>;
    return data['orderId'] as int;
  }

  @override
  Future<OrderListResponseModel> listOrders({int page = 1, int limit = 20}) async {
    final response = await _apiClient.dio.get('/order/client', queryParameters: {'page': page, 'limit': limit});
    return OrderListResponseModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> cancelOrder(int orderId) async {
    await _apiClient.dio.patch('/order/client/cancel', data: {'orderId': orderId.toString()});
  }
}
```

- [ ] **Step 4: Repository**

```dart
// lib/features/customer_history/domain/repositories/order_repository.dart
import '../../../../core/network/result.dart';
import '../entities/remote_order_summary.dart';

abstract class OrderRepository {
  Future<Result<int>> createOrder(Map<String, dynamic> body);
  Future<Result<List<RemoteOrderSummary>>> listOrders({int page, int limit});
  Future<Result<void>> cancelOrder(int orderId);
}
```

```dart
// lib/features/customer_history/data/repositories/order_repository_impl.dart
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/remote_order_summary.dart';
import '../../domain/repositories/order_repository.dart';
import '../datasources/order_remote_datasource.dart';

@LazySingleton(as: OrderRepository)
class OrderRepositoryImpl implements OrderRepository {
  final OrderRemoteDataSource _remote;
  OrderRepositoryImpl(this._remote);

  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) async {
    try {
      return Success(await _remote.createOrder(body));
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({int page = 1, int limit = 20}) async {
    try {
      final response = await _remote.listOrders(page: page, limit: limit);
      return Success(response.orders.map((o) => o.toEntity()).toList());
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<void>> cancelOrder(int orderId) async {
    try {
      await _remote.cancelOrder(orderId);
      return const Success(null);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
      final data = error.response?.data;
      final serverMessage = data is Map ? data['message'] as String? : null;
      if (serverMessage != null) return serverMessage;
    }
    return 'حدث خطأ غير متوقع، حاول مرة أخرى';
  }
}
```

- [ ] **Step 5: UseCases**

```dart
// lib/features/customer_history/domain/usecases/create_order_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/order_repository.dart';

@injectable
class CreateOrderUseCase {
  final OrderRepository _repository;
  CreateOrderUseCase(this._repository);

  Future<Result<int>> call(Map<String, dynamic> body) => _repository.createOrder(body);
}
```

```dart
// lib/features/customer_history/domain/usecases/list_orders_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/remote_order_summary.dart';
import '../repositories/order_repository.dart';

@injectable
class ListOrdersUseCase {
  final OrderRepository _repository;
  ListOrdersUseCase(this._repository);

  Future<Result<List<RemoteOrderSummary>>> call({int page = 1, int limit = 20}) =>
      _repository.listOrders(page: page, limit: limit);
}
```

```dart
// lib/features/customer_history/domain/usecases/cancel_order_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/order_repository.dart';

@injectable
class CancelOrderUseCase {
  final OrderRepository _repository;
  CancelOrderUseCase(this._repository);

  Future<Result<void>> call(int orderId) => _repository.cancelOrder(orderId);
}
```

- [ ] **Step 6: Rewrite `ShopCubit`**

Replace `lib/features/customer_shop/presentation/cubit/shop_cubit.dart` entirely:

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/domain/usecases/create_order_usecase.dart';
import '../../../customer_pricing/domain/entities/client_pricing.dart';
import 'shop_state.dart';

@lazySingleton
class ShopCubit extends Cubit<ShopState> {
  final OrdersHistoryStore _ordersHistoryStore;
  final CreateOrderUseCase _createOrderUseCase;

  ShopCubit(this._ordersHistoryStore, this._createOrderUseCase) : super(const ShopInitial(cart: []));

  /// Adds a new place to the cart, or appends its items to an existing
  /// place with the same name (re-selecting the same category merges).
  void addOrMergePlace(String placeName, List<ShopItem> items) {
    final currentCart = List<ShopPlace>.from(state.cart);
    final existingIndex = currentCart.indexWhere((p) => p.name == placeName);

    if (existingIndex >= 0) {
      final existing = currentCart[existingIndex];
      currentCart[existingIndex] = ShopPlace(
        name: existing.name,
        items: [...existing.items, ...items],
      );
    } else {
      currentCart.add(ShopPlace(name: placeName, items: items));
    }

    emit(ShopUpdated(cart: currentCart));
  }

  /// Removes a single item; removes the whole place if it was the last item.
  void removeItem(int placeIndex, int itemIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    final updatedItems = List<ShopItem>.from(place.items)..removeAt(itemIndex);

    if (updatedItems.isEmpty) {
      currentCart.removeAt(placeIndex);
    } else {
      currentCart[placeIndex] = ShopPlace(name: place.name, items: updatedItems);
    }

    emit(ShopUpdated(cart: currentCart));
  }

  void removePlace(int placeIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart)..removeAt(placeIndex);
    emit(ShopUpdated(cart: currentCart));
  }

  /// Nudges an item's quantity by one step in [direction] (+1 or -1).
  /// Whole-unit-only items (قطعة/علبة) step by 1; weight/volume items step
  /// by 0.5. Never drops to zero or below — use [removeItem] to remove it.
  void updateItemQuantity(int placeIndex, int itemIndex, int direction) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    if (itemIndex < 0 || itemIndex >= place.items.length) return;

    final item = place.items[itemIndex];
    final step = kWholeUnitOnlyUnits.contains(item.unit) ? 1.0 : 0.5;
    final newQuantity = item.quantity + (direction * step);
    if (newQuantity <= 0) return;

    final updatedItems = List<ShopItem>.from(place.items);
    updatedItems[itemIndex] = ShopItem(name: item.name, quantity: newQuantity, unit: item.unit);
    currentCart[placeIndex] = ShopPlace(name: place.name, items: updatedItems);

    emit(ShopUpdated(cart: currentCart));
  }

  Future<void> submitOrder({
    required String receiverName,
    required String receiverPhone,
    required String address,
    required String notes,
    required double deliveryCost,
  }) async {
    final currentCart = state.cart;
    emit(ShopLoading(cart: currentCart));

    final body = {
      'orderType': 'SHOPPING',
      'deliveryCost': deliveryCost.toStringAsFixed(2),
      'address': address,
      'receiverPhone': receiverPhone,
      'receiverName': receiverName,
      if (notes.isNotEmpty) 'notes': notes,
      'shops': currentCart
          .map((place) => {
                'shopName': place.name,
                'items': place.items
                    .map((item) => {
                          'itemName': item.name,
                          'quantity': item.quantity,
                          'unit': item.unit,
                        })
                    .toList(),
              })
          .toList(),
    };

    final result = await _createOrderUseCase.call(body);
    switch (result) {
      case Success(data: final orderId):
        _ordersHistoryStore.addOrder(
          orderId: orderId,
          type: OrderType.shopping,
          totalPrice: deliveryCost,
          details: ShoppingOrderDetails(
            receiverName: receiverName,
            receiverPhone: receiverPhone,
            address: address,
            places: currentCart,
          ),
        );
        emit(const ShopSuccess(cart: []));
      case Failure(message: final message):
        emit(ShopError(message: message, cart: currentCart));
    }
  }
}
```

- [ ] **Step 7: Update `OrdersHistoryStore.addOrder` to take a real `orderId`**

In `lib/features/customer_history/data/orders_history_store.dart`, replace the class body:

```dart
import 'dart:async';
import 'package:injectable/injectable.dart';
import '../domain/entities/history_order.dart';

/// Session-local cache of full order detail, keyed by the real backend `orderId`.
/// Populated the moment an order is created; NOT the list source of truth —
/// `HistoryCubit`/`HomeCubit` load the list from `OrderRepository.listOrders()`
/// (Task 6) and merge in this cache's detail when present.
@lazySingleton
class OrdersHistoryStore {
  final Map<int, HistoryOrder> _detailById = {};
  final _controller = StreamController<void>.broadcast();

  /// Fires whenever a new order's detail is cached, so `HistoryCubit`/`HomeCubit`
  /// (which live inside a `StatefulShellRoute` branch Flutter never disposes)
  /// know to reload the list even while their tab isn't the active branch.
  Stream<void> get onOrderCreated => _controller.stream;

  HistoryOrder? detailFor(int orderId) => _detailById[orderId];

  void addOrder({
    required int orderId,
    required OrderType type,
    required double totalPrice,
    required Object details,
  }) {
    _detailById[orderId] = HistoryOrder(
      orderId: orderId.toString(),
      type: type,
      status: 'قيد الانتظار',
      date: 'الآن',
      totalPrice: totalPrice,
      isActive: true,
      details: details,
    );
    _controller.add(null);
  }
}
```

- [ ] **Step 8: Add notes field + wire real submit + delivery cost from `PricingCubit`**

In `shop_cart_screen.dart`, add a `_notesController` alongside the existing `_nameController`/`_phoneController`/`_addressController` (same pattern — check the `State` class's field declarations near the top of the file and add `final _notesController = TextEditingController();`, disposed alongside the others).

Replace line 85:
```dart
            final deliveryCost = context.read<ShopCubit>().deliveryCostForPlaceCount(cart.length);
```
with:
```dart
            final pricingState = context.watch<PricingCubit>().state;
            final tier = pricingState is PricingLoaded ? pricingState.pricing.tierForPlaceCount(cart.length) : null;
            final deliveryCost = tier?.deliveryCost;
```

Update line 86's `canSubmit` to also require a resolved price:
```dart
            final canSubmit = cart.isNotEmpty && _isRecipientValid && !isLoading && deliveryCost != null;
```

After the existing "العنوان" field block (ends around line 118), add a notes field:
```dart
                      const SizedBox(height: 16),
                      const Text('ملاحظات (اختياري)', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 6),
                      TextField(controller: _notesController, maxLines: 2, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15), decoration: _decoration(hintText: 'أضف ملاحظة إن وجدت')),
```

Replace the price display (line 132) to handle the null/unavailable case:
```dart
                          Text(
                            deliveryCost != null ? '${deliveryCost.toStringAsFixed(2)} ج.م' : 'غير متاح',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryDark),
                          ),
```

Replace the submit call (lines 141-145):
```dart
                          onPressed: canSubmit
                              ? () => context.read<ShopCubit>().submitOrder(
                                    receiverName: _nameController.text.trim(),
                                    receiverPhone: _phoneController.text.trim(),
                                    address: _addressController.text.trim(),
                                    notes: _notesController.text.trim(),
                                    deliveryCost: deliveryCost!,
                                  )
                              : null,
```

Add the two imports at the top of the file:
```dart
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
```

- [ ] **Step 9: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_shop lib/features/customer_history
```
Expected: no errors.

- [ ] **Step 10: Manual smoke test**

Run the app (`flutter run` on an available device/emulator), log in as a test client, add items to the shop cart, fill receiver fields + notes, confirm the price shows "غير متاح" and submit stays disabled (pricing is empty in production today — expected per spec), then confirm no crash navigating away.

- [ ] **Step 11: Commit**

```bash
git add lib/features/customer_history lib/features/customer_shop lib/core/di/injection.config.dart
git commit -m "feat(shop): wire ShopCubit.submitOrder to POST /order/client, add notes field, real pricing"
```

---

### Task 5: Shipping order (internal + external) — real create + sender fields

**Files:**
- Modify: `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart`
- Modify: `lib/features/customer_shipping/presentation/views/shipping_request_screen.dart`

**Interfaces:**
- Consumes: `CreateOrderUseCase` (Task 4), `PricingCubit` (Task 3), `OrdersHistoryStore.addOrder` (Task 4, Step 7).

- [ ] **Step 1: Rewrite `ShippingCubit`**

Replace `shipping_cubit.dart` entirely:

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/domain/usecases/create_order_usecase.dart';
import 'shipping_state.dart';

@injectable
class ShippingCubit extends Cubit<ShippingState> {
  final OrdersHistoryStore _ordersHistoryStore;
  final CreateOrderUseCase _createOrderUseCase;

  ShippingCubit(this._ordersHistoryStore, this._createOrderUseCase) : super(const ShippingInitial(isOutside: false));

  void init(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  void toggleShippingType(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  Future<void> submitShippingRequest({
    required String receiverName,
    required String receiverPhone,
    required String senderName,
    required String senderPhone,
    String? address,
    String? routeFrom,
    String? routeTo,
    required String shipmentType,
    required String notes,
    required double deliveryCost,
  }) async {
    final currentIsOutside = state.isOutside;
    emit(ShippingLoading(isOutside: currentIsOutside));

    final body = {
      'orderType': 'SHIPPING',
      'ShippingType': currentIsOutside ? 'EXTERNAL' : 'INTERNAL',
      'ShipmentType': shipmentType,
      'deliveryCost': deliveryCost.toStringAsFixed(2),
      if (!currentIsOutside) 'address': address,
      if (currentIsOutside) 'from': routeFrom,
      if (currentIsOutside) 'to': routeTo,
      'receiverPhone': receiverPhone,
      'receiverName': receiverName,
      'senderPhone': senderPhone,
      'senderName': senderName,
      if (notes.isNotEmpty) 'notes': notes,
    };

    final result = await _createOrderUseCase.call(body);
    switch (result) {
      case Success(data: final orderId):
        _ordersHistoryStore.addOrder(
          orderId: orderId,
          type: OrderType.shipping,
          totalPrice: deliveryCost,
          details: ShippingOrderDetails(
            receiverName: receiverName,
            receiverPhone: receiverPhone,
            address: address,
            routeFrom: routeFrom,
            routeTo: routeTo,
            shipmentType: shipmentType,
            shipmentDescription: notes,
            collectionPrice: 0,
          ),
        );
        emit(ShippingSuccess(isOutside: currentIsOutside));
      case Failure(message: final message):
        emit(ShippingError(message: message, isOutside: currentIsOutside));
    }
  }
}
```

Note: `ShippingOrderDetails.collectionPrice` is hardcoded to `0` here since the real backend has no such field — it only exists in the local-only detail model for `OrderDetailsScreen`'s this-session display. Consider removing `collectionPrice` from `ShippingOrderDetails` and the details screen's `_buildShippingDetails` card entirely in a follow-up (out of scope here — the field simply reads "0.00 ج.م" for now, which is honest since the real system does not track it).

- [ ] **Step 2: Add sender fields + delivery cost from `PricingCubit`/routes, wire submit**

In `shipping_request_screen.dart`, add `_senderNameController`/`_senderPhoneController` alongside the existing `_nameController`/`_phoneController` (same declaration/dispose pattern).

Replace the route dropdown's `items:` (line 210):
```dart
                                      items: ShippingCubit.mockRoutes.map((route) {
```
with:
```dart
                                      items: (context.watch<PricingCubit>().state is PricingLoaded
                                              ? (context.watch<PricingCubit>().state as PricingLoaded).pricing.external
                                              : const <ShippingRoute>[])
                                          .map((route) {
```

Add sender fields after the receiver phone field (after line 192, before the address/route `AnimatedSize` block at line 196) — mirror the existing receiver fields exactly:
```dart
                        _fieldLabel('اسم المرسل'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _senderNameController,
                          enabled: !isLoading,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: 'أدخل اسم المرسل'),
                        ),
                        const SizedBox(height: 16),
                        _fieldLabel('رقم المرسل'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _senderPhoneController,
                          enabled: !isLoading,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: '01xxxxxxxxx'),
                        ),
                        const SizedBox(height: 16),
```

For internal shipping (not outside), delivery cost must come from `PricingCubit`'s `internal` singleton instead of manual text entry. Replace the "سعر التوصيل" `TextField` block (lines 284-295) with a read-only computed display, matching the shop screen's pattern:
```dart
                        _fieldLabel('سعر التوصيل'),
                        const SizedBox(height: 6),
                        Builder(builder: (context) {
                          final pricingState = context.watch<PricingCubit>().state;
                          final resolvedCost = isOutside
                              ? _selectedRoute?.deliveryCost
                              : (pricingState is PricingLoaded ? pricingState.pricing.internal?.deliveryCost : null);
                          return TextField(
                            controller: TextEditingController(text: resolvedCost?.toStringAsFixed(2) ?? ''),
                            enabled: false,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                            decoration: _buildInputDecoration(hintText: resolvedCost == null ? 'السعر غير متاح حاليًا' : '0.00', suffixText: 'ج.م', readOnly: true),
                          );
                        }),
```

Replace the submit call (lines 306-316):
```dart
                          ? () => context.read<ShippingCubit>().submitShippingRequest(
                                receiverName: _nameController.text.trim(),
                                receiverPhone: _phoneController.text.trim(),
                                senderName: _senderNameController.text.trim(),
                                senderPhone: _senderPhoneController.text.trim(),
                                address: isOutside ? null : _addressController.text.trim(),
                                routeFrom: isOutside ? _selectedRoute?.from : null,
                                routeTo: isOutside ? _selectedRoute?.to : null,
                                shipmentType: _selectedShipmentType!,
                                notes: _descriptionController.text.trim(),
                                deliveryCost: (isOutside
                                    ? _selectedRoute?.deliveryCost
                                    : (context.read<PricingCubit>().state as PricingLoaded?)?.pricing.internal?.deliveryCost)!,
                              )
```

Update the `isFormValid` getter (find it near the top of the `State` class alongside `_isRecipientValid` in the shop screen's equivalent) to also require `_senderNameController.text.trim().isNotEmpty`, `_senderPhoneController.text.trim().isNotEmpty`, and a non-null resolved delivery cost — mirror however `_isRecipientValid`/`isFormValid` is currently computed in this file (read the existing getter first; add the new conditions with `&&`, don't rewrite the whole thing).

Add the two imports at the top of the file:
```dart
import '../../../customer_pricing/domain/entities/client_pricing.dart' show ShippingRoute;
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
```

Remove the now-unused `_collectionPriceController` field, its `TextField` ("سعر التحصيل"), and its dispose call, since the real backend has no `collectionPrice` — this was only ever a local mock field, and keeping a dead required param around would break `submitShippingRequest`'s new signature. Remove the whole "سعر التحصيل" label+field block (lines 271-282).

- [ ] **Step 3: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_shipping
```
Expected: no errors. If `isFormValid`/`_isRecipientValid` references removed controllers, fix those references before proceeding.

- [ ] **Step 4: Manual smoke test**

Run the app, navigate to شحن داخل المدينة and شحن للقرى المجاورة, confirm sender fields render, confirm price shows "السعر غير متاح حاليًا" for internal (empty pricing today) and populates from the route dropdown for external (also empty today, so dropdown will be empty — expected).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shipping
git commit -m "feat(shipping): wire ShippingCubit.submitShippingRequest to POST /order/client, add sender fields, real pricing"
```

---

### Task 6: History list + cancel

**Files:**
- Modify: `lib/features/customer_history/presentation/cubit/history_cubit.dart`
- Modify: `lib/features/customer_history/presentation/cubit/history_state.dart`
- Modify: `lib/features/customer_history/presentation/views/history_screen.dart`
- Modify: `lib/features/customer_home/presentation/cubit/home_cubit.dart`

**Interfaces:**
- Consumes: `ListOrdersUseCase`, `CancelOrderUseCase` (Task 4), `OrdersHistoryStore.detailFor`/`onOrderCreated` (Task 4, Step 7).

- [ ] **Step 1: Rewrite `HistoryCubit`**

Replace `history_cubit.dart` entirely:

```dart
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../data/orders_history_store.dart';
import '../../domain/entities/history_order.dart';
import '../../domain/usecases/cancel_order_usecase.dart';
import '../../domain/usecases/list_orders_usecase.dart';
import 'history_state.dart';

@injectable
class HistoryCubit extends Cubit<HistoryState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final CancelOrderUseCase _cancelOrderUseCase;
  final OrdersHistoryStore _store;
  late final StreamSubscription<void> _sub;

  HistoryCubit(this._listOrdersUseCase, this._cancelOrderUseCase, this._store) : super(HistoryInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadHistory());
  }

  Future<void> loadHistory() async {
    emit(HistoryLoading());
    final result = await _listOrdersUseCase.call(page: 1, limit: 20);
    switch (result) {
      case Success(data: final summaries):
        final orders = summaries.map((s) {
          final cached = _store.detailFor(s.id);
          return cached ?? s.toHistoryOrder();
        }).toList();
        emit(HistorySuccess(orders));
      case Failure(message: final message):
        emit(HistoryError(message));
    }
  }

  Future<void> cancelOrder(String orderId) async {
    final result = await _cancelOrderUseCase.call(int.parse(orderId));
    switch (result) {
      case Success():
        await loadHistory();
      case Failure(message: final message):
        emit(HistoryError(message));
    }
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
```

- [ ] **Step 2: Update `HomeCubit`** (same list source, same merge)

Replace `home_cubit.dart` entirely:

```dart
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'home_state.dart';

@injectable
class HomeCubit extends Cubit<HomeState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final OrdersHistoryStore _store;
  late final StreamSubscription<void> _sub;

  HomeCubit(this._listOrdersUseCase, this._store) : super(const HomeInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadRecentActivities());
    loadRecentActivities();
  }

  Future<void> loadRecentActivities() async {
    final result = await _listOrdersUseCase.call(page: 1, limit: 5);
    if (result case Success(data: final summaries)) {
      final orders = summaries.map((s) => _store.detailFor(s.id) ?? s.toHistoryOrder()).toList();
      emit(HomeLoaded(orders));
    }
    // On failure, keep whatever was last shown rather than clearing the home screen.
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
```

- [ ] **Step 3: Add cancel button to history screen, PENDING-only**

In `history_screen.dart`, the `HistoryCubit` needs to be reachable from the `ListView.builder`'s item — it already is via `context.read<HistoryCubit>()` since the `BlocBuilder` is a descendant of wherever `HistoryCubit` is provided (same provider scope the existing `context.read<HistoryCubit>().loadHistory()` retry button at line 187 already uses).

After the existing price `Text` widget inside the `Row` at lines 133-164 (i.e. right after the price/date row, still inside the `Column` at line 77), add a cancel button shown only for active (`PENDING`) orders:

```dart
                            if (order.isActive) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (dialogContext) => AlertDialog(
                                        title: const Text('إلغاء الطلب', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                                        content: const Text('هل أنت متأكد من إلغاء هذا الطلب؟', style: TextStyle(fontFamily: 'Cairo')),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(dialogContext).pop(false),
                                            child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo')),
                                          ),
                                          TextButton(
                                            onPressed: () => Navigator.of(dialogContext).pop(true),
                                            child: const Text('نعم، إلغاء', style: TextStyle(fontFamily: 'Cairo', color: AppColors.error)),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true && context.mounted) {
                                      context.read<HistoryCubit>().cancelOrder(order.orderId);
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(color: AppColors.error),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  child: const Text('إلغاء الطلب', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
```

**Correction:** no shared `core/widgets/confirmation_dialog.dart` exists in this app (that's the admin panel's convention, a different project, wrongly assumed here). Use the inline `showDialog`/`AlertDialog` above instead — matches the existing pattern in `lib/features/customer_shop/presentation/views/shop_item_entry_screen.dart:59-76`. No new import needed (`history_screen.dart` already imports `package:flutter/material.dart`).

- [ ] **Step 4: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_history lib/features/customer_home
```
Expected: no errors.

- [ ] **Step 5: Manual smoke test**

Run the app, open سجل الطلبات, confirm real orders load (paste-provided sample data had 5 orders for the test account used to gather these responses), confirm the cancel button appears only on `PENDING` orders and successfully cancels one, confirm home screen's recent-activity list matches.

- [ ] **Step 6: Commit**

```bash
git add lib/features/customer_history lib/features/customer_home
git commit -m "feat(history): load real order list from GET /order/client, wire cancel via PATCH /order/client/cancel"
```

---

### Task 7: Order details — cache-first lookup for flat/rich detail

**Files:**
- Modify: `lib/features/customer_order_details/presentation/cubit/order_details_cubit.dart`
- Modify: `lib/features/customer_order_details/presentation/views/order_details_screen.dart`

**Interfaces:**
- Consumes: `OrdersHistoryStore.detailFor(int)` (Task 4, Step 7), `ListOrdersUseCase` (Task 4) as a fallback when the order isn't in `HistoryCubit`'s already-loaded list (deep link / stale cache).

- [ ] **Step 1: Rewrite `OrderDetailsCubit`**

Replace `order_details_cubit.dart` entirely:

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'order_details_state.dart';

@injectable
class OrderDetailsCubit extends Cubit<OrderDetailsState> {
  final OrdersHistoryStore _store;
  final ListOrdersUseCase _listOrdersUseCase;

  OrderDetailsCubit(this._store, this._listOrdersUseCase) : super(OrderDetailsInitial());

  Future<void> loadOrderDetails(String id) async {
    emit(OrderDetailsLoading());

    final orderId = int.tryParse(id);
    final cached = orderId != null ? _store.detailFor(orderId) : null;
    if (cached != null) {
      emit(OrderDetailsSuccess(cached));
      return;
    }

    // Not cached this session (older order / deep link) — pull the flat summary from the list.
    final result = await _listOrdersUseCase.call(page: 1, limit: 50);
    switch (result) {
      case Success(data: final summaries):
        final match = summaries.where((s) => s.id.toString() == id).firstOrNull;
        if (match == null) {
          emit(const OrderDetailsError('لم يتم العثور على الطلب'));
        } else {
          emit(OrderDetailsSuccess(match.toHistoryOrder()));
        }
      case Failure(message: final message):
        emit(OrderDetailsError(message));
    }
  }

  void confirmOrder() {
    if (state is OrderDetailsSuccess) {
      emit((state as OrderDetailsSuccess).copyWith(isConfirmed: true));
    }
  }

  void receiveOrder() {
    if (state is OrderDetailsSuccess) {
      emit((state as OrderDetailsSuccess).copyWith(isReceived: true));
    }
  }
}
```

`firstOrNull` requires `package:collection/collection.dart` — check `pubspec.yaml` for the `collection` package (it's a transitive dependency of `flutter_test`/`flutter_bloc` in most Flutter projects; if `dart run build_runner build` or `flutter analyze` reports it missing, add `import 'package:collection/collection.dart';` and add `collection: ^1.18.0` under `dependencies` in `pubspec.yaml`, then `flutter pub get`).

- [ ] **Step 2: Handle `details == null` in the details screen**

In `order_details_screen.dart`, replace the type-cast block (lines 129-132):
```dart
                          if (order.type == OrderType.shipping)
                            ..._buildShippingDetails(order.details as ShippingOrderDetails)
                          else
                            ..._buildShoppingDetails(order.details as ShoppingOrderDetails),
```
with:
```dart
                          if (order.details == null)
                            ..._buildFlatSummary(order)
                          else if (order.type == OrderType.shipping)
                            ..._buildShippingDetails(order.details as ShippingOrderDetails)
                          else
                            ..._buildShoppingDetails(order.details as ShoppingOrderDetails),
```

Add a new method alongside `_buildShippingDetails`/`_buildShoppingDetails`:
```dart
  List<Widget> _buildFlatSummary(HistoryOrder order) {
    return [
      _buildDataCard(label: 'الحالة', value: order.status, icon: Icons.info_outline_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
      const SizedBox(height: 14),
      const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'تفاصيل إضافية غير متاحة لهذا الطلب',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.textSecondary),
          ),
        ),
      ),
    ];
  }
```

- [ ] **Step 3: Regenerate DI, verify**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib/features/customer_order_details
```
Expected: no errors.

- [ ] **Step 4: Manual smoke test**

Run the app, create a shop order, tap into it from history immediately (should show full items/places), then simulate an older order (any order from the paste-provided sample list, e.g. id `210004`) by deep-linking `/customer/order_details/210004` — should show the flat summary with the "تفاصيل إضافية غير متاحة" note, not crash.

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_order_details
git commit -m "feat(order-details): fall back to flat summary when full detail isn't cached locally"
```

---

## Post-plan cleanup (do last, after all 7 tasks pass manual smoke test)

- Delete `docs/recommended-endpoints.md` (superseded by the spec at `docs/superpowers/specs/2026-08-02-customer-app-real-orders-design.md`) — or add a one-line pointer at its top redirecting to the new spec, whichever you prefer; don't leave both as independently-maintained sources of truth.
- Re-read the full diff with `superpowers:requesting-code-review` before considering this done, since testing was explicitly skipped this pass.
