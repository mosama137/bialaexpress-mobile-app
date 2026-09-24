# Driver Workflow overhaul 🚚

This plan covers the implementation of a unified state for the Driver Gateway. The new flow ensures that accepting an offer makes it the active order, hides other offers, changes the driver's status, and manages the order's lifecycle through the "Orders" and "Earnings" tabs.

## User Review Required
> [!IMPORTANT]
> The current `DriverDashboardCubit` will be replaced by a global `DriverSessionCubit` that manages the driver's state across all three tabs (Home, Orders, Earnings). Is this acceptable?
> I will repurpose `ActiveOrderDetailsScreen` to dynamically show buttons based on the order's current state (Offer vs. Active vs. Completed). 

## Open Questions
- Should the driver be able to accept multiple orders at the same time in the future? For now, the plan assumes **only one active order at a time**.

## Proposed Changes

### Global Driver State (`features/driver_home`)
To share data across tabs, we will create a `DriverSessionCubit` and inject it above the `StatefulShellRoute` for the driver.
#### [NEW] `lib/features/driver_home/presentation/cubit/driver_session_state.dart`
- Holds `availableOffers`, `activeOrder`, `completedOrders`, and `isAvailable`.
#### [NEW] `lib/features/driver_home/presentation/cubit/driver_session_cubit.dart`
- Methods: `loadOffers()`, `toggleAvailability()`, `acceptOffer(id)`, `completeActiveOrder()`.
#### [DELETE] `lib/features/driver_dashboard/presentation/cubit/driver_dashboard_cubit.dart` & state
- Removed in favor of the new global session.

---

### Dashboard (`features/driver_dashboard`)
#### [MODIFY] `lib/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart`
- Listen to `DriverSessionCubit`.
- If `activeOrder != null`, show the status as "في اوردر" (In an order) and display a message instead of offers.
- Wrap order cards in `InkWell` to allow clicking them to view details *before* accepting.
- "Accept" button on the card will call `DriverSessionCubit.acceptOffer(id)`.

---

### Orders Tab (`features/driver_orders` - New)
#### [NEW] `lib/features/driver_orders/presentation/views/driver_orders_screen.dart`
- Listen to `DriverSessionCubit`.
- If `activeOrder` exists, display it as a clickable card.
- Clicking the card navigates to the details screen.

---

### Earnings Tab (`features/driver_earnings` - New)
#### [NEW] `lib/features/driver_earnings/presentation/views/driver_earnings_screen.dart`
- Listen to `DriverSessionCubit`.
- Display a list of `completedOrders`.
- Clicking a card navigates to the details screen.

---

### Shared Details Screen (`features/driver_order_details`)
#### [MODIFY] `lib/features/driver_order_details/presentation/views/active_order_details_screen.dart`
- Fetch the order from `DriverSessionCubit` using the `orderId`.
- **Dynamic Buttons:**
  - If the order is an **Offer**: Show "قبول" (Accept) and "رفض" (Decline).
  - If the order is **Active**: Show "تم التسليم للعميل" (Delivered).
  - If the order is **Completed**: Hide action buttons.

---

### Routing & DI (`core/router` & `core/di`)
#### [MODIFY] `lib/core/router/app_router.dart`
- Wrap `DriverLayoutScreen` with `BlocProvider<DriverSessionCubit>`.
- Update routes for Orders and Earnings to point to their respective screens.
- Remove `ActiveOrderCubit` as the `DriverSessionCubit` will handle all order states.

## Verification Plan
1. **Automated Tests:** Update widget tests to use the new `DriverSessionCubit`.
2. **Manual Verification:** 
   - Click an offer card -> verify details screen opens without accepting.
   - Accept an offer -> verify status changes to "في اوردر", dashboard hides offers, and the order appears in "الطلبات".
   - Open active order details and click "Delivered" -> verify it moves to "ارباح".
