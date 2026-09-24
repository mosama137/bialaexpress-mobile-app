# Initial App Flow Implementation Plan & Log

## Overview
This document logs the implementation of the initial app flow for the "ع السريع" (Tawseel) application, adhering strictly to the Clean Architecture, MVVM with Cubit, Light Mode ONLY, Arabic RTL, and `#8BC34A` primary color rules defined in `agents.md`.

**Implemented Flow:** `/splash` → `/onboarding` → `/login` → `/customer` or `/driver`

---

## Completed Tasks & Changes

### 1. Theme and Core Infrastructure
* **Created `lib/core/theme/app_colors.dart`**: Centralized all design colors (e.g., `#8BC34A` primary, `#3E6A00` primaryDark, etc.) to maintain a clean styling hierarchy.
* **Modified `lib/core/theme/app_theme.dart`**: Switched theme to Material 3, applied custom colors, centralized Cairo Arabic typography, and set default styling for primary/outlined buttons.
* **Modified `pubspec.yaml`**: 
  * Added `google_fonts` package dependency to support the global Cairo Arabic font.
  * Added `flutter_launcher_icons` dev dependency for app icon generation.
  * Declared the `assets/images/logo.png` image asset.
* **Launcher Icon Asset**: Copied the stopwatch logo image to `assets/images/logo.png` and ran the `flutter_launcher_icons` generator to overwrite Android and iOS launcher icons.
* **Android & iOS Configurations**: Changed the display name / application labels to `ع السريع` in `AndroidManifest.xml` and `Info.plist`.
* **Modified `lib/app.dart`**: Updated the `MaterialApp` title to `ع السريع`.

### 2. Routing Configuration (`lib/core/router/app_router.dart`)
* Reworked `GoRouter` navigation to support multiple shells:
  * `/splash` as the starting location.
  * `/onboarding` for the PageView guide screen.
  * `/login` for the role-based mock credentials screen.
  * `/customer`: StatefulShellRoute for the customer layout (Home, Shipping, and Profile).
  * `/driver`: StatefulShellRoute for the driver layout (Dashboard, Orders, and Earnings).

### 3. Splash Screen (`lib/features/splash/presentation/views/splash_screen.dart`)
* Implemented UI with top-right/bottom-left glowing blurs.
* Displayed the new logo image (`assets/images/logo.png`) with rotation and shadow.
* Added Arabic text label `ع السريع`.
* Implemented a custom animated dots indicator showing a wave loop.
* Set transition to the onboarding screen after 2.5 seconds.

### 4. Onboarding Screens (`lib/features/onboarding/presentation/views/onboarding_screen.dart`)
* Built a `PageView` container with 3 steps.
* Included a top Skip action, center glowing container with page icons, speed line accents, active/inactive indicator pills.
* Added "Next"/"Start Now" logic to transition to the Login screen.
* Wrapped content in `SingleChildScrollView` to prevent flex overflow on smaller screens.

### 5. Mock Login Screen (`lib/features/auth/presentation/views/login_screen.dart`)
* Created an elegant mock login UI.
* Applied `BlocConsumer` pattern on `AuthCubit` to handle side effects and loading states.
* Rendered the asset logo image and `ع السريع` app name.
* Provided two large CTA buttons: filled button for Customer role and outlined button for Deliveryman role.

### 6. Driver Layout Shell (`lib/features/driver_home/presentation/views/driver_layout_screen.dart`)
* Implemented a `StatefulShellRoute` shell specifically for the driver role.
* Configured bottom bar layout (الرئيسية, الطلبات, الأرباح) matching the design language.

### 7. Auth Logic (`lib/features/auth/presentation/cubit/auth_cubit.dart` & `auth_state.dart`)
* Created an `@injectable` `AuthCubit` with sealed `AuthState` subclasses (`AuthInitial`, `AuthLoading`, `AuthenticatedAsCustomer`, `AuthenticatedAsDriver`).
* Implemented `mockLoginAsCustomer()` and `mockLoginAsDriver()` with 1-second delays for state simulation.

### 8. Code Generation & Testing
* Regenerated dependencies via `build_runner` to correctly register `AuthCubit` in GetIt.
* Fixed deprecation warnings (e.g., replacing `withOpacity` with `withAlpha`).
* Updated `test/widget_test.dart` to verify starting screen text rendering ("ع السريع" and "الوجهة المستقبلية") and ensure no pending timers remain.
* **Verified**: 0 Static Analysis issues, 100% test pass rate.
