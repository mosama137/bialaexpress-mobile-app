# Tawseel Client/Captain Agent Guide

Source-reviewed 2026-09-20. This guide covers the customer/captain Flutter
repository. Read [README.md](README.md) for setup, payload tables and release
workflow behavior. Historical plans and source comments are context, not evidence
that a feature still works that way.

## Pending Updates

Read [PENDING_UPDATES.md](PENDING_UPDATES.md) when the user asks to implement
**Pharmacy Entry (`image_picker`)**. It records the agreed API/mobile file scope,
migration-free JSON design, public image-storage choice, and verification plan.
This is pending work, not shipped behavior or permission to deploy.

## Scope And Safety

- Inspect this repository's Git status before editing. Preserve unrelated changes, including work added during a review. Do not commit, push, fetch, dispatch releases or deploy without explicit authorization.
- In this workspace, `../..` is the live API repository at `/home/ubuntu/apps/api`; read its [AGENTS.md](../../AGENTS.md) before separately scoped API work. `../admin-app` is the independent admin repository. The parent ignores `.related_apps`; a parent status/commit does not represent this app's worktree. Do not modify sibling/API files as an incidental app fix.
- Keep documentation-only tasks to source/document inspection and `git diff --check`. Do not run tests, analyzer, dependency installs, codegen, builds, service commands or production flows in this app checkout or the live API root during such a task. Use an approved developer checkout for later app work.
- Do not read or print `.env`, secrets, signing keys/certificates/profiles, production logs, embedded API keys, OTP values, tokens or reviewer credentials. Inspect configuration *usage* and secret names, not values. Never disable TLS verification to make an integration test pass.
- Order creation, captain status, accept/reject/deliver, profile updates and deletion are real server mutations. Do not perform production smoke tests with customers, captains or reserved test identities without a separately approved arrangement.
- Do not run or generate full test suites unless explicitly requested. Run only single targeted test files if needed.

## Project Identity

- App branding is 3alsaree3 Biala; Dart package is `tawseel`, version `1.0.1+3`. Both native application IDs are `com.express.biala`.
- `pubspec.yaml` requires Dart `^3.11.5`; both release workflows select Flutter stable `3.41.9`. Use the lockfile, not an unreviewed dependency upgrade.
- Android uses Flutter-provided SDK levels and Java/Kotlin target 17. The iOS deployment target is 15.0. October 5's [UI audit](docs/ui-responsiveness-audit.md) declares Runner for iPhone/iPad: iPhone portrait only, iPad all orientations, without a conflicting Dart orientation lock. Android and iOS runner/workflow files exist; there are no web/desktop runners. These source settings do not establish a native build, store approval, device-tested iPad support or successful push delivery.
- UI intent remains Arabic, RTL, light-only Material 3. `App` uses locale `ar_AE` and `ThemeMode.light`. Use the actual `AppColors` palette: primary `#8BC34A`, logo green `#90C14C`, existing neutral/error/busy colors. Cairo is bundled at `assets/fonts/Cairo-Variable.ttf`, not downloaded through Google Fonts.
- Most Arabic copy lives directly in widgets; there is no current `core/l10n` catalog. Preserve LTR phone/OTP/numeric input inside RTL layouts, directional navigation, keyboard/large-text behavior and existing native-style refresh widgets.
- Reuse `AppDialog`, `AppSnackbar`, `AppLoadingIndicator`, `AppRefreshIndicator`, `NetworkStateView`, cached/offline banners and the custom `core/widgets/shimmer.dart`. `lottie` is present; a third-party `shimmer` or `flutter_form_builder` package is not. Do not add packages just to satisfy the obsolete guide.
- Rule: any change to the app's UI (layout, flow or copy) must review and update the app's guidance in the same task — the affected screen's AppTour steps, target keys and Arabic copy, plus the matching README/guide notes. A tour that no longer matches its screen is a defect, not documentation debt.

## Source Map

