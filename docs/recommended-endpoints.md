# Recommended Backend Endpoints — Client App

Handoff doc for the backend dev: request/response JSON shapes the client app (`Tawseel-Management-System`) needs, matched against what's already scaffolded in `Tawseel-Backend` today. Grows one section per client feature as it's built — currently just شحن (Shipping).

All endpoints below already exist as **stub routes** in `src/modules/client/routes.ts` / `controller.ts` — they currently just `sendSuccess(res, null, '...')`. This doc describes what to fill in, not new routes to create. Auth: `Authorization: Bearer <token>` (role `USER`), same envelope as the rest of the API (`{success, message, data}` / `{success, error, message}`).

---

## 1. شحن (Shipping)

### 1.1 `GET /client/pricing` — route pricing lookup

**Currently:** stub, returns `data: null`.

**Recommended:** same shape as the existing admin `GET /admin/pricing`, just without requiring ADMIN role (client app needs read-only access to populate the route dropdown and auto-fill سعر التوصيل — it currently can't call the admin-only pricing endpoints with a `USER` token).

```json
// response
{
  "success": true,
  "message": "Get pricing",
  "data": {
    "internal": [
      { "id": 1, "deliveryCost": "15.00" }
    ],
    "external": [
      { "id": 1, "from": "بيلا", "to": "الجرايدة", "deliveryCost": "25.00" }
    ]
  }
}
```

Until this returns real data, the client app hardcodes a single mock route (`بيلا → الجرايدة`, 25 ج.م) matching the one example already seeded via `POST /admin/pricing/ship/external` in the Postman collection. Swapping the mock for this endpoint later is a one-line change in `ShippingRepositoryImpl` (see `Tawseel-Backend` pattern already used by the Admin panel's `ServicePricingCubit`).

### 1.2 `POST /client/orders/shipping` — create a shipping order

**Currently:** stub, ignores the request body entirely, returns `data: null`.

**⚠ Schema gap:** the `orders` table (`src/db/schema/orders.ts`) as it stands today has **no columns** for recipient name, collection price, shipment type, or shipment description — only `deliveryAddress`, `receiverPhone`, `zone`, `DeliveryCost`, `notes`. A migration is needed to add:
- `receiverName` (varchar, required)
- `collectionPrice` (decimal, required, `0` allowed — customer already paid electronically)
- `shipmentType` (varchar or enum: `طرد` | `كيس` | `شوال`, required)
- `shipmentDescription` (text, optional — free-text detail, distinct from `notes`)

**Request — شحن داخل مدينة بيلا (internal):**
```json
{
  "zone": "INTERNAL",
  "receiverName": "أحمد محمد",
  "receiverPhone": "01029872400",
  "deliveryAddress": "شارع الجمهورية، بيلا",
  "shipmentType": "طرد",
  "shipmentDescription": "أدوات منزلية",
  "collectionPrice": "150.00",
  "deliveryCost": "15.00"
}
```

**Request — شحن إلى القرى المجاورة (external, route-based):**
```json
{
  "zone": "EXTERNAL",
  "receiverName": "أحمد محمد",
  "receiverPhone": "01029872400",
  "routeFrom": "بيلا",
  "routeTo": "الجرايدة",
  "shipmentType": "طرد",
  "shipmentDescription": "أدوات منزلية",
  "collectionPrice": "0.00",
  "deliveryCost": "25.00"
}
```
Note: `deliveryCost` here is the value looked up from §1.1 for the chosen route — client sends it back so the backend can validate it against the current price table rather than trusting client-computed values blindly (backend should re-derive/verify `deliveryCost` server-side from `routeFrom`/`routeTo`, not just persist whatever the client sent).

**Response (both variants) — mirrors the `orders` row plus the new columns above:**
```json
{
  "success": true,
  "message": "Place shipping order",
  "data": {
    "id": 42,
    "orderId": "ORD-000042",
    "userId": 7,
    "captainId": null,
    "type": "SHIPPING",
    "status": "PENDING",
    "zone": "EXTERNAL",
    "receiverName": "أحمد محمد",
    "receiverPhone": "01029872400",
    "deliveryAddress": null,
    "routeFrom": "بيلا",
    "routeTo": "الجرايدة",
    "shipmentType": "طرد",
    "shipmentDescription": "أدوات منزلية",
    "collectionPrice": "0.00",
    "deliveryCost": "25.00",
    "notes": null,
    "createdAt": "2026-07-23T18:00:00.000Z",
    "updatedAt": "2026-07-23T18:00:00.000Z"
  }
}
```

**Errors** (standard envelope, `sendError(res, message, code, status)`):
| Case | Status | code |
|---|---|---|
| Missing required field | 400 | `VALIDATION_ERROR` |
| Invalid `routeFrom`/`routeTo` pair (no matching price entry) | 400 | `VALIDATION_ERROR` |
| Not authenticated | 401 | `UNAUTHORIZED` |

Until this is implemented, the client app's `ShippingCubit.submitShippingRequest()` stays a local mock (`Future.delayed` + fixed success) — no network call is made for order submission yet, only for §1.1 pricing (which itself is still mocked until that endpoint returns real data).

---

## 2. تسوق (Shop / multi-place cart)

### 2.1 `GET /client/pricing` — shop delivery tiers

**Currently:** stub, returns `data: null` (same route as §1.1 — one endpoint, both `internal`/`external`/`shop` sections).

**Recommended addition to the same response**, mirroring admin `GET /admin/pricing`'s `shop` section:
```json
{
  "success": true,
  "message": "Get pricing",
  "data": {
    "internal": [ { "id": 1, "deliveryCost": "15.00" } ],
    "external": [ { "id": 1, "from": "بيلا", "to": "الجرايدة", "deliveryCost": "25.00" } ],
    "shop": [
      { "id": 1, "shopCount": 5, "deliveryCost": "100.00" },
      { "id": 2, "shopCount": 6, "deliveryCost": "100.00" }
    ]
  }
}
```
**Gap:** only `shopCount` 5 and 6 are seeded today (via `POST /admin/pricing/shop` in the Postman collection). Real customers will often pick 1-4 places — needs tiers for the full 1-6+ range. Until seeded, the client app hardcodes `1-4 places → 50.00 ج.م` (placeholder guess, **please replace with real pricing**), `5-6 places → 100.00 ج.م` (matches the real seed data).

### 2.2 `POST /client/orders/shopping` — create a shop order

**Currently:** stub, ignores the request body, returns `data: null`.

**Schema fit:** unlike شحن, the existing `shop_locations` (place) → `shopping_items` (item + quantity) tables already match this feature's shape well — no migration needed for the cart structure itself. The gap is the same one as شحن: `orders` has only one recipient (name is not even a column — see §1.2's `receiverName` gap) for the whole order, which this app now deliberately targets (one recipient per cart, not per place — see the design spec's Decision #1) rather than requesting a bigger schema change.

**⚠ Second schema gap (found after initial handoff):** `shopping_items.quantity` is `int NOT NULL DEFAULT 1` — no support for weight/volume-based items (e.g. `0.5 كيلو` لحمة). The client now sends a `unit` per item (`قطعة`/`كيلو`/`جرام`/`لتر`/`علبة`) and a decimal `quantity` when the unit isn't `قطعة`/`علبة`. Needs a migration: `quantity` → `decimal(10,3)` (or similar), plus a new `unit` varchar column on `shopping_items`.

**Request:**
```json
{
  "receiverName": "أحمد محمد",
  "receiverPhone": "01029872400",
  "deliveryAddress": "شارع الجمهورية، بيلا",
  "deliveryCost": "100.00",
  "places": [
    {
      "name": "سوبرماركت",
      "items": [
        { "itemName": "أرز", "quantity": 2, "unit": "قطعة" },
        { "itemName": "لحمة مفرومة", "quantity": 0.5, "unit": "كيلو" }
      ]
    },
    {
      "name": "صيدلية",
      "items": [
        { "itemName": "باراسيتامول", "quantity": 1, "unit": "علبة" }
      ]
    }
  ]
}
```
`deliveryCost` is looked up client-side from §2.1's tier table by `places.length` — same validation note as شحن: backend should re-derive/verify this server-side from the place count, not trust the client-sent value blindly.

**Response** — order row plus nested locations/items (mirrors `shop_locations`/`shopping_items`):
```json
{
  "success": true,
  "message": "Place shopping order",
  "data": {
    "id": 43,
    "orderId": "ORD-000043",
    "userId": 7,
    "captainId": null,
    "type": "SHOPPING",
    "status": "PENDING",
    "receiverName": "أحمد محمد",
    "receiverPhone": "01029872400",
    "deliveryAddress": "شارع الجمهورية، بيلا",
    "deliveryCost": "100.00",
    "places": [
      {
        "id": 1,
        "name": "سوبرماركت",
        "locationIndex": 0,
        "status": "PENDING",
        "items": [
          { "id": 1, "itemName": "أرز", "quantity": 2 },
          { "id": 2, "itemName": "زيت", "quantity": 1 }
        ]
      },
      {
        "id": 2,
        "name": "صيدلية",
        "locationIndex": 1,
        "status": "PENDING",
        "items": [ { "id": 3, "itemName": "باراسيتامول", "quantity": 1 } ]
      }
    ],
    "createdAt": "2026-07-23T18:00:00.000Z",
    "updatedAt": "2026-07-23T18:00:00.000Z"
  }
}
```

**Errors:** same pattern as §1.2 (`VALIDATION_ERROR` 400 for missing fields or an empty `places` array, `UNAUTHORIZED` 401).

Until implemented, `ShopCubit.submitOrder()` stays a local mock, same as `ShippingCubit.submitShippingRequest()`.

### 2.3 Order lifecycle + history — `GET /client/orders`

**Currently:** stub, returns `data: null`.

**Client-side behavior this endpoint needs to match** (already built and working against a local mock, see `OrdersHistoryStore`): on successful order submission (§2.2, and the equivalent شحن endpoint in §1.2), the app immediately shows the new order in the history list with status **"قيد الانتظار"** (mirrors the `orders.status` enum's existing `PENDING` default — no new status value needed) and **empties the cart** so the next تسوق session starts fresh. This already matches `orders.status` default (`PENDING`), so no schema change needed here — just fill in the route:

```json
// response
{
  "success": true,
  "message": "List my orders",
  "data": [
    { "orderId": "ORD-000043", "type": "SHOPPING", "status": "PENDING", "deliveryCost": "50.00", "createdAt": "2026-07-23T18:00:00.000Z" },
    { "orderId": "ORD-000042", "type": "SHIPPING", "status": "COMPLETED", "deliveryCost": "25.00", "createdAt": "2026-07-22T10:00:00.000Z" }
  ]
}
```
Once real, `HistoryCubit.loadHistory()` swaps `OrdersHistoryStore` for a call to this endpoint — same `Result<List<HistoryOrder>>` shape it already returns, no UI changes needed.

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
