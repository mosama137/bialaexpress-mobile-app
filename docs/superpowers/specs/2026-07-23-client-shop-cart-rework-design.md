# Client Shop/Cart (تسوق) Rework — Design Spec

Date: 2026-07-23
Scope: **Client (Customer) تسوق flow only** (renamed from the current "كشك"/kiosk single-store list). Sub-project 3 of 3 client-side revamp (login/register and شحن both done). Also includes the leftover home-screen card copy fix (شحن subtitle + كشك→تسوق rename) noticed after the شحن sub-project shipped.

## Context

Current `customer_kiosk/` feature is a single-store, no-quantity, no-cart shopping list (`KioskScreen`/`KioskCubit`/`KioskState`) — far short of the PDF's multi-place cart. Given this is a near-total rewrite (new screens, new state shape, quantity field that doesn't exist today), the feature is renamed `customer_kiosk` → `customer_shop` (`KioskCubit`→`ShopCubit` etc.) rather than kept under a name that no longer matches the UI. Route `/customer/kiosk` → `/customer/shop`.

Checked against the real backend (`Tawseel-Backend/src/db/schema/shopping.ts`, `src/modules/admin/controllers/pricing.controller.ts`, `src/modules/client/controller.ts`):
- DB already models `shop_locations` (place) → `shopping_items` (item + **quantity**, confirming the PDF's "المنتجات والكمية" requirement is realistic) — good structural match.
- Delivery pricing is **tiered by place-count** (`shopCount → deliveryCost`), not per-place. Real seed data: `shopCount=5 → 100.00 ج.م`, `shopCount=6 → 100.00 ج.م` (from the Postman collection). No data below 5.
- `orders` table has exactly **one** recipient (address/phone) per order — no per-location recipient columns. The PDF's "حسب عدد الأماكن" wording is not literally supportable without a schema migration.
- `/client/orders/shopping` and `/client/orders/shop` (alias), `/client/pricing` all exist as **stub routes** (`data: null`) — same as شحن, no real call made yet.

## Decisions (confirmed with user)

1. **Recipient info**: ONE recipient block (name/phone/address) for the whole cart, not per place — matches the actual DB schema, no migration needed.
2. **Delivery pricing for <5 places**: mock-extrapolated tier table, `1-4 places → 50.00 ج.م` (placeholder, marked `ponytail:` for the backend to correct with real tiers), `5-6 places → 100.00 ج.م` (real seed data). Documented in `docs/recommended-endpoints.md`.
3. **"اخرى" (custom place)**: place name typed on the next screen (item-entry screen), as an extra "اسم المكان" text field — not inline on the category card.
4. **Re-selecting the same category**: merges into the existing place's item list in the cart (one `ShopPlace` per category, matches `shop_locations` being one row per place).

## Field/flow list (final)

1. **تسوق category cards screen** (`ShopCategoryScreen`, new) — 6 cards: سوبرماركت، صيدلية، خضروات، مطعم، مقلة، اخرى. Same card visual style as `ShippingTypeSelectionScreen` (per original ask: "الكروت تبقى زي كروت شحن"). Tapping a category (already in the cart or not) navigates to the item-entry screen for that category.
2. **Item-entry screen** (`ShopItemEntryScreen`, replaces `KioskScreen`) — if category is "اخرى", an extra "اسم المكان" text field at the top (required). Product name field + **quantity** field (new — stepper or number field, default 1) + add-icon-button appending `{name, quantity}` to a local draft list (mirrors today's dashed "+ إضافة منتج آخر" pattern). "أضف للسلة" button (enabled once draft list non-empty, and — for اخرى — the place name is filled) commits the draft into the cart via `ShopCubit.addOrMergePlace()`.
3. **Add-to-cart popup** (`AlertDialog`) — "تم إضافة المنتجات إلى السلة. حابب تشتري من مكان تاني؟" — two actions: "نعم" (pop back to the category cards screen) / "اذهب للسلة" (push the cart screen).
4. **Cart screen** (`ShopCartScreen`, new) — one card per `ShopPlace`: place name header, item rows (`name × quantity`, delete-item icon), delete-place icon on the place header. Below the place cards: recipient block (اسم المستلم/رقم المستلم/العنوان — same field pattern as شحن), a computed سعر التوصيل (read-only, from the place-count tier table), "تأكيد الطلب" button (disabled until recipient fields valid and cart non-empty) → `ShopCubit.submitOrder()` (mock) → same success toast + `/customer/history` navigation pattern as شحن/كشك today.

## Architecture

```
features/customer_shop/                          (renamed from customer_kiosk)
  presentation/
    cubit/shop_state.dart, shop_cubit.dart        (rewritten; ShopPlace/ShopItem/ShopPricingTier live here — same "no domain/ split for a still-fully-mocked flow" reasoning as شحن)
    views/shop_category_screen.dart               (new, replaces the "pick a category" gap — today's KioskScreen jumps straight to a single store dropdown)
    views/shop_item_entry_screen.dart              (replaces kiosk_screen.dart's product-entry section, adds quantity + اسم المكان)
    views/shop_cart_screen.dart                    (new)
```

`ShopCubit` state:
```dart
class ShopItem { final String name; final int quantity; }
class ShopPlace { final String name; final List<ShopItem> items; }
class ShopPricingTier { final int minPlaces; final int maxPlaces; final double deliveryCost; }

sealed class ShopState {
  final List<ShopPlace> cart;
}
// ShopInitial, ShopLoading, ShopSuccess, ShopError — same shape convention as ShippingState/KioskState today.
```
`ShopCubit.mockPricingTiers` — static const list, `deliveryCostForPlaceCount(int count)` lookup method (this one IS worth a dedicated method/test, unlike شحن's single-route case — there are multiple tiers and an out-of-range case to guard: `count > 6` falls back to the highest known tier, `count == 0` returns `0.00`).

Draft (in-progress, not-yet-committed) item list for the item-entry screen lives in local widget `State`, same pattern as `_ShippingRequestScreenState` — not in the Cubit, since it's discarded if the user backs out without tapping "أضف للسلة".

## Home screen fix (folded in from the شحن sub-project follow-up)

`_buildActionCard` (`home_screen.dart`) gains an optional `subtitle` param, rendered as a small muted line under the title (style: `fontSize: 11, color: AppColors.textSecondary`, matches the existing subtitle style used on `ShippingTypeSelectionScreen`'s cards). Card copy:
- شحن: title unchanged, subtitle "خاص بالمتاجر الالكترونية".
- كشك → تسوق: title "تسوق", subtitle "تقدر تتسوق من اكتر من مكان", `onTap` target becomes `/customer/shop`.

## Non-goals

- No real network calls (pricing or order submission) — both still stub routes backend-side.
- No per-place recipient info (schema doesn't support it; see Decisions §1).
- No delivery pricing beyond the 1-6 place range without new backend seed data.

## Testing

- `ShopCubit`: `addOrMergePlace` (new place vs. merge into existing), `removePlace`, `removeItem`, `deliveryCostForPlaceCount` (all tiers + the `count > 6` and `count == 0` edge cases — this is the one genuinely branchy piece of logic in this sub-project, per the "leave one runnable check" rule).
- Widget test on `ShopItemEntryScreen`: اخرى category shows the extra اسم المكان field, other categories don't (mirrors شحن's conditional-field test pattern).
- Widget test on `ShopCartScreen`: deleting the last item in a place removes the place card; delivery price updates when a place is added/removed.
