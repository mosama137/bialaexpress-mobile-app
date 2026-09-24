# Apple App Store Review Readiness Report — Tawseel

**Date:** 2026-09-04 (UTC)
**App:** Tawseel / 3alsaree3 (ع السريع بيلا)
**Bundle ID:** `com.express.biala`
**Version audited:** `1.0.1+3` (`pubspec.yaml:19`)
**Platform:** Flutter 3.41.7 / Dart 3.11.5 — iOS deployment target 15.0 — Xcode 26.3
**Category:** `public.app-category.shopping` (`project.pbxproj`)
**Scope:** UI (Human Interface Guidelines), Security, Privacy / Permissions / Signing / Store metadata
**Method:** Static audit only. No source edits. No TestFlight / device run. Evidence cited as `file:line`.

---

## 0. App Description

**Tawseel / 3alsaree3 (ع السريع بيلا)** is a dual-role Arabic-only, light-mode, portrait-only iPhone commerce / delivery app (Flutter, `lib/app.dart:41`, `lib/main.dart:15-18`).

* **Customers:** Home image carousel with dots + two primary actions **شحن (Shipping)** and **كشك (Kiosk)** + recent orders preview. Shipping form with Inside / Outside radio (Outside reveals destination field). Kiosk flow with store dropdown + dynamic item list (name/qty/remove). Read-only checkout with Confirm, order tracking timeline Pending → Accepted → On the way → Delivered, history, order details, notifications inbox, profile, pricing, customer-service card (`tel:` + WhatsApp).
* **Drivers (Captains):** Available toggle (must disable while busy), orders feed with distinct Kiosk vs Shipping cards, expandable order details, active-order card with Picked Up → Delivered actions, dashboard / earnings / history filterable by day/week/month, profile.
* **Platform:** Phone + password / OTP auth, Firebase Cloud Messaging push (`all_users` topic + per-user token), backend `https://3lasreabiala.vercel.app/api/v1`, privacy policy WebView `https://3lasreabiala.vercel.app/privacy` (`lib/core/network/api_endpoints.dart:6-7`).
* **Localization:** Arabic RTL globally, `Locale('ar','AE')` enforced (`lib/app.dart:45`), Cairo variable font (`pubspec.yaml:126-129`).

Source context: `tawseel_client_driver_app_agents.md:10-18,45-58`, `lib/app.dart`, `lib/main.dart`, `lib/core/router/app_router.dart`.

---

## 1. Verdict Summary

| Area | Verdict | Notes |
|------|---------|-------|
| UI / HIG (§2) | **WARN — likely pass with notes, polish gaps** | No dummy content. Risks: light-only, Material-only on iOS, Safe Area gaps, a11y / Dynamic Type gaps, forced splash delay, update dead-end. |
| Security (§3) | **WARN — acceptable posture, hygiene gaps** | HTTPS-only, no ATS bypass, tokens in Keychain, logs hardened. Risks: PII in UserDefaults, residual data on logout/delete, `.env` bundled, no pinning/obfuscation. |
| Privacy / Permissions / Signing / Metadata (§4) | **FAIL — must resolve before submit** | Blockers: `aps-environment=development`, missing `ITSAppUsesNonExemptEncryption`, `PreciseLocation` manifest mismatch, empty iOS update URL. |

No finding in this report alone guarantees rejection or approval. Apple review is manual. FAIL items are expected reviewer questions or technical failures in TestFlight / production.

---

## 2. UI — Human Interface Guidelines

Reference: Apple HIG (Layout, Navigation, Modality, Dark Mode, Accessibility, Launch). App Store Guidelines §2.1 (Completeness), §4.0 (Design).

### 2.1 PASS findings

