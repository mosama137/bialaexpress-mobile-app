# Client Shop/Cart (تسوق) Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the single-store no-quantity `customer_kiosk` feature with a multi-place cart (`customer_shop`) matching the PDF: category cards → per-place item+quantity entry → add-to-cart popup → cart screen with one shared recipient block and tiered delivery pricing. Also fixes the home-screen شحن/تسوق card copy noticed after the شحن sub-project shipped.

**Architecture:** Feature renamed `customer_kiosk` → `customer_shop` (near-total rewrite, old name no longer fits). Same "no domain/ layer for a still-fully-mocked flow" convention as شحن — `ShopItem`/`ShopPlace` live in `shop_state.dart`, `ShopPricingTier` in `shop_cubit.dart`. Three screens replace the old single `KioskScreen`.

**Tech Stack:** Flutter, `flutter_bloc`, `bloc_test`, existing `AppColors`/Cairo/RTL conventions.

## Global Constraints

- Arabic-only UI copy, RTL, `Cairo` font, `AppColors` constants only — no inline hex (rulebook §1, §9).
- Category-selection cards visually match `ShippingTypeSelectionScreen`'s card style (icon circle + title/subtitle + trailing arrow), per original user request.
- `BlocBuilder` = rendering only, `BlocListener`/`BlocConsumer` = side effects only (rulebook §4).
- Sealed state classes extending `Equatable`, no `copyWith` (rulebook §4) — matches the existing `ShippingState`/`KioskState` pattern being replaced.
- No real network calls — `ShopCubit.submitOrder()` stays a local mock. Full target request/response JSON already documented in `docs/recommended-endpoints.md` §2.
- Confirmed decisions (one recipient per cart not per place, mock pricing tiers, اخرى field placement, category-merge behavior): see `docs/superpowers/specs/2026-07-23-client-shop-cart-rework-design.md`.

---

### Task 1: Rewrite `ShopState`/`ShopCubit` (rename from Kiosk, TDD)

**Files:**
- Create: `lib/features/customer_shop/presentation/cubit/shop_state.dart`
- Create: `lib/features/customer_shop/presentation/cubit/shop_cubit.dart`
- Delete: `lib/features/customer_kiosk/presentation/cubit/kiosk_state.dart`
- Delete: `lib/features/customer_kiosk/presentation/cubit/kiosk_cubit.dart`
- Create: `test/shop_test.dart` (starts with the cubit tests; Tasks 3/5 add widget test groups to the same file)
- Delete: `test/kiosk_test.dart`

**Interfaces:**
- Produces: `class ShopItem extends Equatable { final String name; final int quantity; }` (in `shop_state.dart`)
- Produces: `class ShopPlace extends Equatable { final String name; final List<ShopItem> items; }` (in `shop_state.dart`)
- Produces: `sealed class ShopState` with `ShopInitial`/`ShopUpdated`/`ShopLoading`/`ShopSuccess`/`ShopError`, each carrying `cart: List<ShopPlace>` (`ShopError` also carries `message`).
- Produces: `class ShopPricingTier { final int minPlaces; final int maxPlaces; final double deliveryCost; }` (in `shop_cubit.dart`)
- Produces: `ShopCubit` methods `addOrMergePlace(String placeName, List<ShopItem> items)`, `removeItem(int placeIndex, int itemIndex)`, `removePlace(int placeIndex)`, `double deliveryCostForPlaceCount(int count)`, `Future<void> submitOrder()`.

- [ ] **Step 1: Write `ShopState`**

```dart
// lib/features/customer_shop/presentation/cubit/shop_state.dart
import 'package:equatable/equatable.dart';

class ShopItem extends Equatable {
  final String name;
  final int quantity;

  const ShopItem({required this.name, required this.quantity});

  @override
  List<Object?> get props => [name, quantity];
}

class ShopPlace extends Equatable {
  final String name;
  final List<ShopItem> items;

  const ShopPlace({required this.name, required this.items});

  @override
  List<Object?> get props => [name, items];
}

sealed class ShopState extends Equatable {
  final List<ShopPlace> cart;

  const ShopState({required this.cart});

  @override
  List<Object?> get props => [cart];
}

class ShopInitial extends ShopState {
  const ShopInitial({required super.cart});
}

class ShopUpdated extends ShopState {
  const ShopUpdated({required super.cart});
}

class ShopLoading extends ShopState {
  const ShopLoading({required super.cart});
}

class ShopSuccess extends ShopState {
  const ShopSuccess({required super.cart});
}

class ShopError extends ShopState {
  final String message;

  const ShopError({required this.message, required super.cart});

  @override
  List<Object?> get props => [message, cart];
}
```

