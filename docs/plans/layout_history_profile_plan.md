# Layout Updates, History, Order Details, and Profile Implementation Plan

## Goal
Implement layout updates to the main navigation, and add History, Order Details, and Profile features based on the provided design specifications, strictly following Clean Architecture and MVVM (Cubit).

## Proposed Changes

### App Router & Layout (`core/router/`, `features/customer_layout/`)
- Modify `customer_layout_screen.dart`: Remove the "Profile" bottom nav item. Add a custom `AppBar` containing a profile avatar (`CircleAvatar`) and a "مرحباً، أحمد" welcome text, wrapped in an `InkWell` to navigate to `/customer/profile`.
- Modify `app_router.dart`: 
  - Remove the profile branch from `StatefulShellRoute`.
  - Add `/customer/profile` and `/customer/order_details/:id` as top-level routes outside the shell.

---

### History Feature (`features/customer_history/`)
- **[NEW]** `history_cubit.dart` & `history_state.dart` in `presentation/cubit/`. Will manage mock history orders (`HistoryLoading`, `HistorySuccess`, `HistoryError`).
- **[MODIFY]** `history_screen.dart`: Update to consume `HistoryCubit` and display a `ListView.builder` of mock orders.
  - Implement a card UI matching the specs (shadow, white card, Order ID, Status, Date, Total Price) with an `onTap` navigating to `/customer/order_details/{id}`.

---

### Order Details Feature (`features/customer_order_details/`)
- **[NEW]** Create directory structure `features/customer_order_details/presentation/cubit` and `views`.
- **[NEW]** `order_details_cubit.dart` & `order_details_state.dart`: State management for fetching details and status updates.
- **[NEW]** `order_details_screen.dart`: Strict translation of the provided design using `AppColors`. Includes header, status bento box, read-only data cards, and a fixed bottom action area with two buttons.

---

### Profile & Settings Feature (`features/customer_profile/`)
- **[NEW]** `profile_cubit.dart` & `profile_state.dart` in `presentation/cubit/`. Manage `ViewMode` and `EditMode` and a `logout()` functionality.
- **[MODIFY]** `profile_screen.dart` in `presentation/views/`: 
  - Read-only View Mode displaying user details.
  - Edit Mode with `TextFormField`s and a save button.
  - A logout button at the bottom navigating to `/login`.

## Verification Plan
- Launch the app and sign in (if not already).
- Verify the main layout has 2 bottom nav tabs and the top app bar has the user profile.
- Tap the user profile to navigate to the Profile screen. Verify view/edit modes and the logout button.
- Navigate to the History tab. Verify the list of mock order cards.
- Tap an order card to navigate to Order Details. Verify the UI exactly matches the design specs, including colors, fonts, and fixed bottom buttons.
