# Initial Architecture Setup for Tawseel App

This plan covers the implementation of the "Tawseel" Client & Driver App initial architecture, strictly adhering to the guidelines defined in `tawseel_client_driver_app_agents.md`.

## Goal Description
Set up the foundational architecture, including dependencies, Clean Architecture folder structure, dependency injection, global Arabic RTL configuration, and a shell routing system using `go_router` and `StatefulShellRoute`. 

## User Review Required
> [!IMPORTANT]
> - Please review the package versions that will be added to `pubspec.yaml` (I will use `flutter pub add` to ensure the latest compatible versions).
> - The application will be strictly locked to `ar-AE` locale and Light Theme.
> - The initial routing shell will include dummy pages for Home, Shipping, and Profile.

## Open Questions
- Is there any specific font family you want me to add to the `pubspec.yaml` now (e.g., Cairo or Tajawal), or should we rely on the system default for Arabic for this first phase?

## Proposed Changes

### Configuration
#### [MODIFY] pubspec.yaml
Add required dependencies:
- `flutter_bloc`, `equatable`
- `go_router`
- `get_it`, `injectable`
- `dio`
- `flutter_localizations`, `shimmer`, `lottie`
- Dev: `build_runner`, `injectable_generator`

### Core Architecture & DI
#### [NEW] lib/core/di/injection.dart
Setup `get_it` and `@InjectableInit()` boilerplate.

### Theming & App Entry
#### [NEW] lib/core/theme/app_theme.dart
Define `ThemeData` enforcing Light Mode, `#4CAF50` primary color, and `#FFFFFF` scaffold background.
#### [NEW] lib/app.dart
Setup `MaterialApp.router`, enforcing `Locale('ar', 'AE')` and RTL.
#### [NEW] lib/main.dart
Bootstrap the app, initialize GetIt, and start `App`.

### Navigation Shell
#### [NEW] lib/features/main_layout/presentation/views/main_layout_screen.dart
Create the main shell layout with `Scaffold` and `BottomNavigationBar` (الرئيسية, شحن, حسابي).
#### [NEW] lib/core/router/app_router.dart
Implement `GoRouter` using `StatefulShellRoute.indexedStack` to handle the bottom navigation state and nested branches.

### Folder Structure (Empty Directories)
- `lib/core/network/`
- `lib/core/widgets/`
- `lib/features/customer_home/`
- `lib/features/customer_shipping/`

## Verification Plan
### Automated Tests
- Run `flutter pub run build_runner build --delete-conflicting-outputs` to verify GetIt generation.
- Ensure `flutter analyze` passes.

### Manual Verification
- Run the app and verify that the screen displays the BottomNavigationBar with the three tabs in Arabic.
- Verify that the layout is strictly RTL (Right-to-Left) and Light Theme.
