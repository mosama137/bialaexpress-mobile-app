# UI Responsiveness Audit

Source inventory, fixes and automated verification, 2026-10-05. Paths are
relative to the mobile repository. **S = source-audited**, not device-verified.
The source audit/fix pass and final automated verification are complete.
This is not a release, deployment or compiled-binary record.

## Routes

Authority: `lib/core/router/app_router.dart`. All **22 paths** are listed:
**20 screen builders and two redirects**. No `GoRoute.name` values are declared.
`F/` below expands to `lib/features/`; `W/` expands to `lib/core/widgets/`.

| Status | Path | Screen / source |
| --- | --- | --- |
| S | `/splash` | `SplashScreen`: `F/splash/presentation/views/splash_screen.dart` |
| S | `/onboarding` | `OnboardingScreen`: `F/onboarding/presentation/views/onboarding_screen.dart` |
| S | `/login` | `LoginScreen`: `F/auth/presentation/views/login_screen.dart` |
| S | `/maintenance` | `MaintenanceScreen`: `F/maintenance/presentation/views/maintenance_screen.dart` |
| S | `/update-required` | `UpdateRequiredScreen`: `W/update_required_screen.dart` |
| S | `/notifications` | `NotificationsScreen`: `F/notifications/presentation/views/notifications_screen.dart` |
| S | `/customer` | **Redirect only** to `/customer/home` |
| S | `/customer/home` | `HomeScreen`: `F/customer_home/presentation/views/home_screen.dart` |
| S | `/customer/history` | `HistoryScreen`: `F/customer_history/presentation/views/history_screen.dart` |
| S | `/customer/profile` | `ProfileScreen`: `F/customer_profile/presentation/views/profile_screen.dart` |
| S | `/customer/shipping_type` | `ShippingTypeSelectionScreen`: `F/customer_shipping/presentation/views/shipping_type_selection_screen.dart` |
| S | `/customer/shipping_request` | `ShippingRequestScreen`: `F/customer_shipping/presentation/views/shipping_request_screen.dart`; boolean `extra` selects external (`true`) or internal (default `false`) |
| S | `/customer/shop` | `ShopCategoryScreen`: `F/customer_shop/presentation/views/shop_category_screen.dart` |
| S | `/customer/shop/items` | `ShopItemEntryScreen`: `F/customer_shop/presentation/views/shop_item_entry_screen.dart`; category string or `ShopItemEntryArgs` for existing-place editing |
| S | `/customer/shop/cart` | `ShopCartScreen`: `F/customer_shop/presentation/views/shop_cart_screen.dart` |
| S | `/customer/order_details/:id` | `OrderDetailsScreen`: `F/customer_order_details/presentation/views/order_details_screen.dart` |
| S | `/driver` | **Redirect only** to `/driver/home` |
| S | `/driver/home` | `DriverDashboardScreen`: `F/driver_dashboard/presentation/views/driver_dashboard_screen.dart` |
| S | `/driver/earnings` | `DriverEarningsScreen`: `F/driver_earnings/presentation/views/driver_earnings_screen.dart` |
| S | `/driver/profile` | `DriverProfileScreen`: `F/driver_profile/presentation/views/driver_profile_screen.dart` |
| S | `/driver/order_details/:id` | `ActiveOrderDetailsScreen`: `F/driver_order_details/presentation/views/active_order_details_screen.dart` |
| S | `/driver/order_details/:id/complete` | `OrderCompletionScreen`: `F/driver_order_details/presentation/views/order_completion_screen.dart` |

Two additional shell widgets own retained tab navigation, not additional paths:

| Status | Source | Surfaces |
| --- | --- | --- |
| S | `F/customer_layout/presentation/views/customer_layout_screen.dart` | `CustomerLayoutScreen`: branded greeting, notification/cart badges, tour help, offline strip, home/history/profile tabs, back-to-home and exit confirmation |
| S | `F/driver_home/presentation/views/driver_layout_screen.dart` | `DriverLayoutScreen`: branded greeting, notification badge, offline strip, home/earnings/profile tabs, session snackbar |

