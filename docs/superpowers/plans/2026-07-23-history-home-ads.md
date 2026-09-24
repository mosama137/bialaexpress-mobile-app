# History Detail/Type, Real Home Activity, Ads Section — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give `OrdersHistoryStore` real per-order detail and type (شحن vs تسوق), wire both submit flows into it, drop the 4 fake seed rows, make home's "نشاطك الأخير" read the real store (killing the dead mock layer), add a mock scrollable ads section, and document the ads/detail gaps for backend.

**Architecture:** All changes are client-side Flutter, in-memory (`OrdersHistoryStore` singleton), following the existing Cubit/`@injectable`/`@lazySingleton` + `get_it` DI pattern already used by `ShopCubit`/`HistoryCubit`.

**Tech Stack:** Flutter, flutter_bloc, injectable/get_it, go_router, equatable.

## Global Constraints
- Arabic RTL, `Cairo` font, `AppColors` palette only — no inline hex outside existing files.
- No new dependencies.
- `flutter analyze` clean and `flutter test` green after every task.
- Regenerate `injection.config.dart` via `flutter pub run build_runner build --delete-conflicting-outputs` after any `@injectable`/`@lazySingleton` constructor signature change.

---

### Task 1: `HistoryOrder` model — add type + per-type details

**Files:**
- Modify: `lib/features/customer_history/domain/entities/history_order.dart`
- Test: `test/shop_test.dart` (existing `submitOrder` test, updated in Task 2)

**Interfaces:**
- Produces: `enum OrderType { shipping, shopping }`, `class ShippingOrderDetails`, `class ShoppingOrderDetails`, updated `HistoryOrder(orderId, type, status, date, totalPrice, isActive, details)`.

- [ ] **Step 1: Rewrite `history_order.dart`**

```dart
import 'package:equatable/equatable.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart' show ShopPlace;

enum OrderType { shipping, shopping }

class ShippingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String? address; // internal شحن
  final String? routeFrom; // external شحن
  final String? routeTo; // external شحن
  final String shipmentType;
  final String shipmentDescription;
  final double collectionPrice;

  const ShippingOrderDetails({
    required this.receiverName,
    required this.receiverPhone,
    this.address,
    this.routeFrom,
    this.routeTo,
    required this.shipmentType,
    required this.shipmentDescription,
    required this.collectionPrice,
  });

  @override
  List<Object?> get props =>
      [receiverName, receiverPhone, address, routeFrom, routeTo, shipmentType, shipmentDescription, collectionPrice];
}

class ShoppingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String address;
  final List<ShopPlace> places;

  const ShoppingOrderDetails({
    required this.receiverName,
    required this.receiverPhone,
    required this.address,
    required this.places,
  });

  @override
  List<Object?> get props => [receiverName, receiverPhone, address, places];
}

class HistoryOrder extends Equatable {
  final String orderId;
  final OrderType type;
  final String status;
  final String date;
  final double totalPrice;
  final bool isActive; // e.g. true for 'قيد التنفيذ'/'قيد الانتظار', false for 'تم التوصيل'
  final Object details; // ShippingOrderDetails | ShoppingOrderDetails

  const HistoryOrder({
    required this.orderId,
    required this.type,
    required this.status,
    required this.date,
    required this.totalPrice,
    required this.isActive,
    required this.details,
  });

  @override
  List<Object?> get props => [orderId, type, status, date, totalPrice, isActive, details];
}
```

- [ ] **Step 2: Commit**

```bash
git add lib/features/customer_history/domain/entities/history_order.dart
git commit -m "feat(history): add order type and per-type details to HistoryOrder"
```

---

### Task 2: `OrdersHistoryStore` — drop seed mocks, take type+details

**Files:**
- Modify: `lib/features/customer_history/data/orders_history_store.dart`

**Interfaces:**
- Consumes: `HistoryOrder`, `OrderType` from Task 1.
- Produces: `OrdersHistoryStore.addOrder({required OrderType type, required double totalPrice, required Object details})` returns `String orderId`.

- [ ] **Step 1: Rewrite `orders_history_store.dart`**

