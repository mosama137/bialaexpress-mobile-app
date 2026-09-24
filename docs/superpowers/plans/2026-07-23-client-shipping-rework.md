# Client Shipping (شحن) Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rework the client شحن screens to match the full field list from the PDF spec (اسم المستلم, رقم المستلم, العنوان/route, نوع الشحنة, وصف الشحنة, سعر التحصيل, سعر التوصيل) with a mock route/price table for the outside-city case.

**Architecture:** Stays within `features/customer_shipping/presentation/` — no new `data`/`domain` layers (order submission remains a local mock, no real endpoint to call yet; see `docs/recommended-endpoints.md` §1). `ShippingRoute` is a plain 3-field Dart class living directly in `shipping_cubit.dart`.

**Tech Stack:** Flutter, `flutter_bloc`, existing `ShippingCubit`/`ShippingState` (unchanged shape), `flutter_test` widget tests.

## Global Constraints

- Arabic-only UI copy, RTL, `Cairo` font, `AppColors` constants only — no inline hex (rulebook §1, §9).
- `AnimatedSize`/`AnimatedSwitcher` for the inside/outside conditional field reveal, not a hard jump (rulebook §2.1, already the pattern in the current screen — keep it).
- Views call Cubit methods only; validation logic lives in the presentation layer's form validators, not buried elsewhere (rulebook §3, §7).
- Phone numbers validated with an explicit regex in the presentation layer (rulebook §7) — reuse the same `01[0-9]{9}` pattern as the login screen (`login_screen.dart`), per user confirmation.
- Required fields disable the submit button rather than only erroring on submit-press, where feasible (rulebook §7) — matches the existing `_isFormValid` pattern.
- Widget test required for the conditional-field-reveal CRITICAL LOGIC point (rulebook §8) — already exists (`test/shipping_test.dart`), gets rewritten to match the new fields instead of the removed `تفاصيل إضافية للأوردر` field.
- No backend calls — `ShippingCubit.submitShippingRequest()` stays a local mock. Full target request/response JSON already documented in `docs/recommended-endpoints.md` §1.
- Full field list and confirmed decisions: see `docs/superpowers/specs/2026-07-23-client-shipping-rework-design.md`.

---

### Task 1: `ShippingRoute` mock table on `ShippingCubit`

**Files:**
- Modify: `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart`
- Test: `test/shipping_test.dart` (existing `ShippingCubit Tests` group)

**Interfaces:**
- Produces: `class ShippingRoute { final String from; final String to; final double deliveryCost; }` (in `shipping_cubit.dart`).
- Produces: `static const List<ShippingRoute> ShippingCubit.mockRoutes`.

- [ ] **Step 1: Write the failing test**

Add to the existing `group('ShippingCubit Tests', ...)` block in `test/shipping_test.dart`:

```dart
    test('mockRoutes contains the بيلا → الجرايدة route at 25.00', () {
      expect(ShippingCubit.mockRoutes, hasLength(1));
      final route = ShippingCubit.mockRoutes.first;
      expect(route.from, 'بيلا');
      expect(route.to, 'الجرايدة');
      expect(route.deliveryCost, 25.00);
    });
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/shipping_test.dart`

Expected: FAIL — `ShippingCubit.mockRoutes` does not exist (compile error).

- [ ] **Step 3: Add `ShippingRoute` and `mockRoutes` to make it pass**

Replace the full contents of `lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart`:

```dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'shipping_state.dart';

/// A single deliverable route for شحن إلى القرى المجاورة, with its fixed
/// delivery price. Mocked until GET /client/pricing returns real data
/// (see docs/recommended-endpoints.md §1.1).
class ShippingRoute {
  final String from;
  final String to;
  final double deliveryCost;

  const ShippingRoute({
    required this.from,
    required this.to,
    required this.deliveryCost,
  });
}

@injectable
class ShippingCubit extends Cubit<ShippingState> {
  ShippingCubit() : super(const ShippingInitial(isOutside: false));

  /// Mock route/price table for the outside-city case. One entry today,
  /// matching the single example seeded via POST /admin/pricing/ship/external
  /// in the Postman collection — extend this list once more routes exist.
  static const List<ShippingRoute> mockRoutes = [
    ShippingRoute(from: 'بيلا', to: 'الجرايدة', deliveryCost: 25.00),
  ];

  /// Initializes the shipping type selection.
  void init(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  /// Toggles the shipping type between inside and outside.
  void toggleShippingType(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  /// Simulates shipping request submission.
  Future<void> submitShippingRequest() async {
    final currentIsOutside = state.isOutside;
    emit(ShippingLoading(isOutside: currentIsOutside));

    await Future.delayed(const Duration(milliseconds: 1500));

    emit(ShippingSuccess(isOutside: currentIsOutside));
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/shipping_test.dart`

