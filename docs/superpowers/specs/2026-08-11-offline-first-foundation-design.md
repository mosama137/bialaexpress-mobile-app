# Offline-first foundation (Phase 1): connectivity, caching, reusable placeholders

Scope: **read-only offline support + blocking UI for actions that need the server** — not full offline-first with write queueing. Order state (accept, status, shop confirmation, order submission) is server-authoritative; queueing those writes locally and replaying/reconciling them later is out of scope, deliberately, because a stale local "accept" replayed after reconnecting could race a real assignment change server-side.

Shared infra lives once in `core/` and is used by both the client and captain personas (same Flutter app, same shell). Proven end-to-end on three flagship screens; every other data-fetching screen is a follow-up retrofit using the same pattern (tracked separately, not part of this plan).

## Flagship screens

- **Client `HistoryCubit`** (`features/customer_history`) — list shape.
- **Client `OrderDetailsCubit`** (`features/customer_order_details`) — single-object shape.
- **Captain `DriverStatsCubit`** (`features/driver_earnings`) — stats-card shape, already has pull-to-refresh wired.

## 1. Connectivity detection

New `connectivity_plus` dependency (device-level WiFi/cellular/none — no reachability pings against the backend; accepted trade-off, see Out of scope).

`ConnectivityCubit` (`core/network/connectivity_cubit.dart`), `@lazySingleton`, states `ConnectivityOnline`/`ConnectivityOffline`. Subscribes to `Connectivity().onConnectivityChanged` in its constructor, seeded with an initial `Connectivity().checkConnectivity()` call. Started once at app boot (constructed via `getIt` the first time anything reads it — the offline banner, wired into both shells, is what triggers that).

## 2. Global offline banner

`OfflineBanner` (`core/widgets/offline_banner.dart`) — a slim, non-blocking strip ("لا يوجد اتصال بالإنترنت" + a wifi-off icon), shown/hidden via `BlocBuilder<ConnectivityCubit, ConnectivityState>`. Wrapped around the body of `CustomerLayoutScreen` and `DriverLayoutScreen` (the two shell screens every route sits inside), so it's automatic for every screen — no per-screen wiring.

## 3. Action-blocking pattern

No new widget/mixin. Each flagship action handler starts with:

```dart
if (context.read<ConnectivityCubit>().state is ConnectivityOffline) {
  AppSnackbar.error(context, 'لا يوجد اتصال بالإنترنت');
  return;
}
```

One line, reused as a copy-paste pattern for later screens. A shared wrapper widget is only worth it once 4+ screens actually use it identically — not speculatively now.

## 4. Captain-specific: forced unavailable on disconnect