```dart
import 'package:injectable/injectable.dart';
import '../domain/entities/history_order.dart';

/// Shared in-memory order history — the only source `HistoryCubit`/`HomeCubit`
/// read from, and where `ShopCubit`/`ShippingCubit` append a "قيد الانتظار"
/// entry on order confirmation. Stands in for GET/POST /client/orders (still a
/// stub backend-side, see docs/recommended-endpoints.md) until that's real.
@lazySingleton
class OrdersHistoryStore {
  final List<HistoryOrder> _orders = [];

  int _nextOrderId = 1030;

  List<HistoryOrder> get orders => List.unmodifiable(_orders);

  /// Adds a new order to the front of the list (most recent first).
  /// Returns the generated order id.
  String addOrder({
    required OrderType type,
    required double totalPrice,
    required Object details,
  }) {
    final orderId = (_nextOrderId++).toString();
    _orders.insert(
      0,
      HistoryOrder(
        orderId: orderId,
        type: type,
        status: 'قيد الانتظار',
        date: 'الآن',
        totalPrice: totalPrice,
        isActive: true,
        details: details,
      ),
    );
    return orderId;
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add lib/features/customer_history/data/orders_history_store.dart
git commit -m "feat(history): drop fake seed orders, store real type+details on add"
```

---

### Task 3: `ShopCubit` — pass recipient + places into the store

**Files:**
- Modify: `lib/features/customer_shop/presentation/cubit/shop_cubit.dart`
- Modify: `lib/features/customer_shop/presentation/views/shop_cart_screen.dart`
- Modify: `test/shop_test.dart`

**Interfaces:**
- Consumes: `OrdersHistoryStore.addOrder`, `OrderType.shopping`, `ShoppingOrderDetails` from Tasks 1-2.
- Produces: `ShopCubit.submitOrder({required String receiverName, required String receiverPhone, required String address})`.

- [ ] **Step 1: Update `submitOrder` in `shop_cubit.dart`**

Replace the existing `submitOrder` method body:

```dart
import '../../../customer_history/domain/entities/history_order.dart';
// (add alongside existing imports)

  /// Simulates order submission: records a "قيد الانتظار" entry in the
  /// shared order history and empties the cart for the next order.
  Future<void> submitOrder({
    required String receiverName,
    required String receiverPhone,
    required String address,
  }) async {
    final currentCart = state.cart;
    emit(ShopLoading(cart: currentCart));

    await Future.delayed(const Duration(milliseconds: 1500));

    final deliveryCost = deliveryCostForPlaceCount(currentCart.length);
    _ordersHistoryStore.addOrder(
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
  }
```

- [ ] **Step 2: Update call site in `shop_cart_screen.dart`**

In `shop_cart_screen.dart`, change:
```dart
onPressed: canSubmit ? () => context.read<ShopCubit>().submitOrder() : null,
```
to:
```dart
onPressed: canSubmit
    ? () => context.read<ShopCubit>().submitOrder(
          receiverName: _nameController.text.trim(),
          receiverPhone: _phoneController.text.trim(),
          address: _addressController.text.trim(),
        )
    : null,
```

- [ ] **Step 3: Update `test/shop_test.dart`**

Add import:
```dart
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
```

Replace the `submitOrder` test:
```dart
test('submitOrder adds a قيد الانتظار entry to OrdersHistoryStore and clears the cart', () async {
  final store = OrdersHistoryStore();
  final cubit = ShopCubit(store);
  cubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'أرز', quantity: 2)]);
  final ordersBefore = store.orders.length;

  await cubit.submitOrder(receiverName: 'أحمد', receiverPhone: '01029872400', address: 'بيلا');

  expect(cubit.state.cart, isEmpty);
  expect(cubit.state, isA<ShopSuccess>());
  expect(store.orders.length, ordersBefore + 1);
  expect(store.orders.first.status, 'قيد الانتظار');
  expect(store.orders.first.totalPrice, 50.00);
  expect(store.orders.first.type, OrderType.shopping);
  final details = store.orders.first.details as ShoppingOrderDetails;
  expect(details.receiverName, 'أحمد');
  expect(details.places, hasLength(1));
});
```