Shopping, shipping and detail pages use the root navigator outside the tab
shells. Audit shell and root-page insets separately.

## Secondary And Hidden UI

| Status | Surface / source | Reachability and variants |
| --- | --- | --- |
| S | `_PhoneEntry` in `F/auth/presentation/views/login_screen.dart` | Default `/login` body; phone form, send/busy/error |
| S | `F/auth/presentation/views/otp_verify_screen.dart` | `OtpVerifyScreen` inside `/login`, not a separate route; digits, countdown, resend, sending/verifying/errors |
| S | `F/auth/presentation/views/register_screen.dart` | `RegisterScreen` inside `/login`; name/address, consent, busy state, privacy link |
| S | `F/customer_shipping/presentation/views/internal_shipping_screen.dart` | `InternalShippingScreen` for `extra: false`; form and same-route `_confirmation` after creation, numbering reminder, sender/vehicle/totals, child cards/history CTA |
| S | `_LegacyShippingRequestScreen` in `F/customer_shipping/presentation/views/shipping_request_screen.dart` | Reachable external form. Its old internal conditional branches are not selected by the current dispatcher |
| S | `W/webview_screen.dart` | Privacy `WebViewScreen` pushed from registration with `MaterialPageRoute`; native web content, title/back and loading overlay |
| S | `W/coverage_check_host.dart`, `W/coverage_check_screen.dart` | Full-screen overlay above the still-mounted router; startup versus ordering, focus/semantics blocking, back handling, retry/return/continue |
| S | Home `tourPreparing` overlay | Blocking preparation card in `F/customer_home/presentation/views/home_screen.dart`, separate from the spotlight tour |
| S | Nine guided tours | IDs and implementation paths below; no independent routes |

Coverage presentation branches: `idle`, `checking`, `available`, `disabled`,
`outside`, `uncertain`, `denied`, `deniedForever`, `locationOff`,
`locationRequired`, `offline`, `unavailable`, `metadataUnavailable`,
`sessionEnded`. The host suppresses/dismisses `idle`, `disabled`, `sessionEnded`;
do not count these as ordinary persistent overlay screens. Include reduced
motion, animation fallback, settings return and original-order success delay.

These three files are **source-audited orphans**, with no production route/import
found; layout fixes do not make them reachable:

- `F/customer_home/presentation/views/home_kiosk_screen.dart`: `HomeKioskScreen` placeholder.
- `F/customer_home/presentation/views/home_shipping_screen.dart`: `HomeShippingScreen` placeholder, not current shipping.
- `F/onboarding/presentation/views/onboarding_screen_legacy.dart`: old duplicate `OnboardingScreen`, renamed from `onboarding_screen old.dart` to satisfy filename lint; production routing is unchanged.

No separate pricing, support, pharmacy-image-picker, password-reset, captain
registration/deletion, live-map or notification-detail screen was found. Pricing
and support are embedded; all seven shop categories share item entry.

## Feature And State Checklist

All rows are **S**. The checklist includes private builders and inline states,
not just top-level widgets. Loading/empty/error/offline/cached/busy states apply
where implemented; listing a state does not assert a completed device test.