* No `lorem` / `TODO` / `FIXME` / `example.com` rendered UI. Only internal `_placeholderSessionUser` stub in `auth_cubit.dart:37,40,166`, not rendered.
* Real assets: `logo.png`, `onboarding_1..3.json`, category SVGs. No shipped dummy content.
* RTL intent is strong: per-screen `Directionality(rtl)` (~20 files), phone/OTP correctly `Directionality(ltr)` (`login_screen.dart:196`, `register.dart:225`, `otp_input_field.dart:84,101` with `AutofillGroup + oneTimeCode`, paste handling).
* Loading / empty / offline system exists: `network_state_view.dart:11`, `cached_data_banner.dart:20`, `offline_banner.dart:19`, `shimmer.dart:8` with 2s minimum delay. Used in history, order details, driver earnings/dashboard, notifications empty, maintenance terminal + 20s poll.
* Navigation structure is sound: `GoRouter` + `StatefulShellRoute.indexedStack` preserves tab state, maintenance-first redirect, onboarding → login guards (`app_router.dart:52-391`).
* Forms use `SingleChildScrollView`, `FocusNode` chains, `textInputAction next/done` (login, register, `shipping_request.dart:57-64`, `shop_cart.dart:54-56`).

### 2.2 WARN / FAIL findings (findings only)

**2.2.1 Dark Mode — HIG violation, not standalone rejection**
* Finding: Light enforced explicitly. `app.dart:44 themeMode: ThemeMode.light`, `app_theme.dart:13 brightness: light`, no `darkTheme`, no `CupertinoThemeData`. All colors fixed light hex (`app_colors.dart:9-49`), dialogs/snackbars/shimmer fixed white.
* Review impact: iOS Dark Mode setting has no effect. Apple prefers Dark Mode support but does not reject solely for light-only.

**2.2.2 Material-only on iOS — feel, not function**
* Finding: Zero `Cupertino*` / adaptive widgets (only `GlobalCupertinoLocalizations` delegate). All `AlertDialog` (`app_dialog.dart:23`, `api_client.dart:222`), floating `SnackBar`, `BottomNavigationBar`, `CircularProgressIndicator`, `RefreshIndicator`, `Checkbox`, `InkWell` ripple. Detail routes use default `MaterialPage`, no `CupertinoPageTransition` / swipe-back parity. `register_screen.dart:90-94` bypasses `go_router` with `Navigator.push(MaterialPageRoute(WebViewScreen))`.
* Review impact: Functions, but feels Android-native. Not a Guideline 4.0 rejection alone; polish note.

**2.2.3 Layout / Safe Area**
* Finding: `gradient_scaffold.dart:22-42` provides no `SafeArea`. All 6 consumers inherit the gap: order details, shop category, shop cart, shop item entry, shipping request, shipping type selection.
* Finding: `notifications_screen.dart:77`, `webview_screen.dart:39`, `otp_verify_screen.dart:34`, `reset_password_flow_screen:89` — bottom scroll padding can sit under home indicator. `customer_layout_screen:101`, `driver_layout:53` delegate Safe Area to tabs. `branded_app_bar.dart:15,25-30` custom 116pt header exceeds iOS 44+52 guidance; large-text clipping risk.
* Finding: Pervasive hardcoded sizes (100+ hits: `splash:51:256`, `login:136:220`, skeleton `ShimmerBox(90x22)`). Responsive exceptions only in onboarding (`LayoutBuilder clamp 180-320`) and tour tooltip. Portrait lock masks iPad split-view risk but iPad fullscreen portrait shows whitespace.
* Review impact: Guideline §2.1 risk on notched devices / home-indicator overlap if reviewer tests on physical iPhone.

**2.2.4 Accessibility / Dynamic Type**
* Finding: Zero `Semantics` / `MergeSemantics`. Icon-only buttons (bell/cart, back arrows, visibility toggles, steppers) have no `semanticLabel`; only `tooltip:` in profile screens. Decorative blur/Lottie not excluded from semantics.
* Finding: Fixed `fontSize 11-57` everywhere (`splash:124:57`, `branded_app_bar:78:18`). Fixed heights (`actionCard:165`, OTP box 56, onboarding button 54). `app_tour_tooltip.dart:238-243` clamps `maxScaleFactor:1.15` with comment acknowledging large-font breakage. Touch targets <44pt: `customer_service_card:147,162 36px`, `register:281 24x24 Checkbox`, dots 8x8.
* Finding: No `HapticFeedback`. `Dismissible(endToStart)` in `notifications:136` may feel inverted in RTL. Home carousel `Timer.periodic(4s)` (`home_screen:62`) with no background pause / accessibility pause. Contrast: hint `0xFFC2C9B4` on white ~1.8:1, fails 4.5:1; tab unselected `withAlpha(120)` faint.
* Review impact: Accessibility is HIG, rarely sole rejection, but VoiceOver / XXXL audit will show truncation.

