# Tawseel Client and Captain App

The Flutter mobile app for Tawseel / 3alsaree3 Biala. One application serves
customers (`USER`) and delivery captains (`CAPTAIN`), with Arabic RTL screens,
a light Material 3 theme, and the bundled Cairo font.

This documentation was checked against source on 2026-09-20. It describes the
checked-out implementation, not a certification of a shipped binary or store
approval. See [the existing agent guide](tawseel_client_driver_app_agents.md)
for engineering context and review precautions.

The October 5 [UI responsiveness audit](docs/ui-responsiveness-audit.md) adds the
complete route/widget checklist, responsive and accessibility fixes, 604 passing
automated tests, and explicit native-build/device-verification limits.

## Customer Landing Tabs

The October 6 customer UI uses four retained tabs: shopping (the default home),
shipping, history and account. Shopping categories use circular images with a
centered Arabic name below: three columns on narrow phones and four when the
content width allows 80-logical-pixel cells. Descriptions stay out of this grid,
complete titles still resize for accessibility text scales, the first item keeps
its home-tour target, and cart-count badges remain on their category circles.
Recent orders stay below under `طلباتك الأخيرة`. Shipping starts with illustrated
send/receive service cards, then side-by-side inside/outside Biala cards. Both
landing tabs share one ads Cubit and the same header/carousel placement; item
entry, cart and shipment forms remain full-screen routes. `/customer/shop`
redirects to `/customer/home`, preserving existing item-entry return paths.

The thirteen bundled [WebP illustrations](assets/images/README.md) total 108,964
bytes. The nine shopping images are 512 x 512 quality-80 WebP conversions of the
user-supplied ZIP; the four shipping images retain their original 480 x 320
artwork. The new `العناية` tile uses the backend key `CARE` and has store/product
metadata and units. That category is source-only until its separately approved
API enum migration and deployment; no app binary was built or published.

### Account And Rating Prompt (2026-10-23)

Both account screens share `AccountHeader`, `AccountSection`/`AccountCard`/
`AccountTile` and `AccountSkeleton`. The customer screen groups `بياناتي`
(name/phone/address), `الدعم` (customer service, rating and tour replay) and
`الحساب` (logout and customer-only deletion). The captain screen has the same
header and `بياناتي`, an `التطبيق` card with the rating row, and `الحساب` with
logout only: no customer-service card and no profile tour. The customer tour now
targets the header name editor, the customer-service card and the rating row.

`AppRatingService` keeps install-level `SharedPreferences` state (first launch,
unique completed order IDs, last prompt, rated/opted-out flags). The prompt is
eligible after three completed orders and seven days from first launch, at most
once per 90 days, never while the captain has an active order, and is shown only
on `/customer/home` or `/driver/home` after a three-second delay, once per app
session. Completed order IDs come from `OrdersHistoryStore` (customer) and the
captain session's completed orders. The dialog opens the store listing for 4–5
stars, routes 1–3 star customers to support while captains only see a thank-you,
and offers `لاحقاً` / `لا تسألني تاني`. The manual rating row opens the same
dialog at any time. This is source-only: no API, backend, dependency or store
configuration changed. The custom filtered pre-prompt carries the usual
store-policy risk; an OS in-app-review prompt is the alternative if that matters.

## Project Map

| Path | Responsibility |
| --- | --- |
| `lib/main.dart`, `lib/app.dart` | Configuration, Firebase, DI, application theme and lifecycle |
| `lib/core/di/` | GetIt/Injectable registration and generated `injection.config.dart` |
| `lib/core/router/app_router.dart` | Entry guards, customer/captain tab shells, order detail routes |
| `lib/core/network/` | Dio client, endpoint constants, refresh, connectivity, maintenance/update gates, `Result<T>` |
| `lib/core/services/`, `lib/core/storage/`, `lib/core/cache/` | Profile/session metadata, secure tokens, FCM, inbox, tours and local snapshots |
| `lib/core/theme/`, `lib/core/widgets/`, `lib/core/tour/` | Shared Arabic/light UI, loading/error views and screen tours |
| `lib/features/auth/`, `customer_profile/`, `driver_profile/` | OTP login, profile completion/editing, logout and customer-only account deletion |
| `lib/features/customer_home/`, `customer_pricing/` | Ads, recent orders and pricing |
| `lib/features/customer_shipping/`, `customer_shop/`, `customer_products/` | Shipping forms, a persistent multi-shop cart and the cached per-category product directory |
| `lib/features/customer_history/`, `customer_order_details/` | Shared client order networking, paginated history and details |
| `lib/features/driver_home/`, `driver_dashboard/`, `driver_order_details/`, `driver_earnings/` | Captain polling/session, offers, collection/delivery and period statistics |
| `test/` | Unit, Cubit and widget tests using Flutter Test, Bloc Test and Mocktail |
| `android/`, `ios/`, `.github/workflows/` | Native projects and opt-in store upload workflows |
| `docs/`, `report_apple_review.md`, `APP_STORE_REVIEW_NOTES.md` | Historical plans/review material; verify claims against current source |

Feature folders use data/domain/presentation layers where useful, but not every
folder has all three. The main pattern is view -> Cubit -> use case -> repository
-> data source -> `ApiClient`. There are existing direct service/use-case calls
from views and shared cross-feature models. This is not a uniformly enforced
MVVM or pure-domain implementation. Repositories generally return the local
`Success<T>` / `Failure<T>` types, not `dartz`.