| Feature | Grouped surfaces and forms |
| --- | --- |
| Entry/auth | Splash animation/decorations; all three onboarding pages, illustration fallback, indicators, Skip/Next/final CTA; phone, six-digit OTP/paste/autofill/resend, name/multiline address/consent; keyboards and errors |
| Global gates | Maintenance copy/retry/spinner/back block; update copy/store CTA/failure snackbar; coverage variants above |
| Home | Carousel/images/indicators/no-ads; `_buildActionCard`, `_buildActivityCard`, `_RecentActivitySkeleton`; recent empty/data; refresh, coverage, tours |
| History | Filters/chips, shopping/legacy shipping/numbered shipment cards, captain calls, pending cancel, reminder/compact children, pagination/retry, cached banner, `_HistorySkeleton`, tour |
| Customer detail | Flat summary/status; sender/receiver/route/vehicle/collection/captain/date/fee; shopping shops/items/status; internal child cards/reminder/calls; `_sectionCard`, `_buildInfoRow`, `_buildDataCard`, `_OrderDetailsSkeleton`; refresh/error/tour |
| Customer profile | `_buildInfoCard`, `_ProfileSkeleton`; long name/phone/address, both editors, support, logout spinner, customer deletion/error, tour |
| Shipping selection/external | Selection cards; route/pickup/dropoff/type dropdowns; sender/receiver name/phone/address; notes, promo/apply/clear, optional collection; validation, pricing/retry, footer/submit, coverage, tour |
| Internal shipping | Shared sender name/phone/pickup; 1..6 removable child forms with recipient name/phone/address/notes/collection; add-limit feedback; catalog loading/error/disabled/no-fleet/vehicle dropdown; promo; totals/validation/submit; confirmation |
| Shop category/items | Seven category cards from `F/customer_shop/presentation/shop_categories.dart`; new/existing/custom-place modes; place/product/quantity/unit fields; draft/existing item cards, increment/decrement/delete; add-to-cart confirmation, footer, tours |
| Cart | Empty/non-empty/multi-place; edit/remove place/item, quantity controls; recipient name/phone/address, note, promo, fee/discount; validation/submit/coverage/tour |
| Captain dashboard | Availability checking/updating/offline/failed/confirmed; unavailable/no-offer/error messages; offer accept/reject/busy; active shopping/legacy shipping/numbered shipments; refresh, delivery/call/details actions |
| Captain detail | Missing order; restricted offer versus accepted details; shopping collection checklist, collection pending/busy/done/error; shipping route/contact/info cards; accept/reject/on-the-way/delivery; numbered child controls/progress |
| Captain completion | Missing order; `OrderInfoCard` plus delivery action/confirmation; alternative numbered-shipment branch |
| Captain earnings/profile | Period/stat cards, long amounts/counts, cache/loading/error/refresh; profile cards/editors/support/logout/busy/error, no self-deletion |
| Notifications | Empty/list, long title/body/date, swipe-delete background, undo snackbar, responsive Clear All and confirmation |

## Shared Widgets

Complete **26-file** checklist under `lib/core/widgets/` (each **S**):

| File | Components / variants |
| --- | --- |
| `app_content.dart` | `AppContent`, safe area/readable width |
| `gradient_scaffold.dart` | `GradientScaffold`, background/app-bar/content insets |
| `auth_form_layout.dart` | `AuthFormLayout`, back control/scrollable form |
| `checkout_layout.dart` | `CheckoutLayout`, pinned/scrolling footer, resize/focus/scroll continuity |
| `branded_app_bar.dart` | `BrandedAppBar`, text-scaled height, compact actions/greeting/badges |
| `section_card.dart` | `SectionCard`, title/icon/children |
| `app_logo.dart` | `AppLogo` |
| `app_input_decoration.dart` | `appInputDecoration`, hints/field appearance |
| `otp_input_field.dart` | `OtpInputField`, wrapped LTR digits/autofill/focus/disabled |
| `resend_countdown_timer.dart` | `ResendCountdownTimer`, countdown/enabled/disabled |
| `edit_name_dialog.dart` | `showEditNameDialog`, `_EditNameDialog`, name/address/validation/keyboard |
| `app_dialog.dart` | `AppDialog.confirm`, ordinary/destructive/secondary action |
| `app_snackbar.dart` | `AppSnackbar`, success/error, short-window/keyboard behavior |
| `app_loading_indicator.dart` | `AppLoadingIndicator`, inline/button/full-area |
| `app_refresh_indicator.dart` | `AppRefreshIndicator`, sliver pull/release/loading/retraction |
| `shimmer.dart` | `AppShimmer`, `ShimmerBox`, `MinimumLoadingDelay` |
| `network_state_view.dart` | `NetworkStateView`, loading/error/empty/retry and sliver contexts |
| `cached_data_banner.dart` | `CachedDataBanner`, timestamp/retry |
| `offline_banner.dart` | `OfflineBanner` |
| `coverage_banner.dart` | `CoverageBanner`, status/retry/hidden states |
| `coverage_check_host.dart` | `CoverageCheckHost`, navigation observer/pop entry |
| `coverage_check_screen.dart` | `CoverageCheckScreen`, all presentation statuses |
| `customer_service_card.dart` | `CustomerServiceCard`, loading/error/phone/WhatsApp/dial controls |
| `internal_shipment_card.dart` | `ShipmentNumberingReminder`, `InternalShipmentCard`, compact/full/status/action |
| `update_required_screen.dart` | Mandatory-update gate/store failure |
| `webview_screen.dart` | Privacy WebView/loading/back |

