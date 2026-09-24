# Client Login / Register Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the mocked two-button login with a real phone+password login/register form that calls the existing `Tawseel-Backend` `/auth/login` and `/auth/register` endpoints, routes by role, and shows Arabic error toasts.

**Architecture:** Clean Architecture 3-layer feature (`data`/`domain`/`presentation`) under `features/auth`, following this repo's existing pattern (see `features/customer_home`). New core singletons `ApiClient` (Dio) and `TokenStorage` (`flutter_secure_storage`) since this app currently has zero networking wired. Cubit → UseCase → Repository → DataSource, per `tawseel_client_driver_app_agents.md` §3.

**Tech Stack:** Flutter, `dio` (already a dependency, unused until now), `flutter_secure_storage` (new), `get_it`/`injectable`, `flutter_bloc`, `bloc_test`/`mocktail` (new, dev-only).

## Global Constraints

- Domain layer (`domain/`) must not import `package:flutter` or `package:dio` (rulebook §3).
- Views call Cubit methods only, never repository/datasource directly (rulebook §3).
- Cubit never calls repository directly — always through a UseCase (rulebook §3).
- `BlocBuilder` = rendering only, `BlocListener`/`BlocConsumer` = side effects (navigation, SnackBars) only (rulebook §4).
- Sealed state classes extending `Equatable`, one state per distinct UI condition, no `copyWith` (rulebook §4).
- `@lazySingleton` for datasources/repositories, `@injectable` for usecases/cubits (rulebook §5).
- Arabic-only UI copy, RTL, `Cairo` font, `AppColors` constants only — no inline hex (rulebook §1, §9).
- Backend source (`Tawseel-Backend/src/modules/auth/`) is authoritative and must not be modified — this plan only consumes it.
- Full contract and error-mapping table: see `docs/superpowers/specs/2026-07-23-client-login-register-design.md`.

---

### Task 1: Add dependencies

**Files:**
- Modify: `pubspec.yaml`

**Interfaces:**
- Produces: `flutter_secure_storage` package available to `import 'package:flutter_secure_storage/flutter_secure_storage.dart'`; `bloc_test`/`mocktail` available under `test/`.

- [ ] **Step 1: Add the runtime dependency**

Run: `flutter pub add flutter_secure_storage`

Expected: `pubspec.yaml` gains a `flutter_secure_storage: ^<resolved version>` line under `dependencies:`, command exits 0.

- [ ] **Step 2: Add the dev/test dependencies**

Run: `flutter pub add --dev bloc_test mocktail`

Expected: `pubspec.yaml` gains `bloc_test: ^<resolved>` and `mocktail: ^<resolved>` under `dev_dependencies:`, command exits 0.

- [ ] **Step 3: Verify the project still resolves and analyzes clean**

Run: `flutter pub get && flutter analyze`

Expected: `flutter pub get` exits 0, `flutter analyze` reports `No issues found!` (pre-existing warnings, if any, are unrelated — do not fix them in this task).

- [ ] **Step 4: Commit**

```bash
git add pubspec.yaml pubspec.lock
git commit -m "chore: add flutter_secure_storage, bloc_test, mocktail dependencies"
```

---

### Task 2: Domain layer — entity, repository interface, use cases

**Files:**
- Create: `lib/features/auth/domain/entities/auth_user.dart`
- Create: `lib/features/auth/domain/repositories/auth_repository.dart`
- Create: `lib/features/auth/domain/usecases/login_usecase.dart`
- Create: `lib/features/auth/domain/usecases/register_usecase.dart`

**Interfaces:**
- Produces: `AuthUser` (fields: `userId` (int), `token` (String), `fullName` (String), `phoneNumber` (String), `role` (String, raw backend value: `'USER'|'CAPTAIN'|'ADMIN'|'SUBADMIN'`), `isActive` (bool), `isVerified` (bool)).
- Produces: `abstract class AuthRepository { Future<Result<AuthUser>> login(String phoneNumber, String password); Future<Result<AuthUser>> register(String fullName, String phoneNumber, String password); }`
- Produces: `class LoginUseCase { Future<Result<AuthUser>> call(String phoneNumber, String password); }`
- Produces: `class RegisterUseCase { Future<Result<AuthUser>> call(String fullName, String phoneNumber, String password); }`
- Consumes: `Result`/`Success`/`Failure` from `lib/core/network/result.dart` (already exists).

- [ ] **Step 1: Write the entity**

```dart
// lib/features/auth/domain/entities/auth_user.dart
import 'package:equatable/equatable.dart';

class AuthUser extends Equatable {
  final int userId;
  final String token;
  final String fullName;
  final String phoneNumber;
  final String role;
  final bool isActive;
  final bool isVerified;

  const AuthUser({
    required this.userId,
    required this.token,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    required this.isActive,
    required this.isVerified,
  });

  @override
  List<Object?> get props =>
      [userId, token, fullName, phoneNumber, role, isActive, isVerified];
}
```