- [ ] **Step 4: Run tests**

Run: `flutter test test/shop_test.dart`
Expected: PASS (all cases in the file)

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shop/presentation/cubit/shop_cubit.dart lib/features/customer_shop/presentation/views/shop_cart_screen.dart test/shop_test.dart
git commit -m "feat(shop): submit order with real recipient+places into history store"
```

---

### Task 4: `ShippingCubit` — accept form fields, write to the store

**Files:**
- Modify: `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart`
- Modify: `lib/features/customer_shipping/presentation/views/shipping_request_screen.dart`
- Modify: `test/shipping_test.dart`

**Interfaces:**
- Consumes: `OrdersHistoryStore.addOrder`, `OrderType.shipping`, `ShippingOrderDetails` from Tasks 1-2.
- Produces: `ShippingCubit(OrdersHistoryStore)` constructor; `submitShippingRequest({required String receiverName, required String receiverPhone, String? address, String? routeFrom, String? routeTo, required String shipmentType, required String shipmentDescription, required double collectionPrice, required double deliveryCost})`.

- [ ] **Step 1: Rewrite `shipping_cubit.dart`**

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import 'shipping_state.dart';

/// A single deliverable route for شحن إلى القرى المجاورة, with its fixed
/// delivery price. Mocked until GET /client/pricing returns real data
/// (see docs/recommended-endpoints.md §1.1).
class ShippingRoute {
  final String from;
  final String to;
  final double deliveryCost;

  const ShippingRoute({
    required this.from,
    required this.to,
    required this.deliveryCost,
  });
}

@injectable
class ShippingCubit extends Cubit<ShippingState> {
  final OrdersHistoryStore _ordersHistoryStore;

  ShippingCubit(this._ordersHistoryStore) : super(const ShippingInitial(isOutside: false));

  /// Mock route/price table for the outside-city case. One entry today,
  /// matching the single example seeded via POST /admin/pricing/ship/external
  /// in the Postman collection — extend this list once more routes exist.
  static const List<ShippingRoute> mockRoutes = [
    ShippingRoute(from: 'بيلا', to: 'الجرايدة', deliveryCost: 25.00),
  ];

  /// Initializes the shipping type selection.
  void init(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  /// Toggles the shipping type between inside and outside.
  void toggleShippingType(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  /// Simulates shipping request submission: records a "قيد الانتظار" entry
  /// in the shared order history.
  Future<void> submitShippingRequest({
    required String receiverName,
    required String receiverPhone,
    String? address,
    String? routeFrom,
    String? routeTo,
    required String shipmentType,
    required String shipmentDescription,
    required double collectionPrice,
    required double deliveryCost,
  }) async {
    final currentIsOutside = state.isOutside;
    emit(ShippingLoading(isOutside: currentIsOutside));

    await Future.delayed(const Duration(milliseconds: 1500));

    _ordersHistoryStore.addOrder(
      type: OrderType.shipping,
      totalPrice: deliveryCost,
      details: ShippingOrderDetails(
        receiverName: receiverName,
        receiverPhone: receiverPhone,
        address: address,
        routeFrom: routeFrom,
        routeTo: routeTo,
        shipmentType: shipmentType,
        shipmentDescription: shipmentDescription,
        collectionPrice: collectionPrice,
      ),
    );

    emit(ShippingSuccess(isOutside: currentIsOutside));
  }
}
```

- [ ] **Step 2: Update call site in `shipping_request_screen.dart`**

Change:
```dart
onPressed: (isFormValid && !isLoading) ? () => context.read<ShippingCubit>().submitShippingRequest() : null,
```
to:
```dart
onPressed: (isFormValid && !isLoading)
    ? () => context.read<ShippingCubit>().submitShippingRequest(
          receiverName: _nameController.text.trim(),
          receiverPhone: _phoneController.text.trim(),
          address: isOutside ? null : _addressController.text.trim(),
          routeFrom: isOutside ? _selectedRoute?.from : null,
          routeTo: isOutside ? _selectedRoute?.to : null,
          shipmentType: _selectedShipmentType!,
          shipmentDescription: _descriptionController.text.trim(),
          collectionPrice: double.parse(_collectionPriceController.text.trim()),
          deliveryCost: double.parse(_deliveryPriceController.text.trim()),
        )
    : null,
```

