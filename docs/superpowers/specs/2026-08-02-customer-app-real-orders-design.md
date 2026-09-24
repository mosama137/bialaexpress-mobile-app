# Customer app: wire orders/history/cancel/ads/pricing to real backend

Replaces mock data in `ShopCubit`, `ShippingCubit`, `AdsCubit`, `HistoryCubit`, `HomeCubit`, `OrderDetailsCubit` with real calls against the live backend (`https://tawseel-backend.vercel.app/api/v1`), using the endpoints confirmed in `Tawseel Copy 2.postman_collection.json` (`Client` folder) — supersedes the stale `docs/recommended-endpoints.md` draft, which assumed different routes (`/client/orders/shipping` etc.) than what's actually implemented (`POST /order/client` with an `orderType`/`ShippingType` discriminator).

## Confirmed real API shapes

**`POST /order/client`** (shop, ship-internal, ship-external all use this one route):
- Shop request body (all fields required unless noted): `orderType: "SHOPPING"`, `deliveryCost`, `address`, `receiverPhone`, `receiverName`, `notes` (optional), `shops: [{ shopName, shopAddress (optional, not collected by current UI — omitted), items: [{ itemName, quantity, unit }] }]`.
- Shipping request body: `orderType: "SHIPPING"`, `ShippingType: "INTERNAL"|"EXTERNAL"` (capital S), `ShipmentType` (capital S, one of `كيس`/`طرد`/`شوال`), `deliveryCost`, `address` (internal) or `from`/`to` (external), `receiverPhone`, `receiverName`, `senderPhone`, `senderName`, `notes` (optional).
- **Correction from initial proposal:** `collectionPrice` and `shipmentDescription` are NOT part of the real request — those were only in the stale `recommended-endpoints.md` draft. `senderName`/`senderPhone` ARE required by the real endpoint but neither screen has input fields for them today — the plan adds them. `notes` is real too but neither screen has a field for it either — the shipping screen's existing "وصف الشحنة" (shipment description) field doubles as the `notes` value sent to the backend (no separate field added, since the backend has nowhere to store a distinct description); the shop screen gets one new optional "ملاحظات" field.
- Response: `{ orderId: number, type: "SHOPPING"|"SHIPPING", shoppingOrderId|shippingOrderId: number }` — **no cost, status, or echoed detail fields.**

**`GET /order/client?page&limit`**:
```json
{
  "success": true,
  "data": {
    "orders": [
      {
        "id": 270003, "formattedOrderId": "#SHP-202608022874",
        "userId": 30002, "captainId": null,
        "type": "SHIPPING", "status": "PENDING",
        "DeliveryCost": "35.00",
        "address": null, "from": "بيلا", "to": "الجرايدة",
        "receiverPhone": "01029872506", "receiverName": "محمد اسامه",
        "notes": "...", "createdAt": "...", "updatedAt": "..."
      }
    ],
    "pagination": { "total": 5, "page": 1, "limit": 10, "totalPages": 1 }
  }
}
```
Flat only — **no `shops[]`/`items[]`, no `shipmentType`/`shipmentDescription`/`collectionPrice`/`senderName`/`senderPhone`.** `address` is set for internal shipping/shopping orders, `from`/`to` for external shipping. Known `status` values so far: `PENDING`, `CANCELLED` — treat the mapping as open-ended (see below).

**`PATCH /order/client/cancel`** — body `{ "orderId": "<id>" }`, response `{ orderId, status: "CANCELLED" }`.

**`GET /client/ads`** — `{ data: [{ id, imgUrl, isActive, createdAt, updatedAt }] }`, populated today.

**`GET /client/pricing`** — `{ data: { shopping: [], internal: [], external: [] } }` — **empty in production right now**, despite admin having seeded `shopCount 5/6 → 100.00` data separately. Treated as a real, currently-blocking backend gap (see Known limitations).

## Architecture

Reuse `customer_history/data` + `customer_history/domain` as the shared home for order networking — it's already the cross-feature dependency (`ShopCubit`, `ShippingCubit`, `HistoryCubit`, `HomeCubit`, `OrderDetailsCubit` all import from it today). No new top-level feature module.

**Correction from initial proposal:** this app does *not* use the admin panel's `dartz`/`Either<Failure,T>` convention — `dartz` isn't even a dependency here. It already has its own `Result<T>` sealed class (`core/network/result.dart` — `Success<T>`/`Failure<T>`), used today by the `auth` feature with a `Cubit → UseCase → Repository → DataSource` layering (datasource returns a model with `.toEntity()`, repository catches `DioException` and maps it to an Arabic message, returns `Result<T>`, cubit pattern-matches with `switch`). All new code below follows that exact existing pattern, not the admin panel's.