- [ ] **Step 2: Write the repository interface**

```dart
// lib/features/auth/domain/repositories/auth_repository.dart
import '../../../../core/network/result.dart';
import '../entities/auth_user.dart';

abstract class AuthRepository {
  Future<Result<AuthUser>> login(String phoneNumber, String password);
  Future<Result<AuthUser>> register(
      String fullName, String phoneNumber, String password);
}
```

- [ ] **Step 3: Write the use cases**

```dart
// lib/features/auth/domain/usecases/login_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

@injectable
class LoginUseCase {
  final AuthRepository _repository;
  LoginUseCase(this._repository);

  Future<Result<AuthUser>> call(String phoneNumber, String password) {
    return _repository.login(phoneNumber, password);
  }
}
```

```dart
// lib/features/auth/domain/usecases/register_usecase.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

@injectable
class RegisterUseCase {
  final AuthRepository _repository;
  RegisterUseCase(this._repository);

  Future<Result<AuthUser>> call(
      String fullName, String phoneNumber, String password) {
    return _repository.register(fullName, phoneNumber, password);
  }
}
```

- [ ] **Step 4: Verify it compiles**

Run: `flutter analyze lib/features/auth/domain`

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add lib/features/auth/domain
git commit -m "feat(auth): add domain layer (AuthUser, AuthRepository, use cases)"
```

---

### Task 3: Core networking — `ApiClient` and `TokenStorage`

**Files:**
- Create: `lib/core/network/api_client.dart`
- Create: `lib/core/storage/token_storage.dart`

**Interfaces:**
- Produces: `class ApiClient { Dio get dio; }` — wraps a configured `Dio` instance, base URL `http://localhost:3000/api/v1`.
- Produces: `class TokenStorage { Future<void> saveToken(String token); Future<String?> getToken(); Future<void> clearToken(); }`

- [ ] **Step 1: Write `TokenStorage`**

```dart
// lib/core/storage/token_storage.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class TokenStorage {
  final FlutterSecureStorage _storage;
  TokenStorage(this._storage);

  static const _tokenKey = 'auth_token';

  Future<void> saveToken(String token) => _storage.write(key: _tokenKey, value: token);

  Future<String?> getToken() => _storage.read(key: _tokenKey);

  Future<void> clearToken() => _storage.delete(key: _tokenKey);
}
```

- [ ] **Step 2: Write `ApiClient`**

```dart
// lib/core/network/api_client.dart
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import '../storage/token_storage.dart';

@lazySingleton
class ApiClient {
  final Dio dio;

  ApiClient(TokenStorage tokenStorage)
      : dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1')) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await tokenStorage.getToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
    if (kDebugMode) {
      dio.interceptors.add(LogInterceptor(responseBody: true, requestBody: true));
    }
  }
}
```

- [ ] **Step 3: Verify it compiles**

Run: `flutter analyze lib/core/network/api_client.dart lib/core/storage/token_storage.dart`

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
git add lib/core/network/api_client.dart lib/core/storage/token_storage.dart
git commit -m "feat(core): add ApiClient (Dio) and TokenStorage (secure storage)"
```

---

### Task 4: Data layer — model, remote datasource, repository (with error-mapping test)

**Files:**
- Create: `lib/features/auth/data/models/auth_response_model.dart`
- Create: `lib/features/auth/data/datasources/auth_remote_datasource.dart`
- Create: `lib/features/auth/data/repositories/auth_repository_impl.dart`
- Test: `test/features/auth/data/repositories/auth_repository_impl_test.dart`

**Interfaces:**
- Consumes: `ApiClient` (Task 3), `AuthUser`, `AuthRepository`, `Result`/`Success`/`Failure` (Task 2 / existing).
- Produces: `class AuthResponseModel { factory AuthResponseModel.fromJson(Map<String, dynamic> json); AuthUser toEntity(); }`
- Produces: `abstract class AuthRemoteDataSource { Future<AuthResponseModel> login(String phoneNumber, String password); Future<AuthResponseModel> register(String fullName, String phoneNumber, String password); }` and its `@lazySingleton` impl `AuthRemoteDataSourceImpl`.
- Produces: `@LazySingleton(as: AuthRepository) class AuthRepositoryImpl implements AuthRepository`.

- [ ] **Step 1: Write the model**

```dart
// lib/features/auth/data/models/auth_response_model.dart
import '../../domain/entities/auth_user.dart';

class AuthResponseModel {
  final String token;
  final int userId;
  final String fullName;
  final String phoneNumber;
  final String role;
  final bool isActive;
  final bool isVerified;

  const AuthResponseModel({
    required this.token,
    required this.userId,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    required this.isActive,
    required this.isVerified,
  });

