# Goal Description

Implement the **Driver Dashboard** (Home Screen) and **Active Order Details** screens for the "Tawseel" App. We will use Dummy Data models for the UI layout and integrate state management via Cubit to support availability toggling and order acceptance flows.

## Answers to Open Questions
- **Map Library**: We will use a placeholder image/container to save time and avoid Google API costs during this MVP phase.
- **Map Marker Icon**: We will use the default `Icons.location_on` placed inside a circular container with our primary color (`#8BC34A`) and a light shadow for a modern Bento Box look.
- **Driver Status Syncing Logic**: We will use `await context.push('/driver/order_details/${order.id}')` in the dashboard, and `context.pop(true)` in the active order details. When the push completes with `true`, we call a new `cubit.finishOrder()` method to set `isBusy` to false.

## Proposed Changes

### Domain & Dummy Data
- **[NEW]** `lib/features/driver_dashboard/domain/entities/delivery_order_entity.dart`
  - Defines the `DeliveryOrderEntity` model containing: `id`, `type`, `price`, `timeEst`, `size`, `pickupLocation`, and `customerPhone`.

---

### Driver Dashboard Component

- **[NEW]** `lib/features/driver_dashboard/presentation/cubit/driver_dashboard_state.dart`
  - Defines states: `DriverInitial`, `DriverLoading`, and `DriverReady`.
  - `DriverReady` will hold `List<DeliveryOrderEntity> availableOrders`, `bool isAvailable`, and `bool isBusy`.

- **[NEW]** `lib/features/driver_dashboard/presentation/cubit/driver_dashboard_cubit.dart`
  - Handles dummy data generation on initialization.
  - Exposes `toggleAvailability()` to switch online/offline status.
  - Exposes `acceptOrder(String orderId)` to transition into a busy state.
  - Exposes `finishOrder()` to reset the busy state back to false after successful delivery.
  - Exposes `declineOrder(String orderId)` to reject orders.
  - Annotated with `@injectable`.

- **[NEW]** `lib/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart`
  - Builds the Dashboard UI with `#FBF9F9` to `#FFFFFF` linear gradient background.
  - Contains the Status Card with a `Switch` that disables when `isBusy` is true.
  - Contains a `ListView` displaying new delivery opportunity cards with dynamic badging (Kiosk vs Shipping).
  - Handles the "Accept" (with await logic) and "Decline" buttons.

---

### Active Order Details Component

- **[NEW]** `lib/features/driver_order_details/presentation/cubit/active_order_state.dart`
  - Defines states: `ActiveOrderInitial`, `ActiveOrderLoading`, and `ActiveOrderDelivered`.

- **[NEW]** `lib/features/driver_order_details/presentation/cubit/active_order_cubit.dart`
  - Handles `deliverOrder()` logic: emits loading, delays 1.5s, emits delivered state.
  - Annotated with `@injectable`.

- **[NEW]** `lib/features/driver_order_details/presentation/views/active_order_details_screen.dart`
  - Displays the "Delivery Details" UI.
  - Includes a placeholder container for the map (`height: 192`) with a center marker (`Icons.location_on` with `#8BC34A` background).
  - Includes a series of read-only Bento cards for Time, Location, Phone, and Price.
  - Integrates a blurred sticky bottom container containing a full-width delivery completion button.
  - Manages navigation back to dashboard via `context.pop(true)` on successful delivery.

---

### Core Navigation Updates

- **[MODIFY]** `lib/core/router/app_router.dart`
  - Add `/driver/order_details/:id` as a top-level route.
  - Bind `DriverDashboardScreen` to `/driver/home` inside the Driver Layout Shell.
  - Inject Cubits (`DriverDashboardCubit` and `ActiveOrderCubit`) in the routing logic.
