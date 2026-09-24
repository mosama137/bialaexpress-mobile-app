# Custom Shopping List (Kiosk) Implementation Plan

## Goal
Implement the "Custom Shopping List" (Kiosk / كشك) screen where users can select a store, dynamically add/remove items to a shopping list, and submit the order. The implementation will include state management using `KioskCubit`, reactive UI with focus management, and routing updates.

## Proposed Changes

### Core & Routing Setup
#### [MODIFY] `lib/core/router/app_router.dart`
- Add a new root-level `GoRoute` for `/customer/kiosk` (using `parentNavigatorKey: _rootNavigatorKey` so it pushes over the bottom navigation bar).
- Point this route to `KioskScreen`, wrapped in a `BlocProvider` for `KioskCubit`.
- Remove the old nested route for kiosk under home if it exists.

#### [MODIFY] `lib/features/customer_home/presentation/views/home_screen.dart`
- Update the `onTap` for the "كشك" (Kiosk) action card to navigate using `context.push('/customer/kiosk')`.

### State Management
#### [NEW] `lib/features/customer_kiosk/presentation/cubit/kiosk_state.dart`
- Define a sealed class `KioskState`.
- Retain the base state properties: `final List<String> items;` and `final String? selectedStore;` in the sealed class to ensure data is not lost during loading or success transitions.
- Create concrete states: `KioskInitial`, `KioskUpdated`, `KioskLoading`, `KioskSuccess`, and `KioskError`.

#### [NEW] `lib/features/customer_kiosk/presentation/cubit/kiosk_cubit.dart`
- Create `KioskCubit` initialized with an empty item list and null store.
- Annotate with `@injectable`.
- Implement methods:
  - `selectStore(String store)`: Updates selected store.
  - `addProduct(String item)`: Adds item if not empty.
  - `removeProduct(int index)`: Removes item at index.
  - `clearList()`: Clears all items.
  - `submitOrder()`: Emits `KioskLoading`, delays 1.5s, then emits `KioskSuccess`.

### UI Implementation
#### [NEW] `lib/features/customer_kiosk/presentation/views/kiosk_screen.dart`
- **Layout**: `Scaffold` with white background, RTL directionality, `AppBar` titled "تسوق حر".
- **StatefulWidget**: Manage a `TextEditingController` and a `FocusNode` for the product input.
- **Store Selection**: `DropdownButtonFormField` with a `#737A67` border and placeholder "اختر المتجر...".
- **Product Input Row**:
  - `TextField` for "اسم المنتج" tied to the controller and focus node.
  - Primary button (`#8BC34A`) with a `+` icon. On tap: calls `cubit.addProduct`, clears controller, and calls `focusNode.requestFocus()`.
- **Shopping List**:
  - `ListView.builder` inside a `BlocBuilder`.
  - Items styled as `#FBF9F9` containers with `BorderRadius.circular(8)`.
  - Trailing red trash icon (`#BA1A1A`) to call `cubit.removeProduct`.
- **Dashed Add Button**:
  - Button with a `2px dashed #8BC34A` border labeled "+ إضافة منتج آخر".
  - On tap: calls `focusNode.requestFocus()`.
- **Bottom Action Area**:
  - Row with two expanded buttons:
    - "مسح القائمة" (Clear List): Background `#DCEDC8`, Text `#33691E`. Calls `cubit.clearList()`.
    - "تأكيد الطلب" (Submit Order): Background `#3E6A00`, Text `#FFFFFF`. Calls `cubit.submitOrder()`.
- **BlocConsumer Integration**:
  - Disable submit button and show `CircularProgressIndicator` when `KioskLoading`.
  - Listen for `KioskSuccess` to show a green `SnackBar` ("تم تأكيد الطلب بنجاح") and navigate to `/customer/history`.

## Verification Plan
### Automated Tests
- Create `test/kiosk_test.dart`.
- Unit test `KioskCubit` methods (`addProduct`, `removeProduct`, `clearList`, `selectStore`).
- Run `flutter analyze` and `flutter test`.

### Manual Verification
- Verify navigation from Home Screen to Kiosk Screen.
- Verify adding, removing, and clearing items in the list.
- Verify that clicking `+` or the dashed button correctly focuses the text field.
- Verify successful submission navigates to the History tab.
