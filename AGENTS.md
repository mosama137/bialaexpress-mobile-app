# Mobile Agent Handoff

Read [tawseel_client_driver_app_agents.md](tawseel_client_driver_app_agents.md)
first. It is the authoritative detailed guide for this customer/captain Flutter
repository; [README.md](README.md) covers setup and contracts. The guide's focused
September 30, 2026 handoff is separate from its older full source review.

October 27 external shipping UI source: sender mode titles the parties step
`بيانات المستلم` and shows only the receiver card; sender name/phone/address
remain auto-filled from the profile and are still submitted. Receiver mode
titles it `بيانات الراسل` and shows only the sender card. The external footer
now receives no summary, so it contains only the previous/next/confirm buttons;
the pricing loading/retry text was removed. AppTour step 0 already targets the
visible counterparty card. README and the detailed guide were updated; focused
analysis was clean. No app build, publication or device E2E ran.

November 10, 2026 receiver shipping contract (source-verified; no app build or
publication): `عايز أستلم حاجة` is `ShippingPartyRole.receiver` for both scopes.
The saved profile owns the local receiver name/phone (and internal address); the
user enters the other party's sender details. COD/collection is hidden and the
request must send `collectedPrice: "0.00"` (including internal validation).
There is no external route reversal/swap: `_shippingHub` is fixed to `بيلا`, the
place picker lists only configured outside places connected to Bila, receiver
mode submits `from = selected place` and `to = بيلا`, and sender mode submits
`from = بيلا` and `to = selected place`. Internal receiver mode keeps one
shipment, requires its description, and has no route. Do not describe external
receiver mode as swapping pickup/dropoff. Known current gap: changing the
selected external place clears the recipient controllers; in receiver mode those
are the hidden own-profile details, so the receiver sheet may be needed again.

November 10 shop-category source: the home grid uses nine 512 x 512 WebP images
in green-ringed circles with centered names, three columns on narrow content and
four when 80dp cells fit; subtitles are not rendered there, full title heights
still adapt to accessibility scales, and the existing first-card tour key and
cart badges remain. `العناية` uses `CARE`, `care.webp`, store/product metadata and
units. The user-supplied ZIP is preserved untracked at the repository root,
outside the asset bundle. CARE is source-only across mobile/admin/API and needs
a separately approved enum migration and API deployment before production use.
No app build or publication is implied.

The October 5 [UI responsiveness audit](docs/ui-responsiveness-audit.md) records
the full route/widget checklist, local fixes and 604 passing mocked tests.
Native iPad support is now declared in source; iPhone remains portrait-only.
No app build/publication or physical-device verification accompanied this audit.
The checkout lacks its private `.env` asset; tests used an isolated manifest
without that asset declaration, not copied server credentials.

