# Pending Updates

Implementation handoffs only. An entry here is not shipped behavior and does not
authorize implementation, deployment, database writes, or release publication.
When the user explicitly requests an entry, use its settled scope after checking
the current source and worktrees; do not restart the design discussion unless
requirements or relevant contracts have changed.

## Pharmacy Entry (`image_picker`)

**Status: Pending / Not Implemented**

Recorded: 2026-09-21. Future request: "Implement Pharmacy Entry with image_picker
from PENDING_UPDATES.md."

Scope: this customer/captain app and the existing shopping-order API. The API is
at `../..` in this workspace and is a separate, live-production repository.
Read [the mobile guide](tawseel_client_driver_app_agents.md),
[API safety instructions](../../AGENTS.md), and
[local image storage guidance](../../deploy/local-images.md) before implementation.

### Settled Scope

- Extend the existing pharmacy category and shopping flow, not a new feature
  module, order type, or pharmacy/catalog system.
- Pharmacy has two exclusive modes: existing typed medicine/items, or one
  prescription photo. No transcription is required in photo mode.
- Use `image_picker` for a single camera/gallery image, with preview, replace,
  and remove controls. No PDF, OCR, multiple prescriptions, or upload queue.
- Reopening pharmacy edits the same cart place. Confirm before replacing its
  typed items with a photo or vice versa. Other shops remain unchanged.
- Keep mixed-shop orders, shop-count pricing, shipping behavior, assignment,
  collection, and delivery statuses unchanged.
- Represent the photo as one purchase-request item with an optional
  `prescriptionImageUrl` inside the existing `shop_order_items.items` JSON.
  Quantity 1 means one purchase request, not one medicine.
- No database column, table, migration, schema push, or new upload/read endpoint.
  The earlier alternative of a nullable shop-level column is not the selected plan.
- The user explicitly chose existing **public `/img/` links** after being told
  that anyone holding a URL can view the prescription without login, including
  after logout or captain reassignment. Do not add private storage, signed links,
  or an authenticated image endpoint as part of this scope.
- Retain committed photos with order history. Automatic retention/deletion is
  separate work; cancellation, delivery, or reassignment must not delete a photo.
- Admin-app UI work is excluded. Its existing item renderer can show the purchase
  request text but will not display the image without a separately scoped change.

Agreed Arabic UI copy, recorded as JSON Unicode escapes:

```json
{
  "pharmacy": "\u0635\u064a\u062f\u0644\u064a\u0629",
  "typeRequest": "\u0627\u0643\u062a\u0628 \u0637\u0644\u0628\u0643",
  "attachPrescription": "\u0627\u0631\u0641\u0642 \u0635\u0648\u0631\u0629 \u0627\u0644\u0631\u0648\u0634\u062a\u0629",
  "viewPrescription": "\u0639\u0631\u0636 \u0627\u0644\u0631\u0648\u0634\u062a\u0629"
}
```

### Source And Database Findings

- [shop_categories.dart](lib/features/customer_shop/presentation/shop_categories.dart)
  already contains pharmacy; no new category tile is required.
- [shopping.ts](../../src/db/schema/shopping.ts) declares `ShopItem` with
  `itemName`, `quantity`, and `unit`, stored in a required JSON column. Despite
  its name, `shop_order_items` contains one row per shop, not one row per product.
- [handleShoppingOrder](../../src/utils/helpers.ts) persists `items: shop.items`
  directly. Client/admin reads in
  [order.service.ts](../../src/modules/order/services/order.service.ts) and the
  captain query in [db.get.ts](../../src/utils/db.get.ts) forward that JSON intact.
  An optional item key needs no additional selected SQL column or read route.
- The API has a free-form `shopName`, not a pharmacy/category ID. Validate the
  attachment target against the existing trimmed pharmacy label for this scope;
  do not introduce a new category registry.
- A read-only, certificate-verified database inspection on 2026-09-21 reported
  `8.0.11-TiDB-v8.5.3-serverless` and confirmed the existing JSON `items` column
  on `shop_order_items`. Only server version and column metadata for `orders`,
  `shop_order`, and `shop_order_items` were queried. This was not a customer-data
  scan, full schema audit, mutation, or end-to-end test.

### Request And Storage Contract

Extend **`POST /api/v1/order/client`**, keeping its existing app-token, JWT,
maintenance, and USER-role gates before upload handling.

