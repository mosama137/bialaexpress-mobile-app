# Client Login / Register — Design Spec

Date: 2026-07-23
Scope: **Client (Customer) + Driver login only.** Sub-project 1 of 3 client-side revamp
(shipping form rework and shop/كشك cart rework are separate specs, done after this one).

## Context

- App (`Tawseel-Management-System`) is currently a fully mocked MVP — no `Dio`/network
  call exists anywhere. `AuthCubit.mockLoginAsCustomer/mockLoginAsDriver` just delay 1s
  and set a role string in `SharedPreferences`.
- Login screen (`login_screen.dart`) is two role-select buttons, no credentials form.
- A real backend already exists and is NOT to be modified — this spec only consumes it.
  Verified directly against `Tawseel-Backend/src/modules/auth/controller.ts` and
  `services/user-access.ts` (source is authoritative over the Postman collection or any
  stale docs).

## Backend contract (as implemented today, do not change)

`POST {{baseUrl}}/auth/login`
```json
// request
{ "phoneNumber": "01029872506", "password": "223456" }
// success 200
{ "success": true, "message": "Login successful", "data": {
  "token": "...", "expiresIn": "24h",
  "user": { "userId": 1, "fullName": "...", "phoneNumber": "01029872506",
            "role": "USER" | "CAPTAIN" | "ADMIN" | "SUBADMIN",
            "isActive": true, "isVerified": false }
}}
```
Failure cases actually distinguishable from the response:
- No account OR wrong password → **same** generic error, `400 VALIDATION_ERROR`,
  message `"Invalid credentials"`. Cannot be split into two different toasts.
- Account disabled (`isActive:false`) → `403 ACCOUNT_DISABLED`, `"Account is disabled. Please contact support."`
- `isVerified:false` does **not** block login. No "not activated" toast (confirmed with user, dropped).
- Nothing server-side blocks ADMIN/SUBADMIN from calling this endpoint — must reject client-side after success.
- Network/timeout → Dio exception, no server response at all.

`POST {{baseUrl}}/auth/register` (client only; `role` field in body is ignored server-side, always creates `USER`)
```json
// request
{ "fullName": "Mohamed osama", "phoneNumber": "01029872400", "password": "ClientPass123!" }
// success 201 — same shape as login (token + user), auto-login, isVerified:false but doesn't matter (see above)
```
Failure: phone already registered → `400`, `"User already exists"`.

Phone format backend expects: cleaned to 11 digits starting `01` (`cleanEgyptianPhoneNumber` accepts
`01xxxxxxxxx`, `+201xxxxxxxxx`, `201xxxxxxxxx` and normalizes). Client-side validation: require
`01[0-9]{9}` (11 digits, starts with 01) before enabling submit.

Password rule used elsewhere in this backend (`resetPassword`/`changePassword`): min 6 chars. Apply
same client-side minimum on register.

## Non-goals (explicitly out of scope, per user)

- No email/OTP verification flow.
- No forgot/change-password screens.
- No admin login (rejected, not built).
- No modifications to `Tawseel-Backend` source.
- Driver-side screens beyond the login form itself are untouched.

## Architecture

```
features/auth/
  data/
    datasources/auth_remote_datasource.dart   # Dio calls: login(), register()
    models/auth_response_model.dart           # fromJson -> toEntity
    repositories/auth_repository_impl.dart    # catches DioException -> Result<Failure(arabic msg)>
  domain/
    entities/auth_user.dart                   # token, userId, fullName, phoneNumber, role, isActive, isVerified
    repositories/auth_repository.dart
    usecases/login_usecase.dart
    usecases/register_usecase.dart
  presentation/
    cubit/auth_cubit.dart, auth_state.dart    # rewritten
    views/login_screen.dart                   # rewritten (real form, was 2 buttons)
    views/register_screen.dart                # new
```

Reuses the existing `core/network/result.dart` `Result<T>` (`Success`/`Failure(String)`) pattern
already used by `HomeRepositoryImpl` — no new error-code enum introduced.