**2.2.5 Keyboard / Forms**
* Finding: No `keyboardDismissBehavior.onDrag`, no `ensureVisible` for 8-field shipping / cart submit buttons, no `resizeToAvoidBottomInset` override. All `TextField`, not `TextFormField`; no `validator / errorText / helperText` — errors via red border + `AppSnackbar`. No `autofillHints` for name/phone (OTP only).
* Review impact: Usability note, not blocker.

**2.2.6 Launch / Splash**
* Finding: `splash_screen.dart:27-31` forces 2.5s delay then `go('/onboarding')` with router redirect bounce for logged-in users (double flicker). 57pt brand title with no `FittedBox` overflows SE 320pt. `BackdropFilter blur sigma32` heavy on old iPhones. Dots/Lottie ignore Reduce Motion. Native `LaunchScreen.storyboard` is plain white + centered `LaunchImage`; `LaunchImage.imageset/*.png` are 68B placeholders.
* Review impact: Forced delay violates “launch instantly” HIG; white launch looks unfinished but is not a rejection.

**2.2.7 Error / Empty / Update lock**
* Finding: `home_screen:121,221` carousel empty + `CachedNetworkImage errorWidget: SizedBox.shrink` renders silent blank 16:9 + dots. Maintenance screen has no support link. `api_client.dart:215-264` non-dismissable update lock with only “تحديث الآن”; on iOS `APP_STORE_URL` is empty (`api_client.dart:277 return`) so dialog is a dead-end with no escape — reviewer trap. `PopScope(canPop:false)` in customer layout, shop cart/item entry, maintenance is correct for checkout but reviewer checks for escape.
* Review impact: Dead-end update dialog is the highest UI rejection risk in this section if triggered during review.

---

## 3. Security

Reference: App Store Guidelines §5.1 (Data), ATS, secure storage best practice.

### 3.1 PASS findings

* **Transport is HTTPS-only:** `baseUrl=https://3lasreabiala.vercel.app/api/v1` (`api_endpoints.dart:6-7`). No `http://` API calls in `lib/` (only OFL.txt, SVG doctypes, lock hashes). External launches are `https://wa.me/`, `https://play.google.com/`, `market://` with fallback (`api_client.dart:275-298`, `customer_service_card.dart:73-76`).
* **ATS enforced:** `Info.plist:1-65` contains no `NSAppTransportSecurity` / `NSAllowsArbitraryLoads`. Android manifest comment explicitly keeps cleartext off.
* **Auth transport correct:** `Authorization: Bearer` per-request (`api_client.dart:68-73`), 401 single-retry via interceptor-free `_refreshDio` (`api_client.dart:115-136,323-366`), `ADMIN/SUBADMIN` blocked with generic message (no role oracle). Logout order is server-first then local clear (`auth_cubit.dart:145-159`).
* **Tokens in Keychain:** `auth_token`, `refresh_token` via `FlutterSecureStorage` (`token_storage.dart:1-30`, wired `register_module.dart:11`).
* **Logging hardened:** No `LogInterceptor`. All `debugPrint` gated by `kDebugMode`; refresh logs presence only (`token present: bool`). Android release strips `Log.d/v/i` (`proguard-rules.pro:17-23`).
* **Permissions minimal:** Zero `NS*UsageDescription` in `Info.plist` — correct today (no camera/location/contacts/mic/photo; ad images are `https` only). No `permission_handler` / `ATT` / `IDFA`.

### 3.2 WARN / FAIL findings (findings only)