| Request | Planned contract |
| --- | --- |
| Ordinary shopping/shipping | Existing `application/json` body and response fields unchanged |
| Prescription shopping | `multipart/form-data` with exactly one `payload` JSON text field and one `image` file |
| Metadata bound | `payload` at most 10 KiB; do not raise the global JSON limit |
| Pharmacy mapping | `payload.prescriptionShopSequence`, a 1-based position in this request's `shops` array, not a database ID |
| Photo target | `orderType: "SHOPPING"`; selected pharmacy sends `items: []`; server inserts the canonical prescription item after processing the upload |
| Other shops | Existing typed items, unaffected by the prescription |

Require a valid file/mapping pair, exactly one pharmacy photo per order, an
in-range integer sequence, and no typed items in the selected pharmacy. Reject
missing, duplicate, nested, unexpected, or malformed multipart parts. Do not
depend on the file arriving before or after metadata. Reject prescription URLs
supplied by callers, including ordinary JSON requests; only the server-generated
URL from this request may be persisted. Never transmit a local picker path in
the JSON payload.

The server constructs this persisted shop shape. The escaped Arabic item name
means "Buy the medicines according to the prescription"; the unit means "request":

```json
{
  "shopName": "\u0635\u064a\u062f\u0644\u064a\u0629",
  "items": [
    {
      "itemName": "\u0634\u0631\u0627\u0621 \u0627\u0644\u0623\u062f\u0648\u064a\u0629 \u062d\u0633\u0628 \u0627\u0644\u0631\u0648\u0634\u062a\u0629",
      "quantity": 1,
      "unit": "\u0637\u0644\u0628",
      "prescriptionImageUrl": "https://130.110.247.98/img/<generated-uuid>.webp"
    }
  ]
}
```

Preserve HTTP 201 and the success envelope. For photo creates, add optional
`data.prescriptionImageUrl` alongside existing `orderId`, `type`, and
`shoppingOrderId`; normal creates retain their current response shape. The mobile
creation result must carry the URL back to the cart/history caller, not discard
it by returning only an integer ID.

Existing full reads will carry the new key at these paths:

- Client: `data.orders[].shops[].items[].prescriptionImageUrl`.
- Captain: `data.order.shoppingDetails.shops[].items[].prescriptionImageUrl`.
- Admin: `data[].orderDetails.shops[].items[].prescriptionImageUrl`.

Keep status-only responses status-only; merging a shop-status update must not
erase its items or image URL. Preserve the existing endpoint-specific ID and
money-field spelling. Do not hide URLs in `notes` or `itemName`.

### API File Scope

Paths below are relative to the API repository at `../..`.

| Existing file | Planned work |
| --- | --- |
| `src/modules/order/routes.ts` | Extend the existing POST `/client` registration with conditional multipart upload handling after `authorize("USER")`; bypass upload work for ordinary JSON |
| `src/config/multer.ts` | Add the order-specific `payload` + `image` policy using shared bounded disk-upload mechanics; do not loosen the ad-only `image` + optional ignored `isActive` contract |
| `src/modules/order/controllers/client.controller.ts` | Extend `createOrder()` to parse/validate metadata, retain authenticated `userId`, process the image, construct the canonical item, call existing `CreateOrder()`, return the URL, and perform commit-aware cleanup |
| `src/utils/imageStorage.ts` | Reuse existing save/delete/Sharp logic, currently named `saveAdImage`/`deleteAdImage`; use neutral names only if needed, not a second image pipeline |
| `src/db/schema/shopping.ts` | Add `prescriptionImageUrl?: string` to the `ShopItem` TypeScript interface only; leave table declarations and migration history unchanged |
| `src/types/order.types.ts` | Add only request metadata typing needed by the multipart branch; retain the existing shopping/shipping payload contracts |
| `src/modules/order/services/order.service.ts`, `src/utils/helpers.ts` | Keep existing `CreateOrder()` transaction and `handleShoppingOrder()` JSON insertion; no new service or rewritten order persistence is needed |
| `src/utils/db.get.ts` and existing order GET handlers | No new projection is needed because they already return item JSON; verify preservation rather than making unnecessary edits |

### Upload And Lifecycle Rules

- Reuse `public/imgs/` and private `tmp/image-uploads/` on the same filesystem.
  Serve only completed UUID-named WebP outputs via existing Nginx `/img/`.
  No Nginx configuration change, restart, or permission change is planned.
- Keep static JPEG/PNG/WebP validation, 5 MiB file and 20-million-pixel limits,
  orientation/metadata processing, 1920 x 1920 fit, and WebP quality 82. Verify
  prescription legibility on devices before considering a separately justified
  quality change. Do not alter ad processing incidentally.