| Start here | Purpose |
| --- | --- |
| `lib/main.dart`, `lib/app.dart` | Boot order, Firebase timeout, configuration loading, profile/FCM restore and resume checks |
| `lib/core/router/app_router.dart` | Splash/onboarding/login guards, update/maintenance redirects, two stateful tab shells |
| `lib/core/di/injection.dart`, `register_module.dart`, `injection.config.dart` | DI bootstrap, platform services and generated registrations |
| `lib/core/network/api_client.dart`, `api_endpoints.dart` | All API paths, app/Bearer headers, on-demand refresh and interceptors |
| `lib/core/services/storage_service.dart`, `user_profile_service.dart`, `lib/core/storage/token_storage.dart` | Session metadata, profile write/read ordering and token storage |
| `lib/core/services/fcm_service.dart`, `notification_store.dart` | Push/token lifecycle, display and per-user local inbox |
| `lib/core/cache/cache_store.dart` | Timestamped SharedPreferences cache envelopes |
| `lib/features/auth/` | Phone/OTP/complete-profile steps under one route-scoped Cubit |
| `lib/features/customer_history/` | Shared client order repository/use cases and persisted creation detail |
| `lib/features/customer_home/`, `customer_pricing/`, `customer_shipping/`, `customer_shop/`, `customer_products/` | Ads/recent activity, prices, shipping, grouped cart submission and the cached per-category product directory |
| `lib/features/customer_order_details/` | Client detail lookup through the history endpoint |
| `lib/features/driver_home/` | Captain order data layer, session state, active/completed/collection stores |
| `lib/features/driver_dashboard/`, `driver_order_details/`, `driver_earnings/` | Availability/offers, collection/delivery screens, backend period statistics |
| `lib/features/customer_profile/`, `driver_profile/` | Profile editors and logout; customer-only self-deletion cleanup |
| `test/`, `.github/workflows/`, `android/`, `ios/` | Targeted coverage, release scripts and native configuration |

The usual data flow is view -> Cubit -> use case -> repository -> data source.
Use the existing local `Result<T>` (`Success`/`Failure`) and Arabic error mapping.
Do not impose three empty layers on presentation-only features or claim strict
domain purity: some entities import presentation models and have JSON helpers,
and some views invoke services/use cases directly. Keep new changes focused.

Cubit states use a mixture of sealed classes, Equatable and `copyWith`.
`DriverSessionReady.copyWith` and history state copying are existing patterns,
not prohibited conventions. Keep rendering separate from navigation/snackbar
effects where the feature uses listeners, and guard late async results after
close/session changes rather than assuming a widget remains mounted.

## DI And Setup

`main` loads the required bundled `.env` before its guarded Firebase attempt,
awaits `configureDependencies()`, renders, then initializes FCM asynchronously.
Missing configuration can therefore fail before rendering. Read the README's
configuration table: both HTTP clients use the hardcoded live `ApiConfig.baseUrl`;
`API_BASE_URL` is not consumed. `APP_TOKEN` is sent verbatim. Store links are
hardcoded too; neither `PLAY_STORE_URL` nor `APP_STORE_URL` is consumed. There is
no current `.env.example`. A non-production target requires an explicitly approved
source change in a development checkout, not merely a different configuration file.

In a configured, approved development checkout only:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

`RegisterModule` pre-resolves SharedPreferences. Data sources, repositories,
shared services/stores, `ConnectivityCubit`, `ShopCubit`, `PricingCubit`,
`ShopStoresCubit` and
`DriverSessionCubit` are lazy singletons. Most use cases and screen Cubits are
factories. Regenerate the checked-in `injection.config.dart` after changing
annotations/constructors; the release workflows do not do this for you.
`customer_products` is the current exception: it has no Injectable annotations
and is composed manually by `createProductCatalogCubit` from `ApiClient` and
`StorageService`, so regenerating DI does not register it. Preserve
`BlocProvider.value` ownership for singleton Cubits and their reset
paths; disposing a route must not accidentally close shared state.

## Auth And Accounts