**3.2.1 Sensitive PII in unencrypted `SharedPreferences` (UserDefaults)**
* Finding: `user_id, user_full_name, user_phone_number, user_role` (`storage_service.dart:11-19,46-58`); `shop_cart` JSON + recipient name/phone/address/notes persisting across restart (`storage_service.dart:60-95`); `customer_service_phone` cache; push inbox `received_notifications_<userId>` titles/bodies (max 100) (`notification_store.dart:50-61,118-153`, written from bg isolate); full order detail `orders_history_detail` with receiver/sender names, phones, addresses, notes (`orders_history_store.dart:22,53-56`); captain active/completed orders with same PII (`active_order_store.dart:20-23,36-78`); generic `offline_cache_<key>` (`cache_store.dart:20-25`).
* Review impact: Guideline §5.1.1 data-minimization / protection note. UserDefaults is backed up and jailbreak-readable; Keychain-level data is not the issue, prefs PII is.

**3.2.2 Residual data on logout / account delete**
* Finding: `clearSession():106-111` removes only id/name/phone/role — leaves cart, recipient, service-phone cache, notifications, history detail, offline cache, collected shops. Customer `deleteAccount/logout` clears tokens + FCM + session only; driver adds `ActiveOrderStore` but same residuals. `FcmService.clearTokenOnLogout():158-164` POSTs empty token requiring still-valid auth; `all_users` topic subscription persists regardless.
* Review impact: Guideline §5.1.1(v) account-deletion hygiene question.

**3.2.3 `.env` bundled as asset — not a secret**
* Finding: `.env:1` single line `APP_TOKEN=v1.0.1.21`. `pubspec.yaml:91-94` ships `.env` as Flutter asset, extractable from IPA (`flutter_assets/.env`). `x-app-token` sent on both Dio instances (`api_client.dart:39-42,56-59`); mismatch triggers fatal 403 lock (`api_client.dart:93-106`). `.gitignore:57-58` untracked in git, but bundling negates secrecy. `GoogleService-Info.plist` API key committed (normal for Firebase, must be bundle-restricted).
* Review impact: Not an Apple rejection, but posture must be treated as version-gate, not secret.

**3.2.4 No pinning / hardening / obfuscation**
* Finding: No `badCertificateCallback / SecurityContext / pinning` (0 hits, system trust store only). No jailbreak/root, screenshot, Frida, DeviceCheck/App Attest, `FLAG_SECURE` (0 hits). `FlutterSecureStorage()` uses platform defaults (no `ThisDeviceOnly`, no `encryptedSharedPreferences` hardening). iOS UserDefaults included in iCloud backup by default. No `--obfuscate --split-debug-info` wired in CI; Android has minify/shrink (`build.gradle.kts:62-76`), iOS strings remain recoverable.
* Review impact: Acceptable for commerce app; do not claim anti-tamper. No direct rejection.

**3.2.5 WebView / URL handling**
* Finding: `webview_screen.dart:24-32` `JavaScriptMode.unrestricted`, no allow-list, no `onNavigationRequest` block, no SSL/error handling (relies on WKWebView defaults). Only caller today is privacy-policy `https` URL (safe), but widget accepts arbitrary URL. `tel:` launches fire-and-forget without `canLaunchUrl` / error UI (5 call sites).
* Review impact: Guideline §5.1 note if future URLs load untrusted content with full JS.

**3.2.6 Push behavior notes**
* Finding: `subscribeToTopic('all_users'):32,84-88` on every install regardless of login — logged-out devices reachable. `willPresent [.banner,.sound,.badge]` (`AppDelegate.swift:18-24`) combined with local `show()` (`fcm_service.dart:166-191`) double-presents in foreground. `Timer.periodic(30s)` token refresh (`api_client.dart:144-147`) runs even backgrounded.
* Review impact: Must be disclosed as operational notifications; battery / UX note.

---

## 4. Privacy, Signing, and Store Metadata

### 4.1 Privacy manifest — mismatch (FAIL)