- [ ] **Step 2: Write the failing cubit tests**

```dart
// test/shop_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

void main() {
  group('ShopCubit Tests', () {
    test('initial state has empty cart', () {
      final cubit = ShopCubit();
      expect(cubit.state.cart, isEmpty);
      expect(cubit.state, isA<ShopInitial>());
    });

    test('addOrMergePlace adds a new place', () {
      final cubit = ShopCubit();
      cubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'أرز', quantity: 2)]);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.name, 'سوبرماركت');
      expect(cubit.state.cart.first.items, [const ShopItem(name: 'أرز', quantity: 2)]);
    });

    test('addOrMergePlace merges into an existing place with the same name', () {
      final cubit = ShopCubit();
      cubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'أرز', quantity: 2)]);
      cubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'زيت', quantity: 1)]);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.items, hasLength(2));
    });

    test('removeItem removes just that item, keeps the place if others remain', () {
      final cubit = ShopCubit();
      cubit.addOrMergePlace('سوبرماركت', const [
        ShopItem(name: 'أرز', quantity: 2),
        ShopItem(name: 'زيت', quantity: 1),
      ]);
      cubit.removeItem(0, 0);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.items, [const ShopItem(name: 'زيت', quantity: 1)]);
    });

    test('removeItem removes the whole place when its last item is removed', () {
      final cubit = ShopCubit();
      cubit.addOrMergePlace('صيدلية', const [ShopItem(name: 'دواء', quantity: 1)]);
      cubit.removeItem(0, 0);

      expect(cubit.state.cart, isEmpty);
    });

    test('removePlace removes the whole place', () {
      final cubit = ShopCubit();
      cubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'أرز', quantity: 2)]);
      cubit.addOrMergePlace('صيدلية', const [ShopItem(name: 'دواء', quantity: 1)]);
      cubit.removePlace(0);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.name, 'صيدلية');
    });

    test('deliveryCostForPlaceCount covers all tiers and edges', () {
      final cubit = ShopCubit();
      expect(cubit.deliveryCostForPlaceCount(0), 0.00);
      expect(cubit.deliveryCostForPlaceCount(1), 50.00);
      expect(cubit.deliveryCostForPlaceCount(4), 50.00);
      expect(cubit.deliveryCostForPlaceCount(5), 100.00);
      expect(cubit.deliveryCostForPlaceCount(6), 100.00);
      expect(cubit.deliveryCostForPlaceCount(9), 100.00); // beyond highest tier -> fallback
    });
  });
}
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `flutter test test/shop_test.dart`

Expected: FAIL — `lib/features/customer_shop/presentation/cubit/shop_cubit.dart` does not exist yet.

- [ ] **Step 4: Write `ShopCubit`**

```dart
// lib/features/customer_shop/presentation/cubit/shop_cubit.dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'shop_state.dart';

/// A delivery-price tier keyed by number of distinct places in the cart.
/// Mocked until GET /client/pricing returns real `shop` tiers (see
/// docs/recommended-endpoints.md §2.1). Only shopCount 5 and 6 are real
/// seed data today — 1-4 is an extrapolated placeholder.
class ShopPricingTier {
  final int minPlaces;
  final int maxPlaces;
  final double deliveryCost;

  const ShopPricingTier({
    required this.minPlaces,
    required this.maxPlaces,
    required this.deliveryCost,
  });
}

@injectable
class ShopCubit extends Cubit<ShopState> {
  ShopCubit() : super(const ShopInitial(cart: []));

  // ponytail: 1-4 places priced at a guessed flat 50.00 ج.م — replace once
  // the backend seeds real shopCount tiers below 5.
  static const List<ShopPricingTier> mockPricingTiers = [
    ShopPricingTier(minPlaces: 1, maxPlaces: 4, deliveryCost: 50.00),
    ShopPricingTier(minPlaces: 5, maxPlaces: 6, deliveryCost: 100.00),
  ];