Numbered internal shipments for customer and captain flows are committed/pushed
app source; Git publication is not evidence of installed binaries. The API and
required schema were deployed on 2026-10-05 at approximately 13:01 UTC, initially
with creation disabled. Creation was separately activated at 13:15 UTC with
`INTERNAL_SHIPMENTS_ENABLED=true` after the user confirmed compatible
customer/captain/admin installations and older versions blocked. This is
user-reported rollout confirmation, not independently observed device E2E.
Application publication and distribution remain manual/user-managed; no
publication was performed here. See the canonical
[API contract and activation record](../../deploy/internal-shipments.md#creation-activation).
Accepted internal orders retain their captain on logout and are recovered by the
ordinary assignment read after login; clearing local auth is not order cancellation.

October 7 workflow-v2 source handoff: pickup decisions/finalization, per-child
cancellation and sender returns now share `CaptainShipmentsCard`. Workflow and
child outcome fields survive captain/customer caches; mixed terminal outcomes
are never converted into all-delivered children. Missing/version-1 workflow
remains legacy, unknown versions/phases are read-only. Mutation DTOs are merged
into the current order, not parsed as full orders. After an ambiguous terminal
write, a null or next assignment alone does not archive/release v2 custody: retry
the old action to obtain its terminal DTO. Captain GET does not return completed
orders. Backend terminal replay support is therefore required, including after
restart. The API/schema were separately deployed and workflow-2 creation enabled
October 7 at approximately 13:35 UTC; see the
[release record](../../deploy/internal-shipment-lifecycle.md#production-deployment).
The user confirmed compatible customer/captain/admin installations and older
versions blocked. This is a user report, not device E2E or app publication here.
`INTERNAL_SHIPMENT_LIFECYCLE_ENABLED=true` is now pinned in the backend ecosystem,
live process and both PM2 saved lists. No mobile build/publication or code tests
ran during that deployment. October 7 independent-review follow-up adds required
`expectedPickupRevision` to pickup/finalize bodies and persists the server's
`pickupRevision` (missing old-cache values default to zero). Conflicts refresh,
never silently retry with a newer revision. Confirmed terminal active snapshots
are archived before assignment reads on startup/reconciliation; archival upserts
by order ID and serializes with logout cleanup. Failed local writes remain
retryable without another business mutation. Shared child labels now use both
workflow version and parent status, including cancellation before pickup.

Customer `OrderRepositoryImpl` persists successful remote observations from every
page in `OrdersHistoryStore`; offline fallbacks and delayed creation snapshots
cannot overwrite them. The local warning means a saved snapshot, not necessarily
creation-time data. Existing broader cross-account cache scoping remains separate
work; new asynchronous repository writes use session-generation fencing.
DI was regenerated with an output filter for `lib/core/di/injection.config.dart`.

Admin-managed store names are committed/pushed app source: `ShopStoresCubit`
loads `GET /client/stores` (active only) once per session; categories with
managed names require picking one for item entry and group the cart by that
store name, while categories without names keep the legacy category-title
grouping and custom `اخرى` keeps its typed name. The item-entry screen now uses
a pale-green surface with a market/store card (black title, outlined white
picker field and in-field tinted storefront icon chip), white product and
purchases cards, compact Cairo type, equal 50/50 quantity/unit columns and 32dp circular
quantity controls with 48dp touch targets (centered value, plus on the right,
minus on the left), plus 48dp inputs and tighter card padding; item rows show 40dp
product thumbnails or the category icon when no product/image matched, validation is inline and
`إضافة للقائمة` adds a draft to the local list before the dark-green footer
`متابعة إلى السلة` saves the place. Existing rows are labeled `في السلة` and new
drafts `منتجات جديدة`; home category cards show a badge with the matching
cart-row count. The item-entry tour has five steps (store for managed names,
item, quantity/unit, add-to-list, continue-to-cart), waiting up to three seconds
for the store load and skipping the store step while loading, on failure or with
no names.
This is source, not a published binary.

October 21 product catalog source: fixed shop categories load
`GET /client/products?category=...`, cache each category locally for 24 hours
(`product_catalog_v1_<CATEGORY>` in SharedPreferences), and show up to eight
Arabic-normalized suggestions with 36dp thumbnails while still accepting free
text; selecting one shows its 30dp thumbnail at the field start (search icon at
the end) until the name is edited or cleared; `اخرى` has no catalog. The chosen
`imgUrl` is local-only (`ShopItem.imgUrl`), never sent in order JSON, appears as
a 40dp entry thumbnail plus 36dp cart and 34dp order-detail thumbnails, and falls
back to the category icon when the item or image is unavailable.
`OrdersHistoryStore.preserveLocalProductImages` merges local images/category tags
into remote refreshes, and `OrderDetailsCubit` applies that merge to fresh online
responses too. The feature is composed manually by
`customer_products/presentation/product_catalog_factory.dart` from `ApiClient`
and `StorageService`; it has no Injectable annotations, so DI codegen was not
regenerated. Targeted search/cache/history tests were added, but Flutter/Dart is
unavailable on this host, so they have not been run; no build, publication or
device E2E accompanied this source change.

October 22 compact cart source: the `قائمة مشترياتي` item row is now the shared
`ShopItemTile` (with `ShopCircleAction`) used by both item entry and the cart;
cart stores render as compact pale-green cards with 30dp category chips, 13dp
titles, 10.5dp counts and the same 40dp product thumbnails/32dp visual controls
inside 48dp targets. The editable `بيانات الاستلام` card was removed: checkout
prefers the saved profile name/phone/address in the request, then a locally
corrected fallback saved by the compact sheet (legacy recipient drafts without
the new fallback marker are ignored), and opens the sheet only when neither is
valid. Sheet values are local to the cart and clear after a successful order.
Notes remain persistent; the captain-confirmation note now sits above the store list; the
footer confirm and promo apply actions use the item-entry dark-green CTA with
white text, and the promo action matches the code field's actual height. All
shared `AppDialog` primary actions now use the same dark-green CTA with white
text (destructive actions stay red), including the add-to-cart `اذهب للسلة`
dialog. The footer is 48dp high and the cart tour is now two steps (review
places, confirm).
Shipping's own sender/recipient forms are unchanged. Targeted `flutter test`
passed 58/58 for `test/address_autofill_test.dart` and `test/shop_test.dart`,
plus 41/41 for the customer-profile and logout-regression files (99 targeted
tests) with the temporary `/tmp/opencode/flutter-3.41.9-arm64`
SDK (an empty temporary `.env` asset was needed as the build asset and removed
afterward). With that asset present, `flutter analyze --no-pub` is clean; an
unnecessary `!` in `product_thumbnail.dart` was removed. A separate run of
`test/core/widgets/android_display_layout_test.dart` hit an unrelated,
reproducible driver-dashboard active-shipping `scrollUntilVisible` error
(`No element`); its two AppDialog checks passed in isolation. No app build or
publication.

Flutter 3.41.9 targeted checks passed: 43 in `test/captain_shipments_test.dart`,
33 in `test/internal_shipping_test.dart`, 7 in the customer-history repository
test file and 2 in the customer-detail Cubit test file, plus focused Dart analysis
and `git diff --check`. Tests used `--no-pub` and
`--no-test-assets`; customer fixtures load checked-in fonts/images directly,
without a private `.env` bundle. No full suite, native build or device E2E ran.

October 20 shop-entry UI verification (re-run after the final compact sizing
pass with smaller type, card padding and centered quantity controls): focused `flutter analyze --no-pub` was clean with the ignored `.env`
asset present; 29 checks in `test/shop_test.dart` and 8 in
`test/features/customer_home/presentation/home_responsive_test.dart` passed with
`--no-pub --no-test-assets`. A regression run of
`test/internal_shipping_test.dart` reported 32 passes and one unrelated
`_Coverage.status` null failure in `failed submission does not retry or lose
draft`; no shipping source changed. No full suite, native build, app publication
or device E2E ran.

October 20 coverage timing: location/coverage checks no longer start on app open,
login/registration/restoration, customer navigation or resume. They start only
inside a new order submission (`OrderRemoteDataSourceImpl.createOrderData`,
fresh + prompt), or after an explicit retry/settings return from a coverage
failure. The checkout banner stays hidden while the controller is idle, and
`CoverageCheckHost` never starts a check by itself. Focused analysis was clean;
66 `test/app_policies_test.dart` checks (including startup/resume, banner-idle and
order submission) plus the 29 shop and 8 home responsive checks passed. The
unrelated `internal_shipping_test.dart` failure above was not re-run. No full
suite, native build, app publication or device E2E ran.

October 21 coverage send confirmation (superseded December 1, 2026): every order
check was documented as keeping the original
submission pending until the user taps `تأكيد وإرسال الطلب`; the old 900 ms
success auto-dismiss and implicit send are removed. `locationOff` and
`deniedForever` stay pending through retry/settings return, while back/leave,
role/session changes and disposal cancel with `CoverageOrderCancelled` before the
order POST. Non-order checks still only drive the banner. Focused analysis and
`git diff --check` were clean; 69 `test/app_policies_test.dart`, 33
`test/internal_shipping_test.dart` and 27 `test/address_autofill_test.dart`
checks passed, plus 29 shop, 33 shipping and 3 reception-closed checks. Missing
fake `status` getters were stubbed in the two test files. No full suite, native
build, app publication or device E2E ran.

- Rule: before implementing any change in this app (code, UI, tests, documentation or configuration), present the user with concrete options and wait for their explicit selection/confirmation. Do not start editing before that, even when the request itself seems clear.
- Rule: in build mode, before the first code edit of every task, ask the user questions with concrete choices that confirm the scope (which files or areas will change) and the exact steps you will take. Wait for explicit confirmation; do not begin editing until the user answers.
- Rule: before starting any task, check and run `git pull` across all three repositories (API, Admin, and Customer/Captain/Store Mobile App) to ensure local working trees are fully up to date with remote HEAD before beginning any work. Preserve any existing uncommitted changes.
- Inspect this repository's Git status and preserve existing/concurrent edits, ignored configuration and build artifacts. Never reset or clean the worktree to start a task.
- Keep documentation-only work to source/document inspection and `git diff --check`: no tests, analyzer, installs, codegen, builds, service commands or production flows. Do not read `.env`, secrets, signing material or credential-bearing logs.
- Rule: any change to the app's UI (شكل) must review and update the app's guidance in the same task — keep the affected screen's AppTour steps, target keys and Arabic copy in sync, and update the detailed guide/README UI notes. A UI change is incomplete while its tour or guide notes are stale.
- For future edit tasks, the user gives standing approval to commit and push the task's changes after implementation and required verification are complete, unless the user explicitly says otherwise. Do not commit after every individual file edit; commit the completed task. Inspect `git status`, `git diff` and `git log --oneline -10` before committing; stage only intended task changes and preserve unrelated work. Use a concise commit message matching the repository's style; check the current branch, remote and upstream before pushing; never force-push, amend commits or skip hooks. Dispatching workflows, signing, publishing or releasing still require separate explicit approval. Pushed source and configured CI uploads are not evidence of a shipped mobile release.
- This is an independent repository under `.related_apps/bialaexpress-mobile-app` locally (VPS path: `/home/ubuntu/apps/api/.related_apps/client-captain-app`). The parent API is `../..` (`bialaexpress-api` locally / `/home/ubuntu/apps/api` on VPS); its guide is [../../AGENTS.md](../../AGENTS.md). The sibling admin app is `../bialaexpress-admin-app` locally (VPS: `../admin-app`). Check whichever folder name exists under `.related_apps/`. Keep edits within the assigned repository; cross-repository work and deployment require separate scope and approval.

## Recent Mobile Source Updates (December 4–7, 2026): Source Only

- **Customer Orders History, Home Recent Orders & Order Details Redesign (Dec 7, 2026):**
  Unifies customer order cards (`customer_order_card.dart`) in `history_screen` and
  `home_screen` («آخر الطلبات») to match the Store's compact tappable card layout (order type
  icon, order ID, status badge, chevron, captain summary, compact type/date/price footer,
  no inline call/cancel buttons). Redesigns `order_details_screen` to match
  `store_order_details_screen` (clean surface canvas, white `AppBar`, summary card with
  active 3-step progress strip, dedicated captain card with phone and «اتصال» button,
  framed 50dp/56dp item thumbnails with quantity pills, unified white section cards, and a
  sticky bottom «إلغاء الطلب» footer wired through `OrderDetailsCubit.cancelOrder` with
  `OrdersHistoryStore.notifyOrdersChanged`). Keeps `history_screen_tour` and
  `order_details_screen_tour` keys/copy in sync.
- **Store UI Redesign — Orders, Products, Dedicated Offers Tab & Product Cards (Dec 7, 2026):**
  Upgrades the `STORE` shell (`app_router`, `store_layout_screen`) to share `StoreOrdersCubit`
  and `StoreProductsCubit` at the shell level with 4 bottom tabs (`الطلبات` • `المنتجات` •
  `العروض` • `حسابي`), live pending-order & active-offer badges, and `PopScope` back handling.
  Redesigns `store_orders_screen` as compact tappable order cards (order ID, status, captain
  name, item count, relative time, segmented tabs, quick status filters, shimmer skeletons)
  that navigate directly to the dedicated `store_order_details_screen` (`/store/orders/:shopOrderId`)
  showing the 3-step active-order progress bar, requested items, captain card with phone/call
  button, and sticky bottom «تم تجهيز الطلب» CTA. Also removes the redundant «عرض تفاصيل الطلب»
  button from the captain active order card in `driver_dashboard_screen` (keeping direct
  whole-card tap navigation with a trailing chevron). Upgrades `store_products_screen` with a
  default 2-column Grid /
  compact List toggle (`store_product_card.dart`), status & subcategory filter chips, modern
  add/edit form bottom sheet (`store_product_form_sheet.dart`) and offer bottom sheet with
  quick discount & expiry presets (`store_offer_sheet.dart`); adds dedicated `store_offers_screen`
  with KPI stats, product picker sheet, and offer cards; and adds a live overview strip to
  `store_account_screen`.
- **Store Shell, Role Selection & Switching, Preparation Status (`88f6726`, Dec 6, 2026):**
  Adds the unified `STORE` role shell (`store_layout_screen`, active & 30-day history
  `store_orders_screen` with «تم التجهيز» action, `store_products_screen` CRUD/offers,
  `store_account_screen`), post-login `role_selection_screen` and profile role switching
  between `STORE`/`CAPTAIN` and `USER`, plus store-prepared badges in captain/order views.
- **OTP Hardening, Caching, Network Resilience & App Size Reduction (`4360162`, `c23fda3`, `96c1869`, `7a1d85d`, Dec 4, 2026):**
  Adds persistent OTP device IDs, slow-network resilience and auto-recovery, client image/data
  caching improvements, asset/font/dependency size reduction across Android/iOS builds, and
  disables iOS SwiftPM so CocoaPods applies the geolocator always-location bypass.
- **No app build, signing or publication occurred** for these source-only notes.

## Location / GPS Issue: Source Updated December 1, 2026

The current source follows the approved 2.5 km / 15-minute client/API gate.
The client listens for up to 60 seconds, ignores unusable stream fixes, shows
street-facing-window/open-area guidance after 10 seconds, and retries a failed
location acquisition after one second while the order is active. Cancellation
stops native acquisition. A successful `AVAILABLE` check proceeds to the
existing immediate order POST. Source changes are not a mobile publication.

The October 24 notes below are historical context; their proposed solutions
were subsequently selected and are represented by the current source above.

October 24, 2026, source-only note; no app build or publication. This mirrors the
API guide's [Location / GPS section](../../AGENTS.md#location--gps-issue-pending-review).
Treat the context below as already verified; do not re-investigate it when the
customer location issue is raised. Still present concrete options and wait for
explicit selection before editing (including tests/docs), and never describe any
item as implemented.

Already verified:

- "موقعك مش واضح" is this app's local `locationRequired` copy
  (`lib/core/widgets/coverage_check_screen.dart`), not an API string. Other
  messages map to distinct statuses, so this text does not prove an API refusal.
- The pre-`c9405a6` API returned three coverage outcomes: `AVAILABLE`,
  `OUTSIDE_COVERAGE`, and `LOCATION_UNCERTAIN` (422 when the fix accuracy reached
  a boundary). `LOCATION_REQUIRED` (400) was payload validation only.
- Most occurrences are local, before the API call: the 20-second GPS stream
  timeout with no cached fix, a cached fix older than five minutes, accuracy
  worse than 2000 m, or location service/permission disabled
  (`lib/core/services/coverage_controller.dart`).
- API commit `c9405a6` (source only, not deployed) makes coverage tolerant:
  boundary-adjacent fixes are `AVAILABLE` for the nearest area and
  `LOCATION_UNCERTAIN` was removed, leaving inside/outside. The app still maps
  the old `LOCATION_UNCERTAIN` code harmlessly, and its own accuracy >2000 m
  check still shows "نحتاج موقع أدق".

Historical solution ideas listed below are superseded by the source update
above. They are retained as context only, not as current implementation status:

1. Two-stage fix (fast medium accuracy, then refine) instead of one 20 s wait.
2. Accept the OS last-known fix with an "approximate location" warning instead of
   blocking; today `lastKnown` is used only after a stream timeout.
3. Short automatic retries before showing "موقعك مش واضح".
4. Extend the five-minute fix-freshness window.
5. Customer guidance for precise location, battery saver, Wi-Fi scanning and
   open-sky retry.
6. Optional manual area/address fallback when GPS is unavailable.