Expected: the new test passes (other tests in this file will still fail/error at this point — Task 3 rewrites the rest of the file. That's expected; just confirm the new test specifically passes, e.g. `flutter test test/shipping_test.dart --plain-name "mockRoutes contains"`).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shipping/presentation/cubit/shipping_cubit.dart test/shipping_test.dart
git commit -m "feat(shipping): add ShippingRoute mock price table to ShippingCubit"
```

---

### Task 2: Update type-selection card copy

**Files:**
- Modify: `lib/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart:49-63`

**Interfaces:** none (copy-only change, no new interface).

- [ ] **Step 1: Update the two card titles/subtitles**

In `shipping_type_selection_screen.dart`, change the two `_buildSelectionCard` calls:

```dart
              _buildSelectionCard(
                context: context,
                title: 'شحن داخل مدينة بيلا',
                subtitle: 'توصيل داخل بيلا',
                icon: Icons.location_city,
                isOutside: false,
              ),
              const SizedBox(height: 16),
              _buildSelectionCard(
                context: context,
                title: 'شحن إلى القرى المجاورة',
                subtitle: 'توصيل للقرى المجاورة',
                icon: Icons.local_shipping,
                isOutside: true,
              ),
```

- [ ] **Step 2: Verify it compiles**

Run: `flutter analyze lib/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart`

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
git add lib/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart
git commit -m "feat(shipping): update type-selection card copy to بيلا branding"
```

---

### Task 3: Rework `ShippingRequestScreen` fields

**Files:**
- Modify: `lib/features/customer_shipping/presentation/views/shipping_request_screen.dart` (full rewrite)
- Test: `test/shipping_test.dart` (`ShippingRequestScreen Widget Tests` group, rewritten)

**Interfaces:**
- Consumes: `ShippingCubit.mockRoutes`, `ShippingRoute` (Task 1), `ShippingCubit.submitShippingRequest()`, `ShippingState`/`ShippingInitial`/`ShippingLoading`/`ShippingSuccess` (existing, unchanged).

- [ ] **Step 1: Write the failing widget test**

Replace the `ShippingRequestScreen Widget Tests` group in `test/shipping_test.dart` (keep the `ShippingCubit Tests` group from Task 1 as-is):

```dart
  group('ShippingRequestScreen Widget Tests', () {
    late ShippingCubit shippingCubit;

    setUp(() {
      shippingCubit = ShippingCubit();
    });

    Widget createWidgetUnderTest({required bool isOutside}) {
      shippingCubit.init(isOutside);
      return MaterialApp(
        home: BlocProvider<ShippingCubit>.value(
          value: shippingCubit,
          child: ShippingRequestScreen(isOutsideType: isOutside),
        ),
      );
    }

    testWidgets('inside-city form shows العنوان and editable سعر التوصيل, no route dropdown', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(isOutside: false));
      await tester.pumpAndSettle();

      expect(find.text('العنوان'), findsOneWidget);
      expect(find.text('سعر التحصيل'), findsOneWidget);
      expect(find.text('سعر التوصيل'), findsOneWidget);
      expect(find.text('المسار'), findsNothing);
    });

    testWidgets('outside-city form shows route dropdown instead of العنوان, no manual price entry', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(isOutside: true));
      await tester.pumpAndSettle();

      expect(find.text('المسار'), findsOneWidget);
      expect(find.text('العنوان'), findsNothing);
      expect(find.text('سعر التحصيل'), findsOneWidget);
    });

    testWidgets('picking a route on the outside-city form auto-fills read-only سعر التوصيل', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(isOutside: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<ShippingRoute>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('بيلا → الجرايدة').last);
      await tester.pumpAndSettle();

      expect(find.text('25.00'), findsOneWidget);
    });
  });
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/shipping_test.dart`

Expected: FAIL — current screen has no العنوان/المسار/سعر التحصيل fields.

- [ ] **Step 3: Rewrite `ShippingRequestScreen`**

Replace the full contents of `lib/features/customer_shipping/presentation/views/shipping_request_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../cubit/shipping_cubit.dart';
import '../cubit/shipping_state.dart';

class ShippingRequestScreen extends StatefulWidget {
  final bool isOutsideType;
  const ShippingRequestScreen({super.key, required this.isOutsideType});

  @override
  State<ShippingRequestScreen> createState() => _ShippingRequestScreenState();
}

class _ShippingRequestScreenState extends State<ShippingRequestScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _collectionPriceController = TextEditingController();
  final _deliveryPriceController = TextEditingController();
  String? _selectedShipmentType;
  ShippingRoute? _selectedRoute;

  static final _phoneRegex = RegExp(r'^01[0-9]{9}$');

  @override
  void initState() {
    super.initState();
    context.read<ShippingCubit>().init(widget.isOutsideType);

    for (final c in [
      _nameController,
      _phoneController,
      _addressController,
      _descriptionController,
      _collectionPriceController,
      _deliveryPriceController,
    ]) {
      c.addListener(_onFieldChanged);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _collectionPriceController.dispose();
    _deliveryPriceController.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    setState(() {});
  }

  bool _isFormValid(bool isOutside) {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final type = _selectedShipmentType;
    final description = _descriptionController.text.trim();
    final collectionPrice = _collectionPriceController.text.trim();

    final baseValid = name.isNotEmpty &&
        _phoneRegex.hasMatch(phone) &&
        type != null &&
        description.isNotEmpty &&
        collectionPrice.isNotEmpty &&
        double.tryParse(collectionPrice) != null;

    if (isOutside) {
      return baseValid && _selectedRoute != null;
    }

    final address = _addressController.text.trim();
    final deliveryPrice = _deliveryPriceController.text.trim();
    return baseValid &&
        address.isNotEmpty &&
        deliveryPrice.isNotEmpty &&
        double.tryParse(deliveryPrice) != null;
  }

  InputDecoration _buildInputDecoration({required String hintText, String? suffixText, bool readOnly = false}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.primaryMuted, fontSize: 14),
      suffixText: suffixText,
      suffixStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.textSecondary, fontWeight: FontWeight.bold),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: readOnly ? AppColors.surface : AppColors.white,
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

  Widget _fieldLabel(String text) => Text(
        text,
        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'تفاصيل الشحنة',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: BlocConsumer<ShippingCubit, ShippingState>(
          listener: (context, state) {
            if (state is ShippingSuccess) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('جار تحضير الشحن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  backgroundColor: AppColors.primary,
                  behavior: SnackBarBehavior.floating,
                  margin: EdgeInsets.all(16),
                ),
              );
              context.go('/customer/history');
            }
          },
          builder: (context, state) {
            final isOutside = state.isOutside;
            final isFormValid = _isFormValid(isOutside);
            final isLoading = state is ShippingLoading;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.inactive, width: 1),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تفاصيل الشحنة',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 16),

                        _fieldLabel('اسم المستلم'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _nameController,
                          enabled: !isLoading,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: 'أدخل اسم المستلم'),
                        ),
                        const SizedBox(height: 16),

                        _fieldLabel('رقم المستلم'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _phoneController,
                          enabled: !isLoading,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: '01xxxxxxxxx'),
                        ),
                        const SizedBox(height: 16),

                        // Conditional: العنوان (inside) vs المسار (outside)
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          child: isOutside
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _fieldLabel('المسار'),
                                    const SizedBox(height: 6),
                                    DropdownButtonFormField<ShippingRoute>(
                                      initialValue: _selectedRoute,
                                      hint: const Text('اختر المسار', style: TextStyle(fontFamily: 'Cairo', color: AppColors.primaryMuted, fontSize: 14)),
                                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                                      decoration: _buildInputDecoration(hintText: ''),
                                      items: ShippingCubit.mockRoutes.map((route) {
                                        return DropdownMenuItem<ShippingRoute>(
                                          value: route,
                                          child: Text('${route.from} → ${route.to}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15)),
                                        );
                                      }).toList(),
                                      onChanged: isLoading
                                          ? null
                                          : (route) {
                                              setState(() {
                                                _selectedRoute = route;
                                                _deliveryPriceController.text = route?.deliveryCost.toStringAsFixed(2) ?? '';
                                              });
                                            },
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _fieldLabel('العنوان'),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _addressController,
                                      enabled: !isLoading,
                                      textDirection: TextDirection.rtl,
                                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                                      decoration: _buildInputDecoration(hintText: 'أدخل العنوان'),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                ),
                        ),

                        _fieldLabel('نوع الشحنة'),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedShipmentType,
                          hint: const Text('اختر نوع الشحنة', style: TextStyle(fontFamily: 'Cairo', color: AppColors.primaryMuted, fontSize: 14)),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                          decoration: _buildInputDecoration(hintText: ''),
                          items: ['كيس', 'طرد', 'شوال'].map((val) {
                            return DropdownMenuItem<String>(value: val, child: Text(val, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15)));
                          }).toList(),
                          onChanged: isLoading ? null : (val) => setState(() => _selectedShipmentType = val),
                        ),
                        const SizedBox(height: 16),

                        _fieldLabel('وصف الشحنة'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _descriptionController,
                          enabled: !isLoading,
                          textDirection: TextDirection.rtl,
                          maxLines: 2,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: 'صف محتوى الشحنة'),
                        ),
                        const SizedBox(height: 16),

                        _fieldLabel('سعر التحصيل'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _collectionPriceController,
                          enabled: !isLoading,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: '0.00 (صفر إذا دفع إلكترونياً)', suffixText: 'ج.م'),
                        ),
                        const SizedBox(height: 16),

                        _fieldLabel('سعر التوصيل'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _deliveryPriceController,
                          enabled: !isLoading && !isOutside,
                          readOnly: isOutside,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                          decoration: _buildInputDecoration(hintText: isOutside ? 'اختر المسار أولاً' : '0.00', suffixText: 'ج.م', readOnly: isOutside),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: (isFormValid && !isLoading) ? () => context.read<ShippingCubit>().submitShippingRequest() : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: AppColors.primaryMuted.withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: isLoading
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, valueColor: AlwaysStoppedAnimation<Color>(AppColors.white)))
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('تأكيد الشحن', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.white)),
                                SizedBox(width: 8),
                                Icon(Icons.local_shipping, color: AppColors.white),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/shipping_test.dart`

Expected: `All tests passed!` (4 cubit tests + 3 widget tests = 7 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shipping/presentation/views/shipping_request_screen.dart test/shipping_test.dart
git commit -m "feat(shipping): rework request form with full field list + route auto-price"
```

---

### Task 4: Final integration check

**Files:** none (verification only)

- [ ] **Step 1: Full analyze + test run**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all tests pass (25 from the login sub-project + 7 from this one = 32), 0 failures.

- [ ] **Step 2: Manual smoke test (no backend needed — this flow is fully mocked)**

Steps to hand to the user:
1. `flutter run`, log in as a client.
2. From home, tap شحن → confirm the two cards read "شحن داخل مدينة بيلا" / "شحن إلى القرى المجاورة".
3. Tap the first card → confirm العنوان field is present, submit button stays disabled until all 7 fields are filled (try leaving رقم المستلم as `123` — button should stay disabled until it's a valid `01xxxxxxxxx` number).
4. Go back, tap the second card → confirm العنوان is gone, المسار dropdown is present instead; pick `بيلا → الجرايدة` and confirm سعر التوصيل auto-fills to `25.00` and can't be typed into.
5. Fill the rest, submit → confirm the same "جار تحضير الشحن" toast + navigation to history as before (unchanged success path).

- [ ] **Step 3: Report results back, do not commit further changes in this task**

---

## Plan Self-Review Notes

- Spec coverage: full field list for both variants ✓ (Task 3), mock route/price table ✓ (Task 1), card copy update ✓ (Task 2), phone regex reuse ✓ (Task 3), read-only auto-fill on route pick ✓ (Task 3 + its widget test).
- **Deviation from spec:** the design spec mentioned a `routePrice()` lookup method on `ShippingCubit`. This plan drops it — the route dropdown's value type is `ShippingRoute` itself (not a `from`/`to` string pair), so the widget reads `route.deliveryCost` directly with no lookup indirection needed. Same requirement satisfied (auto-filled, read-only, sourced from the mock table) with less code. Task 1's test (`mockRoutes contains...`) covers the "guards against a copy-paste bug" concern the spec raised, without needing the extra method.
- Type consistency: `ShippingRoute` (Task 1) is imported and used as-is in Task 3's dropdown and test — no signature drift.