  factory AuthResponseModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    return AuthResponseModel(
      token: json['token'] as String,
      userId: user['userId'] as int,
      fullName: user['fullName'] as String,
      phoneNumber: user['phoneNumber'] as String,
      role: user['role'] as String,
      isActive: user['isActive'] as bool,
      isVerified: user['isVerified'] as bool,
    );
  }

  AuthUser toEntity() => AuthUser(
        userId: userId,
        token: token,
        fullName: fullName,
        phoneNumber: phoneNumber,
        role: role,
        isActive: isActive,
        isVerified: isVerified,
      );
}
```

- [ ] **Step 2: Write the remote datasource**

```dart
// lib/features/auth/data/datasources/auth_remote_datasource.dart
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../models/auth_response_model.dart';

abstract class AuthRemoteDataSource {
  Future<AuthResponseModel> login(String phoneNumber, String password);
  Future<AuthResponseModel> register(
      String fullName, String phoneNumber, String password);
}

@LazySingleton(as: AuthRemoteDataSource)
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final ApiClient _apiClient;
  AuthRemoteDataSourceImpl(this._apiClient);

  @override
  Future<AuthResponseModel> login(String phoneNumber, String password) async {
    final response = await _apiClient.dio.post('/auth/login', data: {
      'phoneNumber': phoneNumber,
      'password': password,
    });
    return AuthResponseModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  @override
  Future<AuthResponseModel> register(
      String fullName, String phoneNumber, String password) async {
    final response = await _apiClient.dio.post('/auth/register', data: {
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'password': password,
    });
    return AuthResponseModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }
}
```

- [ ] **Step 3: Write the failing repository test (error-mapping table from the spec)**

```dart
// test/features/auth/data/repositories/auth_repository_impl_test.dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:tawseel/features/auth/data/models/auth_response_model.dart';
import 'package:tawseel/features/auth/data/repositories/auth_repository_impl.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

DioException _dioError({required int statusCode, required String message, String? code}) {
  return DioException(
    requestOptions: RequestOptions(path: '/auth/login'),
    response: Response(
      requestOptions: RequestOptions(path: '/auth/login'),
      statusCode: statusCode,
      data: {'success': false, 'error': code ?? 'ERROR', 'message': message},
    ),
    type: DioExceptionType.badResponse,
  );
}

void main() {
  late MockAuthRemoteDataSource remote;
  late AuthRepositoryImpl repository;

  setUp(() {
    remote = MockAuthRemoteDataSource();
    repository = AuthRepositoryImpl(remote);
  });

  group('login', () {
    test('returns Success with mapped AuthUser on 200', () async {
      when(() => remote.login('01029872506', '223456')).thenAnswer((_) async =>
          const AuthResponseModel(
            token: 't',
            userId: 1,
            fullName: 'Test',
            phoneNumber: '01029872506',
            role: 'USER',
            isActive: true,
            isVerified: false,
          ));

      final result = await repository.login('01029872506', '223456');

      expect(result, isA<Success<dynamic>>());
      expect((result as Success).data.role, 'USER');
    });

    test('maps invalid credentials (400) to Arabic message', () async {
      when(() => remote.login(any(), any())).thenThrow(
        _dioError(statusCode: 400, message: 'Invalid credentials', code: 'VALIDATION_ERROR'),
      );

      final result = await repository.login('01000000000', 'wrong');

      expect(result, isA<Failure<dynamic>>());
      expect((result as Failure).message, 'رقم الهاتف أو كلمة المرور غير صحيحة');
    });

    test('maps account disabled (403) to Arabic message', () async {
      when(() => remote.login(any(), any())).thenThrow(
        _dioError(statusCode: 403, message: 'Account is disabled.', code: 'ACCOUNT_DISABLED'),
      );

      final result = await repository.login('01000000000', 'pass');

      expect(result, isA<Failure<dynamic>>());
      expect((result as Failure).message, 'الحساب موقوف، تواصل مع الدعم');
    });

    test('maps connection error to Arabic network message', () async {
      when(() => remote.login(any(), any())).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/auth/login'),
          type: DioExceptionType.connectionError,
        ),
      );

      final result = await repository.login('01000000000', 'pass');

      expect(result, isA<Failure<dynamic>>());
      expect((result as Failure).message, 'تحقق من اتصال الإنترنت');
    });

    test('maps unexpected error to generic Arabic message', () async {
      when(() => remote.login(any(), any())).thenThrow(Exception('boom'));

      final result = await repository.login('01000000000', 'pass');

      expect(result, isA<Failure<dynamic>>());
      expect((result as Failure).message, 'حدث خطأ غير متوقع، حاول مرة أخرى');
    });
  });

  group('register', () {
    test('maps user-already-exists (400) to Arabic message', () async {
      when(() => remote.register(any(), any(), any())).thenThrow(
        _dioError(statusCode: 400, message: 'User already exists', code: 'VALIDATION_ERROR'),
      );

      final result = await repository.register('Name', '01000000000', 'pass123');

      expect(result, isA<Failure<dynamic>>());
      expect((result as Failure).message, 'رقم الهاتف مسجل بالفعل');
    });
  });
}
```

- [ ] **Step 4: Run the test to verify it fails**

Run: `flutter test test/features/auth/data/repositories/auth_repository_impl_test.dart`

Expected: FAIL — compile error, `AuthRepositoryImpl` does not exist yet.

- [ ] **Step 5: Write `AuthRepositoryImpl` to make the test pass**

```dart
// lib/features/auth/data/repositories/auth_repository_impl.dart
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';

