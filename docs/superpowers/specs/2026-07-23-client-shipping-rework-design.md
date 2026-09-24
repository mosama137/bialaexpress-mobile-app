# Client Shipping (شحن) Rework — Design Spec

Date: 2026-07-23
Scope: **Client (Customer) شحن flow only.** Sub-project 2 of 3 client-side revamp (login/register done; تسوق/كشك cart rework is sub-project 3, separate spec).

## Context

Current screens (`customer_shipping/`) are close in shape to the target but missing fields and structurally wrong for the "outside" case:
- `ShippingTypeSelectionScreen` — داخلي/خارجي card picker, close to right, subtitle copy needs updating to match branding (`شحن داخل مدينة بيلا` / `شحن إلى القرى المجاورة`).
- `ShippingRequestScreen` — has اسم (name), الرقم (phone), وصف المنتج (mislabeled — should split into two fields), السعر (single price field). **Missing entirely:** العنوان, سعر التحصيل. The "outside" case currently reveals a free-text `تفاصيل إضافية للأوردر` field — this must be replaced by a route (from→to) dropdown per the PDF spec.
- `ShippingCubit`/`ShippingState` — fully mocked (`Future.delayed` + fixed success), stays that way (see below).

No backend order-creation endpoint is wired yet — confirmed against `Tawseel-Backend/src/modules/client/controller.ts`: `/client/orders/shipping` and `/client/pricing` exist as **stub routes** returning `data: null`. Full recommended request/response JSON for both already written to `docs/recommended-endpoints.md` §1 — this spec's job is to make the client UI/state match that contract shape locally (mocked), not to call it.

## Decisions (confirmed with user)

- **نوع الشحنة** dropdown: reuse the exact 3 existing options — `طرد` / `كيس` / `شوال`. Field renamed from `وصف المنتج`. A new separate `وصف الشحنة` free-text field is added next to it (currently doesn't exist).
- **سعر التوصيل for the outside/route case**: auto-filled and **read-only** once a route is picked, from a hardcoded mock route→price table (not manual entry). For the inside-city case it stays manual entry, same as today.
- **Route list**: one entry only for now — `بيلا → الجرايدة`, 25 ج.م (the one real example already seeded via `POST /admin/pricing/ship/external` in the Postman collection). Not inventing extra village names.
- **العنوان**: only exists on the داخل مدينة بيلا (inside) form, free text. The خارج/القرى المجاورة (outside) form has no separate address field — the route dropdown *is* the address, per the PDF ("العنوان (dropdown من إلي)").

## Field list (final)

**شحن داخل مدينة بيلا** (`isOutside: false`):
1. اسم المستلم — text, required
2. رقم المستلم — text, phone keyboard, required
3. العنوان — text, required
4. نوع الشحنة — dropdown (طرد/كيس/شوال), required
5. وصف الشحنة — text, required
6. سعر التحصيل — number, required, `0` allowed (electronic payment)
7. سعر التوصيل — number, required, manual entry

**شحن إلى القرى المجاورة** (`isOutside: true`):
1. اسم المستلم — text, required
2. رقم المستلم — text, phone keyboard, required
3. المسار (from→to) — dropdown, single combined selection (e.g. `بيلا → الجرايدة`), required
4. نوع الشحنة — dropdown (طرد/كيس/شوال), required
5. وصف الشحنة — text, required
6. سعر التحصيل — number, required, `0` allowed
7. سعر التوصيل — **read-only**, auto-filled from the route table on step 3's selection

## Architecture

No new feature-level layers needed — `customer_shipping/` already has `presentation/cubit` (no `data`/`domain` yet, matching its current fully-mocked nature; not introducing Clean Architecture layers for a still-fully-mocked flow would be over-engineering per this app's own "reuse before writing" convention — the moment `submitShippingRequest` calls a real endpoint, that's when `data`/`domain` folders get added, same shape as `features/auth`).

Changes confined to:
```
features/customer_shipping/
  presentation/
    cubit/shipping_state.dart   — extended fields
    cubit/shipping_cubit.dart   — extended fields, mock route table
    views/shipping_type_selection_screen.dart  — copy update only
    views/shipping_request_screen.dart          — field rework
```

### `ShippingState` (extended, still one Cubit per screen per rulebook §4)

Keep the existing `isOutside`-keyed sealed states (`ShippingInitial`/`ShippingLoading`/`ShippingSuccess`/`ShippingError`) — they already carry no form data (the widget owns `TextEditingController`s, same pattern as the rewritten login screen). Only addition: a `mockRoutes` list exposed as a cubit-level constant (not state — it never changes) for the dropdown to read, and a `routePrice(from, to)` lookup method on the cubit.

### Route mock table (in `ShippingCubit`)

```dart
static const List<ShippingRoute> mockRoutes = [
  ShippingRoute(from: 'بيلا', to: 'الجرايدة', deliveryCost: 25.00),
];
```
`ShippingRoute` — small plain Dart class (`from`, `to`, `deliveryCost`), lives in `shipping_cubit.dart` (no separate file — three fields, not worth a `domain/entities` split at this scale).

### Form validation (`ShippingRequestScreen`, mirrors existing pattern)

`_isFormValid` extended: inside-city requires name/phone/address/type/description/collectionPrice/deliveryPrice all non-empty + both prices parse as numbers; outside requires name/phone/selected-route/type/description/collectionPrice (deliveryPrice comes from the route, always valid once a route is picked).

### JSON shape produced (documentation only — logged/asserted in the widget test, not sent anywhere)

Matches `docs/recommended-endpoints.md` §1.2 request bodies exactly (`zone`, `receiverName`, `receiverPhone`, `deliveryAddress` or `routeFrom`/`routeTo`, `shipmentType`, `shipmentDescription`, `collectionPrice`, `deliveryCost`). No `ShippingRequestModel.toJson()` class is introduced in this sub-project since nothing consumes it yet (`submitShippingRequest()` stays a bare `Future.delayed`) — adding a JSON serializer with no caller would be dead code. The doc alone is the contract; wiring real serialization happens when `/client/orders/shipping` stops being a stub.

## Non-goals

- No real network call for pricing or order submission (both still stubbed backend-side).
- No additional routes beyond `بيلا → الجرايدة`.
- No `data`/`domain` folders for this feature yet (see Architecture above).

## Testing

Existing `test/shipping_test.dart` breaks (asserts on `تفاصيل إضافية للأوردر` which is being removed) — rewritten to assert on the new fields instead: inside-city shows العنوان + سعر التحصيل + سعر التوصيل (editable); outside shows the route dropdown + read-only auto-filled سعر التوصيل after a route is picked. Cubit-level test for `routePrice()` lookup (found route → correct price; unknown route → null/error, though with only one route this mainly guards against a copy-paste bug later).