- `/auth/otp/request` and `/auth/otp/verify` send `clientType: "mobile"`. There is no password login. Request OTP has a 130-second receive timeout; other HTTP operations use 15-second connect/send/receive timeouts.
- The phone/OTP/profile views share `AuthCubit` on `/login`. `HOME` accepts `USER` or `CAPTAIN`; `COMPLETE_PROFILE` keeps only a registration credential in memory until `/auth/register/complete` receives `registrationToken`, `fullName`, `address` and optional `fcmToken`.
- Initial session keys are lowercase `accesstoken` / `refreshtoken`; refresh returns camelCase `accessToken` / `refreshToken`. Preserve that actual contract, including the existing parser's handling of both spellings.
- Input validation is `^01[0-9]{9}$` for phones, six ASCII digits for OTPs, and trimmed 1-50 character name/address values in app registration/editors. Resend starts with a two-minute cooldown and can honor server `Retry-After`; account restrictions are not OTP-expiry errors.
- API source sets OTP lifetime to five minutes, resend cooldown to two minutes and exhaustion to five wrong guesses. Signup proof lasts five minutes from issuance after verification, is single-use, and is invalidated by resend. These are server checks, not client timers or token-session lifetimes.
- Tokens live in secure storage. Profile/local role/onboarding/recipient drafts live in SharedPreferences. `StorageService.sessionGeneration` and `UserProfileService` serialize profile writes and fence old responses. Preserve those protections when touching address autofill or login/account switching.
- Fresh captain login attempts to set availability false and sync FCM. A restored role is only a router hint; server authentication/authorization remains authoritative. There is no periodic timer; `ApiClient.ensureFreshSession()` rotates the token pair on app open and resume (when a local session exists), and authenticated 401s attempt refresh before local logout. Protected 403 `ACCOUNT_DISABLED` responses trigger local logout without refresh, so idle users discover restrictions on their next request.
- API `JWT_REFRESH_EXPIRY` defaults to `7d` in source; the live `.env` was raised to `30d` on November 12, 2026. This is expiry counted from each issued refresh token, not unconditional logout from login. Successful refresh (on-demand or the open/resume rotation) issues and stores a new pair, so an actively opened session keeps rolling. An expired or missing refresh token cannot recover: `ensureFreshSession()` and the inherited 401 path both clear the session, which is the expected logout after the refresh lifetime without any app open.
- Profile logout uses shared `ApiClient.logout()`: fence session requests and stop captain polling first, call `/auth/logout` best-effort within a three-second network budget, then clear local tokens/session and the active-order store. This is not a fixed delay or a total storage deadline. Server captain logout can unassign pending/in-progress orders. Do not equate logout with revoking issued JWTs.
- Customer profile self-deletion calls `DELETE /auth/delete-user`; the API requires `USER` in both route authorization and a transaction-locked role check. It clears FCM and marks the user soft-deleted, unverified and inactive, not a complete erasure of histories or local caches. Captain self-deletion UI/Cubit wiring was removed in `325722e`; the shared use case remains for customers. This is distinct from admin-managed captain deletion. Source pushed to `origin/main` is not proof of a mobile release.
- Logout no longer posts an empty `fcmToken` or a separate captain-status update; server `/auth/logout` owns that cleanup. Preserve session-generation fencing, serialized token writes and the rule that cleanup-only refreshed tokens are never persisted. Customer logout keeps the profile visible with a disabled spinner button rather than the initial-loading skeleton.
- The API's 2026-09-20 reserved-test-identity OTP exception is server-owned. Do not add a client bypass, distribute credentials, or reuse historical Apple password/review instructions as the current login procedure.

## Orders And Status

