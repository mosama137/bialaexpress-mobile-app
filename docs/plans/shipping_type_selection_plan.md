# Implement "Shipping Type Selection" Screen & Update Flow

The goal of this task is to introduce an intermediate selection screen before a user fills out a shipping request. This gives the user two options: "شحن داخلي" (Internal) and "شحن خارجي" (External). 

## Proposed Changes

### `lib/features/customer_shipping/`

#### [NEW] `presentation/views/shipping_type_selection_screen.dart`
- Create a `Scaffold` displaying two distinct, large cards (Internal/External Shipping).
- The "Internal" card directs to `context.push('/customer/shipping_request', extra: false)`.
- The "External" card directs to `context.push('/customer/shipping_request', extra: true)`.

#### [MODIFY] `presentation/cubit/shipping_cubit.dart`
- Add an `init(bool isOutside)` method that sets the initial state: `emit(ShippingInitial(isOutside: isOutside));`.

#### [MODIFY] `presentation/views/shipping_request_screen.dart`
- Update the constructor to require `final bool isOutsideType;`.
- Ensure the selected choice from the selection screen populates the radio group correctly on initialization.

---

### `lib/core/router/`

#### [MODIFY] `app_router.dart`
- Add new route `/customer/shipping_type` resolving to `ShippingTypeSelectionScreen`.
- Modify `/customer/shipping_request` to extract the `isOutside` flag from `state.extra` and pass it to the Cubit: `getIt<ShippingCubit>()..init(isOutside)`. Also, pass `isOutsideType` to `ShippingRequestScreen`.

---

### `lib/features/customer_home/`

#### [MODIFY] `presentation/views/home_screen.dart`
- Update the tap handler for the "شحن" (Shipping) action card from `context.push('/customer/shipping_request')` to `context.push('/customer/shipping_type')`.

## Verification Plan

### Manual Verification
1. Run `flutter run`.
2. Tap "شحن" on the Home Screen.
3. Verify navigation to the Shipping Type Selection Screen.
4. Tap "شحن داخلي". Verify the form defaults to "داخل" and the details box is hidden.
5. Go back, tap "شحن خارجي". Verify the form defaults to "خارج" and the details box is visible.