@LazySingleton(as: AuthRepository)
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remote;
  AuthRepositoryImpl(this._remote);

  @override
  Future<Result<AuthUser>> login(String phoneNumber, String password) async {
    try {
      final model = await _remote.login(phoneNumber, password);
      return Success(model.toEntity());
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<AuthUser>> register(
      String fullName, String phoneNumber, String password) async {
    try {
      final model = await _remote.register(fullName, phoneNumber, password);
      return Success(model.toEntity());
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
      final data = error.response?.data;
      final serverMessage = data is Map ? data['message'] as String? : null;
      final statusCode = error.response?.statusCode;

      if (statusCode == 403) {
        return 'الحساب موقوف، تواصل مع الدعم';
      }
      if (serverMessage == 'Invalid credentials') {
        return 'رقم الهاتف أو كلمة المرور غير صحيحة';
      }
      if (serverMessage == 'User already exists') {
        return 'رقم الهاتف مسجل بالفعل';
      }
    }
    return 'حدث خطأ غير متوقع، حاول مرة أخرى';
  }
}
```

- [ ] **Step 6: Run the test to verify it passes**

Run: `flutter test test/features/auth/data/repositories/auth_repository_impl_test.dart`

Expected: `All tests passed!` (7 tests)

- [ ] **Step 7: Commit**

```bash
git add lib/features/auth/data test/features/auth/data
git commit -m "feat(auth): add data layer with Arabic error-mapping repository"
```

---

### Task 5: Presentation — `AuthState` and `AuthCubit` (role routing + admin block, TDD)

**Files:**
- Modify: `lib/features/auth/presentation/cubit/auth_state.dart` (full rewrite)
- Modify: `lib/features/auth/presentation/cubit/auth_cubit.dart` (full rewrite)
- Test: `test/features/auth/presentation/cubit/auth_cubit_test.dart`

**Interfaces:**
- Consumes: `LoginUseCase`, `RegisterUseCase` (Task 2), `TokenStorage` (Task 3), `StorageService` (existing, `setUserRole`/`clearSession`), `Result`/`Success`/`Failure`.
- Produces: `AuthState` variants `AuthInitial`, `AuthLoading`, `AuthenticatedAsCustomer(AuthUser user)`, `AuthenticatedAsDriver(AuthUser user)`, `AuthError(String message)`.
- Produces: `AuthCubit` methods `Future<void> login(String phoneNumber, String password)`, `Future<void> register(String fullName, String phoneNumber, String password)`, `Future<void> logout()`.

- [ ] **Step 1: Rewrite `AuthState`**

```dart
// lib/features/auth/presentation/cubit/auth_state.dart
import 'package:equatable/equatable.dart';
import '../../domain/entities/auth_user.dart';

sealed class AuthState extends Equatable {
  const AuthState();
}

final class AuthInitial extends AuthState {
  const AuthInitial();
  @override
  List<Object?> get props => [];
}

final class AuthLoading extends AuthState {
  const AuthLoading();
  @override
  List<Object?> get props => [];
}

final class AuthenticatedAsCustomer extends AuthState {
  final AuthUser user;
  const AuthenticatedAsCustomer(this.user);
  @override
  List<Object?> get props => [user];
}

final class AuthenticatedAsDriver extends AuthState {
  final AuthUser user;
  const AuthenticatedAsDriver(this.user);
  @override
  List<Object?> get props => [user];
}

final class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
  @override
  List<Object?> get props => [message];
}
```

- [ ] **Step 2: Write the failing Cubit test**

```dart
// test/features/auth/presentation/cubit/auth_cubit_test.dart
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/features/auth/domain/entities/auth_user.dart';
import 'package:tawseel/features/auth/domain/usecases/login_usecase.dart';
import 'package:tawseel/features/auth/domain/usecases/register_usecase.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_state.dart';

class MockLoginUseCase extends Mock implements LoginUseCase {}
class MockRegisterUseCase extends Mock implements RegisterUseCase {}
class MockTokenStorage extends Mock implements TokenStorage {}
class MockStorageService extends Mock implements StorageService {}