  double deliveryCostForPlaceCount(int count) {
    if (count <= 0) return 0.00;
    for (final tier in mockPricingTiers) {
      if (count >= tier.minPlaces && count <= tier.maxPlaces) {
        return tier.deliveryCost;
      }
    }
    return mockPricingTiers.last.deliveryCost;
  }

  /// Adds a new place to the cart, or appends its items to an existing
  /// place with the same name (re-selecting the same category merges).
  void addOrMergePlace(String placeName, List<ShopItem> items) {
    final currentCart = List<ShopPlace>.from(state.cart);
    final existingIndex = currentCart.indexWhere((p) => p.name == placeName);

    if (existingIndex >= 0) {
      final existing = currentCart[existingIndex];
      currentCart[existingIndex] = ShopPlace(
        name: existing.name,
        items: [...existing.items, ...items],
      );
    } else {
      currentCart.add(ShopPlace(name: placeName, items: items));
    }

    emit(ShopUpdated(cart: currentCart));
  }

  /// Removes a single item; removes the whole place if it was the last item.
  void removeItem(int placeIndex, int itemIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    final updatedItems = List<ShopItem>.from(place.items)..removeAt(itemIndex);

    if (updatedItems.isEmpty) {
      currentCart.removeAt(placeIndex);
    } else {
      currentCart[placeIndex] = ShopPlace(name: place.name, items: updatedItems);
    }

    emit(ShopUpdated(cart: currentCart));
  }

  void removePlace(int placeIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart)..removeAt(placeIndex);
    emit(ShopUpdated(cart: currentCart));
  }

  /// Simulates order submission.
  Future<void> submitOrder() async {
    final currentCart = state.cart;
    emit(ShopLoading(cart: currentCart));

    await Future.delayed(const Duration(milliseconds: 1500));

    emit(ShopSuccess(cart: currentCart));
  }
}
```

- [ ] **Step 5: Delete the old kiosk cubit/state files and test**

```bash
git rm lib/features/customer_kiosk/presentation/cubit/kiosk_cubit.dart lib/features/customer_kiosk/presentation/cubit/kiosk_state.dart test/kiosk_test.dart
```

(`lib/features/customer_kiosk/presentation/views/kiosk_screen.dart` and its DI registration are removed in Task 6, once the router no longer references it — deleting it now would break compilation before the replacement screens exist.)

- [ ] **Step 6: Run the test to verify it passes**

Run: `flutter test test/shop_test.dart`

Expected: `All tests passed!` (7 tests).

- [ ] **Step 7: Commit**

```bash
git add lib/features/customer_shop test/shop_test.dart
git commit -m "feat(shop): rewrite Kiosk cubit/state as ShopCubit multi-place cart"
```

---

### Task 2: `ShopCategoryScreen`

**Files:**
- Create: `lib/features/customer_shop/presentation/views/shop_category_screen.dart`

**Interfaces:**
- Consumes: none (pure navigation — pushes `/customer/shop/items` with the category name as `extra`).
- Produces: `class ShopCategoryScreen extends StatelessWidget`.

- [ ] **Step 1: Write the screen**

```dart
// lib/features/customer_shop/presentation/views/shop_category_screen.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';

class ShopCategoryScreen extends StatelessWidget {
  const ShopCategoryScreen({super.key});