Both captain reusable files are **S**, under
`lib/features/driver_order_details/presentation/widgets/`:

- `order_info_card.dart`: `OrderInfoCard`, info/contact rows.
- `captain_shipments_card.dart`: `CaptainShipmentsCard`, shared sender/progress, numbered recipients/calls/status/delivery controls and per-child busy/error/confirmation.

## Dialogs And Tours

All **12 `AppDialog.confirm` call sites** are S: customer shell exit; customer
account deletion; history cancellation; cart place removal; cart item removal;
item-entry go-to-cart choice; notification Clear All; captain dashboard delivery;
captain detail shop collection; captain detail delivery; completion delivery;
numbered-child delivery. The four editor variants are customer/captain name and
address. Include validation, cancel/save, long labels and keyboard-open layout.

Dropdowns: external route/pickup/dropoff/shipment type, internal vehicle, shopping
unit. Other feedback: shared snackbars, notification Undo, update store-error
snackbar, WebView loading, native permission prompts/notification banners. No
application-defined bottom sheets, drawers or date/time pickers were found.

All nine tour IDs are **S**:

| ID | Targets |
| --- | --- |
| `home_screen_tour` | Shipping/shopping actions |
| `history_screen_tour` | Filters/order details |
| `profile_screen_tour` | Support/edit name |
| `order_details_screen_tour` | Status/conditional call |
| `shipping_type_screen_tour` | Internal/external choices |
| `shipping_request_screen_tour` | Route/pickup/dropoff/sender/receiver/shipment/confirm |
| `shop_category_screen_tour` | Category selection |
| `shop_item_entry_screen_tour` | Product/quantity/add to cart |
| `shop_cart_screen_tour` | Review/recipient/confirm |

UI outside `lib/features/` and `lib/core/widgets/` is also S:

- `lib/app.dart`, `lib/main.dart`: app host, locale/theme, coverage overlay, system UI.
- `lib/core/tour/app_tour_tooltip.dart`, `app_tour_help_button.dart`, `app_tour_mixin.dart`, `app_tour_controller.dart`, `app_tour_step.dart`: spotlight/tooltips, replay, scope, geometry; `AppTourTrigger` remains unused outside its declaration/example.
- `lib/core/theme/app_theme.dart`, `app_colors.dart`, `order_status_colors.dart`: typography, contrast, status styling.
- `lib/core/network/api_client.dart`, `maintenance_notifier.dart`, `update_required_notifier.dart`: global snackbar/navigation/gates.
- `lib/core/services/coverage_controller.dart`, `fcm_service.dart`, `notification_store.dart`, `app_tour_service.dart`: status copy, permissions/settings, native notification presentation, inbox/tour state.
- Native sources below. Test-only `_TourScreen` and `_ReplayScreen` live in `test/core/tour/app_tour_tooltip_test.dart` and `app_tour_replay_test.dart`; these are not production destinations. Generated registrants/build caches are not authored UI.

## Source Fix Summary

