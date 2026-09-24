# History / Home Activity / Ads — Design

## Context

`OrdersHistoryStore` (added last session) is the shared in-memory order history. Today: only `ShopCubit.submitOrder()` writes to it; it's seeded with 4 fake entries; entries carry only `totalPrice`, no per-order detail; `HomeCubit` still runs its own disconnected mock recent-activity pipeline; home has no ads section; `OrderDetailsCubit` renders one hardcoded unrelated mock regardless of which order was tapped.

## 1. `HistoryOrder` model — add type + real details

```dart
enum OrderType { shipping, shopping }

class HistoryOrder extends Equatable {
  final String orderId;
  final OrderType type;
  final String status;
  final String date;
  final double totalPrice;
  final bool isActive;
  final Object details; // ShippingOrderDetails | ShoppingOrderDetails
}

class ShippingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String? address;       // internal
  final String? routeFrom;     // external
  final String? routeTo;       // external
  final String shipmentType;
  final String shipmentDescription;
  final double collectionPrice;
}

class ShoppingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String address;
  final List<ShopPlace> places; // reuse existing ShopPlace/ShopItem
}
```

`OrdersHistoryStore.addOrder()` becomes:
```dart
String addOrder({required OrderType type, required double totalPrice, required Object details})
```
Removes the 4 hardcoded seed rows — store starts empty (`_orders = []`), only real submissions populate it.

## 2. شحن → history wiring

`ShippingCubit.submitShippingRequest()` gains params for the fields `ShippingRequestScreen` already collects (name, phone, address/route, shipmentType, description, collectionPrice, deliveryCost) and calls `OrdersHistoryStore.addOrder(type: OrderType.shipping, ...)`, mirroring `ShopCubit.submitOrder()`. `ShippingCubit` needs `@lazySingleton` (was `@injectable`) since it now depends on the shared store the same way `ShopCubit` does — no functional need for per-route-push freshness here, but consistency avoids surprise; actually: no cart-like state to preserve, so `@injectable` is fine to keep — only the store dependency is injected, not mutated cross-route state. **Keep `@injectable`.**

Nav already goes to `/customer/history` on success in both `ShopCartScreen` and `ShippingRequestScreen` — no router changes needed.

## 3. Order details screen — real data per order

`OrderDetailsCubit.loadOrderDetails(id)` looks up `OrdersHistoryStore.orders.firstWhere((o) => o.orderId == id)` instead of building a hardcoded mock. `order_details_screen.dart` branches on `order.type` to render either a شحن detail layout (recipient/phone/address-or-route/shipment type/description/collection price) or a تسوق detail layout (recipient/phone/address + place/item list, reusing the same row style as `ShopCartScreen`'s read-only view). Existing "confirm"/"receive" mock actions on `OrderDetailsCubit` stay as-is (out of scope — not mentioned in the ask).

## 4. Home recent activity — real data, no dead mock layer

Delete: `customer_home/data/models/recent_activity_model.dart`, `customer_home/data/repositories/home_repository_impl.dart`, `customer_home/domain/repositories/home_repository.dart`, `customer_home/domain/usecases/get_recent_activities_usecase.dart`, `customer_home/domain/entities/recent_activity.dart`.

`HomeCubit` becomes:
```dart
@injectable
class HomeCubit extends Cubit<HomeState> {
  final OrdersHistoryStore _store;
  HomeCubit(this._store) : super(const HomeInitial());

  void loadRecentActivities() {
    emit(HomeLoaded(_store.orders.take(5).toList()));
  }
}
```
`HomeState.HomeLoaded` now carries `List<HistoryOrder>` instead of `List<RecentActivity>`. `home_screen.dart`'s `_buildActivityCard` reads `HistoryOrder` fields directly (`orderId`, `status`, `date`, `type` for icon choice — shipping truck vs shopping cart icon). Remove the "عرض الكل" `TextButton` entirely (row becomes just the title). Since this is synchronous in-memory reads, no loading/error states are reachable in practice, but the sealed `HomeState` shape is kept as-is (matches existing pattern, avoids a wider refactor for no behavior change).

## 5. Ads section — mock + scrollable, doc gap

New `customer_home/presentation/cubit/ads_cubit.dart`:
```dart
class Ad {
  final String imageAsset; // mock uses local assets, matches admin's imgUrl shape
  const Ad({required this.imageAsset});
}

@injectable
class AdsCubit extends Cubit<List<Ad>> {
  AdsCubit() : super(const [
    Ad(imageAsset: 'assets/images/slide_locker.png'),
    Ad(imageAsset: 'assets/images/slide_groceries.png'),
    Ad(imageAsset: 'assets/images/slide_delivery.png'),
  ]);
}
```
`ponytail:` comment: mock reuses existing carousel images as placeholders — replace with real `imgUrl` network images once `GET /client/ads` (or role-relaxed `/admin/ads`) exists.

New section in `home_screen.dart` between action cards and "نشاطك الأخير": title "إعلانات" + horizontally scrollable `ListView.builder(scrollDirection: Axis.horizontal, ...)` of fixed-size ad cards (rounded image, ~160x100).

## 6. `docs/recommended-endpoints.md` additions

- New §3 "الإعلانات (Ads)": `GET /admin/ads` exists but is ADMIN-role-gated; client (`USER` role) needs a read path — either a new `GET /client/ads` or relaxing role on the existing list route (same pattern as §1.1/§2.1 pricing gap). Response shape already matches `imgUrl`/`isActive` from `ads.controller.ts`.
- Extend §1.2 and §2.2 response shape notes: once `GET /client/orders/:id` exists, it should return the same per-type detail shape now stored client-side in `HistoryOrder.details` (shipping fields vs places/items) so `OrderDetailsCubit` swaps the store lookup for a real call with no UI change — same pattern already used for §2.3.

## Out of scope
- Real ads network image loading / caching — mock uses local assets only.
- `OrderDetailsCubit`'s confirm/receive mock actions — untouched.
- Backend implementation — this is client-only + a docs update.