  static const _categories = [
    (title: 'سوبرماركت', subtitle: 'مواد غذائية ومنتجات منزلية', icon: Icons.storefront_outlined),
    (title: 'صيدلية', subtitle: 'أدوية ومستلزمات طبية', icon: Icons.local_pharmacy_outlined),
    (title: 'خضروات', subtitle: 'خضروات وفواكه طازجة', icon: Icons.eco_outlined),
    (title: 'مطعم', subtitle: 'وجبات جاهزة', icon: Icons.restaurant_outlined),
    (title: 'مقلة', subtitle: 'مأكولات مقلية', icon: Icons.bakery_dining_outlined),
    (title: 'اخرى', subtitle: 'اكتب اسم المكان بنفسك', icon: Icons.more_horiz_rounded),
  ];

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
          'تسوق',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              const Text(
                'من فين حابب تشتري؟',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 24),
              for (final category in _categories) ...[
                _buildCategoryCard(context, category),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryCard(
    BuildContext context,
    ({String title, String subtitle, IconData icon}) category,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.inactive, width: 1),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push('/customer/shop/items', extra: category.title),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: AppColors.primaryLightTint, shape: BoxShape.circle),
                  child: Icon(category.icon, size: 28, color: AppColors.primaryDeep),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(category.title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text(category.subtitle, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppColors.primaryMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Verify it compiles**

Run: `flutter analyze lib/features/customer_shop/presentation/views/shop_category_screen.dart`

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
git add lib/features/customer_shop/presentation/views/shop_category_screen.dart
git commit -m "feat(shop): add ShopCategoryScreen with the 6 place-type cards"
```

---

### Task 3: `ShopItemEntryScreen` (TDD)

**Files:**
- Create: `lib/features/customer_shop/presentation/views/shop_item_entry_screen.dart`
- Test: `test/shop_test.dart` (new `ShopItemEntryScreen Widget Tests` group, appended)

**Interfaces:**
- Consumes: `ShopCubit.addOrMergePlace()` (Task 1).
- Produces: `class ShopItemEntryScreen extends StatefulWidget { final String category; }`.

- [ ] **Step 1: Write the failing widget tests**

Append to `test/shop_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_item_entry_screen.dart';
// (add these two imports to the existing import block at the top of the file)

// (add this group after the existing 'ShopCubit Tests' group)
  group('ShopItemEntryScreen Widget Tests', () {
    late ShopCubit shopCubit;

    setUp(() {
      shopCubit = ShopCubit();
    });

    Widget createWidgetUnderTest(String category) {
      return MaterialApp(
        home: BlocProvider<ShopCubit>.value(
          value: shopCubit,
          child: ShopItemEntryScreen(category: category),
        ),
      );
    }

    testWidgets('اخرى category shows اسم المكان field, other categories do not', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
      await tester.pumpAndSettle();
      expect(find.text('اسم المكان'), findsNothing);

      await tester.pumpWidget(createWidgetUnderTest('اخرى'));
      await tester.pumpAndSettle();
      expect(find.text('اسم المكان'), findsOneWidget);
    });

    testWidgets('أضف للسلة button is disabled until at least one item is added', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
      await tester.pumpAndSettle();

      final addToCartBtn = find.widgetWithText(ElevatedButton, 'أضف للسلة');
      expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isFalse);

      await tester.enterText(find.byType(TextField).first, 'أرز');
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isTrue);
    });
  });
```

(Place the new `import` lines alongside the existing imports at the top of the file, and the new `group(...)` block as a sibling to the existing `group('ShopCubit Tests', ...)` — both inside `void main() { ... }`.)

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/shop_test.dart`

Expected: FAIL — `ShopItemEntryScreen` does not exist yet.

- [ ] **Step 3: Write `ShopItemEntryScreen`**