AuthUser _user({required String role, bool isActive = true}) => AuthUser(
      userId: 1,
      token: 'tok',
      fullName: 'Test',
      phoneNumber: '01000000000',
      role: role,
      isActive: isActive,
      isVerified: false,
    );

void main() {
  late MockLoginUseCase loginUseCase;
  late MockRegisterUseCase registerUseCase;
  late MockTokenStorage tokenStorage;
  late MockStorageService storageService;

  setUp(() {
    loginUseCase = MockLoginUseCase();
    registerUseCase = MockRegisterUseCase();
    tokenStorage = MockTokenStorage();
    storageService = MockStorageService();
    when(() => tokenStorage.saveToken(any())).thenAnswer((_) async {});
    when(() => storageService.setUserRole(any())).thenAnswer((_) async => true);
    when(() => storageService.getUserRole()).thenReturn(null);
  });

  AuthCubit buildCubit() =>
      AuthCubit(loginUseCase, registerUseCase, tokenStorage, storageService);

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthenticatedAsCustomer] on USER login',
    build: () {
      when(() => loginUseCase.call('01000000000', 'pass123'))
          .thenAnswer((_) async => Success(_user(role: 'USER')));
      return buildCubit();
    },
    act: (cubit) => cubit.login('01000000000', 'pass123'),
    expect: () => [const AuthLoading(), isA<AuthenticatedAsCustomer>()],
    verify: (_) {
      verify(() => tokenStorage.saveToken('tok')).called(1);
      verify(() => storageService.setUserRole('customer')).called(1);
    },
  );

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthenticatedAsDriver] on CAPTAIN login',
    build: () {
      when(() => loginUseCase.call('01000000000', 'pass123'))
          .thenAnswer((_) async => Success(_user(role: 'CAPTAIN')));
      return buildCubit();
    },
    act: (cubit) => cubit.login('01000000000', 'pass123'),
    expect: () => [const AuthLoading(), isA<AuthenticatedAsDriver>()],
    verify: (_) {
      verify(() => storageService.setUserRole('driver')).called(1);
    },
  );

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthError] and does not persist session on ADMIN login',
    build: () {
      when(() => loginUseCase.call('01000000000', 'pass123'))
          .thenAnswer((_) async => Success(_user(role: 'ADMIN')));
      return buildCubit();
    },
    act: (cubit) => cubit.login('01000000000', 'pass123'),
    expect: () => [
      const AuthLoading(),
      const AuthError('لا يمكن تسجيل الدخول كمشرف من هذا التطبيق'),
    ],
    verify: (_) {
      verifyNever(() => tokenStorage.saveToken(any()));
      verifyNever(() => storageService.setUserRole(any()));
    },
  );

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthError] with backend message on invalid credentials',
    build: () {
      when(() => loginUseCase.call('01000000000', 'wrong')).thenAnswer(
          (_) async => const Failure('رقم الهاتف أو كلمة المرور غير صحيحة'));
      return buildCubit();
    },
    act: (cubit) => cubit.login('01000000000', 'wrong'),
    expect: () => [
      const AuthLoading(),
      const AuthError('رقم الهاتف أو كلمة المرور غير صحيحة'),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthError] on network failure',
    build: () {
      when(() => loginUseCase.call('01000000000', 'pass123'))
          .thenAnswer((_) async => const Failure('تحقق من اتصال الإنترنت'));
      return buildCubit();
    },
    act: (cubit) => cubit.login('01000000000', 'pass123'),
    expect: () => [const AuthLoading(), const AuthError('تحقق من اتصال الإنترنت')],
  );

  blocTest<AuthCubit, AuthState>(
    'emits [Loading, AuthenticatedAsCustomer] on successful register (auto-login)',
    build: () {
      when(() => registerUseCase.call('Name', '01000000000', 'pass123'))
          .thenAnswer((_) async => Success(_user(role: 'USER')));
      return buildCubit();
    },
    act: (cubit) => cubit.register('Name', '01000000000', 'pass123'),
    expect: () => [const AuthLoading(), isA<AuthenticatedAsCustomer>()],
  );
}
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `flutter test test/features/auth/presentation/cubit/auth_cubit_test.dart`

Expected: FAIL — `AuthCubit` constructor signature does not match / does not compile.

- [ ] **Step 4: Rewrite `AuthCubit` to make the test pass**