- [ ] **Step 3: Update `test/shipping_test.dart`**

Add import: `import 'package:tawseel/features/customer_history/data/orders_history_store.dart';`

Replace every `ShippingCubit()` with `ShippingCubit(OrdersHistoryStore())` (4 occurrences: 3 in `ShippingCubit Tests` group, 1 in `setUp` for widget tests).

- [ ] **Step 4: Run tests**

Run: `flutter test test/shipping_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart lib/features/customer_shipping/presentation/views/shipping_request_screen.dart test/shipping_test.dart
git commit -m "feat(shipping): submit request with real fields into history store"
```

---

### Task 5: Order details — real per-type lookup and layout

**Files:**
- Modify: `lib/features/customer_order_details/presentation/cubit/order_details_state.dart`
- Modify: `lib/features/customer_order_details/presentation/cubit/order_details_cubit.dart`
- Modify: `lib/features/customer_order_details/presentation/views/order_details_screen.dart`

**Interfaces:**
- Consumes: `OrdersHistoryStore`, `HistoryOrder`, `OrderType`, `ShippingOrderDetails`, `ShoppingOrderDetails` from Tasks 1-2.
- Produces: `OrderDetailsSuccess(HistoryOrder order, {bool isConfirmed, bool isReceived})`.

- [ ] **Step 1: Rewrite `order_details_state.dart`**

```dart
import 'package:equatable/equatable.dart';
import '../../../customer_history/domain/entities/history_order.dart';

abstract class OrderDetailsState extends Equatable {
  const OrderDetailsState();

  @override
  List<Object?> get props => [];
}

class OrderDetailsInitial extends OrderDetailsState {}

class OrderDetailsLoading extends OrderDetailsState {}

class OrderDetailsSuccess extends OrderDetailsState {
  final HistoryOrder order;
  final bool isConfirmed;
  final bool isReceived;

  const OrderDetailsSuccess(this.order, {this.isConfirmed = false, this.isReceived = false});

  OrderDetailsSuccess copyWith({bool? isConfirmed, bool? isReceived}) {
    return OrderDetailsSuccess(
      order,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      isReceived: isReceived ?? this.isReceived,
    );
  }

  @override
  List<Object?> get props => [order, isConfirmed, isReceived];
}

class OrderDetailsError extends OrderDetailsState {
  final String message;

  const OrderDetailsError(this.message);

  @override
  List<Object?> get props => [message];
}
```

- [ ] **Step 2: Rewrite `order_details_cubit.dart`**

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../customer_history/data/orders_history_store.dart';
import 'order_details_state.dart';

@injectable
class OrderDetailsCubit extends Cubit<OrderDetailsState> {
  final OrdersHistoryStore _store;

  OrderDetailsCubit(this._store) : super(OrderDetailsInitial());