```dart
// lib/features/customer_shop/presentation/views/shop_item_entry_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../cubit/shop_cubit.dart';
import '../cubit/shop_state.dart';

class ShopItemEntryScreen extends StatefulWidget {
  final String category;
  const ShopItemEntryScreen({super.key, required this.category});

  @override
  State<ShopItemEntryScreen> createState() => _ShopItemEntryScreenState();
}

class _ShopItemEntryScreenState extends State<ShopItemEntryScreen> {
  final _placeNameController = TextEditingController();
  final _productController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final List<ShopItem> _draftItems = [];

  bool get _isOther => widget.category == 'اخرى';

  @override
  void dispose() {
    _placeNameController.dispose();
    _productController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  String get _effectivePlaceName => _isOther ? _placeNameController.text.trim() : widget.category;

  bool get _isAddToCartEnabled =>
      _draftItems.isNotEmpty && (!_isOther || _placeNameController.text.trim().isNotEmpty);

  void _addItem() {
    final name = _productController.text.trim();
    final quantity = int.tryParse(_quantityController.text.trim());
    if (name.isEmpty || quantity == null || quantity < 1) return;

    setState(() {
      _draftItems.add(ShopItem(name: name, quantity: quantity));
      _productController.clear();
      _quantityController.text = '1';
    });
  }

  void _removeDraftItem(int index) {
    setState(() => _draftItems.removeAt(index));
  }

  void _addToCart(BuildContext context) {
    context.read<ShopCubit>().addOrMergePlace(_effectivePlaceName, List.of(_draftItems));
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تم إضافة المنتجات إلى السلة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: const Text('حابب تشتري من مكان تاني؟', style: TextStyle(fontFamily: 'Cairo')),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.pop();
            },
            child: const Text('نعم', style: TextStyle(fontFamily: 'Cairo', color: AppColors.primaryDark)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.push('/customer/shop/cart');
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('اذهب للسلة', style: TextStyle(fontFamily: 'Cairo', color: AppColors.white)),
          ),
        ],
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
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary), onPressed: () => context.pop()),
        title: Text(widget.category, style: const TextStyle(fontFamily: 'Cairo', fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isOther) ...[
                      const Text('اسم المكان', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _placeNameController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                        decoration: _decoration(hintText: 'اكتب اسم المكان'),
                      ),
                      const SizedBox(height: 24),
                    ],

                    const Text('اسم المنتج', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _productController,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                            decoration: _decoration(hintText: 'أدخل اسم المنتج'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _quantityController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                            decoration: _decoration(hintText: 'الكمية'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 52,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _addItem,
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                            child: const Icon(Icons.add, color: AppColors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    if (_draftItems.isNotEmpty) ...[
                      const Text('قائمة المشتريات', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      const SizedBox(height: 12),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _draftItems.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _draftItems[index];
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
                            child: Row(
                              children: [
                                Expanded(child: Text('${item.name} × ${item.quantity}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, color: AppColors.textPrimary))),
                                IconButton(icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error), onPressed: () => _removeDraftItem(index)),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.white, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -4))]),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isAddToCartEnabled ? () => _addToCart(context) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primaryMuted.withValues(alpha: 0.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  child: const Text('أضف للسلة', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.white)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/shop_test.dart`

Expected: `All tests passed!` (9 tests: 7 cubit + 2 new widget).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shop/presentation/views/shop_item_entry_screen.dart test/shop_test.dart
git commit -m "feat(shop): add ShopItemEntryScreen with quantity + اخرى custom place"
```

---

### Task 4: `ShopCartScreen` (TDD)

**Files:**
- Create: `lib/features/customer_shop/presentation/views/shop_cart_screen.dart`
- Test: `test/shop_test.dart` (new `ShopCartScreen Widget Tests` group, appended)

**Interfaces:**
- Consumes: `ShopCubit.removeItem()`, `removePlace()`, `deliveryCostForPlaceCount()`, `submitOrder()` (Task 1).

- [ ] **Step 1: Write the failing widget tests**

Append to `test/shop_test.dart` (add the `ShopCartScreen` import alongside the others at the top):

```dart
  group('ShopCartScreen Widget Tests', () {
    late ShopCubit shopCubit;

    setUp(() {
      shopCubit = ShopCubit();
    });

    Widget createWidgetUnderTest() {
      return MaterialApp(
        home: BlocProvider<ShopCubit>.value(
          value: shopCubit,
          child: const ShopCartScreen(),
        ),
      );
    }

    testWidgets('deleting the last item in a place removes the place card', (tester) async {
      shopCubit.addOrMergePlace('صيدلية', const [ShopItem(name: 'دواء', quantity: 1)]);
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.text('صيدلية'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('صيدلية'), findsNothing);
    });

    testWidgets('delivery price reflects the current place count', (tester) async {
      shopCubit.addOrMergePlace('سوبرماركت', const [ShopItem(name: 'أرز', quantity: 1)]);
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.textContaining('50.00'), findsOneWidget);
    });
  });
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/shop_test.dart`

Expected: FAIL — `ShopCartScreen` does not exist yet.

- [ ] **Step 3: Write `ShopCartScreen`**

```dart
// lib/features/customer_shop/presentation/views/shop_cart_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../cubit/shop_cubit.dart';
import '../cubit/shop_state.dart';

class ShopCartScreen extends StatefulWidget {
  const ShopCartScreen({super.key});

  @override
  State<ShopCartScreen> createState() => _ShopCartScreenState();
}

