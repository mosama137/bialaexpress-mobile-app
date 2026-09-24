# Captain order lifecycle after admin cancel/reassign

Backend is not being changed for this — this documents its actual behavior
(read from `Tawseel-Backend` source, not guessed) and how the captain app
handles it as-is.

## What the backend actually does

- **`PATCH /order/admin/cancel/:id`** (`adminCancelOrder`,
  `order.service.ts`): sets `orders.status = CANCELLED` and the vacated
  captain's `currentStatus = true` in the same transaction.
- **`PATCH /order/admin/change-captain/:id`** (`adminChangeCaptain`, same
  file): sets `orders.status = PENDING`, moves `captainId` to a newly
  assigned captain, and sets the **vacated** captain's `currentStatus =
  false`. Deliberately left this way — a captain who has an order pulled by
  an admin goes offline and must manually reactivate to receive new orders.
- **`GET /captain/order`** (`getActiveOrderByCaptainId` in `db.get.ts`):
  only returns a row where `captainId` matches this captain AND
  `status IN (PENDING, IN_PROGRESS)`. So the moment either admin action
  moves/cancels the order, this endpoint returns `order: null` for the
  vacated captain — no stale echo of the old order. It also includes
  `orderStatus` on the returned order.
- **`GET /captain/status`**: returns `{ currentStatus: bool }`, and is kept
  accurate by accept/deliver/cancel/reassign on the backend (reassign just
  intentionally sets it `false` rather than restoring it).

## What the captain app does with that

In `lib/features/driver_home/presentation/cubit/driver_session_cubit.dart`:

- 30s poll (`_checkStillAssigned`) detects the active order is gone the
  moment `GET /captain/order` stops returning that same id as `IN_PROGRESS`.
- On detection, `_releaseStaleOrder()` clears the local active order, then
  reads `GET /captain/status` (`GetCaptainStatusUseCase`) instead of
  assuming a value:
  - `currentStatus: true` (cancel) → captain shown available, new offers
    fetched immediately.
  - `currentStatus: false` (reassign) → captain shown offline; the existing
    online/offline toggle (`toggleAvailability()`) is what gets them
    receiving orders again once tapped — it already fetches offers the
    moment it flips on.
  - Request failure → defaults to offline (never claim available when the
    real state is unknown).
- Any captain-mutating call rejected by the backend while an order is
  active (shop-collect, on-the-way, deliver) also routes through the same
  release path via `releaseInvalidOrder()`.
- 2 consecutive `GET /captain/order` poll failures also trigger a release
  (covers the backend erroring instead of returning a clean empty result).