New files:
- `customer_history/data/datasources/order_remote_datasource.dart` — raw `Dio` via `ApiClient`: `createOrder(Map body)`, `listOrders({page, limit})`, `cancelOrder(int orderId)`.
- `customer_history/data/repositories/order_repository_impl.dart` implementing `customer_history/domain/repositories/order_repository.dart` — catches `DioException`, returns `Result<T>`.
- `customer_history/domain/usecases/` — `create_order_usecase.dart`, `list_orders_usecase.dart`, `cancel_order_usecase.dart` (thin `call()` wrappers, matches `LoginUseCase`).
- `customer_history/domain/entities/remote_order_summary.dart` — mirrors the flat `GET /order/client` row exactly.
- `customer_home/data/datasources/ads_remote_datasource.dart` + `data/repositories/ads_repository_impl.dart` + `domain/repositories/ads_repository.dart` + `domain/usecases/get_ads_usecase.dart` — `GET /client/ads`.
- New `customer_pricing/` feature (data/domain layers, same shape) — `GET /client/pricing`, shared by `ShopCubit`'s and `ShippingCubit`'s screens via a new `PricingCubit`.

`HistoryOrder` (`orderId, type, status, date, totalPrice, isActive, details`) stays the UI view-model, but `details` becomes **nullable**:
- Populated when the order was created this session — `OrdersHistoryStore` is kept, but repurposed as a **session-local rich-detail cache only** (no longer the list source of truth), keyed by the real integer `orderId` the backend returns.
- `null` when the order came from `RemoteOrderSummary` (an older order with no nested detail available). `OrderDetailsScreen` renders a flatter summary (status/cost/receiver/address-or-route/notes) plus a "تفاصيل إضافية غير متاحة" note when `details == null`.

## Per-feature behavior

**Ads:** `AdsCubit` fetches `GET /client/ads` on init, renders `imgUrl` as a network image (was: 3 local asset paths). Simplest piece, built first.

**Pricing:** New `PricingCubit` fetches `GET /client/pricing` on init for both the shop and shipping screens. Trusts the API fully — if a section is empty, the relevant cost/tier UI shows an explicit "الأسعار غير متاحة حاليًا" state and **disables order submission** for that flow, rather than silently falling back to the current hardcoded mock tables (`ShopCubit.mockPricingTiers`, `ShippingCubit.mockRoutes` — both deleted). In production today, this means shop/shipping submission stays blocked until the backend seeds `GET /client/pricing`.

**Order creation (shop / ship-internal / ship-external):** All three call `OrderRepository.createOrder(body)`. On success (response has no cost/status), the cubit builds the `HistoryOrder` itself from the cart/form data + the `deliveryCost` it already computed from `PricingCubit`, status hardcoded `"PENDING"`, and pushes it into `OrdersHistoryStore` keyed by the real `orderId`. Preserves today's "instant history entry + empty cart" UX.

**History + cancel:** `HistoryCubit.loadHistory()` calls `OrderRepository.listOrders(page: 1, limit: 20)` — first page only, no infinite-scroll UI this pass. Each `RemoteOrderSummary` maps to a `HistoryOrder`, checking `OrdersHistoryStore`'s cache by id first for rich detail. `HomeCubit`'s "recent activity" (top 5) uses the same mapped list. Cancel button shows only when `status == 'PENDING'`; confirmed via the existing `showConfirmationDialog` shared widget, then `OrderRepository.cancelOrder(id)` → on success, flips that order's status to `CANCELLED` in the in-memory list and drops it from `OrdersHistoryStore`'s cache if present.

**Status mapping:** open-ended — known values (`PENDING`, `CANCELLED`) map to existing Arabic labels/`isActive`; any unrecognized status displays the raw backend string rather than guessing or crashing.

**Order details:** `OrderDetailsCubit.loadOrderDetails(id)` checks `OrdersHistoryStore` first (full detail, this-session orders); falls back to the flat `RemoteOrderSummary` already loaded by `HistoryCubit`/`HomeCubit` (passed via route `extra`, since no `GET /order/client/:id` endpoint exists) when not cached.

## Error handling

Every repository call returns `Result<T>` (`Success<T>`/`Failure<T>` from `core/network/result.dart`). Cubits `switch` on the result (matches `AuthCubit._handleResult`) and emit an explicit `*Error(message)` state (matches the existing `OrderDetailsError` pattern), shown via snackbar or inline text. No silent fallback to mock data anywhere, except the one explicit empty-pricing state described above.

## Known limitations / backend gaps (surfaced, not hidden)

- `GET /client/pricing` returns empty sections in production — blocks real order submission until backend seeds it. Not something the client app should mask with stale mock numbers.
- `GET /order/client` never returns nested shop/item lines, shipment type/description, collection price, or sender name/phone — order details for orders from a previous session/app-restart can only show the flat summary. A future `GET /order/client/:id` with full nested detail would remove this limitation.
- `orders.status` enum isn't fully known (only `PENDING`/`CANCELLED` observed) — mapping is intentionally open-ended.

## Explicitly out of scope

- Pagination UI / infinite scroll for history (loads page 1 only).
- Polling or realtime order-status updates (manual pull-to-refresh only, if that pattern already exists elsewhere in the app).
- Automated tests (skipped per explicit instruction).
