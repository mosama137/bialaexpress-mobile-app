# Shipping Request Implementation Plan

## Goal
Implement the "Shipping Request" (تفاصيل الشحنة) screen for the Tawseel Client App. This involves updating the main navigation shell, building a responsive form with conditional fields, managing state with `ShippingCubit`, and handling success navigation.

## Proposed Changes

### Core & Routing Setup
#### [MODIFY] `lib/features/customer_layout/presentation/views/customer_layout_screen.dart`
- Change the BottomNavigationBar item that was previously "شحن" (Shipping) to "السجل" (History).

#### [MODIFY] `lib/core/router/app_router.dart`
- Change the `shipping` route in the `StatefulShellBranch` to point to `/customer/history` and load a placeholder `HistoryScreen`.
- Add a new top-level route (or a child route under `/customer/home` using `parentNavigatorKey`) for `/customer/shipping_request`.
- Update the action card in `HomeScreen` to navigate to `/customer/shipping_request` instead of the old shipping route.

### State Management
#### [NEW] `lib/features/customer_shipping/presentation/cubit/shipping_state.dart`
- Define a sealed class `ShippingState`.
- Create states: `ShippingInitial`, `ShippingLoading`, `ShippingSuccess`, and `ShippingError`.
- State needs to hold the `isOutside` boolean to rebuild the UI when the radio button changes.

#### [NEW] `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart`
- Initialize with `ShippingInitial(isOutside: false)`.
- Implement `toggleShippingType(bool isOutside)` to emit new state with updated boolean.
- Implement `submitShippingRequest()`:
  - Emit `ShippingLoading`.
  - Delay 1.5 seconds (mock API).
  - Emit `ShippingSuccess`.

#### [MODIFY] `lib/core/di/injection.dart` (or module)
- Register `ShippingCubit` as a factory so it can be injected via `getIt`.

### UI Implementation
#### [NEW] `lib/features/customer_shipping/presentation/views/shipping_request_screen.dart`
- **Layout**: Scaffold, white background, AppBar titled "تفاصيل الشحنة". Directionality RTL.
- **BlocConsumer**: Wrap the body. Listen for `ShippingSuccess` to show a green snackbar "جار تحضير الشحن" and navigate to `/customer/history`.
- **Form Card**:
  - Container with white background, `1px solid #E3E2E2`, `BorderRadius.circular(16)`, and subtle shadow.
- **Radio Group**:
  - Row with two `InkWell` containers for "داخل" (Inside) and "خارج" (Outside).
  - Selected state gets `#8BC34A` border and icon color.
- **Form Fields**:
  - Name: TextField with placeholder "أدخل الاسم".
  - Phone: TextField with placeholder "01xxxxxxxxx".
  - Product Description: DropdownButtonFormField with placeholder "اختر وصف المنتج" and options (كيس, طرد, شوال).
  - Price: TextField with suffix "ج.م".
  - Additional Details (Conditional): Multiline TextField (maxLines: 4) visible only if `isOutside` is true.
- **Submit Button**:
  - Full-width button with `#8BC34A` color.
  - Shows `CircularProgressIndicator` if state is `ShippingLoading`, otherwise shows "تأكيد الشحن" with a trailing truck icon.

#### [NEW] `lib/features/customer_history/presentation/views/history_screen.dart`
- Create a simple placeholder for the History tab to satisfy the new routing structure.

## Verification Plan
### Automated Tests
- Run `flutter analyze` to ensure no linting errors.
- Run `flutter test` to ensure existing tests pass and no DI errors are introduced.

### Manual Verification
- Verify the Bottom Nav Bar now says "السجل" instead of "شحن".
- Verify clicking "شحن" from the Home Screen opens the Shipping Form.
- Verify changing the Radio Button to "خارج" reveals the Additional Details text area.
- Verify clicking Submit shows a loader, then a Snackbar, and navigates to the History tab.