- Preserve shared process-wide limits of two active uploads and one processing
  job. Nginx's 6 MiB limit includes multipart overhead. Do not add independent
  prescription counters that increase total processing capacity.
- Preserve meaningful 400/413/415/422/503 errors and `Retry-After` for busy uploads.
  The current order controller otherwise labels unexpected errors
  `UNAVAILABLE_CAPTAINS`; do not mislabel image errors or trigger unrelated
  maintenance/forced-update behavior. Nginx may return HTML errors.
- Process/publish the image before the existing DB transaction, not while holding
  a transaction open for upload or encoding. Clean private staging on every path
  without deleting it while processing still uses it.
- Delete newly published output on a confirmed pre-commit rejection/rollback.
  Once committed, keep it even if the client disconnects or the response fails.
  A disconnect during persistence requires waiting for the persistence outcome.
- Filesystem and database changes are not atomic. An uncertain commit or crash
  requires reference reconciliation, not blind deletion. Future orphan checks
  must include prescription URLs in item JSON as well as ad references. Do not
  add a cleanup queue or run an orphan sweep as part of this feature.
- Use the configured trusted image base, not a request Host header. Never accept
  arbitrary deletion paths or log prescription bodies, image bytes, or credentials.

### Mobile File Scope

Paths below are relative to this mobile repository. Extend the existing
view/Cubit/use-case/repository/data-source flow; no separate pharmacy module.

| Existing file(s) | Planned work |
| --- | --- |
| `lib/features/customer_shop/presentation/views/shop_item_entry_screen.dart` | Pharmacy-only mode selection, camera/gallery picker, preview/replace/remove, and reopening the existing pharmacy cart entry |
| `lib/features/customer_shop/presentation/cubit/shop_state.dart` | Optional local-photo and server-URL fields on `ShopItem`; update equality and JSON round trips; missing fields keep old text items valid |
| `lib/features/customer_shop/presentation/cubit/shop_cubit.dart` | Exclusive pharmacy modes, replacement instead of accidental append/merge, one photo, correct target sequence, and submission/history handling |
| `lib/features/customer_shop/presentation/views/shop_cart_screen.dart` | Show the prescription thumbnail/request line instead of medicine quantity controls; retain the pharmacy as one shop for pricing |
| `lib/features/customer_history/data/datasources/order_remote_datasource.dart` | Construct fresh multipart data only for photo requests; retain JSON for ordinary orders; parse order ID plus optional returned URL |
| `lib/features/customer_history/domain/repositories/order_repository.dart`, `lib/features/customer_history/data/repositories/order_repository_impl.dart`, `lib/features/customer_history/domain/usecases/create_order_usecase.dart` | Carry optional photo input and the small ID-plus-URL creation result through existing layers; do not add parallel upload repositories/use cases |
| `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart` | Only adapt the shared creation-result access if its return type changes; shipping wire payload and behavior remain unchanged |
| `lib/features/customer_history/data/models/order_summary_model.dart`, `lib/features/customer_history/data/orders_history_store.dart` | Parse and retain the image URL; seed provisional history with the server URL rather than a temporary local path; ensure later merges do not restore a stale photo-less snapshot |
| `lib/features/customer_history/domain/entities/history_order.dart`, `lib/features/customer_history/domain/entities/remote_order_summary.dart` | Verify their nested `ShopItem` serialization preserves the new URL; avoid unnecessary new top-level fields |
| `lib/features/customer_order_details/presentation/views/order_details_screen.dart` | Display the prescription in the customer's pharmacy details |
| `lib/features/driver_home/domain/entities/captain_order_entity.dart`, `lib/features/driver_home/data/models/captain_order_model.dart` | Add the optional URL to `CaptainShopItem`, equality, parsing, and serialization |
| `lib/features/driver_home/data/active_order_store.dart` | Verify nested prescription URLs survive active/completed snapshots and restart; change only what the round-trip requires |
| `lib/features/driver_order_details/presentation/views/active_order_details_screen.dart` | Show the prescription inside the pharmacy purchasing section, preserving existing pre-accept detail visibility; provide zoom and loading/error/retry UI |
| `lib/core/network/api_client.dart` | Rebuild/clone multipart data for a bounded authenticated 401-refresh replay; preserve ordinary JSON and exact maintenance/app-token error handling |
| `lib/core/services/storage_service.dart` and the cart/history stores above | Keep photo drafts and stored references isolated between accounts; clear/reset relevant in-memory state and fence late picker/network results with the current session |
| `pubspec.yaml`, `pubspec.lock`, `ios/Runner/Info.plist` | Add compatible locked `image_picker` and appropriate camera/photo-library usage descriptions; review Android picker setup without broad storage permissions |