```dart
// lib/features/auth/presentation/cubit/auth_cubit.dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/storage/token_storage.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/register_usecase.dart';
import '../../../../core/network/result.dart';
import 'auth_state.dart';

/// AuthCubit — real login/register against the Tawseel backend.
///
/// Per agents.md §4: Cubit → UseCase → Repository → DataSource.
@injectable
class AuthCubit extends Cubit<AuthState> {
  final LoginUseCase _loginUseCase;
  final RegisterUseCase _registerUseCase;
  final TokenStorage _tokenStorage;
  final StorageService _storageService;

  AuthCubit(
    this._loginUseCase,
    this._registerUseCase,
    this._tokenStorage,
    this._storageService,
  ) : super(const AuthInitial()) {
    final savedRole = _storageService.getUserRole();
    if (savedRole == 'customer') {
      emit(const AuthenticatedAsCustomer(_placeholderSessionUser));
    } else if (savedRole == 'driver') {
      emit(const AuthenticatedAsDriver(_placeholderSessionUser));
    }
  }

  Future<void> login(String phoneNumber, String password) async {
    emit(const AuthLoading());
    final result = await _loginUseCase.call(phoneNumber, password);
    await _handleResult(result);
  }

  Future<void> register(
      String fullName, String phoneNumber, String password) async {
    emit(const AuthLoading());
    final result = await _registerUseCase.call(fullName, phoneNumber, password);
    await _handleResult(result);
  }

  Future<void> _handleResult(Result<AuthUser> result) async {
    switch (result) {
      case Success(data: final user):
        if (user.role == 'ADMIN' || user.role == 'SUBADMIN') {
          emit(const AuthError('لا يمكن تسجيل الدخول كمشرف من هذا التطبيق'));
          return;
        }
        await _tokenStorage.saveToken(user.token);
        if (user.role == 'CAPTAIN') {
          await _storageService.setUserRole('driver');
          emit(AuthenticatedAsDriver(user));
        } else {
          await _storageService.setUserRole('customer');
          emit(AuthenticatedAsCustomer(user));
        }
      case Failure(message: final message):
        emit(AuthError(message));
    }
  }

  /// Resets auth state — called on logout.
  Future<void> logout() async {
    await _tokenStorage.clearToken();
    await _storageService.clearSession();
    emit(const AuthInitial());
  }
}

/// Router only cares about the persisted role string to gate routes on app
/// restart (see app_router.dart redirect) — it does not read `AuthState`.
/// This placeholder keeps the constructor session-restore branch valid
/// without re-fetching the profile; screens needing the real user must read
/// it from the state emitted by an explicit login/register call in this session.
const _placeholderSessionUser = AuthUser(
  userId: -1,
  token: '',
  fullName: '',
  phoneNumber: '',
  role: '',
  isActive: true,
  isVerified: true,
);
```

- [ ] **Step 5: Run the test to verify it passes**

Run: `flutter test test/features/auth/presentation/cubit/auth_cubit_test.dart`

Expected: `All tests passed!` (6 tests)

- [ ] **Step 6: Commit**

```bash
git add lib/features/auth/presentation/cubit test/features/auth/presentation
git commit -m "feat(auth): rewrite AuthCubit for real login/register + role routing"
```

---

### Task 6: DI wiring

**Files:**
- Modify: `lib/core/di/register_module.dart`