  /// Loads details for the given order ID from the shared history store.
  Future<void> loadOrderDetails(String id) async {
    emit(OrderDetailsLoading());

    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final order = _store.orders.firstWhere((o) => o.orderId == id);
      emit(OrderDetailsSuccess(order));
    } catch (_) {
      emit(const OrderDetailsError('لم يتم العثور على الطلب'));
    }
  }

  /// Updates local confirmation flag (mock — no backend call yet).
  void confirmOrder() {
    if (state is OrderDetailsSuccess) {
      emit((state as OrderDetailsSuccess).copyWith(isConfirmed: true));
    }
  }

  /// Updates local received flag (mock — no backend call yet).
  void receiveOrder() {
    if (state is OrderDetailsSuccess) {
      emit((state as OrderDetailsSuccess).copyWith(isReceived: true));
    }
  }
}
```

- [ ] **Step 3: Rewrite `order_details_screen.dart` body to branch by type**

Keep the outer `Scaffold`/`AppBar`/`BackdropFilter` bottom action bar exactly as-is (still uses `order` — now a `HistoryOrder` — plus local `isConfirmed`/`isReceived` from state). Replace the `OrderDetailsSuccess` branch's data-card section with a type switch:

```dart
} else if (state is OrderDetailsSuccess) {
  final order = state.order;
  return Stack(
    children: [
      Positioned.fill(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(left: 20.0, right: 20.0, top: 10.0, bottom: 180.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رقم الطلب', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.textSecondary)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: state.isReceived ? AppColors.textSecondary : (state.isConfirmed ? AppColors.primary : const Color(0xFF8BC34A)),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(order.status, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
                          ],
                        ),
                      ],
                    ),
                    Text('#${order.orderId}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.primaryDark)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (order.type == OrderType.shipping)
                ..._buildShippingDetails(order.details as ShippingOrderDetails)
              else
                ..._buildShoppingDetails(order.details as ShoppingOrderDetails),
              const SizedBox(height: 14),
              _buildDataCard(
                label: 'سعر التوصيل',
                value: '${order.totalPrice.toStringAsFixed(2)} ج.م',
                icon: Icons.account_balance_wallet_rounded,
                iconColor: const Color(0xFF33691E),
                iconBgColor: const Color(0xFFB9F474),
                isPrice: true,
              ),
            ],
          ),
        ),
      ),
      // ... existing Positioned bottom action area unchanged, but replace
      // order.isConfirmed/order.isReceived with state.isConfirmed/state.isReceived
      // in its onPressed/disabled checks.
    ],
  );
}
```

Add two new private helper methods (below `_buildDataCard`):

```dart
List<Widget> _buildShippingDetails(ShippingOrderDetails d) {
  return [
    _buildDataCard(label: 'اسم المستلم', value: d.receiverName, icon: Icons.person_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
    const SizedBox(height: 14),
    _buildDataCard(label: 'رقم المستلم', value: d.receiverPhone, icon: Icons.phone_enabled_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
    const SizedBox(height: 14),
    _buildDataCard(
      label: d.address != null ? 'العنوان' : 'المسار',
      value: d.address ?? '${d.routeFrom} → ${d.routeTo}',
      icon: Icons.location_on_rounded,
      iconColor: const Color(0xFF1B5E20),
      iconBgColor: const Color(0xFFB5F397),
    ),
    const SizedBox(height: 14),
    _buildDataCard(label: 'نوع الشحنة', value: d.shipmentType, icon: Icons.local_shipping_rounded, iconColor: const Color(0xFF2D4E00), iconBgColor: const Color(0xFFD7E8C3)),
    const SizedBox(height: 14),
    _buildDataCard(label: 'وصف الشحنة', value: d.shipmentDescription, icon: Icons.description_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
    const SizedBox(height: 14),
    _buildDataCard(label: 'سعر التحصيل', value: '${d.collectionPrice.toStringAsFixed(2)} ج.م', icon: Icons.payments_rounded, iconColor: const Color(0xFF33691E), iconBgColor: const Color(0xFFB9F474)),
  ];
}

List<Widget> _buildShoppingDetails(ShoppingOrderDetails d) {
  return [
    _buildDataCard(label: 'اسم المستلم', value: d.receiverName, icon: Icons.person_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
    const SizedBox(height: 14),
    _buildDataCard(label: 'رقم المستلم', value: d.receiverPhone, icon: Icons.phone_enabled_rounded, iconColor: AppColors.textSecondary, iconBgColor: const Color(0xFFE3E2E2)),
    const SizedBox(height: 14),
    _buildDataCard(label: 'العنوان', value: d.address, icon: Icons.location_on_rounded, iconColor: const Color(0xFF1B5E20), iconBgColor: const Color(0xFFB5F397)),
    const SizedBox(height: 14),
    for (final place in d.places)
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(place.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              for (final item in place.items)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${item.name} — ${item.formattedQuantity} ${item.unit}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.textSecondary)),
                ),
            ],
          ),
        ),
      ),
  ];
}
```

Add imports at the top of `order_details_screen.dart`:
```dart
import '../../../customer_history/domain/entities/history_order.dart';
```

In the bottom action area, replace the two `onPressed`/disabled checks that reference `order.isConfirmed`/`order.isReceived` with `state.isConfirmed`/`state.isReceived` (the `Positioned` bottom bar is built inside the same `builder`, so `state` is in scope).

- [ ] **Step 4: Analyze**

Run: `flutter analyze`
Expected: No issues in the three modified files.

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_order_details
git commit -m "feat(order-details): render real شحن/تسوق details from history store"
```