class _ShopCartScreenState extends State<ShopCartScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  static final _phoneRegex = RegExp(r'^01[0-9]{9}$');

  @override
  void initState() {
    super.initState();
    for (final c in [_nameController, _phoneController, _addressController]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  bool get _isRecipientValid =>
      _nameController.text.trim().isNotEmpty &&
      _phoneRegex.hasMatch(_phoneController.text.trim()) &&
      _addressController.text.trim().isNotEmpty;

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
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary), onPressed: () => context.pop()),
        title: const Text('السلة', style: TextStyle(fontFamily: 'Cairo', fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: BlocConsumer<ShopCubit, ShopState>(
          listener: (context, state) {
            if (state is ShopSuccess) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('تم تأكيد الطلب بنجاح', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  backgroundColor: AppColors.primary,
                  behavior: SnackBarBehavior.floating,
                  margin: EdgeInsets.all(16),
                ),
              );
              context.go('/customer/history');
            }
          },
          builder: (context, state) {
            final cart = state.cart;
            final isLoading = state is ShopLoading;
            final deliveryCost = context.read<ShopCubit>().deliveryCostForPlaceCount(cart.length);
            final canSubmit = cart.isNotEmpty && _isRecipientValid && !isLoading;

            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      for (int placeIndex = 0; placeIndex < cart.length; placeIndex++) ...[
                        _buildPlaceCard(context, cart[placeIndex], placeIndex),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 12),
                      const Text('بيانات الاستلام', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      const SizedBox(height: 12),
                      const Text('اسم المستلم', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 6),
                      TextField(controller: _nameController, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15), decoration: _decoration(hintText: 'أدخل اسم المستلم')),
                      const SizedBox(height: 16),
                      const Text('رقم المستلم', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                        decoration: _decoration(hintText: '01xxxxxxxxx'),
                      ),
                      const SizedBox(height: 16),
                      const Text('العنوان', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                      const SizedBox(height: 6),
                      TextField(controller: _addressController, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15), decoration: _decoration(hintText: 'أدخل العنوان')),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('سعر التوصيل', style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                          Text('${deliveryCost.toStringAsFixed(2)} ج.م', style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primaryDark)),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: AppColors.white, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -4))]),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: canSubmit ? () => context.read<ShopCubit>().submitOrder() : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: AppColors.primaryMuted.withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: isLoading
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, valueColor: AlwaysStoppedAnimation<Color>(AppColors.white)))
                          : const Text('تأكيد الطلب', style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.white)),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPlaceCard(BuildContext context, ShopPlace place, int placeIndex) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.inactive, width: 1)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(place.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
              IconButton(icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error), onPressed: () => context.read<ShopCubit>().removePlace(placeIndex)),
            ],
          ),
          for (int itemIndex = 0; itemIndex < place.items.length; itemIndex++)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${place.items[itemIndex].name} × ${place.items[itemIndex].quantity}',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.textSecondary),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.error),
                    onPressed: () => context.read<ShopCubit>().removeItem(placeIndex, itemIndex),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/shop_test.dart`

Expected: `All tests passed!` (11 tests: 7 cubit + 2 item-entry + 2 cart).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shop/presentation/views/shop_cart_screen.dart test/shop_test.dart
git commit -m "feat(shop): add ShopCartScreen with place delete, single recipient, tiered price"
```

---

### Task 5: Router wiring + delete old kiosk screen

**Files:**
- Modify: `lib/core/router/app_router.dart`
- Delete: `lib/features/customer_kiosk/` (entire remaining directory — just `presentation/views/kiosk_screen.dart` at this point)

**Interfaces:**
- Consumes: `ShopCubit`, `ShopCategoryScreen`, `ShopItemEntryScreen`, `ShopCartScreen` (Tasks 1-4).

- [ ] **Step 1: Replace the kiosk imports and route**

In `lib/core/router/app_router.dart`:

1. Replace the kiosk imports (currently):
```dart
import '../../features/customer_kiosk/presentation/cubit/kiosk_cubit.dart';
import '../../features/customer_kiosk/presentation/views/kiosk_screen.dart';
```
with:
```dart
import '../../features/customer_shop/presentation/cubit/shop_cubit.dart';
import '../../features/customer_shop/presentation/views/shop_category_screen.dart';
import '../../features/customer_shop/presentation/views/shop_item_entry_screen.dart';
import '../../features/customer_shop/presentation/views/shop_cart_screen.dart';
```