## Safe Setup

Use a developer-owned checkout and an approved non-production API/Firebase
configuration. In the related-apps workspace, the parent API at `../..` is live
production. During documentation reviews, do not run tests, analyzer, installs,
codegen, builds, service commands or production flows in either checkout. The
current API target is hardcoded; non-production use needs a separately approved
source change in the developer checkout, not just a different `.env`.

| Setting | Current source |
| --- | --- |
| Package/version | `tawseel`, `1.0.1+3` in `pubspec.yaml`; CI overrides release versions |
| Dart | `^3.11.5` |
| Flutter | Both release workflows select stable `3.41.9`; do not assume arbitrary latest stable |
| Android | `com.express.biala`, Java/Kotlin target 17; min/compile/target SDK values come from Flutter's Gradle configuration |
| iOS | `com.express.biala`, deployment target 15.0; source targets iPhone (portrait) and iPad (all orientations), not yet device-verified |
| Other platforms | No web or desktop runner projects in this checkout; plugin support is not proof of app support |

Obtain the appropriate local `.env` and native Firebase configuration through an
approved private channel. Do not copy the production API's `.env`. The app calls
`dotenv.load(fileName: '.env')` before rendering, and `pubspec.yaml` bundles that
file as an asset. It is ignored by Git; there is no tracked `.env.example`.

| App configuration | Behavior |
| --- | --- |
| API target | Both HTTP clients use `ApiConfig.baseUrl`, hardcoded to **production** `https://130.110.247.98/api/v1`; `API_BASE_URL` is not consumed |
| `APP_TOKEN` | Sent verbatim as `x-app-token` by normal and refresh clients; must match the target API's approved compatibility token |
| Android store URLs | Native Play link and web fallback use the fixed package ID in `update_required_screen.dart`; `PLAY_STORE_URL` is not consumed |
| iOS store/privacy URLs | Constants in `update_required_screen.dart` and `api_endpoints.dart`; no current `APP_STORE_URL` setting. Changing the API base does not change the privacy URL |

Client-bundled configuration is extractable from a mobile binary. It must never
contain database credentials, service-account private keys or signing material.
An app token is a build-compatibility gate, not a replacement for user authentication.
Native Firebase configuration files are tracked and can be replaced by CI;
do not print their embedded keys during reviews.

After configuration, run these only in the development checkout:

```bash
flutter --version
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

Keep `pubspec.lock` versioned. Generate `lib/core/di/injection.config.dart` after
changing Injectable annotations or constructor dependencies; do not hand-edit
that generated graph. The `customer_products` feature is currently composed
manually by `createProductCatalogCubit` (from `ApiClient` and `StorageService`)
and has no Injectable annotations, so codegen does not add it. `RegisterModule` pre-resolves `SharedPreferences` and
provides secure storage. Most use cases/screen Cubits are factories; `ShopCubit`,
`ShopStoresCubit`, `PricingCubit`, `DriverSessionCubit` and shared
stores/services are lazy singletons.
Routes use `BlocProvider.value` for those shared Cubits.

## Startup And Auth

1. Startup loads configuration, enables Android edge-to-edge without an orientation lock (iOS retains portrait), attempts Firebase initialization with a timeout, awaits DI, and renders the app. FCM initialization runs after `runApp`, not before the first frame.
2. GoRouter starts at `/splash`, then uses the onboarding flag and stored role to choose login or a persona shell. Customer tabs are home/history/profile; captain tabs are home/earnings/profile. Stored roles are navigation hints, not authorization.
3. `/login` owns one `AuthCubit` and switches between phone entry, WhatsApp OTP verification and profile completion. These are not separate password-login/register routes. Phone validation is 11 ASCII digits beginning with `01`; OTPs are six ASCII digits.
4. Only `USER` and `CAPTAIN` sessions are accepted. `USER` maps to local `customer`; `CAPTAIN` maps to `driver`. A new phone must complete name/address and accept the privacy policy before a customer session is stored. There is no captain self-registration or login role chooser.

All paths below are relative to `/api/v1`. Most responses use a
`{success, message, data}` envelope; errors expose `error` and `message`.

| Request | Payload/result |
| --- | --- |
| `GET /auth/app-check` | No user session needed; successful compatibility check is **204 with no JSON body** |
| `POST /auth/otp/request` | `{phoneNumber, clientType: "mobile"}`; request receive timeout is 130 seconds for WhatsApp delivery |
| `POST /auth/otp/verify` | `{phoneNumber, otp, clientType: "mobile", fcmToken?}`; `data.nextStep` is `HOME` or `COMPLETE_PROFILE` |
| `HOME` result | `data.user` plus initially lowercase `accesstoken` / `refreshtoken` |
| `COMPLETE_PROFILE` result | `registrationToken`, kept only in the route-scoped Cubit; no authenticated session yet |
| `POST /auth/register/complete` | `{registrationToken, fullName, address, fcmToken?}`; no password or repeated phone field. App trims and limits name/address to 50 characters |
| `POST /auth/refresh-token` | `{refreshToken}`; response uses camelCase `accessToken` / `refreshToken` |
| `GET /auth/user`, `POST /auth/user` | Read profile or update `{fullName?, address?}`; app profile editors currently cap both at 50 characters |
| `POST /auth/logout` | Best-effort server cleanup before clearing the local session |
| `DELETE /auth/delete-user` | Authenticated `USER`-only self-deletion, enforced by route and transaction-locked role checks. Customer UI remains; captain UI/Cubit deletion wiring was removed in `325722e`. API clears FCM and soft-deletes/disables the account, not a hard purge of all records |

The app's initial resend cooldown is two minutes. It honors bounded `Retry-After`
values and distinguishes expired/used/attempt-exhausted OTPs from account
restrictions. Notification token acquisition must not block OTP login.
As of 2026-09-20 the API has an explicitly approved exception for reserved test
identities. That is server-owned, not a client bypass or a general reviewer
password flow. Do not put identities, OTPs or reviewer credentials in docs.
The older Apple review documents are not current authentication instructions.

Access/refresh tokens use `FlutterSecureStorage`; identity, address, local role
and onboarding metadata use `SharedPreferences`. `UserProfileService` refreshes
cached profiles, serializes writes and fences stale reads by session generation.
Shipping sender fields use the profile as defaults while preserving edited
drafts; external shipping keeps the saved sender profile without an editable
sender card. The shopping cart now uses the saved profile name, phone and address
without a recipient form; if those values are missing or invalid it prefers a
locally corrected checkout fallback (legacy recipient drafts are ignored) and
opens a compact sheet only when neither is valid. Cart notes persist locally.
Logout clears
session/profile/recipient metadata but preserves onboarding and does **not**
clear every cache or cart item.

`ApiClient` attaches Bearer access tokens and attempts refresh after authenticated
401 responses; it also calls `ensureFreshSession()` on app open and resume when a
local session exists, so the refresh token rolls without waiting for a 401. There
is no periodic timer. A protected request returning 403 `ACCOUNT_DISABLED`
triggers local logout without refreshing. Idle users discover account
restrictions on their next request, while the API continues checking account
status on protected requests.
Refresh only clears credentials for an absent refresh token or definitive auth
rejection (401 / disabled account). Network failures, malformed refresh responses,
policy lookup 503s and update/maintenance gates retain the session and propagate
the actual failure, so a later request can retry refresh after recovery.
Normal HTTP timeouts are 15 seconds. Do not describe logout
as server-side JWT revocation: current server cleanup clears FCM association and,
for captains, availability and pending/in-progress assignments. Shared
`ApiClient.logout()` fences session requests and stops captain polling before
best-effort server cleanup with a three-second network budget, followed by local
token/session cleanup. This is not a fixed delay or a total storage deadline.
Logout does not send an empty FCM-token update or a separate captain-status POST;
the logout endpoint performs the server detach. Any cleanup-only refreshed tokens
are never persisted. The customer profile stays visible with a disabled spinner
button while logout finishes.

## Version And Coverage Rollout

The authoritative shared contract is
[`../../deploy/app-policies-contract.md`](../../deploy/app-policies-contract.md).
This is mobile source implementation, not a deployed API policy or a published app.
Native Android/iOS device behavior has not been verified for this change.

- Both Dio transports send `x-app-kind: mobile`, the Android/iOS platform, and
  `x-app-version` / `x-app-build` from installed `package_info_plus` metadata.
  CI/native build overrides, not this README or pubspec, determine those values.
  Metadata is resolved before requests, with a three-second deadline. A failed or
  invalid native read is not cached permanently: the next request retries. The
  injectable reader uses `PackageInfoPlatform.getAll()` directly rather than
  `PackageInfo.fromPlatform()`'s global cache; only validated metadata is cached.
  The affected request fails locally with `APP_METADATA_UNAVAILABLE`, not an incomplete
  version that might trigger strict server rejection. It never marks update-required
  or clears the session, and does not block startup. Login/order error mapping
  provides Arabic retry/restart guidance.
- `CoverageController` is shared across customer order submission, explicit retry
  and settings return. Opening the app, login/registration/restoration, navigating
  customer screens and returning from the background never start coverage or
  location work: a check starts only inside a new order submission, or when the
  user taps retry on a coverage failure. It follows the persisted customer role
  and session generation; captain sessions never request coverage/location.
  Concurrent checks and permission prompts are deduplicated. Old-session results
  cannot authorize a new session's order or overwrite its coverage status.
- Each check first POSTs `{}` to `/client/coverage-check`. `DISABLED` allows
  ordering without requesting location permission. Only `400 LOCATION_REQUIRED`
  proceeds to foreground permission and a bounded position-stream subscription.
  The subscription ignores unusable fixes and is cancelled after the first
  valid fix, error, 60-second deadline,
  session invalidation, disposal or backgrounding, invoking native location stop
  rather than merely timing out a Dart future. Permission-dialog `inactive`
  transitions do not cancel acquisition; paused/hidden/detached states do.
  Offline, unknown/malformed responses and lookup failures do not imply outside
  coverage, disabled enforcement, maintenance or an obsolete app.
- Every new SHOPPING/SHIPPING submission, including an existing repository retry,
  obtains its own fresh fix and coverage check, then adds `location` containing
  `latitude`, `longitude`, `accuracy`, UTC `capturedAt`. It never reuses the banner's
  previous fix; only a live-stream timeout takes one best-effort OS last-known
  read, still under the same gates. Local checks accept accuracy up to 2.5 km and
  fixes up to 15 minutes old, matching the API; they still reject nonpositive
  accuracy, malformed coordinates and fixes over 30 seconds in the future.
  Server geometry/accuracy and final order enforcement remain authoritative.
- Only NEW order submission is blocked. Browsing, checkout forms, existing orders,
  cancellation, support, profile and logout remain available. The checkout banner
  stays hidden until a check starts. Arabic banners and error messages distinguish
  outside coverage, uncertainty, denied permission, location disabled, offline and
  service failure, with retry/settings actions. Returning from settings after an
  explicit retry checks once. For an order submission the original request stays
  pending during location acquisition; after the API confirms `AVAILABLE`, the
  existing data source sends it immediately. Back, leave or cancellation stops
  the active location stream and prevents the POST; browsing retries never
  replay an order. After 10 seconds of a live acquisition, the screen advises
  the customer to move toward a street-facing window or open area. Location
  retries repeat with a one-second pause until success or cancellation. For iOS
  global Location Services being off, the banner gives the manual path Settings >
  Privacy & Security > Location Services and no misleading switch button. Per-app
  permission settings retain their own settings button.
  Coverage 403 is never a forced-update signal. The existing exact
  `403 FORBIDDEN / Invalid Token` contract remains the update signal.
- `CoverageCheckHost` presents a full-screen Arabic location check on every order
  check; it never starts one during startup, login, browsing or resume. Splash,
  login, captain sessions, maintenance and mandatory updates do not start any
  location work. The compact screen uses the bundled
  `assets/lottie/Map location on smartphone.json` animation while checking and
  respects reduced-motion settings. Playback loops its first 60 frames because
  Flutter does not evaluate the export's `loopOut()` expressions; the original
  asset is unchanged. No animation network request is needed.
  The enlarged checking illustration stays visible for at least three seconds;
  this is presentation-only and does not delay location work or order submission.
  Disabled coverage, session changes and blocking app gates bypass that minimum.
  Permission denial, location services off, poor accuracy, connection failures
  and outside coverage have distinct messages and retry/settings guidance.
- An order check (`CoverageController.checkForOrder`) keeps the original
  submission pending during location/coverage verification. On `AVAILABLE`,
  the existing data source sends the order immediately. `LOCATION_REQUIRED`
  retries continue until success or cancellation. Back, leave or session
  invalidation cancels it before any POST and the form receives
  `CoverageOrderCancelled`.
- Coverage checks that do not belong to an order only update the banner/screen;
  they never replay an order. Failure screens can be dismissed to browse or
  return to the unchanged form. The router stays mounted; ordinary and
  predictive Android back cannot pop the form during the check. Disabled
  enforcement allows ordering without requesting permission; an order check
  still waits for the send confirmation, while a browsing check dismisses
  without claiming the location was verified. Existing banners retain status
  afterward.
- Android declares coarse/fine foreground location only. iOS declares
  `NSLocationWhenInUseUsageDescription` and the geolocator pod's
  `BYPASS_PERMISSION_LOCATION_ALWAYS=1`. No background location permission,
  background location mode, foreground-service tracking, persistent position feed, saved
  coordinates or request-body logging was added. Existing push background mode
  is unrelated and unchanged. Update store privacy disclosures before publication.

Deploy the reviewed server endpoints/additive schema with policies disabled before
publishing this app. Do not enable order enforcement or reject legacy versions
until compatible apps are reachable. If the endpoint is missing or unavailable,
new ordering fails closed with retry messaging, not a fallback location bypass.
API policy activation, migration and store publication require separate approval.

Targeted offline verification (no `.env` asset or real HTTP/position provider):

```bash
flutter test --no-pub --no-test-assets test/app_policies_test.dart
```

Tests that render bundled images/lottie need the asset bundle, so
`--no-test-assets` fails them with image errors. In a checkout without the
private `.env`, temporarily drop only the `.env` line from `pubspec.yaml`,
run `flutter test --no-pub <file>`, then restore `pubspec.yaml`.

Manual Android/iOS device acceptance is still required: real login/registration
and cold restoration, disabled policy with no prompt, precise/approximate and
denied/permanently denied permissions, location services off, settings return,
outside/boundary/inside positions, network loss, background/resume, account switch,
fresh SHOPPING/SHIPPING submission and final server rejection. Confirm installed
release version/build headers (without logging credentials or coordinates), layout
with large Arabic text, and that existing-order/support/profile/logout flows remain
usable. Mock tests and static analysis do not establish native permission behavior,
geographic correctness, store approval or end-to-end production readiness.

## Client Orders

- Home loads ads and three recent orders. History fetches pages of 20 with load-more and pull-to-refresh. Order creation, cancellation, foreground FCM and app resume signal the shared history store to reload lists; there is no socket/GPS tracking feed.
- New internal shipping uses the child-order contract below; external routes (`from`/`to`) retain the existing `ShippingCubit` form and payload. Legacy single-shipment orders remain readable.
- Shipping entry asks for a role first (`ShippingTypeSelectionScreen`) and immediately opens `ShippingScopeScreen` at `/customer/shipping_request/scope`. That first wizard step, `المكان فين`, uses the two internal/external image cards. Both scopes then use a four-step wizard (scope → parties → shipment with route or shipments with delivery → review) with a progress bar and next/previous footer, plus per-step tours. Sender-mode external parties is titled `بيانات المستلم` and shows only the receiver card; the sender name/phone/address stay auto-filled from the saved profile and are still submitted. Receiver-mode external parties is titled `بيانات الراسل` and shows only the sender card. The external footer contains only the `السابق`/`التالي`/`تأكيد الشحن` buttons, with no pricing summary or retry text. Shipment type is a selection-only `DropdownMenu` (tap to pick from the list, no typing or filtering), while the external place picker stays searchable; both menus share the same field style, cap their visible list at five rows and scroll normally. Phone/system back moves one wizard step back and only leaves the wizard from its first step. Receiver mode hides COD and submits `collectedPrice: "0.00"`; internal receiver mode keeps one shipment. External route selection shares the shipment step as a single-place picker, not a reversible route pair. The fixed hub is `بيلا`: only configured places connected to Bila are listed, and receiver mode submits the selected outside place as `from` with `to` fixed to `بيلا`; sender mode is the inverse (`from = بيلا`, `to = selected place`). There is no pickup/dropoff swap or direction control. Known current gap: changing the selected place clears the recipient controllers; in receiver mode those are the hidden own-profile details, so the receiver sheet may need to be completed again. Internal keeps its address form, vehicle and collection fields on the shipments/delivery step.
- Shopping groups item names, numeric quantities and units by `shopName`. When the admin manages store names for a category, item entry requires choosing one from `GET /client/stores` (active only, each with a server-computed `isOpen` flag) and the cart groups by that store name; the picker shows a green dot for open stores and a red dot with a `مغلق الآن` label for closed ones, which are disabled from selection (and adding to the cart re-checks the open state). A category without managed names keeps grouping by the category title, and custom `اخرى` places keep their typed name. A local-only `category` tag keeps same-named stores of different categories apart. The item-entry screen uses a pale-green surface and white cards with compact Cairo type: a store picker card with a black title, outlined white field and in-field tinted storefront icon chip, a product card, equal 50/50 quantity/unit columns and a purchases card, keeping the legacy place field when no store names exist. Each fixed category loads `GET /client/products?category=...` and keeps the active rows in a 24-hour per-category `SharedPreferences` cache; typing shows up to eight Arabic-normalized suggestions with product thumbnails, while free text remains allowed; choosing a suggestion shows its 30dp thumbnail at the start of the field (the search icon stays at the end), and editing or clearing the name removes it. Product images use the existing cached-network-image disk cache, load when shown or added, render fully inside their square thumbnail on a pale tint (no cropping), and fall back to the category icon when the product is absent or its image fails. Cart rows and order details show the same local `imgUrl` thumbnail when available; the image is never sent to the API, so older or remote-only orders use the icon. Inputs and card actions are 48dp high with tighter padding, and the quantity controls are 32dp circles inside 48dp touch targets with the value centered between them, plus on the right and minus on the left. The product action is a full-width `إضافة للقائمة`. The dark-green footer `متابعة إلى السلة` saves the place, and the purchases card separates `في السلة` from `منتجات جديدة`; home category cards show a badge with the number of cart rows for that category. The item-entry tour has five steps: store (managed names only), item name, quantity/unit, add-to-list and continue-to-cart; it waits up to three seconds for the store load and skips the store step while loading, on failure or when the category has none. Cart items and notes persist locally; the cart reuses the compact purchases-row component, keeps the saved profile recipient without an editable card, and opens a compact fallback sheet only when the profile and a locally corrected checkout fallback are both invalid. The captain-confirmation note sits above the store list. The footer `تأكيد الطلب` and promo `تطبيق` actions use the item-entry dark-green CTA with white text, and the promo action matches the code field's actual height. Shared `AppDialog` primary actions, including the add-to-cart `اذهب للسلة` dialog, use the same dark-green CTA; destructive actions remain red. The cart tour has two steps: review the compact store rows and confirm the order. The quoted checkout amount is the delivery fee, not a priced merchandise total; the UI says the captain confirms merchandise costs with the customer. Completed shopping details show each shop's captain-entered paid amount plus a `ملخص المشتريات` card with purchases, delivery and the combined total; shops without a recorded amount show `غير مسجل` and the combined total stays unavailable.
- Pricing comes from `/client/pricing`: `shopping` tiers by shop count, `internal` prices and `external` routes. Missing relevant pricing blocks submission. `PricingCubit` normally memoizes its first success; the new internal form can explicitly retry missing pricing. This is not a live subscription to admin changes.

| Contract | Exact shape/meaning |
| --- | --- |
| `POST /order/client` legacy/shopping common fields | `orderType`, `deliveryCost`, `receiverName`, `receiverPhone`, optional `notes` / `promoCode`. The app formats money as decimal strings |
| Shopping fields | `orderType: "SHOPPING"`, `receiverAddress`, `shops: [{shopName, items: [{itemName, quantity, unit}]}]` |
| Legacy shipping fields | `orderType: "SHIPPING"`, capitalized `ShippingType: "INTERNAL"` or `"EXTERNAL"`, capitalized `ShipmentType`, `collectedPrice`, `senderName`, `senderPhone`, optional `senderAddress`; internal `receiverAddress` or external `from`/`to` |
| Legacy/shopping creation result | IDs/discriminator only: `orderId`, `type`, and `shoppingOrderId` or `shippingOrderId`. The app seeds provisional detail from the submitted form |
| `GET /order/client?page=1&limit=20` | `data.orders` plus `data.pagination` (`total`, `page`, `limit`, `totalPages`); rows have `id`, `formattedOrderId`, `status`, capitalized `DeliveryCost`, recipient/captain details and inline shipping fields or `shops` |
| `PATCH /order/client/cancel` | `{orderId: "<id>"}`; client UI only offers cancellation for `PENDING` orders |
| `GET /client/check-promo` | **JSON request body** `{promoCode}`, not query parameters; valid result has numeric `data.discount`. New internal shipping sends only the promo code, not a client-priced fee |
| `GET /client/shop/status` | API reads `shoppingOrderId` from the request body. The app instead sends it as a query parameter, so this call is incompatible (HTTP 400). Current detail screens primarily use inline shop-status data from history |
| `GET /client/products?category=...` | Active products for `SUPERMARKET`, `PHARMACY`, `VEGETABLES`, `RESTAURANT` or `NUTS`, ordered by id: `{id, category, name, imgUrl}`. The app caches each category locally for 24 hours; `imgUrl` is local display data and is not part of the order payload |
| `GET /client/ads` | Ad list with absolute `imgUrl`; display both current local-storage URLs and older external image URLs |
| `GET /client/cusomer-service` | Support contact; the spelling `cusomer` is the API contract, not a client typo to fix alone |

Order status is `PENDING`, `IN_PROGRESS`, `IN_OFFICE`, `COMPLETED` or `CANCELLED`.
`IN_OFFICE` is still active for the customer. Unknown values are shown as received
rather than invented transitions. There are no persisted `ACCEPTED`, `PICKED_UP`
or `ON_THE_WAY` statuses and no customer "received" confirmation endpoint.

### New Internal Shipments

The API and required schema were deployed on 2026-10-05 at approximately 13:01 UTC,
initially with creation disabled. Creation was separately activated at 13:15 UTC
with `INTERNAL_SHIPMENTS_ENABLED=true` after the user confirmed compatible
customer/captain/admin installations and older versions blocked. This is
user-reported rollout confirmation, not independent store/device verification;
committed/pushed source alone does not establish installed binaries. Application
publication and distribution remain manual/user-managed and were not performed
here. See the canonical
[`../../deploy/internal-shipments.md`](../../deploy/internal-shipments.md#creation-activation)
for the backend contract and activation record.

- `GET /client/shipping-vehicles` returns standard `data: {enabled, vehicleTypes}`. The form uses only distinct offered types with Arabic labels. Disabled/missing endpoints and empty catalogs block new internal creation; network failures have an explicit retry, never a legacy-payload fallback.
- `POST /order/client` sends `{orderType:'SHIPPING', ShippingType:'INTERNAL', senderName, senderPhone, senderAddress, vehicleType, shipments, promoCode?, location?}`. Each child is `{receiverName, receiverPhone, receiverAddress, notes, collectedPrice}`; `notes` is the required description and collection is a decimal string. No `ShipmentType`, parent receiver or client delivery-price fields are sent.
- The form starts with one numbered card and permits 1..6 children. The outlined add action labeled `ابعت شحنة لعميل آخر` (border, icon and label in `primaryDark`) remains visible; a seventh attempt shows `وصلت للحد الأقصى للشحنات في الطلب` without losing drafts. Sender/pickup and the required exact vehicle are common to the order; children cannot be edited after confirmation.
- Preview uses integer cents: unit fee times child count, promo once on the total, final amount rounded half-up to a cent (10.05 x 3 less 10% = 27.14). Collection is independent. Creation returns `{orderId,type,shippingOrderId,DeliveryCost,vehicleType,shipments}`; the returned price and child IDs/sequences are authoritative and cached. There is no distinct price-change error; preview pricing may be stale.
- USER history adds flat `vehicleType` and `shipments`. Children retain `{id,sequence,receiverName,receiverPhone,receiverAddress,notes,collectedPrice,status,deliveredAt}` and immutable numbering even if delivered out of order. Home/history retain two price decimals for child orders; legacy formatting/cache decoding remains supported. Details walk existing history pages rather than an invented single-order endpoint; failed reads label creation-time snapshots as stale.
- After successful confirmation, and on fresh PENDING details, the reminder `رقّم شحناتك قبل وصول الكابتن` tells customers to write each fixed number on its parcel before pickup. History/details show child progress and collection totals. Cancellation remains PENDING-only and partial delivery is rejected by the server.
- Submission uses the existing fresh, session-fenced coverage/location check. Catalog/coverage retry does not replay a POST. No silent new-flow creation retry is added; the activation record's user confirmation is not independently observed native-device or cross-app E2E acceptance.

Focused offline check: `flutter test --no-pub --no-test-assets test/internal_shipping_test.dart`.

## Captain Workflow

- `DriverSessionCubit` owns `availableOffers` (plus `availableOffer` as the primary offer), `activeOrders` (plus `activeOrder` as the primary active order), local completed snapshots and the availability toggle. A fresh login attempts to set server availability false. A restart can restore cached state; it is not a fresh-login reset.
- The normal timer is **30 seconds**. While available/idle it fetches offers; while active it reconciles active assignments and any additional offers up to the configured per-captain limit. Pull-to-refresh is also available. `GET /order/captain` returns `data: {captainId, order, orders}` (`order` is the oldest active/pending assignment for backward compatibility; `orders` is the full list). The app also tolerates non-map/null `data`.
- Captain order fields include `order_id`, `orderStatus`, `DeliveryCost`, shipping fields or nested `shoppingDetails.shops`. Current API returns both `PENDING` offers and the captain's `IN_PROGRESS` orders. Old comments saying active recovery/status reads do not exist are obsolete.
- `GET /captain/status` reads `{currentStatus}`; `POST /captain/status` writes `{currentStatus: boolean}`. The app disables the toggle while any active order is held.
- `POST /order/captain/accept`, `/reject`, `/delivered` and `/on-the-way` accept an optional `{orderId}` body (defaulting on the server to the oldest matching assignment when omitted). Accept returns `{orderId, status, captain}`. Rejection attempts immediate reassignment to another captain in the API; it does not depend solely on an open admin panel.
- Shopping collection sends `POST /order/captain/shop/status` with `{shopOrderId: "<id>"}` and receives `status: "COMPLETED"`. The screen also maintains a local per-order `shopSequence` checklist before opening the completion page.
- The shop WhatsApp action shares order text only for ordinary shops. When a shop order contains a prescription image, Android opens that pharmacy's WhatsApp chat with the image and order text ready; the captain confirms sending in WhatsApp. Other platforms/devices fall back to the pharmacy chat with the order text and temporary prescription link.
- `/on-the-way` sends a notification only; the order stays `IN_PROGRESS`. Delivering internal shipping or shopping completes the order. Delivering external shipping moves it to `IN_OFFICE`; admin confirmation finishes that flow. Both free the captain on success.
- Earnings use `GET /captain/stats`, `data.statsByPeriod` (`period`, `totalOrders`, `totalDeliveryCost`). The local completed-order list is not the authoritative earnings ledger.

## Offline And Push

Offline support is read-only snapshots, not a queued-write/sync engine.
`ConnectivityCubit` checks device connectivity, not API reachability. History and
captain statistics fall back to `CacheStore` after a failed request only when the
device is marked offline; ads additionally load a persisted list and disk-cached
images. Details can fall back to locally created order snapshots. Pricing is
in-memory. Not every screen blocks writes offline; failed writes must not be
treated as proof of a server state change.

FCM subscribes to `all_users`, requests permission, caches the device token and
syncs it through `/auth/refresh-fcmtoken` on login/session restore/token refresh.
Foreground messages nudge customer history; displayable messages also create a
local notification on Android channel `tawseel_default` and enter the local inbox.
The background handler writes inbox data through `SharedPreferences`. The inbox
is capped at 100 entries per user ID, with a separate anonymous bucket; it is not
a server inbox. Captain offers still depend on polling, not an FCM order stream.

There are no `getInitialMessage`, `onMessageOpenedApp` or local-notification tap
routing handlers. Do not promise that tapping a push opens an order. Background
delivery and inbox synchronization are platform-dependent and need device tests.

The iOS project includes `remote-notification`, production `aps-environment`, and
a native foreground presentation override in `AppDelegate.swift`, alongside Dart
local notifications. The APNs-token waiting/retry alternative in `FcmService` is
commented out. Validate first-install permission/token registration, foreground
presentation, background/terminated delivery and inbox catch-up on a signed
physical device. Source entitlements and a successful archive alone do not prove
APNs/Firebase/provisioning or App Store readiness.

## Known Limits

These are source-review limitations, not fixes included in this documentation:

- Customer history/detail, captain-stat caches and cart items are not consistently user-scoped or cleared on logout. Do not assume account switching or deletion removes private local snapshots.
- Going offline while available cancels the captain poll timer; toggling available after reconnect currently does not restart it. Assignment failures can also clear an active order without confirmed cancellation/reassignment.
- `ActiveOrderStore` currently omits `collectedPrice` and `senderAddress` when serializing a captain order; restoring it loses those fields.
- Accept recovery still relies on the cached offer and can treat a repeated offer after an error as active. The returned accepted order ID is not propagated through the repository.
- Customer details now walk history pages until found or exhausted; deep history can require multiple requests. Failed reads can show explicitly labelled creation-time snapshots; no single-client-order detail endpoint is currently called or exposed.
- The standalone shop-status request uses `queryParameters` in `lib/features/customer_history/data/datasources/order_remote_datasource.dart:64`, while the API reads `req.body` in `../../src/modules/client/controllers/order.controller.ts:8`. The query-only call receives HTTP 400 instead of a status list; this is separate from the inline shop-status data returned in history.
- The maintenance recovery probe posts an empty body to `/auth/refresh-token`. The API mounts `/auth` **before** maintenance middleware, so this probe cannot establish recovery. A 400 from it must not be read operationally as maintenance ending.

Build compatibility is separate from maintenance: the API's `/api` gate returns
403 with `error: "FORBIDDEN"` and exact `message: "Invalid Token"` for a rejected
app token. The app enters an undismissable update route on that exact response.
A 503 with `error: "SERVICE_UNAVAILABLE"` enters the maintenance route, whose
current recovery check runs every 20 seconds. Auth routes are not maintenance-gated;
`/health` and `/auth/app-check` are not maintenance-readiness probes.

## Release Workflows

The [Android Play release review](docs/android-play-release-review.md) records
the October 4 display/insets and adaptive-layout fixes, preserved shrinker
configuration, verification, and remaining Flutter-embedding/device checks for
the recommendations reported against release 9 / version 1.0.2.

Release dispatch, signing and publication require separate approval. The following
describes scripts, not actions to execute during a review:

| Workflow | Current behavior |
| --- | --- |
| `release-android.yml` | Ubuntu, Flutter 3.41.9, release AAB. Manual upload defaults off; Play track `0820` is closed testing, `production` requests a full rollout using `status: completed` |
| `release-ios.yml` | macOS, latest-stable Xcode, Flutter 3.41.9, signed IPA/export options. Manual TestFlight upload defaults off; it is not automatic App Store publication |

Android pins AGP 9.0.1, Gradle 9.1.0 (checksum-verified distribution), Kotlin
2.3.20 and Java/Kotlin target 17. Release code and resource shrinking remain
enabled; AGP 9 enables optimized resource shrinking by default, so no
`android.r8.optimizedResourceShrinking` opt-in is needed. Keep the existing
`android.builtInKotlin=false` and `android.newDsl=false` compatibility settings
while Flutter/plugins use the legacy Kotlin plugin and Android DSL. These flags
do not disable resource optimization. Flutter, Dart dependencies, signing and
keep rules are unchanged by this toolchain upgrade.

Before publishing this upgrade, verify a release AAB on a supported Android
builder and device-check notification resources, Firebase/background handling,
secure storage, preferences and WebView. Configuration checks or compiling
Flutter's Gradle plugin alone do not verify release R8 output or clear Play
Console recommendations; those require the new artifact and Play analysis.

Local verification on 2026-10-03 compiled Flutter 3.41.9's Gradle plugin in an
isolated Gradle 9.1.0/JDK 17 workspace. The main app's Gradle script compiled and
its release-shrinking, Kotlin JVM-target and package-identity assertions passed,
but configuration stopped because this ARM64 host has no Android SDK. No full
Android plugin-graph verification, release AAB or device check was completed.

Both accept `v*.*.*` tag pushes or manual dispatch. Version names come from the
tag (leading `v` removed) or `version_name`; build numbers use that workflow's
`github.run_number`. Check store monotonicity before upload: rerunning a workflow
reuses its build number.

Both manual workflows write `app_token` **verbatim**, without adding a prefix,
and persist the resulting configuration back to the shared `ENV_FILE` repository
secret even when publication is disabled. This affects later Android and iOS
runs and needs coordination with the API compatibility gate. No token values
belong in this document.

Both workflows actively configure `actions/upload-artifact@v4`: Android uploads
the release AAB and iOS uploads the IPA, with seven-day retention and an error if
files are missing. These steps also apply to tag/manual builds without store
publication; they exclude loose secret files and hidden files, but the app itself
still bundles client configuration. Neither workflow publishes a GitHub Release.
Neither currently runs tests, analysis or DI codegen. Configuration alone does not
prove a successful upload or an available artifact.

Required configuration is referenced by name in the workflows: shared `ENV_FILE`
and manual-run `ADMIN_GH_TOKEN`; Android keystore/password/alias secrets (the
workflow does not restore `GOOGLE_SERVICES_JSON`); iOS distribution
certificate/password and provisioning profile secrets. iOS optionally restores
`IOS_GOOGLE_SERVICE_INFO_PLIST`, otherwise
uses the tracked configuration. Play and TestFlight uploads additionally require
their respective service-account/App Store Connect secrets. Never print or commit
these materials. Android falls back to debug signing when local `key.properties`
is absent; such a release build is not publishable.

## Verification

Do not run or generate full test suites unless explicitly requested. Run only
single targeted test files if needed.

Examples for a configured development checkout, choosing only the relevant file:

```bash
flutter test test/core/cache/cache_store_test.dart
```

```bash
flutter test test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart
```

Other focused coverage exists for OTP/auth data sources and Cubits, profile
serialization/session races, address autofill, history pagination, model mapping,
shipping/cart behavior, update gates, refresh UI and tours. These use mocks;
they do not establish live dispatch, WhatsApp delivery or mobile push behavior.
The captain-session test currently covers offline state changes, not full
reconnect/assignment recovery. The FCM test covers the absent-token path, not APNs.

For this documentation review, only source/document consistency and Git diff/scope
checks were performed. No tests, analyzer, dependency installation, codegen,
Android/iOS build, store workflow or authenticated/live API flow was run. Flutter,
Dart, Java and Xcode commands were not available in the review shell.

## Cross-Repo Work

The API (`../..`) and admin app (`../admin-app`) are independent repositories;
the parent ignores `.related_apps`. Read each repository's own guide before work
there, preserve unrelated changes, and keep app/API deployment approvals separate.
Coordinate changes to OTP steps and casing, app-token rollout, profile limits,
prices/promos, assignment and status semantics, image URLs and push behavior.
In particular, database order-ID resets and local caches need an explicit plan;
never assume an old device snapshot identifies a newly created order safely.
Do not use real customer orders or reserved review identities for unapproved tests.

## Focused Handoff: 2026-09-30

Only contradictory setup, self-deletion and CI descriptions were refreshed here;
the September 20 review is not a new full audit. See the agent guide's
[focused handoff](tawseel_client_driver_app_agents.md#focused-handoff-2026-09-30)
for verified source references, OTP/proof timing and refresh-expiry semantics.
Captain self-deletion removal in `325722e` is pushed source (local `HEAD` and recorded
`origin/main` agree), not verification of a mobile release. No tests, builds,
service commands, production flows or release actions were run for this update.