Read the payload tables in [README.md](README.md#client-orders) and compare narrow
API source paths before changing models: `../../src/modules/order/routes.ts`,
its controllers/services, `../../src/utils/db.get.ts`, and client/captain routes.

- All client orders use `POST /order/client`. Preserve `receiverAddress`, `ShippingType`, `ShipmentType`, `collectedPrice`, sender fields, decimal-string money and numeric item quantities. Shopping item names live under `items[].itemName`; don't substitute cart-internal `name` keys.
- Admin-managed store names come from `GET /client/stores` (active only, `{id, category, name, isOpen}`) via `ShopStoresCubit`; `isOpen` is computed by the API in Africa/Cairo from the store's opening/closing hours and its manual closed-now flag. When a category has names, the item-entry screen requires picking one and groups the cart by that store name (the same name may appear once per category); the store dropdown shows a green dot for open stores and a red dot plus a `مغلق الآن` label for closed ones, and closed stores are disabled so they cannot be selected (adding to the cart re-checks the open state). A category without names keeps the legacy grouping by the category title, and custom `اخرى` places keep their typed name. Opening a category with store names always starts a fresh entry; only the legacy path reopens an existing place. `ShopPlace.category` (local only) keeps same-named stores of different categories apart and is never sent to the API. Fixed categories load `GET /client/products?category=...` and cache the result per category in `SharedPreferences` for 24 hours; `اخرى` has no catalog. The item-entry product field shows up to eight Arabic-normalized suggestions (hamza/taa-marbuta/yaa normalization, starts-with before contains) with 36dp thumbnails while still accepting free text; selecting one puts its 30dp thumbnail at the field start (the search icon stays at the end) until the name is edited or cleared. The item-entry UI uses a pale-green surface with a market/store card (black title, outlined white picker field and in-field tinted storefront icon chip), white product and purchases cards, compact Cairo type, equal 50/50 quantity/unit columns and 32dp circular quantity controls with 48dp touch targets (centered value, plus on the right, minus on the left), plus 48dp inputs and tighter card padding; item rows show 40dp product thumbnails (contained on a pale tint so the whole image is visible, never cropped) or the category icon when no product/image matched, validation is inline, the quantity stepper moves whole units by 1 and weight/volume units by 0.5, and `إضافة للقائمة` adds to the local purchase list before the dark-green footer `متابعة إلى السلة` saves the place. `ShopItem.imgUrl` is local-only and survives the cart/history JSON; cart and order-detail rows show it, and remote refreshes merge the local image/place category back into matching items. The image is never sent to the API, so old or remote-only orders fall back to the category icon. Completed shopping details also show the captain-entered per-shop `paidAmount` and a `ملخص المشتريات` card with purchases, delivery and the combined total; legacy shops without an amount show `غير مسجل` and the combined total stays unavailable. The purchases card labels existing rows `في السلة` and new drafts `منتجات جديدة`; home category cards badge the matching cart-row count. The cart reuses the same compact `ShopItemTile` inside pale-green store cards, takes recipient name/phone/address from the saved profile without a recipient form, uses a locally corrected checkout fallback when profile fields are missing/invalid (legacy recipient drafts are ignored), keeps notes/promo/fee compact, and shows the captain-confirmation note above the store list. The footer confirm and promo apply actions use the same dark-green CTA as item entry, and the promo action matches the code field's actual height. All shared `AppDialog` primary actions, including `اذهب للسلة`, use that dark-green CTA with white text; destructive actions stay red. Its tour has two steps: review places and confirm. The item-entry tour has five steps (store when names exist, item, quantity/unit, add-to-list, continue-to-cart): a bounded preparation waits for the store load and the store step is skipped while loading, on failure or when the category has none; the item step now mentions image suggestions and free text.
- Shipping now starts on `ShippingTypeSelectionScreen` with full-width illustrated role cards: sender (`ابعت شحنة`) or receiver (`عايز أستلم حاجة`). Tapping either role opens `ShippingScopeScreen` at `/customer/shipping_request/scope`; its first wizard step (`المكان فين`) uses the same internal/external image cards, while receiver mode uses pickup wording (`استلام من مدينة بيلا` / `استلام من خارج مدينة بيلا`, `مكان الاستلام`). The choice is passed through `ShippingRequestArgs(isOutside, role, scopeHandled)` and applies to both internal and external requests. The request screen is a four-step wizard (scope → parties → shipment/route or shipments/delivery → review) with `ShippingStepProgress`, a compact `ShippingWizardFooter`, next/previous only (no step jumping) and per-step tours `shipping_scope_tour`, `external_shipping_step_<n>_tour` / `internal_shipping_step_<n>_tour`. External sender mode titles the parties step `بيانات المستلم` and shows only the receiver card; sender name/phone/address remain auto-filled from the saved profile and are still submitted. External receiver mode titles it `بيانات الراسل` and shows only the sender card. The external footer has only the previous/next/confirm buttons, with no pricing summary or retry text. Shipment type is a selection-only `DropdownMenu` (tap to pick from the list, no typing or filtering), while the external place picker stays searchable; both menus share the same field style, cap their visible list at five rows and scroll normally. Phone/system back moves one wizard step back and only leaves the wizard from its first step. Receiver mode hides COD and its own receiver-details card, shows `تفاصيل الاستلام` as the parties-step title and submits `collectedPrice: "0.00"`; internal receiver mode keeps exactly one shipment. The internal sender add-shipment action is an outlined button labeled `ابعت شحنة لعميل آخر`, with border, icon and text all using `primaryDark`. If saved receiver name/phone/address are missing or invalid, the parties step opens `showShippingReceiverSheet` to complete the hidden fields instead of sending incomplete data. External route data shares the shipment step, but it is a single-place selection, not a reversible route pair. The fixed hub is `بيلا`: configured external places come only from routes touching Bila, and receiver mode submits the selected outside place as `from` with `to` fixed to `بيلا`; sender mode is the inverse (`from = بيلا`, `to = selected place`). There is no pickup/dropoff swap or direction control. Do not describe external receiver mode as reversing or swapping the route. Known current gap: changing the selected place clears the recipient controllers; in receiver mode those are the hidden own-profile details, so completing `showShippingReceiverSheet` may be required again. Internal keeps the child-order address form, vehicle selection and collection fields on the shipments/delivery step.
- Creation returns IDs/type, not a full order. `OrdersHistoryStore` seeds provisional detail from the form. Client history is paginated (`orders` plus `pagination`) and now includes rich shipping/shop data; older plans describing summary-only results are obsolete.
- Order coverage uses `CoverageController.checkForOrder`. The client accepts fixes up to 5000 m accuracy and 15 minutes old, matching the live API; it still validates coordinates, positive finite accuracy, and the 30-second future-skew bound. The original submission stays pending until the user taps `تأكيد وإرسال الطلب` on the allowed screen; `locationOff`/`deniedForever` stay pending across retry/settings return. Back/leave or session invalidation cancels before the order POST (`CoverageOrderCancelled`). Do not restore the old 900 ms success auto-dismiss or implicit send.
- Home requests three recent orders; history requests 20 per page. Creation/cancellation/foreground FCM/app resume trigger the shared store's refresh stream. Details currently refetch only the first page of 20 and can fall back to stale local detail. There is no client single-order detail endpoint or customer delivery-confirmation action.
- Pricing uses backend shopping-count tiers/internal prices/external routes. `PricingCubit` memoizes its first success for its lifetime. Promo preview is a GET with a JSON body and numeric `data.discount`; the UI submits its computed delivery fee. Coordinate fee/discount changes with the API/admin app instead of assuming the server reprices the request.
- `PENDING` is cancellable, `IN_PROGRESS` is accepted, `IN_OFFICE` is active external shipping awaiting admin completion, and `COMPLETED`/`CANCELLED` are terminal in the client mapper. Unknown statuses are displayed raw. Do not invent `PICKED_UP` or persisted `ON_THE_WAY` steps.
- `DriverSessionCubit.pollInterval` is 30 seconds despite stale 10-second comments. The normal idle/available poll fetches offers; the busy poll reconciles all active assignments and any additional offers up to the configured per-captain limit. The server returns `{captainId, order, orders}` (`order` is the first item for backward compatibility), and uses `orderStatus`, `order_id`, `DeliveryCost` and nested `shoppingDetails.shops` for captain data.
- `/captain/status` supports GET and POST with `currentStatus`. `/order/captain/accept`, `/reject`, `/delivered` and `/on-the-way` accept an optional `{orderId}` body (falling back to the oldest matching assignment on the server when omitted). Accept includes the accepted `orderId`; reconciliation must not assume a cached offer stayed assigned during the request.
- Current API rejection attempts immediate reassignment; stale comments saying only an admin-panel timer can reassign are not the contract. Admin changes, logout and server workers also affect assignments. There are no sockets or continuously running mobile background workers here.
- Shop collection posts the shop row's ID as `shopOrderId`, not its sequence, to `/order/captain/shop/status`. The UI additionally persists a local sequence checklist. `/on-the-way` only notifies the customer; delivery then completes shopping/internal shipping or moves external shipping to `IN_OFFICE`.
- In captain order details, the shop WhatsApp action sends text only for regular shops. A prescription image marks the pharmacy case; Android opens the matching WhatsApp chat with the image and order text ready, pending the captain's send confirmation. Other platforms/devices use a pharmacy chat link with the text and temporary image URL.
- Captain earnings come from `/captain/stats` and `statsByPeriod`, not local completion snapshots. Ads use returned absolute image URLs; support uses the deliberately misspelled `/client/cusomer-service` route.

## Caches And Push

SharedPreferences caches are not a database or an offline write queue. History
page 1 and captain stats use timestamped `CacheStore` envelopes and offline-only
fallback after failed requests. Ads additionally restore/prefetch disk-cached
images. `ConnectivityCubit` reflects connectivity interfaces, not reachability.
Do not assume every mutation is disabled offline or that a network failure proves
an order was cancelled. Orders, amounts and assignment remain server-owned.

FCM subscribes to `all_users`; token sync occurs on login/restore/token refresh
without blocking authentication. Foreground messages refresh customer lists,
and notification payloads also enter the local inbox and display locally.
Background handling persists through SharedPreferences without DI. Inbox entries
are capped at 100 per user ID, with a separate anonymous bucket. It is not a
server-synchronized inbox or an order deep-link router, and it does not refresh
captain offers instead of polling.

There are no notification-tap/terminated-launch routing handlers. For iOS, inspect
`AppDelegate.swift`, `Info.plist` and `Runner.entitlements` together with Dart FCM:
native foreground presentation and Dart local notifications coexist, background
remote notifications and production APS are declared, but APNs waiting/retry
code is commented out. Test real-device permission/registration, foreground,
background and terminated delivery before claiming support. Do not inspect
signing material or Firebase keys to infer a successful delivery test.

## Review Hotspots

These source-observed issues were not fixed by the documentation update:

- Session isolation: `CacheStore` keys `history_orders` and `captain_stats`, `OrdersHistoryStore` and cart items lack consistent user scoping/cleanup. `StorageService.clearSession()` is not a complete private-data wipe. Home's three-row fetch also shares the history cache key with 20-row fetches.
- Captain reconnect: `_onConnectivityChanged` cancels the polling timer when an available captain goes offline. `toggleAvailability` does not restart it after reconnect.
- Captain recovery: two failed assignment reads, or failed delivery/collection actions, can release local active state without a confirmed server reassignment. The accept repository drops the returned order ID, and failed accept can resume a repeated `PENDING` offer as active.
- Captain persistence: `ActiveOrderStore._encode` omits `collectedPrice` and `senderAddress`; restored shipping information is incomplete. Same-ID assignment checks do not refresh those fields.
- Client details: page-2-or-later navigation is not backed by a matching detail fetch. Cached creation-time status is not current truth.
- Shop-status request: `lib/features/customer_history/data/datasources/order_remote_datasource.dart:64` sends `shoppingOrderId` as a query parameter to `GET /client/shop/status`, but `../../src/modules/client/controllers/order.controller.ts:8` reads it from `req.body`. The query-only call is rejected with HTTP 400; do not document its app implementation as the server contract or confuse it with inline history data.
- Maintenance: the app probes `/auth/refresh-token` with an empty body and treats non-503 as recovery. `../../src/modules/routesV1.ts` mounts auth before maintenance, so its 400 response is a false recovery signal. Neither `/health` nor the 204 app-check establishes maintenance readiness.

The update gate is different: `/api` app-token rejection is exactly 403,
`error: "FORBIDDEN"`, `message: "Invalid Token"`. `ApiClient` sets the global
update notifier; GoRouter puts `/update-required` ahead of other guards. A 503
`SERVICE_UNAVAILABLE` selects maintenance, with a 20-second recovery timer.
Do not turn offline/timeouts or unrelated 403s into forced-update proof.

## Release And Tests

Both workflows use tag/manual triggers and `github.run_number` build numbers.
They write manual `app_token` inputs verbatim and update shared `ENV_FILE` even
without store publication. Neither prefixes the token. Both actively configure
`actions/upload-artifact@v4` for the Android AAB or iOS IPA, with seven-day retention
and missing files treated as an error; uploads are not gated on store publication.
Neither workflow has a GitHub Release publication step. Store uploads require
manual dispatch with the matching publish flag. Neither workflow runs
analysis/tests/codegen. Configured steps do not prove a successful run or release.

Android can fall back to debug signing locally. iOS uses macOS/latest-stable
Xcode, distribution signing/export options and an optional TestFlight upload.
These scripts are not evidence of store acceptance, production release access,
matching APNs credentials or device verification. Leave release configuration,
server compatibility rollout and signing to separately approved work.

Choose one relevant file in an approved development checkout:

```bash
flutter test test/features/auth/presentation/cubit/auth_cubit_test.dart
```

```bash
flutter test test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart
```

Useful additional targets are `test/address_autofill_test.dart`,
`test/features/customer_profile/profile_cubit_test.dart`,
`test/features/customer_history/presentation/cubit/history_cubit_test.dart`,
`test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart`,
`test/core/cache/cache_store_test.dart`, `test/core/network/force_update_integration_test.dart`,
`test/shipping_test.dart` and `test/shop_test.dart`. Existing mocked tests are not
end-to-end production checks; the captain-session file only covers immediate
offline state behavior, and the FCM file only covers absent-token sync.

The 2026-09-20 documentation pass ran no Flutter tests, analyzer, codegen,
dependency install, build, device flow or live API mutation. Flutter/Dart/Java/
Xcode tools were unavailable in the shell. Report exact checks and gaps on each
future task rather than carrying forward historical pass counts. Keep findings
separate from documentation changes and request approval before fixing code.

## Focused Handoff: 2026-09-30

This documentation-only update checked account deletion, OTP/proof/session timing,
configuration consumers and release workflow definitions, not all September 20
review findings. The older review date and verification limitations remain historical.

- Local `HEAD` and the recorded `origin/main` both identify `325722e` (`Remove captain account self-deletion`), consistent with pushed source. No fetch, CI-run inspection, store check or mobile release was performed; do not call this a shipped binary change.
- Deletion references: `lib/features/customer_profile/presentation/cubit/profile_cubit.dart:130`, `lib/features/customer_profile/presentation/views/profile_screen.dart:255`, and the captain profile Cubit/view with deletion removed. Backend: `../../src/modules/auth/routes.ts:28` and `../../src/modules/auth/services/user.service.ts:43` enforce USER-only deletion.
- Timing references: `../../src/modules/auth/services/otp.service.ts:11` defines five-minute expiry, two-minute cooldown and five attempts; lines 88, 128, 144 and 180 implement resend invalidation, exhaustion, proof expiry and consumption. `../../src/config/env.ts:18`, `../../src/utils/jwt.ts:12` and `../../src/modules/auth/controllers/refresh.controller.ts:60` define refresh defaults and new token issuance. Local `lib/features/auth/presentation/cubit/auth_cubit.dart:160` starts the resend cooldown; `lib/core/network/api_client.dart:119` and `:324` implement on-demand refresh and token persistence.
- Setup/CI references: `lib/core/network/api_client.dart:44`, `lib/core/network/api_endpoints.dart:6`, `lib/core/widgets/update_required_screen.dart:11`, `.github/workflows/release-android.yml:115` and `.github/workflows/release-ios.yml:202`. Artifact uploads are active, but source configuration does not establish artifact availability or store acceptance.
- Verification was limited to source/document consistency, local Git metadata and `git diff --check`. No secrets/environment values, tests, installs, analyzer/codegen/builds, services, production flows, commits, pushes or release actions were involved.

## Focused Handoff: 2026-10-23

Source-only account-page refresh and app-rating prompt; no build, publication,
store configuration, API/backend change or new dependency.

- Shared UI is in `lib/core/widgets/account_header.dart`,
  `account_section.dart` (`AccountSection`/`AccountCard`/`AccountTile`) and
  `account_skeleton.dart`. Both profile views use the same header and `بياناتي`
  grouping. The customer keeps service, rating, tour-replay, logout and deletion;
  the captain has rating and logout only (no customer-service card, no tour).
- `lib/core/services/app_rating_service.dart` stores first-launch time, unique
  completed order IDs, last-prompt time and rated/opted-out flags in
  `SharedPreferences`. Eligibility is three completed orders + seven days from
  first launch, at most once per 90 days, and only after the prompt is shown.
- `lib/core/widgets/rating_prompt_host.dart` is mounted in `lib/app.dart`. It
  records completed IDs from `OrdersHistoryStore` and the captain session,
  prompts only on `/customer/home` or `/driver/home` after three seconds, once
  per app session, and skips while the captain has an active order. The manual
  account row bypasses those presentation conditions. Because the host sits in
  `MaterialApp.builder` above the navigator, it shows the dialog through the
  router's root-navigator context. `OrdersHistoryStore.onOrdersObserved` is a
  separate stream from `onOrderCreated`; the home/history reload listeners stay
  on the latter so persisted remote observations can re-arm the prompt without
  a refresh loop.
- The customer tour `profile_screen_tour` now has two steps and keys for the
  customer-service card and rating row. The header no longer carries a name
  editor; names and addresses stay editable from the `بياناتي` rows. Replay is
  available from the tour help button beside the cart, not from the profile
  screen. Keep these in sync with any later layout change.
- The customer profile support card now ends with a `سياسة الخصوصية` row that
  opens `ApiConfig.privacyPolicyUrl` in `WebViewScreen` (same link as
  registration). The account section shows `حذف الحساب` before the unchanged
  `تسجيل الخروج` button.
- Dialog behavior (`lib/core/widgets/app_rating_dialog.dart`): 4–5 stars open the
  platform store listing (`market://` with a Play fallback, or the App Store);
  1–3 stars offer customer support on the customer side and a thank-you only on
  the captain side; `لاحقاً` postpones and `لا تسألني تاني` disables the prompt.
  The custom filtered prompt carries store-policy risk; it is not equivalent to
  the operating system's in-app review API.
- Verification: focused `flutter analyze --no-pub` reported only the two
  pre-existing `driver_session_cubit_test.dart` argument-count errors for
  `ConfirmShopCollectedUseCase.call` (unrelated to this task). Targeted tests
  passed: customer profile 6/6, captain profile 5/5, rating service 5/5, rating
  dialog 4/4, rating host 1/1, App/widget compatibility 26/26 and the four
  profile cases in `captain_ui_test.dart`, using `--no-pub --no-test-assets`.
  The three dashboard groups in that file fail identically against `HEAD`'s test
  snapshot and the unchanged dashboard source, so they are pre-existing and
  unrelated. No full suite, native build, device E2E or publication ran.

## Focused Handoff: 2026-11-10

- Shopping's `ShopCategoryGrid` now renders the user-supplied 512 x 512 WebP
  artwork in white circles with a light-green ring and soft shadow, centered
  Cairo titles and no subtitles. Its RTL `Wrap` fits three columns on narrow
  content and four when 80dp cells fit, measures the tallest complete title at
  every text scale, and preserves the first-category home-tour key, cart-count
  badges and full-cell tap targets. The nine assets total 87,998 bytes; the
  source ZIP remains untracked at the repository root, outside Flutter's asset
  directory. `العناية` is mapped to `CARE` with a spa icon, store picker text,
  product metadata and whole-package unit choices.
- Admin and V1 API source expose the same `CARE` category. This is not a live
  category: no SQL, API build/deployment, database write, native app build or
  publication occurred. Production use requires a separately approved additive
  enum migration for `stores`, `products` and `product_subcategories`, then an
  API release and manually distributed app builds.