---

### Task 6: Home — delete dead mock layer, read real store, drop "عرض الكل"

**Files:**
- Delete: `lib/features/customer_home/data/models/recent_activity_model.dart`
- Delete: `lib/features/customer_home/data/repositories/home_repository_impl.dart`
- Delete: `lib/features/customer_home/domain/repositories/home_repository.dart`
- Delete: `lib/features/customer_home/domain/usecases/get_recent_activities_usecase.dart`
- Delete: `lib/features/customer_home/domain/entities/recent_activity.dart`
- Modify: `lib/features/customer_home/presentation/cubit/home_state.dart`
- Modify: `lib/features/customer_home/presentation/cubit/home_cubit.dart`
- Modify: `lib/features/customer_home/presentation/views/home_screen.dart`

**Interfaces:**
- Consumes: `OrdersHistoryStore`, `HistoryOrder`, `OrderType` from Tasks 1-2.
- Produces: `HomeCubit.loadRecentActivities()` (synchronous), `HomeLoaded(List<HistoryOrder> activities)`.

- [ ] **Step 1: Delete the five dead mock-layer files**

```bash
git rm lib/features/customer_home/data/models/recent_activity_model.dart \
       lib/features/customer_home/data/repositories/home_repository_impl.dart \
       lib/features/customer_home/domain/repositories/home_repository.dart \
       lib/features/customer_home/domain/usecases/get_recent_activities_usecase.dart \
       lib/features/customer_home/domain/entities/recent_activity.dart
```

- [ ] **Step 2: Rewrite `home_state.dart`**

```dart
import 'package:equatable/equatable.dart';
import '../../../customer_history/domain/entities/history_order.dart';

sealed class HomeState extends Equatable {
  const HomeState();
}

final class HomeInitial extends HomeState {
  const HomeInitial();
  @override
  List<Object?> get props => [];
}

final class HomeLoaded extends HomeState {
  final List<HistoryOrder> activities;

  const HomeLoaded(this.activities);

  @override
  List<Object?> get props => [activities];
}
```

- [ ] **Step 3: Rewrite `home_cubit.dart`**

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../customer_history/data/orders_history_store.dart';
import 'home_state.dart';

@injectable
class HomeCubit extends Cubit<HomeState> {
  final OrdersHistoryStore _store;

  HomeCubit(this._store) : super(const HomeInitial());