`DriverSessionCubit` subscribes to `ConnectivityCubit` (constructor injection, like its other dependencies). On transition to offline:
- Cancels the poll timer (no point hammering a dead connection).
- Force-sets `isAvailable = false` in local state only — **no** backend call (there's no connection to make it with).
- Does **not** auto-resume polling/availability on reconnect — matches the earlier decision that a captain must manually re-toggle every time, online or offline. Shows a one-line hint ("تم إيقاف التوفر تلقائيًا لفقدان الاتصال") via the existing one-shot `snackbarMessage`/`snackbarToken` mechanism `DriverSessionState` already has (used today for the "offer no longer available" case) — no new state field needed.

On reconnect, nothing is auto-triggered — the toggle just becomes tappable again (already the case, since `toggleAvailability()` has no online guard other than the new blocking check from §3, which now trivially passes).

## 5. Generic cache layer

`core/cache/cache_store.dart` — `CacheStore`, an `@lazySingleton` class taking `SharedPreferences` via constructor, matching the codebase's existing pattern for anything backed by it (`ActiveOrderStore`, `TokenStorage`) rather than a bespoke top-level-function shape:

```dart
class CachedValue<T> {
  final T value;
  final DateTime cachedAt;
}

class CacheStore {
  CacheStore(SharedPreferences prefs);
  Future<void> save(String key, Map<String, dynamic> json);
  Future<CachedValue<T>?> read<T>(String key, T Function(Map<String, dynamic>) fromJson);
  Future<DateTime?> cachedAt(String key);
}
```

Internally stores `{"cachedAt": <iso8601>, "data": <json>}` under a namespaced key (e.g. `cache_history_orders`, `cache_captain_stats`) via the existing `SharedPreferences` dependency — no new storage package.

**Repository pattern** (applied to the 3 flagship repositories only, for now): on a successful fetch, `CacheStore.save(key, response.toJson())` before returning `Success`. On failure, check `ConnectivityCubit` — if offline, `CacheStore.read` and return a `Success` wrapping the cached value (the cubit/UI can tell it's cache-sourced because the `CachedValue.cachedAt` timestamp is non-null/present, surfaced through `NetworkStateView`'s cached-data path in §6). If failure happens while online, behavior is **unchanged** — a real error propagates as `Failure`, no cache fallback. Cache is an offline safety net only, never a substitute for a fresh successful fetch.

## 6. Reusable network-state placeholder

Two widgets, not one — they solve structurally different problems:

- `NetworkStateView` (`core/widgets/network_state_view.dart`) — full-area replacement for `loading`/`error`/`empty` states (icon + message + retry button for `error`), used when there's nothing else to render.
- `CachedDataBanner` (`core/widgets/cached_data_banner.dart`) — a compact banner shown *above* real (cached) content, not replacing it, with the cached-at timestamp ("آخر تحديث: ...") and a retry action. Used whenever a fetch actually has data to show (cached), just stale.

Together they replace the current inconsistent ad-hoc states (plain `Text`, the empty-cart screen's bespoke layout, etc.) on the 3 flagship screens; the reference pattern for later retrofits.

## 7. Exception → message consolidation

`core/network/map_dio_error.dart` — one `String mapDioError(Object error)` function, extracted from the near-identical `_mapError` private methods duplicated today in `captain_order_repository_impl.dart`, `captain_stats_repository_impl.dart`, and others. Repositories call the shared function instead of each owning a copy. Net deletion of duplicated code, not a new abstraction — every one of those private methods is already byte-for-byte or near-identical.

## Data flow (flagship example: `HistoryCubit.loadHistory`)

1. Call `ListOrdersUseCase` as today.
2. On `Success`: `CacheStore.save('cache_history_orders', ...)`, emit `HistorySuccess` as today.
3. On `Failure`:
   - `ConnectivityCubit` offline → `CacheStore.read`; found → emit `HistorySuccess` with a `cachedAt` field set (new, nullable, on `HistoryState`) so the screen renders `NetworkStateView(offlineCached)` framing instead of the normal list chrome; not found → emit `HistoryError` (unchanged, "no cache and no connection").
   - Online → emit `HistoryError` as today, unchanged.

`OrderDetailsCubit` and `DriverStatsCubit` follow the identical shape.

## Out of scope (this phase)

- Write queueing / offline action replay (see top).
- Real reachability check beyond device-level connectivity (accepted: a WiFi-connected-but-no-internet captive-portal case will incorrectly show "online" until an actual request fails).
- Retrofitting any screen beyond the 3 flagships — home, shop, shipping, pricing, ads, profile, dashboard, notifications, driver order details all keep today's behavior (no cache, plain error text) until a follow-up plan picks them up individually using this same pattern.
- A shared action-blocking widget/mixin (§3) — inline guard for now.

## Testing

- `ConnectivityCubit`: unit test the online↔offline state transitions from a faked `Connectivity` stream.
- `cache_store.dart`: round-trip test (`CacheStore.save` → `CacheStore.read` returns equal value + non-null `cachedAt`); missing-key returns `null`.
- One flagship repository (`captain_stats` or `history`): test the three branches — success (writes cache), failure+offline (reads cache), failure+online (propagates error, no cache read).
- `mapDioError`: table test over the existing error-message cases already covered by the repositories' current tests, if any exist, plus the connection-error/timeout cases.