Observed in the current Git diff; not a claim that every widget needed a change:

- Reflowed narrow/large-text rows into wrapping or stacked cards, promo/quantity controls and actions; relaxed fixed CTA heights and dropdown item sizing across customer and captain flows.
- Made short-window content, profiles, missing/error states and captain completion/actions scrollable; improved long order/contact/item/notification text and loading skeleton layouts.
- Scaled app bars and branded shell headers, rearranged actions without remounting navigation controls, and preserved readable text instead of shrinking titles in affected screens.
- Improved RTL back affordances, phone/quantity LTR handling, action tooltips and 48-pixel touch targets; notification deletion now removes the dismissed row before awaiting storage, clamps Undo insertion and checks mounting after Clear All.
- Bounded/scrollable snackbars and tour cards account for short windows and keyboard insets; tour actions can stack and whole-card scrolling preserves access in very small remaining space.
- Confirmation and profile-editor actions join the content scroll when the keyboard leaves insufficient height. The inset matrix exposed and verified these fixes without changing return values, validation or text-controller ownership.
- Kept Cairo and the light palette; added readable dark foregrounds on green buttons, darker status labels without changing status fills, stronger hints/navigation/spinners and earnings-card contrast. No global text-scale suppression was added.
- Repaired test fixtures for current coverage/installed-app metadata, shared state/DI, rich history details and directional back widgets. Initial failures included fixture drift; the final full suite passes without removing or skipping tests.

## Native Source Scope

- Android remains edge-to-edge in `lib/main.dart`, without a Dart orientation lock. `android/app/src/main/AndroidManifest.xml` has resizable activity, `adjustResize` and orientation/keyboard/font-scale/screen configuration changes. `MainActivity.kt` remains a plain Flutter activity.
- Android inset/launch sources: `android/app/src/main/res/values/styles.xml`, `values-night/styles.xml`, `values/colors.xml`, `values-v26/colors.xml`, `values-v29/colors.xml`, `drawable/launch_background.xml`, `drawable-v21/launch_background.xml`. Debug/profile manifests add no display override; SDK levels come from Flutter in `android/app/build.gradle.kts`.
- **Current iOS source supersedes the earlier inventory:** all Runner configurations in `ios/Runner.xcodeproj/project.pbxproj` target family `1,2`. `ios/Runner/Info.plist` keeps iPhone portrait-only and permits all four iPad orientations. The Dart iOS orientation override was removed from `lib/main.dart`.
- `ios/Runner/AppDelegate.swift`, `SceneDelegate.swift`, `Base.lproj/Main.storyboard` and `Base.lproj/LaunchScreen.storyboard` cover native host/notification/launch UI; no custom native inset override was identified.
- Shared inset boundaries remain `AppContent`/`GradientScaffold`, auth safe areas, shell bottom navigation, checkout layout and tour overlay geometry. iPad rotation/multitasking declarations are source only: no compiled binary or device acceptance is established.

## Verification Matrix And Limits

The passing tests cover the following matrix slices, **not a proven Cartesian
product of every route, state, device and text scale**. The shared matrix includes
320x568, 360x640, 360x800, 393x873, 412x915, 430x932, 480x1040, 600x960,
800x1280, 1024x1366, 1366x1024 and 568x320 at baseline and enlarged text where
applicable. It loads the bundled Cairo font and uses Arabic RTL.