**Interfaces:**
- Consumes: `ApiClient`, `TokenStorage` (Task 3) — already `@lazySingleton`-annotated on their classes, so no explicit provider methods are needed here; this task only adds the one dependency that needs manual construction (`FlutterSecureStorage` itself has no annotation since it's a third-party class).

- [ ] **Step 1: Register the `FlutterSecureStorage` instance**

```dart
// lib/core/di/register_module.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

@module
abstract class RegisterModule {
  @preResolve
  Future<SharedPreferences> get prefs => SharedPreferences.getInstance();

  @lazySingleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage();
}
```

- [ ] **Step 2: Regenerate the injectable config**

Run: `flutter pub run build_runner build --delete-conflicting-outputs`

Expected: exits 0, `lib/core/di/injection.config.dart` is regenerated and now contains registrations for `ApiClient`, `TokenStorage`, `AuthRemoteDataSourceImpl`, `AuthRepositoryImpl`, `LoginUseCase`, `RegisterUseCase`, `AuthCubit`.

- [ ] **Step 3: Verify**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all existing + new tests pass (13 tests from Tasks 4 and 5, plus any pre-existing tests).

- [ ] **Step 4: Commit**

```bash
git add lib/core/di
git commit -m "chore(di): register FlutterSecureStorage, regenerate injectable config"
```

---

### Task 7: Login screen rewrite

**Files:**
- Modify: `lib/features/auth/presentation/views/login_screen.dart` (full rewrite of `_LoginScreenBody`, keep `_AppLogo`)

**Interfaces:**
- Consumes: `AuthCubit.login(String, String)`, `AuthState` variants (Task 5).

- [ ] **Step 1: Rewrite the screen body**

```dart
// lib/features/auth/presentation/views/login_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';
import '../../../../core/di/injection.dart';

/// Login Screen — real phone+password auth against the backend.
///
/// BlocListener handles navigation + error toasts only.
/// BlocBuilder renders the loading overlay only.
/// Per agents.md §4: never call Navigator from inside BlocBuilder.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<AuthCubit>(),
      child: const _LoginScreenBody(),
    );
  }
}

class _LoginScreenBody extends StatefulWidget {
  const _LoginScreenBody();

  @override
  State<_LoginScreenBody> createState() => _LoginScreenBodyState();
}

class _LoginScreenBodyState extends State<_LoginScreenBody> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  static final _phoneRegex = RegExp(r'^01[0-9]{9}$');

  @override
  void initState() {
    super.initState();
    _phoneController.addListener(() => setState(() {}));
    _passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _isFormValid =>
      _phoneRegex.hasMatch(_phoneController.text.trim()) &&
      _passwordController.text.isNotEmpty;

  void _showErrorToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  InputDecoration _decoration({required String hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.primaryMuted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primaryMuted, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthenticatedAsCustomer) {
          context.go('/customer');
        } else if (state is AuthenticatedAsDriver) {
          context.go('/driver');
        } else if (state is AuthError) {
          _showErrorToast(context, state.message);
        }
      },
      builder: (context, state) {
        final isLoading = state is AuthLoading;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AppColors.white,
            body: Stack(
              children: [
                Positioned(
                  top: -80,
                  right: -50,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: const BoxDecoration(color: AppColors.primaryShadow, shape: BoxShape.circle),
                  ),
                ),
                Positioned(
                  bottom: -100,
                  left: -60,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: const BoxDecoration(color: AppColors.primaryGlow, shape: BoxShape.circle),
                  ),
                ),
                SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'ع السريع',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 48,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryDark,
                              letterSpacing: -1.2,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'الوجهة المستقبلية',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 16, color: AppColors.primaryMuted),
                          ),
                          const SizedBox(height: 56),
                          const Text(
                            'مرحباً بك',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'سجل الدخول للمتابعة',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 40),

                          // Phone field
                          TextField(
                            controller: _phoneController,
                            enabled: !isLoading,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                            decoration: _decoration(hintText: 'رقم الهاتف'),
                          ),
                          const SizedBox(height: 16),

                          // Password field
                          TextField(
                            controller: _passwordController,
                            enabled: !isLoading,
                            obscureText: _obscurePassword,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                            decoration: _decoration(hintText: 'كلمة المرور').copyWith(
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                  color: AppColors.textSecondary,
                                ),
                                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: (_isFormValid && !isLoading)
                                  ? () => context.read<AuthCubit>().login(
                                      _phoneController.text.trim(), _passwordController.text)
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                disabledBackgroundColor: AppColors.primaryMuted.withValues(alpha: 0.5),
                                foregroundColor: AppColors.primaryDeep,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                elevation: 0,
                              ),
                              child: isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primaryDeep),
                                    )
                                  : const Text(
                                      'تسجيل الدخول',
                                      style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w700),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          TextButton(
                            onPressed: isLoading ? null : () => context.push('/register'),
                            child: const Text(
                              'ليس لديك حساب؟ سجل الآن',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 2: Verify it compiles**

Run: `flutter analyze lib/features/auth/presentation/views/login_screen.dart`

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
git add lib/features/auth/presentation/views/login_screen.dart
git commit -m "feat(auth): rewrite login screen with real phone+password form"
```

---

### Task 8: Register screen (new) + router wiring

**Files:**
- Create: `lib/features/auth/presentation/views/register_screen.dart`
- Modify: `lib/core/router/app_router.dart`

**Interfaces:**
- Consumes: `AuthCubit.register(String, String, String)`, `AuthState` (Task 5).

- [ ] **Step 1: Write the register screen**

```dart
// lib/features/auth/presentation/views/register_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/di/injection.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<AuthCubit>(),
      child: const _RegisterScreenBody(),
    );
  }
}

class _RegisterScreenBody extends StatefulWidget {
  const _RegisterScreenBody();

  @override
  State<_RegisterScreenBody> createState() => _RegisterScreenBodyState();
}

class _RegisterScreenBodyState extends State<_RegisterScreenBody> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;

  static final _phoneRegex = RegExp(r'^01[0-9]{9}$');

  @override
  void initState() {
    super.initState();
    for (final c in [_nameController, _phoneController, _passwordController, _confirmController]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool get _isFormValid =>
      _nameController.text.trim().isNotEmpty &&
      _phoneRegex.hasMatch(_phoneController.text.trim()) &&
      _passwordController.text.length >= 6 &&
      _confirmController.text == _passwordController.text;

  void _showErrorToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold), textAlign: TextAlign.center),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  InputDecoration _decoration({required String hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.primaryMuted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.primaryMuted, width: 1)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthenticatedAsCustomer) {
          context.go('/customer');
        } else if (state is AuthError) {
          _showErrorToast(context, state.message);
        }
      },
      builder: (context, state) {
        final isLoading = state is AuthLoading;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AppColors.white,
            appBar: AppBar(
              backgroundColor: AppColors.white,
              elevation: 0,
              centerTitle: true,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary),
                onPressed: () => context.pop(),
              ),
              title: const Text('إنشاء حساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _nameController,
                    enabled: !isLoading,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    decoration: _decoration(hintText: 'الاسم بالكامل'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _phoneController,
                    enabled: !isLoading,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    decoration: _decoration(hintText: 'رقم الهاتف'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passwordController,
                    enabled: !isLoading,
                    obscureText: _obscurePassword,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    decoration: _decoration(hintText: 'كلمة المرور (٦ أحرف على الأقل)').copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: AppColors.textSecondary),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _confirmController,
                    enabled: !isLoading,
                    obscureText: _obscurePassword,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    decoration: _decoration(hintText: 'تأكيد كلمة المرور'),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: (_isFormValid && !isLoading)
                        ? () => context.read<AuthCubit>().register(
                            _nameController.text.trim(), _phoneController.text.trim(), _passwordController.text)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      disabledBackgroundColor: AppColors.primaryMuted.withValues(alpha: 0.5),
                      foregroundColor: AppColors.primaryDeep,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                    child: isLoading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primaryDeep))
                        : const Text('إنشاء حساب', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: isLoading ? null : () => context.pop(),
                    child: const Text('لديك حساب بالفعل؟ سجل الدخول', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 2: Wire the route and extend the unauthenticated allow-list**

In `lib/core/router/app_router.dart`:

1. Add the import near the other auth import (line 6):
```dart
import '../../features/auth/presentation/views/register_screen.dart';
```

2. Change the "enforce login if not logged in" block (currently lines 55-60):
```dart
    // 2. Enforce login if not logged in
    if (!isLoggedIn) {
      if (location != '/login' && location != '/register' && location != '/splash') {
        return '/login';
      }
      return null;
    }
```

3. Change the "redirect away from entry pages" check (currently line 63):
```dart
    if (location == '/login' || location == '/register' || location == '/onboarding' || location == '/splash') {
```

4. Add the route (near the existing `/login` `GoRoute`, currently lines 86-90):
```dart
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
```

- [ ] **Step 3: Verify**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all tests pass (same count as Task 6, no regressions).

- [ ] **Step 4: Commit**

```bash
git add lib/features/auth/presentation/views/register_screen.dart lib/core/router/app_router.dart
git commit -m "feat(auth): add register screen and wire /register route"
```

---

### Task 9: Final integration check

**Files:** none (verification only)

- [ ] **Step 1: Full analyze + test run**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all tests pass, 0 failures.

- [ ] **Step 2: Manual smoke test (requires `Tawseel-Backend` running on `localhost:3000` and an Android emulator/device — emulators must use `http://10.0.2.2:3000/api/v1` instead of `localhost`, note this to the user if testing on emulator)**

Steps to hand to the user for manual verification (cannot be automated in this environment):
1. Start the backend: `cd Tawseel-Backend && npm run dev`.
2. Run the app: `flutter run`.
3. From `/login`, tap "ليس لديك حساب؟ سجل الآن" → register a new client account → confirm auto-navigation to `/customer/home`.
4. Log out (existing profile screen logout, if present) and log back in with the same phone/password → confirm navigation to `/customer/home` again.
5. Log in with a known CAPTAIN test account (e.g. from the Postman collection) → confirm navigation to `/driver/home`.
6. Attempt login with a wrong password → confirm the red "رقم الهاتف أو كلمة المرور غير صحيحة" toast appears and the screen stays on `/login`.
7. Turn off the backend (or airplane mode) and attempt login → confirm "تحقق من اتصال الإنترنت" toast.

- [ ] **Step 3: Report results back, do not commit further changes in this task**

---

## Plan Self-Review Notes

- Spec coverage: login form ✓ (Task 7), register form ✓ (Task 8), role routing ✓ (Task 5), all 5 error-mapping rows ✓ (Task 4 test + Task 5 admin-block test), router minimal-change requirement ✓ (Task 8 step 2 shows exact diffs, not a rewrite), DI ✓ (Task 6), Cubit test requirement from rulebook §8 ✓ (Task 5).
- `AuthCubit`'s constructor session-restore branch (Task 5) cannot reconstruct a full `AuthUser` from a bare role string in `SharedPreferences` — documented via the `_placeholderSessionUser` comment. This is a pre-existing limitation carried over from the current mocked implementation (same gap existed before this plan) — the router's redirect already works off the raw role string, not `AuthState`, so this doesn't block navigation; it only means a cold-start session doesn't have the user's real name available without an extra profile fetch, which is out of scope for this plan.