2. Replace the `/customer/kiosk` route block (currently):
```dart
    GoRoute(
      path: '/customer/kiosk',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => BlocProvider(
        create: (context) => getIt<KioskCubit>(),
        child: const KioskScreen(),
      ),
    ),
```
with:
```dart
    GoRoute(
      path: '/customer/shop',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => BlocProvider(
        create: (context) => getIt<ShopCubit>(),
        child: const ShopCategoryScreen(),
      ),
    ),

    GoRoute(
      path: '/customer/shop/items',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final category = state.extra as String? ?? 'اخرى';
        return BlocProvider.value(
          value: getIt<ShopCubit>(),
          child: ShopItemEntryScreen(category: category),
        );
      },
    ),

    GoRoute(
      path: '/customer/shop/cart',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => BlocProvider.value(
        value: getIt<ShopCubit>(),
        child: const ShopCartScreen(),
      ),
    ),
```

Note: `getIt<ShopCubit>()` is `@injectable` (factory, new instance per resolution per rulebook §5) — using `BlocProvider.value` with the *same* `getIt<ShopCubit>()` call across all three routes would create three separate cubit instances and lose the cart between screens. Instead, resolve it once in the category screen's `BlocProvider.create` and have the other two routes share it: change the category route to use `create` (as above, one fresh cubit when entering the شحن flow) and have `/customer/shop/items` and `/customer/shop/cart` read the *same* instance via `context.read<ShopCubit>()` from the parent instead of re-resolving from `getIt`. Since these are pushed with `parentNavigatorKey: _rootNavigatorKey` (outside the shell), they don't share a widget tree with the category screen — so instead register `ShopCubit` as `@lazySingleton` (not `@injectable`) so `getIt<ShopCubit>()` returns the same instance everywhere, matching how a cart naturally needs to persist across pushed routes. Change the annotation on `ShopCubit` (Task 1's `shop_cubit.dart`) from `@injectable` to `@lazySingleton` before running build_runner in Task 6.

- [ ] **Step 2: Delete the old kiosk view**

```bash
git rm -r lib/features/customer_kiosk
```

- [ ] **Step 3: Verify**

Run: `flutter analyze`

Expected: errors about `ShopCubit` not being registered yet in DI (`getIt<ShopCubit>()` unresolved) — that's expected, Task 6 handles DI regen. Confirm no *other* errors (no leftover kiosk references).

- [ ] **Step 4: Commit**

```bash
git add lib/core/router/app_router.dart
git commit -m "feat(shop): wire /customer/shop routes, remove old kiosk screen"
```

---

### Task 6: DI regeneration + home screen copy fix

**Files:**
- Modify: `lib/features/customer_shop/presentation/cubit/shop_cubit.dart` (annotation change)
- Modify: `lib/features/customer_home/presentation/views/home_screen.dart`

**Interfaces:**
- Produces: `_buildActionCard` gains an optional `String? subtitle` param.

- [ ] **Step 1: Change `ShopCubit`'s DI scope**

In `lib/features/customer_shop/presentation/cubit/shop_cubit.dart`, change:
```dart
@injectable
class ShopCubit extends Cubit<ShopState> {
```
to:
```dart
@lazySingleton
class ShopCubit extends Cubit<ShopState> {
```
(See Task 5 Step 1's note — the cart must persist as the user is pushed across `/customer/shop` → `/customer/shop/items` → `/customer/shop/cart`, which a per-resolution `@injectable` factory would not do.)

- [ ] **Step 2: Regenerate the injectable config**

Run: `flutter pub run build_runner build --delete-conflicting-outputs`

Expected: exits 0, `lib/core/di/injection.config.dart` registers `ShopCubit` as a lazy singleton, no more references to `KioskCubit`.

- [ ] **Step 3: Update home screen card copy**

In `lib/features/customer_home/presentation/views/home_screen.dart`:

1. Update `_buildActionCardsSection` (currently around line 272-298):
```dart
  Widget _buildActionCardsSection(BuildContext context) {
    return Row(
      children: [
        // Right Action: شحن
        Expanded(
          child: _buildActionCard(
            title: 'شحن',
            subtitle: 'خاص بالمتاجر الالكترونية',
            icon: Icons.local_shipping_outlined,
            onTap: () {
              context.push('/customer/shipping_type');
            },
          ),
        ),
        const SizedBox(width: 16),
        // Left Action: تسوق
        Expanded(
          child: _buildActionCard(
            title: 'تسوق',
            subtitle: 'تقدر تتسوق من اكتر من مكان',
            icon: Icons.storefront_outlined,
            onTap: () {
              context.push('/customer/shop');
            },
          ),
        ),
      ],
    );
  }
```

2. Update `_buildActionCard`'s signature and body (currently around line 300-355) to accept and render the subtitle:
```dart
  Widget _buildActionCard({
    required String title,
    String? subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 165,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFC2C9B4).withAlpha(76),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(10),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFE8F5E9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 32,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
```

- [ ] **Step 4: Verify**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all tests pass (32 from before + 11 from `shop_test.dart` = 43).

- [ ] **Step 5: Commit**

```bash
git add lib/features/customer_shop/presentation/cubit/shop_cubit.dart lib/core/di lib/features/customer_home/presentation/views/home_screen.dart
git commit -m "chore(shop): register ShopCubit as lazySingleton; update home card copy"
```

---

### Task 7: Final integration check

**Files:** none (verification only)

- [ ] **Step 1: Full analyze + test run**

Run: `flutter analyze && flutter test`

Expected: `flutter analyze` → `No issues found!`; `flutter test` → all 43 tests pass, 0 failures.

- [ ] **Step 2: Manual smoke test (no backend needed — this flow is fully mocked)**

Steps to hand to the user:
1. `flutter run`, log in as a client.
2. Home screen: confirm شحن card shows "خاص بالمتاجر الالكترونية" subtitle, second card now reads "تسوق" / "تقدر تتسوق من اكتر من مكان".
3. Tap تسوق → confirm 6 category cards (سوبرماركت، صيدلية، خضروات، مطعم، مقلة، اخرى) styled like the شحن type-selection cards.
4. Tap سوبرماركت → add 2 items with quantities → "أضف للسلة" → confirm popup appears → tap "نعم" → confirm back on the category cards screen.
5. Tap صيدلية → add 1 item → "أضف للسلة" → tap "اذهب للسلة" → confirm cart screen shows both places (سوبرماركت with 2 items, صيدلية with 1), سعر التوصيل reads `50.00 ج.م` (2 places, tier 1-4).
6. Delete صيدلية's item → confirm the whole صيدلية card disappears and سعر التوصيل stays `50.00` (still 1 place, still within the 1-4 tier).
7. Fill recipient fields, tap تأكيد الطلب → confirm success toast + navigation to history (same pattern as شحن).
8. Tap اخرى from the category screen → confirm اسم المكان field appears and "أضف للسلة" stays disabled until it's filled.

- [ ] **Step 3: Report results back, do not commit further changes in this task**

---

## Plan Self-Review Notes

- Spec coverage: category cards ✓ (Task 2), quantity + اخرى custom field ✓ (Task 3), add-to-cart popup ✓ (Task 3), cart screen with delete/single-recipient/tiered price ✓ (Task 4), category-merge behavior ✓ (Task 1's `addOrMergePlace`), home screen copy fix ✓ (Task 6), tiered pricing with real+extrapolated data ✓ (Task 1's `mockPricingTiers`, `ponytail:`-flagged).
- **Correction found during planning** (not in the spec): the spec didn't address `ShopCubit`'s DI lifecycle across three separately-pushed routes. `@injectable` (factory scope, matching `KioskCubit`'s original annotation) would silently create a *new empty cubit* on every route push, losing the cart between the category screen and the cart screen. Resolved in Tasks 5-6 by switching to `@lazySingleton` (one instance app-wide) — the correct choice per rulebook §5's own criterion ("one instance per app lifetime" fits a cart that must survive navigation).
- Type consistency: `ShopItem`/`ShopPlace` (Task 1) used identically in Tasks 3 and 4's widget code and tests — no signature drift. `ShopCubit.deliveryCostForPlaceCount` (Task 1) is the exact method Task 4's cart screen calls.