| Dimension | Cases represented / acceptance checklist | Status |
| --- | --- | --- |
| Narrow portrait | Width 320; heights 568/640; long content and reachable controls | Automated cases passed |
| Short landscape | 568x320, 640x320 and 640x360; smaller residual keyboard windows | Automated cases passed |
| Tablets/resizing | Matrix above plus 1024x768, 1200x800, 1280x800; resize continuity/readable width | Automated cases passed |
| Typography | Scale 2, with baseline cases where supplied; Arabic RTL/Cairo, LTR numbers, wrapping and touch targets | Automated cases passed |
| Keyboard/insets | Auth and profile editors, checkout, snackbar/tours; simulated bottom/side insets, focus/scroll continuity | Automated cases passed; real IME/system bars pending |
| Contrast | Selected text/button/status pairs assert 4.5:1; outlines/loading foreground assert 3:1, with translucent fills composited | Nine tests passed; not full visual/accessibility certification |
| Feature states | Offer/active/missing orders, 1..6 shipments, collection/delivery states, empty/error/cache, forms/dialogs/tours | Source-audited; fixture coverage varies |
| Native | Android gesture/three-button/cutout/split-screen; iPhone portrait and iPad rotation/multitasking; native WebView/permissions | Compiled/device verification outstanding |

Test entry points include `test/core/widgets/{responsive_matrix,responsive_shared_widgets,contrast_styles,android_display_layout,checkout_layout,edit_name_dialog,otp_input_field,resend_countdown_timer,update_required_screen}_test.dart`,
`test/core/tour/{app_tour_tooltip,app_tour_replay}_test.dart`,
`test/captain_ui_test.dart`, `test/captain_shipments_test.dart`,
`test/{shipping,internal_shipping,shop,address_autofill,app_policies}_test.dart`,
and feature responsive tests under `test/features/{auth,customer_home,customer_order_details,notifications,onboarding,splash}/`.
Existing history/profile/earnings screen tests complement these. Braces denote
path groups, not a test command or authorization to run a suite.

Environment and evidence boundaries:

- The repository `.env` asset is absent (filename-only check; no secret read). Normal asset bundling cannot be assumed to work unchanged. The coordinator's isolated scratch runner omits **only that asset declaration**; no secret is copied and production configuration is not synthesized. The real checkout's declaration is not removed by this documentation task.
- Android SDK/build tools are reported absent; iOS compilation is blocked on this Linux host. Widget/platform mocks are not native builds or device E2E.
- Final independent review found no remaining introduced source regressions. A header breakpoint initially remounted an awaiting notification action; stable `Flex` children, a mounted guard and a passing resize regression address it.
- No production API calls, OTPs, orders, service restarts, deployment, app publication, dependency updates or commits were performed for this audit.

### Final Results

- Flutter 3.41.9 / Dart 3.11.5: `flutter analyze --no-pub` in the real checkout reported **0 errors, 1 warning, 0 infos**. The sole warning is the absent private `.env` asset. The same analysis in the isolated test workspace reported **No issues found**. The repository manifest and lockfile are unchanged.
- `flutter test --no-pub --concurrency=2 --reporter expanded` in `/tmp/opencode/mobile-full-audit-ukAF3P`: **604 passed, 0 failed, 0 skipped, 47 files**. Includes the final source/fixture revisions, 64 matrix cases, nine contrast cases, and the header navigation-state regression.
- Machine-readable results: `/tmp/opencode/mobile-full-audit-ukAF3P/results-final-verified.json`. Complete expanded output: `/home/ubuntu/.local/share/opencode/tool-output/tool_10ca46c0b001xEApqElGPNmg3e`.
- `git diff --check` passed. iOS plist passed XML/property-list parsing; family/orientation keys were checked. This does not compile or validate an iOS release.
- Android build unavailable: no Android SDK/Java/Gradle toolchain. iOS build unavailable on Linux. No signed or unsigned application artifact was produced.

### Remaining Acceptance

- Physical Android/iPhone/iPad rendering, real status/navigation bars and cutouts, Dynamic Island, IME/autofill, floating keyboards, rotation/multitasking and native WebView content require device or emulator acceptance.
- TalkBack/VoiceOver, nonlinear system font scaling, pressed/focused color states, image content and all possible dynamic-data combinations are not certified by widget tests. Flutter's existing `BottomNavigationBar` caps label scaling internally; its standard semantics and touch targets were retained rather than replacing navigation.
- Background notification routing, timed splash accessibility and pre-existing backend/session/business limitations documented in the developer guide are not resolved by a UI audit.