New core pieces (both needed because this app currently has zero networking wired despite `dio`
being a declared-but-unused dependency):
- `core/network/api_client.dart` — single `Dio` instance, `baseUrl: http://localhost:3000/api/v1`,
  interceptor attaches `Authorization: Bearer <token>` from `TokenStorage`, logging interceptor
  disabled in release (per rulebook §6).
- `core/storage/token_storage.dart` — `flutter_secure_storage` wrapper (`saveToken`/`getToken`/`clearToken`),
  matching the sibling Admin panel's convention and this app's own rulebook §6 (token must not live in
  `SharedPreferences`). New dependency: `flutter_secure_storage` (not yet in `pubspec.yaml`).

## Error mapping (in `AuthRepositoryImpl`, returns Arabic `Failure(String)`)

| Condition | Arabic message |
|---|---|
| Dio connection/timeout error | تحقق من اتصال الإنترنت |
| 400 `"Invalid credentials"` | رقم الهاتف أو كلمة المرور غير صحيحة |
| 403 `ACCOUNT_DISABLED` | الحساب موقوف، تواصل مع الدعم |
| register 400 `"User already exists"` | رقم الهاتف مسجل بالفعل |
| any other/unexpected | حدث خطأ غير متوقع، حاول مرة أخرى |

Handled in `AuthCubit` (presentation-level policy, not a data-mapping concern):
- On successful login/register, if `user.role` is `ADMIN` or `SUBADMIN` → do **not** persist
  session, emit `AuthError('لا يمكن تسجيل الدخول كمشرف من هذا التطبيق')`.
- If `role == 'USER'` → `TokenStorage.saveToken(token)`, `StorageService.setUserRole('customer')`,
  emit `AuthenticatedAsCustomer(user)`.
- If `role == 'CAPTAIN'` → same but `setUserRole('driver')`, emit `AuthenticatedAsDriver(user)`.

Shown to the user via the existing custom `SnackBar` pattern (rulebook already mandates this for all
side-effect notifications) — no new toast package.

## State shape

```dart
sealed class AuthState extends Equatable {}
final class AuthInitial extends AuthState {}
final class AuthLoading extends AuthState {}
final class AuthenticatedAsCustomer extends AuthState { final AuthUser user; }
final class AuthenticatedAsDriver extends AuthState { final AuthUser user; }
final class AuthError extends AuthState { final String message; }
```

## UI

- **Login** (`/login`, rewritten): phone field, password field (obscure + visibility toggle),
  submit button (disabled until both non-empty + phone passes regex), "ليس لديك حساب؟ سجل الآن"
  text link → `/register`. Keeps existing logo/decorative background from current screen.
- **Register** (`/register`, new): fullName, phone, password, confirm-password (client-only match
  check, backend doesn't need it), submit → same success handling as login (auto-login). "لديك حساب
  بالفعل؟ سجل الدخول" link back to `/login`.

## Router (`core/router/app_router.dart`)

No structural changes to the existing `redirect` logic — it already gates on
`StorageService.getUserRole() != null` and already redirects `'customer'`/`'driver'` roles to their
home shells (lines 38-72). Only change: add `/register` to the list of paths allowed while logged out
(same treatment as `/login`).

## DI (`register_module.dart` / `injection.dart`)

- `ApiClient`, `TokenStorage` → lazy singletons (core services, hand-wired in `register_module.dart`
  like the existing `SharedPreferences` `@preResolve`, per rulebook §5 exception for core services).
- `AuthRemoteDataSource`, `AuthRepositoryImpl` → `@lazySingleton`.
- `LoginUseCase`, `RegisterUseCase`, `AuthCubit` → `@injectable`.
- Run `flutter pub run build_runner build --delete-conflicting-outputs` after.

## Testing

`bloc_test` on `AuthCubit`, covering all 6 outcomes: customer success, driver success, invalid
credentials, account disabled, network error, admin-blocked. This is the one required check for the
role/error-mapping branching logic (rulebook §8 already requires Cubit state-transition tests).
