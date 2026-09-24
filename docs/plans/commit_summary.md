# Commit Summary: Initial App Flow & Branding Implementation

**Title:** feat: implement initial app flow and brand assets ("ع السريع")

**Description:**
*   **Branding & Theming:**
    *   Renamed the application to "ع السريع" globally (Flutter, Android `AndroidManifest.xml`, iOS `Info.plist`).
    *   Integrated `flutter_launcher_icons` and generated new launcher icons using the custom stopwatch logo (`assets/images/logo.png`).
    *   Configured global theme with Material 3, custom `AppColors`, and "Cairo" font family.
*   **Routing (`GoRouter`):**
    *   Configured entry routes (`/splash`, `/onboarding`, `/login`).
    *   Set up role-based `StatefulShellRoute` implementations for `/customer` and `/driver` shells.
*   **UI Implementation:**
    *   **Splash Screen:** Added animated wave dots, blurred ambient backgrounds, and the new rotated image logo.
    *   **Onboarding Screen:** Created a 3-step `PageView` with interactive UI elements, illustrations, and indicators.
    *   **Login Screen:** Implemented a mock login interface utilizing `BlocConsumer` for state-driven navigation with separate Customer/Driver CTAs.
    *   **Driver Shell Layout:** Built the bottom navigation container for drivers (Dashboard, Orders, Earnings).
*   **State Management & Injection:**
    *   Created `AuthCubit` with sealed `AuthState` classes for mock login flows.
    *   Regenerated GetIt configurations via `build_runner`.
*   **Testing & Maintenance:**
    *   Refactored `widget_test.dart` to verify the new Splash Screen.
    *   Resolved all static analysis deprecations (e.g., `withOpacity` to `withAlpha`) resulting in 0 issues.