* Finding: `PrivacyInfo.xcprivacy:1-96` present and bundled. `NSPrivacyTracking=false`, `TrackingDomains=[]`, collected `Name, PhoneNumber, PreciseLocation, OtherUsageData` (all Linked, AppFunctionality), accessed APIs `UserDefaults CA92.1, FileTimestamp C617.1, DiskSpace E174.1, SystemBootTime 35F9.1` — correct coverage for Flutter/Firebase/secure_storage/shared_prefs/cache. SDK manifests auto-bundled via CocoaPods.
* Finding (blocker): `PreciseLocation` declared but app links no location plugin (`Geolocator / CLLocation` 0 hits, not in `Podfile.lock`) and requests no location permission. Addresses are user-typed (`receiverAddress, routeFrom/To`). Apple will query this mismatch, and nutrition labels will mismatch.
* Nutrition disclosure needed in App Store Connect: Contact Info (Name/Phone/Address), Identifiers (User ID, FCM Device ID), Usage Data, Purchases/order history. `all_users` is first-party, consistent with `Tracking=false`.

### 4.2 `Info.plist` — missing keys (FAIL/WARN)

* Verified present: `CFBundleDisplayName/Name=ع السريع بيلا`, `UILaunchStoryboardName`, `UIMainStoryboardFile`, iPhone + iPad portrait-only, `SupportsMultipleScenes=false`, `LSRequiresIPhoneOS=true`.
* Verified missing (zero hits in `ios/`): `ITSAppUsesNonExemptEncryption`, `UIBackgroundModes`, any `NS*UsageDescription`, `LSApplicationQueriesSchemes`, `NSAppTransportSecurity` (correctly absent), `CFBundleURLTypes`, `BGTaskSchedulerPermittedIdentifiers`.
* Finding: Missing `ITSAppUsesNonExemptEncryption` forces export-compliance questionnaire on every submit. Missing `UIBackgroundModes=remote-notification` means `content-available:1` background pushes will not wake the app (foreground + tap-through work without it).

### 4.3 Signing / entitlements (FAIL)

* Finding: `Runner.entitlements:5-6` hardcoded `aps-environment=development`. `project.pbxproj` uses `Automatic` signing, team `T4TR27WR66`, `CODE_SIGN_IDENTITY=Apple Development` in all configs. Release archive must show `production`; otherwise pushes fail in TestFlight / review.
* Finding: `INFOPLIST_KEY_CFBundleDisplayName=ع  السريع بيلا` (double space) in all 3 configs vs `Info.plist:10` single space — pbxproj wins, will display double-space. `TARGETED_DEVICE_FAMILY` effective iPhone-only; keep `~ipad` orientation harmless but store screenshots/metadata must be iPhone-only unless iPad intended.
* Finding: No `ExportOptions.plist`, no `fastlane/`, only `.github/workflows/release-android.yml` — iOS release is manual.

### 4.4 Icons / launch / version

* Finding: `AppIcon.appiconset/Contents.json` full set + `Icon-App-1024x1024@1x.png` (669KB) present — marketing icon OK. `MARKETING_VERSION=1.0.1`, `CURRENT_PROJECT_VERSION=$(FLUTTER_BUILD_NUMBER)=3`, bundle `com.express.biala` matches `GoogleService-Info.plist:12` (`PROJECT_ID=bialaexpress-b8834`, analytics disabled).
* Finding: Launch is plain white (placeholder `LaunchImage` 68B) — not a rejection, looks unfinished. Dart + plist both lock portrait — consistent.

### 4.5 iOS update path broken (FAIL)

* Finding: `.env` ships only `APP_TOKEN`; `APP_STORE_URL` / `PLAY_STORE_URL` read in `api_client.dart:277,293` are empty on iOS, so force-update dialog silently does nothing on iOS (dead-end noted in §2.2.7).

### 4.6 Store metadata still required outside repo

