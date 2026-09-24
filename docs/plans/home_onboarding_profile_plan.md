# Implementation Plan: Home Screen, Onboarding Persistence & Profile Logout

## Goal Description
Implement the persistent Onboarding flow, the Customer Home Screen UI/logic based on the provided design specifications, and the Profile screen with a functional Logout mechanism. All implementations will strictly follow the Clean Architecture guidelines, RTL/Arabic requirements, and `flutter_bloc` state management outlined in `agents.md`.

## Proposed Changes

### 1. Dependencies & Core Setup
#### [MODIFY] `pubspec.yaml`
- Add `shared_preferences: ^2.2.3`.

#### [NEW] `lib/core/services/storage_service.dart` (Optional but recommended)
- A simple wrapper class for `SharedPreferences` to manage keys like `is_onboarding_completed` and `is_logged_in`.

### 2. Routing & Onboarding Persistence
#### [MODIFY] `lib/core/router/app_router.dart`
- Inject or read `SharedPreferences` to determine the initial route.
- Add a global `redirect` to enforce:
  - If `!is_onboarding_completed` -> go to `/onboarding`.
  - Else if `!isLoggedIn` (from AuthCubit/Storage) -> go to `/login`.

#### [MODIFY] `lib/features/onboarding/presentation/views/onboarding_screen.dart`
- Update `_onNext()` (when on the last page) and `_onSkip()` to save `is_onboarding_completed = true` to `SharedPreferences` before calling `context.go('/login')`.

### 3. Auth Logic
#### [MODIFY] `lib/features/auth/presentation/cubit/auth_cubit.dart`
- Add `logout()` method to clear the login state from `SharedPreferences` and emit `AuthInitial()`.
- Update `mockLoginAsCustomer` and `mockLoginAsDriver` to save `is_logged_in = true` to `SharedPreferences`.

### 4. Customer Home Screen
#### [NEW] `lib/features/customer_home/presentation/cubit/home_state.dart` & `home_cubit.dart`
- Create `HomeCubit` with states `HomeLoading`, `HomeLoaded` (holding a list of recent activities), and `HomeError`.
- Implement `fetchRecentActivities()` to simulate an API call and return mock data ("طلب شحن #1029").

#### [NEW] `lib/features/customer_home/presentation/views/home_screen.dart`
- Build the UI according to `image_7c2d17.png`:
  - **Header & Carousel:** `PageView` with 3 mock slides ("استلام ذكي"), grey background, and a custom dot indicator.
  - **Action Cards:** Two `171x171` cards ("كشك" and "شحن") placed in a `Row` with standard borders/shadows.
  - **Recent Activity:** "نشاطك الأخير" header with "عرض الكل" text button.
  - Render the list using `BlocBuilder<HomeCubit, HomeState>`. Include a custom list tile matching the design (Box icon, order number, "تم التوصيل بنجاح" text, and green status dot).

### 5. Profile / Logout Screen
#### [NEW] `lib/features/customer_profile/presentation/views/profile_screen.dart`
- Create the Profile screen UI.
- Add a "تسجيل الخروج" (Logout) button.
- On tap: Trigger `context.read<AuthCubit>().logout()`. Use `BlocListener` to detect state change back to `AuthInitial` and route to `/login`.

## Verification Plan

### Automated Tests
- Run `flutter analyze` to ensure zero static analysis errors.
- Run `flutter test` to verify `AuthCubit` state transitions and widget mounting.

### Manual Verification
- Restart the app multiple times to verify `SharedPreferences` correctly skips onboarding after the first completion.
- Click "Logout" and confirm redirection to `/login` and that restarting the app keeps the user on `/login`.