  /// Loads the latest 5 orders from the shared history store.
  void loadRecentActivities() {
    emit(HomeLoaded(_store.orders.take(5).toList()));
  }
}
```

- [ ] **Step 4: Update `home_screen.dart`**

Replace the `initState` call:
```dart
context.read<HomeCubit>().fetchRecentActivities();
```
with:
```dart
context.read<HomeCubit>().loadRecentActivities();
```

Replace the `onRefresh` callback:
```dart
onRefresh: () => context.read<HomeCubit>().fetchRecentActivities(),
```
with:
```dart
onRefresh: () async => context.read<HomeCubit>().loadRecentActivities(),
```

Replace the "نشاطك الأخير" header `Row` (drop the `TextButton`):
```dart
const Text(
  'نشاطك الأخير',
  style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
),
```
(remove the surrounding `Row`/`mainAxisAlignment.spaceBetween`/`TextButton` — just the `Text` directly as a child of the outer `Column`).

Replace the `BlocBuilder<HomeCubit, HomeState>` body — drop the `HomeLoading`/`HomeError` branches (no longer reachable, store read is synchronous) and drop the shimmer helper:
```dart
BlocBuilder<HomeCubit, HomeState>(
  builder: (context, state) {
    if (state is! HomeLoaded || state.activities.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 32.0),
          child: Text('لا توجد أنشطة مؤخراً', style: TextStyle(fontFamily: 'Cairo', color: AppColors.textSecondary)),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: state.activities.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildActivityCard(state.activities[index]),
    );
  },
),
```

Delete the `_buildShimmerLoading()` method entirely (no longer called), and delete the now-unused `shimmer` import.

Update `_buildActivityCard` to take `HistoryOrder` instead of `RecentActivity`, and pick an icon by `type`:
```dart
Widget _buildActivityCard(HistoryOrder activity) {
  final isShipping = activity.type == OrderType.shipping;
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFC2C9B4).withAlpha(50), width: 1),
      boxShadow: [BoxShadow(color: Colors.black.withAlpha(5), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(12)),
          child: Icon(isShipping ? Icons.local_shipping_outlined : Icons.storefront_outlined, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${isShipping ? 'طلب شحن' : 'طلب تسوق'} ${activity.orderId}',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(activity.status, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
        Text(activity.date, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.textSecondary)),
      ],
    ),
  );
}
```

Add import: `import '../../../customer_history/domain/entities/history_order.dart';` and remove `import '../../domain/entities/recent_activity.dart';`.

- [ ] **Step 5: Analyze**

Run: `flutter analyze`
Expected: No issues (confirms no other file still references the deleted `RecentActivity`/`HomeRepository`/`GetRecentActivitiesUseCase`/`HomeError`/`HomeLoading`).

- [ ] **Step 6: Commit**

```bash
git add lib/features/customer_home
git commit -m "feat(home): read real recent activity from OrdersHistoryStore, drop mock layer and عرض الكل"
```

---

### Task 7: Ads section — mock cubit + scrollable home UI

**Files:**
- Create: `lib/features/customer_home/presentation/cubit/ads_cubit.dart`
- Modify: `lib/features/customer_home/presentation/views/home_screen.dart`
- Modify: `lib/core/router/app_router.dart`

**Interfaces:**
- Produces: `class Ad { final String imageAsset; }`, `@injectable class AdsCubit extends Cubit<List<Ad>>`.

- [ ] **Step 1: Create `ads_cubit.dart`**

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

class Ad {
  final String imageAsset;
  const Ad({required this.imageAsset});
}

// ponytail: mock reuses existing carousel images as placeholders — swap for
// real imgUrl network images once GET /client/ads exists (see
// docs/recommended-endpoints.md §3).
@injectable
class AdsCubit extends Cubit<List<Ad>> {
  AdsCubit()
      : super(const [
          Ad(imageAsset: 'assets/images/slide_locker.png'),
          Ad(imageAsset: 'assets/images/slide_groceries.png'),
          Ad(imageAsset: 'assets/images/slide_delivery.png'),
        ]);
}
```

- [ ] **Step 2: Wire `AdsCubit` in the route provider**

In `app_router.dart`, change the `/customer/home` route builder from a single `BlocProvider` to a `MultiBlocProvider`:
```dart
GoRoute(
  path: '/customer/home',
  builder: (context, state) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => getIt<HomeCubit>()),
      BlocProvider(create: (context) => getIt<AdsCubit>()),
    ],
    child: const HomeScreen(),
  ),
  routes: const [],
),
```
Add imports: `import 'package:flutter_bloc/flutter_bloc.dart';` (if not already present) and `import '../../features/customer_home/presentation/cubit/ads_cubit.dart';`.

- [ ] **Step 3: Add ads section to `home_screen.dart`**

Insert a new section between `_buildActionCardsSection` and the "نشاطك الأخير" header:
```dart
const SizedBox(height: 28),
const Text(
  'إعلانات',
  style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
),
const SizedBox(height: 8),
_buildAdsSection(),
```

Add the builder method:
```dart
Widget _buildAdsSection() {
  return BlocBuilder<AdsCubit, List<Ad>>(
    builder: (context, ads) {
      if (ads.isEmpty) return const SizedBox.shrink();
      return SizedBox(
        height: 100,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: ads.length,
          separatorBuilder: (context, index) => const SizedBox(width: 12),
          itemBuilder: (context, index) => ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset(ads[index].imageAsset, width: 160, height: 100, fit: BoxFit.cover),
          ),
        ),
      );
    },
  );
}
```