* Finding: Arabic store description, screenshots (iPhone 6.7"/6.5"), support URL, privacy-policy URL (`https://3lasreabiala.vercel.app/privacy`), age rating, contact-info / location / usage nutrition labels, APNs Auth Key in Firebase console, Push capability on App ID — none verifiable in repo; must be confirmed in App Store Connect before submit. Ready-to-paste values are provided in §5.

---

## 5. App Store Connect — Bundle ID + Listing (Ready to Paste)

Use this section when creating the Identifier + App record. Values match the audited binary so review does not flag a mismatch.

### 5.1 Bundle ID registration (Apple Developer → Identifiers)

* **Type:** Explicit App ID (not Wildcard)
* **Bundle ID:** `com.express.biala`
* **Description:** `Tawseel - 3alsaree3 Customer and Driver`
* **Team ID:** `T4TR27WR66` (matches `project.pbxproj:506`)
* **Capabilities to enable:** Push Notifications only. Do NOT enable Location, Camera, HealthKit, Associated Domains, App Groups — none are used (`Info.plist` has zero `NS*UsageDescription`).
* **SKU (App Store Connect, internal, never shown):** `tawseel-biala-001`
* **Primary bundle display name on device:** `ع السريع بيلا` (single space — fix double-space in `project.pbxproj:509` before archive)

### 5.2 New App record (App Store Connect → My Apps → +)

* **Platform:** iOS
* **Name:** `ع السريع بيلا` (30-char limit — 12 chars, OK)
* **Primary Language:** Arabic (U.A.E. / Egypt storefront shows Arabic; add English localization as secondary)
* **Bundle ID:** select `com.express.biala`
* **SKU:** `tawseel-biala-001`
* **Primary Category:** Shopping (`public.app-category.shopping`)
* **Secondary Category:** leave empty (do not set Food & Drink / Navigation — triggers extra review)
* **Content Rights:** confirm you own/have rights to logo, onboarding Lottie, ad banners served from `https://3lasreabiala.vercel.app`

### 5.3 App Information

* **Subtitle (30 chars max):** `شحن وكشك لحد باب البيت`
* **Content Rights / Age Rating:** No objectionable content, no gambling, no user-generated unmoderated content. Orders contain user-typed addresses/notes only. Expect **4+**. Answer Honestly: Gambling No, Contests No, Unrestricted web No (WebView is privacy-policy `https` only), Messaging is order-support only (`tel:` + `https://wa.me/`).
* **Support URL:** `https://3lasreabiala.vercel.app/support` (must be live before submit — maintenance screen currently has no support link)
* **Marketing URL (optional):** `https://3lasreabiala.vercel.app`
* **Privacy Policy URL (required, §5.1.1):** `https://3lasreabiala.vercel.app/privacy` (must match in-app `api_endpoints.dart:7`)

### 5.4 Description — Arabic (Primary, 4000 chars max, paste as-is)

```
ع السريع بيلا — تطبيق الشحن والمشاوير السريعة للعملاء والكباتن.

للعملاء:
• اطلب شحن داخل أو خارج منطقتك من فورم واحد سريع.
• اطلب من الكشك: اختار المتجر، ضيف أصنافك بكمياتها، وراجع حسابك قبل التأكيد.
• تتبع طلبك لحظة بلحظة: قيد الانتظار، تم القبول، في الطريق، تم التوصيل.
• سجل طلباتك، تفاصيل كل طلب، إشعارات فورية، وأسعار واضحة.
• تواصل مع خدمة العملاء بمكالمة أو واتساب من داخل التطبيق.

للكباتن:
• زر متاح واحد لاستقبال الطلبات، وبيتقفل تلقائياً وانت مشغول بطلب نشط.
• فيد منفصل لطلبات الكشك والشحن ببطاقات مميزة وتفاصيل كاملة.
• إدارة الطلب النشط من الاستلام لحد التسليم، وسجل أرباح يومي وأسبوعي وشهري.
• إشعارات فورية بالطلبات الجديدة وحالة التوصيل.

التطبيق بالعربية بالكامل، مصمم للسرعة والبساطة، مع دفع وتسجيل آمن برقم الموبايل وكلمة السر ورمز تحقق OTP.
```