Use Flutter's built-in `InteractiveViewer` for zoom and existing UI/image tools.
No additional image-viewer package is needed. Reuse a small preview widget where
the customer and captain presentation genuinely share it.

Do not assume picker cache files are permanent: check before preview/upload and
require reattachment if missing, never silently submit a text-only prescription
request. Handle cancellation, denied permissions, and late results after logout.
Verify iOS HEIC inputs are actually converted to an accepted format or rejected
clearly; changing the filename/MIME label is not conversion.

The existing repository retries `UNAVAILABLE_CAPTAINS` once, and `ApiClient`
replays requests after token refresh. Both paths need fresh multipart content.
Do not add automatic timeout/ambiguous-outcome retries or an offline order queue.
An image-display failure must not clear the captain's active assignment.

### Focused Acceptance

Implementation verification is pending. Do not run or generate full test suites
unless explicitly requested. Select single targeted files, one at a time, in an
approved isolated development workspace with stubbed infrastructure and images.
Do not use production orders, uploads, credentials, or reserved test identities.

- [ ] Existing JSON shopping/shipping contracts, IDs, and pricing remain unchanged.
- [ ] Pharmacy supports typed input or exactly one photo, including replace/remove,
  mode switching, reopening, and a mixed-shop cart targeting the correct pharmacy.
- [ ] Multipart validation rejects missing/extra files, malformed/oversized
  metadata, invalid mapping, conflicting typed items, forged URLs, and corrupt,
  unsupported, animated, oversized, or over-pixel-limit images.
- [ ] Shared upload bounds, staging cleanup, rollback cleanup, commit-in-flight
  disconnect handling, and committed-image preservation are verified offline.
- [ ] The canonical URL survives DB item JSON, create response, client/captain
  parsing, customer history, and restored captain order serialization.
- [ ] Refresh replay uses fresh multipart data; upload errors do not become
  maintenance, forced-update, or unsafe duplicate-order retries.
- [ ] Missing local files, permission denial, picker cancellation, app restart,
  logout/account switch, and late async results cannot submit or display another
  account's prescription.
- [ ] Customer/captain image loading, retry, and zoom work; actual Android/iOS
  camera/gallery formats and prescription legibility are checked on devices.

Useful existing focused files, not a command to run them all:

- API: [ad-image-upload.test.cjs](../../tests/ad-image-upload.test.cjs),
  [ad-image-storage.test.cjs](../../tests/ad-image-storage.test.cjs), and
  [order-promo-transactions.test.cjs](../../tests/order-promo-transactions.test.cjs).
  Add one focused prescription-upload file if needed; keep DB/cache/provider stubs
  and scratch images isolated. Shared upload edits must preserve ad behavior.
- Mobile: [shop_test.dart](test/shop_test.dart),
  [captain_order_model_test.dart](test/features/captain_order_model_test.dart),
  [orders_history_store_test.dart](test/features/customer_history/data/orders_history_store_test.dart),
  [remote_order_summary_test.dart](test/features/customer_history/remote_order_summary_test.dart),
  [order_repository_impl_test.dart](test/features/customer_history/data/repositories/order_repository_impl_test.dart),
  and [force_update_integration_test.dart](test/core/network/force_update_integration_test.dart)
  for the existing no-network adapter pattern.

### Implementation And Release Order

1. Recheck both repositories' current worktrees and the narrow source contracts
   above. Preserve unrelated changes. The settled design is migration-free and
   public-image based; stop and discuss only if new source/requirements conflict.
2. Implement the API's optional upload branch and focused checks, preserving the
   normal JSON path. Build only in isolated `/tmp/opencode` scratch with independent
   locked dependencies, never over live root `dist` or `node_modules`.
3. Implement mobile picker/cart/submission, then customer/captain parsing and
   display, session-safe persistence, and the relevant targeted tests. Regenerate
   DI only if constructors/annotations change; do not hand-edit generated DI.
4. Coordinate API activation and mobile releases separately with explicit approval.
   Captains must support viewing prescriptions before customers can create photo
   orders; old builds ignore the new URL field. Do not automatically rotate the
   shared `APP_TOKEN`, publish releases, restart services, or change Nginx.
5. Record actual changed files, individual verification commands/results, and
   remaining device/rollout gaps here. Mark implemented only after the agreed
   code and required verification are complete; deployment is a separate status.

Saving this handoff changed documentation only. No pharmacy code, dependency
installation, test generation/execution, migration, upload, or deployment was
performed for this pending entry.