Add import: `import '../cubit/ads_cubit.dart';`.

- [ ] **Step 4: Analyze**

Run: `flutter analyze`
Expected: No issues.

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_home lib/core/router/app_router.dart
git commit -m "feat(home): add mock scrollable ads section"
```

---

### Task 8: Regenerate DI config, run full suite, update docs

**Files:**
- Modify: `lib/core/di/injection.config.dart` (generated)
- Modify: `docs/recommended-endpoints.md`

- [ ] **Step 1: Regenerate injection config**

Run: `flutter pub run build_runner build --delete-conflicting-outputs`
Expected: Completes with `HomeCubit(OrdersHistoryStore)`, `AdsCubit()`, `OrderDetailsCubit(OrdersHistoryStore)`, `ShippingCubit(OrdersHistoryStore)` all registered.

- [ ] **Step 2: Append ads gap + detail-shape notes to `docs/recommended-endpoints.md`**

Add after the existing §2.3 section:
```markdown
---

## 3. الإعلانات (Ads)

### 3.1 `GET /client/ads` (or relax role on `GET /admin/ads`)

**Currently:** `GET /admin/ads` exists and works (`src/modules/admin/controllers/ads.controller.ts`), but is behind the ADMIN-only admin router — the client app (`USER` role) gets a 403 calling it. Same gap shape as §1.1/§2.1 pricing.

**Recommended:** either a new `GET /client/ads` route reusing `service.listAds()`, or relax the role guard on the existing `/admin/ads` GET (write routes — `POST`/`DELETE` — should stay ADMIN-only).

```json
// response — same shape service.listAds() already returns
{
  "success": true,
  "message": "List ads",
  "data": [
    { "id": 1, "imgUrl": "https://.../ad1.png", "isActive": true }
  ]
}
```

Until this exists, the client app's `AdsCubit` returns a hardcoded list of 3 local asset images (see `ponytail:` comment in `ads_cubit.dart`).

## 4. Order detail shape (شحن + تسوق)

Once `GET /client/orders/:id` (or `GET /client/orders` returning full rows) is implemented, each order's response should carry the same per-type detail fields the client now stores locally in `HistoryOrder.details`:

- **SHIPPING:** `receiverName`, `receiverPhone`, `address` (internal) or `routeFrom`/`routeTo` (external), `shipmentType`, `shipmentDescription`, `collectionPrice` — matches the `orders` schema gap already flagged in §1.2.
- **SHOPPING:** `receiverName`, `receiverPhone`, `address`, `places[]` with nested `items[]` — matches the §2.2 response shape already documented.

This lets `OrderDetailsCubit.loadOrderDetails(id)` swap its `OrdersHistoryStore` lookup for a real network call with no screen changes — same pattern as §2.3's `HistoryCubit` swap.
```

- [ ] **Step 3: Run full test suite**

Run: `flutter test`
Expected: All tests PASS (0 failures).

- [ ] **Step 4: Run analyzer**

Run: `flutter analyze`
Expected: No issues found.

- [ ] **Step 5: Commit**

```bash
git add lib/core/di/injection.config.dart docs/recommended-endpoints.md
git commit -m "chore: regenerate DI config, document ads gap and order-detail shape"
```

---

## Self-Review Notes

- **Spec coverage:** All 6 spec sections (§1-§6) map to Tasks 1-8. §6 (docs) covered in Task 8.
- **Type consistency:** `HistoryOrder.details` typed `Object`, cast at each read site (`order_details_screen.dart`, `shop_cubit.dart` construction) — consistent with how `ShopPlace`/`ShopItem` are already passed around untyped-container style elsewhere in this codebase.
- **DI lifecycle:** `ShippingCubit` stays `@injectable` (no cross-route state to preserve, unlike `ShopCubit`'s cart) — confirmed against the existing pattern comment in the spec.
- **Test coverage:** Task 3 and 4 update existing cubit tests for the new required params; Task 5-7 are UI/wiring changes without dedicated new test files (matches this repo's existing pattern of widget-testing only cart/shipping-form screens, not the simpler home/order-details screens).