### 5.5 Description — English (Secondary localization)

```
3alsaree3 Biala — fast shipping and kiosk delivery for customers and captains.

Customers:
• Request local or out-of-area shipping from one fast form.
• Order from the kiosk: pick a store, add items with quantities, review before confirm.
• Live tracking: Pending, Accepted, On the way, Delivered.
• Order history, full details, instant notifications, clear pricing.
• Call or WhatsApp customer service in-app.

Captains:
• One Available switch, auto-disabled while on an active order.
• Separate Kiosk vs Shipping feed with full details.
• Manage active order to delivered, daily/weekly/monthly earnings.
• Instant push for new orders.

Arabic-first, fast and simple, secure phone + password + OTP sign-in.
```

### 5.6 Keywords / Promo / What's New (paste)

* **Keywords (100 chars max, comma-separated, no spaces after commas — Arabic storefront):**
  `شحن,توصيل,كشك,مندوب,طلبات,دليفري,مشاوير,بيلا,ع السريع`
* **Promotional Text (170 chars max, editable without new version):**
  `اطلب شحن أو من الكشك في دقيقة — تتبع مباشر لحد باب البيت. الكباتن: افتح متاح واستقبل طلباتك فوراً.`
* **What's New v1.0.1 (English + Arabic for review):**
  `Initial iOS release: customer shipping + kiosk ordering, live tracking, driver availability and earnings, push notifications, Arabic RTL. / أول إصدار iOS: طلبات شحن وكشك، تتبع مباشر، واجهة كباتن بالأرباح، إشعارات فورية، ودعم عربي كامل.`

### 5.7 Privacy / Review notes (paste into App Review Information)

* **Data collection disclosure (must match `PrivacyInfo.xcprivacy` + Nutrition Labels):** Name, Phone Number, User-typed Addresses, Order contents/history, Device push token. No precise GPS collected (remove `PreciseLocation` from manifest before submit or reviewer will ask). No tracking (`NSPrivacyTracking=false`).
* **Sign-in required:** Provide a sandbox customer account + sandbox driver account + test OTP (e.g. `01XXXXXXXXX / password`) in Review Notes. Backend must accept them on the review build pointed at `https://3lasreabiala.vercel.app/api/v1`.
* **Notes to reviewer:** `App is Arabic-only by design (locale ar-AE enforced). Light mode only. iPhone portrait only. Push uses Firebase; APNs key configured for production. Support: [phone/WhatsApp].`
* **Export compliance:** App uses standard HTTPS only, no custom encryption → answer `ITSAppUsesNonExemptEncryption = NO` (add the key to `Info.plist` to skip the questionnaire).

---

## Appendix — Evidence Index (no fix code per request)

* Identity: `pubspec.yaml:19`, `ios/Flutter/Generated.xcconfig:7-8`, `project.pbxproj:516,710,745`, `GoogleService-Info.plist:12`, `api_client.dart:285`
* Plist/entitlements/delegate: `ios/Runner/Info.plist:1-65`, `Runner.entitlements:5-6`, `AppDelegate.swift:18-24`, `PrivacyInfo.xcprivacy:1-96`
* UI: `lib/app.dart:40-53`, `lib/main.dart:13-30`, `app_router.dart:52-391`, `app_theme.dart:10-68`, `app_colors.dart:9-49`, `gradient_scaffold.dart:22-42`, `branded_app_bar.dart:15,25-30`, `splash_screen.dart:27-31,42-183`, `home_screen.dart:62,121,221`, `api_client.dart:215-264,277`
* Security: `api_endpoints.dart:6-7`, `api_client.dart:37-73,93-106,115-168,323-366`, `token_storage.dart:1-30`, `storage_service.dart:11-111`, `notification_store.dart:50-173`, `orders_history_store.dart:22,53-56`, `active_order_store.dart:20-98`, `webview_screen.dart:24-32`, `fcm_service.dart:22-191`, `.env:1`, `pubspec.yaml:91-94`

*End of report — findings only, no edits made.*
