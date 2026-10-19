import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/utils/app_regex.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_state.dart';
import '../cubit/shop_cubit.dart';
import '../cubit/shop_state.dart';
import '../shop_categories.dart';

/// Opens the item-entry screen for an existing cart place, prefilled with
/// what's already in it — used by both the category screen's cart preview
/// and the cart screen's place cards so tapping a place always "re-enters"
/// the same shop instead of starting a fresh one.
void openShopPlace(BuildContext context, ShopPlace place) {
  final meta = shopCategoryMetaFor(place.category ?? place.name);
  final isKnownCategory = meta?.apiCategory != null;
  context.push(
    '/customer/shop/items',
    extra: ShopItemEntryArgs(
      category: isKnownCategory ? meta!.title : 'اخرى',
      existingItems: place.items,
      existingPlaceName: place.name,
      existingPlaceCategory: place.category,
    ),
  );
}

/// Navigation payload for `/customer/shop/items`, passed as `state.extra`.
class ShopItemEntryArgs {
  final String category;
  final List<ShopItem>? existingItems;
  final String? existingPlaceName;
  final String? existingPlaceCategory;

  const ShopItemEntryArgs({
    required this.category,
    this.existingItems,
    this.existingPlaceName,
    this.existingPlaceCategory,
  });
}

class ShopItemEntryScreen extends StatefulWidget {
  final String category;

  /// Items already sitting in the cart for this place — passed when opening
  /// an existing place card from the cart screen so the user can see what
  /// they already added on top of adding more.
  final List<ShopItem>? existingItems;

  /// The name of the place to reopen when this isn't a fresh entry — keeps
  /// `addOrMergePlace` matching the same place instead of creating a second
  /// one. Passed for store-name places and custom "اخرى" places alike.
  final String? existingPlaceName;

  /// The category of the place being reopened — null for legacy places
  /// saved before store names existed and for custom "اخرى" places.
  final String? existingPlaceCategory;

  const ShopItemEntryScreen({
    super.key,
    required this.category,
    this.existingItems,
    this.existingPlaceName,
    this.existingPlaceCategory,
  });

  @override
  State<ShopItemEntryScreen> createState() => _ShopItemEntryScreenState();
}

class _ShopItemEntryScreenState extends State<ShopItemEntryScreen>
    with AppTourMixin {
  late final _placeNameController = TextEditingController(
    text: widget.existingPlaceName ?? '',
  );
  final _productController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _productFocusNode = FocusNode();
  final _quantityFocusNode = FocusNode();
  late String _selectedUnit = _units.first;
  final List<ShopItem> _draftItems = [];
  String? _selectedStoreName;
  bool _productNameError = false;
  bool _placeNameError = false;
  bool _storeError = false;

  final _storePickerKey = GlobalKey();
  final _productNameFieldKey = GlobalKey();
  final _quantityRowKey = GlobalKey();
  final _addToCartButtonKey = GlobalKey();

  bool get _isOther => widget.category == 'اخرى';
  bool get _isEditingExistingPlace => widget.existingItems != null;

  List<String> get _units =>
      kCategoryUnits[widget.category] ?? kCategoryUnits['اخرى']!;

  @override
  void initState() {
    super.initState();
    // No-op when the shell already loaded the store names.
    context.read<ShopStoresCubit>().load();
    startTourOnce(
      tourId: 'shop_item_entry_screen_tour',
      prepare: _waitForStoreNames,
      steps: () => [
        if (_storeNamesForTour().isNotEmpty)
          AppTourStep(
            targetKey: _storePickerKey,
            title: 'اختر المتجر',
            description:
                'اختار المتجر اللي هتشتري منه الأول، وبعد كده اكتب اسم المنتج والكمية.',
          ),
        AppTourStep(
          targetKey: _productNameFieldKey,
          title: 'اكتب اسم المنتج',
          description: 'ابدأ باسم المنتج اللي عايز تضيفه من المتجر.',
        ),
        AppTourStep(
          targetKey: _quantityRowKey,
          title: 'حدد الكمية والوحدة',
          description: 'اختار الكمية والوحدة، وبعدين اضغط + عشان تضيف المنتج.',
        ),
        AppTourStep(
          targetKey: _addToCartButtonKey,
          title: 'أضف للسلة',
          description:
              'المنتجات اللي تضيفها هتظهر في قائمة المشتريات فوق الزرار ده، وبعد ما تخلص اضغط هنا عشان تحفظها في السلة.',
        ),
      ],
    );
  }

  @override
  void dispose() {
    _placeNameController.dispose();
    _productController.dispose();
    _quantityController.dispose();
    _productFocusNode.dispose();
    _quantityFocusNode.dispose();
    super.dispose();
  }

  ShopCategoryMeta? get _categoryMeta => shopCategoryMetaFor(widget.category);

  /// Admin-managed store names for this category, in API order. Empty while
  /// loading, after a failure, and for "اخرى" — the picker is then hidden
  /// and the screen keeps the legacy category-as-place behavior.
  List<String> _storeNames(BuildContext context) => context
      .watch<ShopStoresCubit>()
      .state
      .namesFor(_categoryMeta?.apiCategory);

  List<String> _storeNamesForTour() => context
      .read<ShopStoresCubit>()
      .state
      .namesFor(_categoryMeta?.apiCategory);

  Future<void> _waitForStoreNames() async {
    final cubit = context.read<ShopStoresCubit>();
    if (cubit.state.status != ShopStoresStatus.loading) return;
    try {
      await cubit.load().timeout(const Duration(seconds: 3));
    } on Exception {
      return;
    }
  }

  /// The store currently picked in the dropdown — an explicit selection, or
  /// the existing place's store when reopening it.
  String? _effectiveSelectedStore(List<String> storeNames) {
    final selected = _selectedStoreName;
    if (selected != null && storeNames.contains(selected)) return selected;
    final existing = widget.existingPlaceName;
    if (existing != null && storeNames.contains(existing)) return existing;
    return null;
  }

  bool get _isAddToCartEnabled =>
      _draftItems.isNotEmpty &&
      (!_isOther || _placeNameController.text.trim().isNotEmpty);

  void _addItem() {
    final name = _productController.text.trim();
    final quantity = double.tryParse(_quantityController.text.trim());

    if (name.isEmpty ||
        !AppRegex.hasLetter.hasMatch(name) ||
        !AppRegex.productName.hasMatch(name)) {
      setState(() => _productNameError = true);
      AppSnackbar.error(
        context,
        name.isEmpty
            ? 'الرجاء إدخال اسم المنتج'
            : !AppRegex.hasLetter.hasMatch(name)
            ? 'اسم المنتج يجب ألا يكون أرقامًا فقط'
            : 'برجاء إدخال اسم منتج بدون رموز أو إيموجي',
      );
      return;
    }
    if (quantity == null ||
        quantity <= 0 ||
        !AppRegex.quantity.hasMatch(_quantityController.text.trim())) {
      AppSnackbar.error(context, 'الرجاء إدخال كمية صحيحة أكبر من صفر');
      return;
    }
    if (quantity > AppRegex.maxQuantity) {
      AppSnackbar.error(
        context,
        'الكمية يجب ألا تتجاوز ${AppRegex.maxQuantity}',
      );
      return;
    }
    if (kWholeUnitOnlyUnits.contains(_selectedUnit) &&
        quantity != quantity.roundToDouble()) {
      AppSnackbar.error(context, 'الكمية يجب أن تكون رقمًا صحيحًا لهذه الوحدة');
      return;
    }

    final existingIndex = _draftItems.indexWhere(
      (item) => item.name == name && item.unit == _selectedUnit,
    );
    if (existingIndex != -1) {
      AppSnackbar.error(
        context,
        'المنتج ده متضاف بالفعل، استخدم + عشان تزود الكمية',
      );
      return;
    }

    setState(() {
      _draftItems.add(
        ShopItem(name: name, quantity: quantity, unit: _selectedUnit),
      );
      _productController.clear();
      _quantityController.text = '1';
    });
  }

  void _removeDraftItem(int index) {
    setState(() => _draftItems.removeAt(index));
  }

  /// Steps a not-yet-added item's quantity by one unit — whole-unit-only
  /// units (قطعة/علبة) step by 1, weight/volume ones step by 0.5. Never
  /// drops to zero or below; use [_removeDraftItem] to remove it instead.
  void _updateDraftItemQuantity(int index, int direction) {
    final item = _draftItems[index];
    final step = kWholeUnitOnlyUnits.contains(item.unit) ? 1.0 : 0.5;
    final newQuantity = item.quantity + (direction * step);
    if (newQuantity <= 0) return;
    setState(() {
      _draftItems[index] = ShopItem(
        name: item.name,
        quantity: newQuantity,
        unit: item.unit,
      );
    });
  }

  String get _existingPlaceLookupName =>
      widget.existingPlaceName ?? widget.category;

  String? get _existingPlaceLookupCategory => widget.existingPlaceCategory;

  /// Reads the place's items straight from the live cart (instead of the
  /// [widget.existingItems] snapshot) so a removal here is reflected
  /// immediately, and so the list stays correct if the cart changed
  /// elsewhere while this screen was open.
  List<ShopItem> _liveExistingItems(BuildContext context) {
    if (!_isEditingExistingPlace) return const [];
    final cart = context.watch<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) =>
          p.name == _existingPlaceLookupName &&
          p.category == _existingPlaceLookupCategory,
    );
    return placeIndex >= 0 ? cart[placeIndex].items : const [];
  }

  void _removeExistingItem(BuildContext context, int itemIndex) {
    final cart = context.read<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) =>
          p.name == _existingPlaceLookupName &&
          p.category == _existingPlaceLookupCategory,
    );
    if (placeIndex < 0) return;
    context.read<ShopCubit>().removeItem(placeIndex, itemIndex);
  }

  void _updateExistingItemQuantity(
    BuildContext context,
    int itemIndex,
    int direction,
  ) {
    final cart = context.read<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) =>
          p.name == _existingPlaceLookupName &&
          p.category == _existingPlaceLookupCategory,
    );
    if (placeIndex < 0) return;
    context.read<ShopCubit>().updateItemQuantity(
      placeIndex,
      itemIndex,
      direction,
    );
  }

  Future<void> _addToCart(BuildContext context) async {
    final storeNames = context
        .read<ShopStoresCubit>()
        .state
        .namesFor(_categoryMeta?.apiCategory);
    final String placeName;
    final String? placeCategory;

    if (_isOther) {
      placeName = _placeNameController.text.trim();
      if (!AppRegex.lettersOnly.hasMatch(placeName)) {
        setState(() => _placeNameError = true);
        AppSnackbar.error(context, 'اسم المكان يجب أن يحتوي على حروف فقط');
        return;
      }
      placeCategory = null;
    } else if (storeNames.isNotEmpty) {
      final selected = _effectiveSelectedStore(storeNames);
      if (selected == null) {
        setState(() => _storeError = true);
        AppSnackbar.error(context, 'الرجاء اختيار المتجر أولاً');
        return;
      }
      placeName = selected;
      placeCategory = widget.category;
    } else {
      // No admin-managed store names for this category — keep grouping by
      // the category itself (or the existing legacy place), as before.
      placeName = _isEditingExistingPlace
          ? _existingPlaceLookupName
          : widget.category;
      placeCategory = _isEditingExistingPlace
          ? _existingPlaceLookupCategory
          : null;
    }

    context
        .read<ShopCubit>()
        .addOrMergePlace(placeName, List.of(_draftItems), category: placeCategory);
    final goToCart = await AppDialog.confirm(
      context,
      title: 'تم إضافة المنتجات إلى السلة',
      message: 'حابب تشتري من مكان تاني؟',
      secondaryLabel: 'نعم',
      primaryLabel: 'اذهب للسلة',
    );
    if (!context.mounted) return;
    if (goToCart == true) {
      context.push('/customer/shop/cart');
    } else {
      context.pop();
    }
  }

  static const _errorBorderColor = AppColors.error;

  InputDecoration _decoration({
    required String hintText,
    bool hasError = false,
  }) {
    final errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _errorBorderColor, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 14,
      ),
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.olive, width: 1),
            ),
      focusedBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.primaryDark,
                width: 1.5,
              ),
            ),
    );
  }

  // This screen can be pushed again per shop on top of an already-open item
  // entry (e.g. reopening another place from the category screen's cart
  // preview), so back always lands on the shops list instead of unwinding
  // that stack one screen at a time.
  void _backToShopList(BuildContext context) => context.go('/customer/shop');

  @override
  Widget build(BuildContext context) {
    final storeNames = _storeNames(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _backToShopList(context);
      },
      child: GradientScaffold(
        appBar: AppBar(
          toolbarHeight:
              kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
          backgroundColor: AppColors.transparent,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const BackButtonIcon(),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => _backToShopList(context),
          ),
          actions: [AppTourHelpButton(controller: tourController)],
          title: Text(
            widget.category,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: CheckoutLayout(
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isOther) ...[
                  const Text(
                    'اسم المكان',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _placeNameController,
                    enabled: !_isEditingExistingPlace,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _productFocusNode.requestFocus(),
                    inputFormatters: [
                      FilteringTextInputFormatter.deny(AppRegex.emoji),
                    ],
                    onChanged: (_) => setState(() => _placeNameError = false),
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    decoration: _decoration(
                      hintText: 'اكتب اسم المكان',
                      hasError: _placeNameError,
                    ),
                  ),
                  const SizedBox(height: 24),
                ] else if (storeNames.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    key: _storePickerKey,
                    initialValue: _effectiveSelectedStore(storeNames),
                    isExpanded: true,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textSecondary,
                    ),
                    decoration: _decoration(hintText: '', hasError: _storeError),
                    hint: Text(
                      _categoryMeta?.storePickerLabel ?? 'اختر المتجر',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: AppColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                    items: storeNames.map((name) {
                      return DropdownMenuItem<String>(
                        value: name,
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (name) => setState(() {
                      _selectedStoreName = name;
                      _storeError = false;
                    }),
                  ),
                  const SizedBox(height: 24),
                ],

                const Text(
                  'اسم المنتج',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: _productNameFieldKey,
                  controller: _productController,
                  focusNode: _productFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _quantityFocusNode.requestFocus(),
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(AppRegex.emoji),
                  ],
                  onChanged: (_) {
                    if (_productNameError) {
                      setState(() => _productNameError = false);
                    }
                  },
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                  decoration: _decoration(
                    hintText: 'أدخل اسم المنتج',
                    hasError: _productNameError,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'الكمية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const fieldStyle = TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                    );
                    final textScaler = MediaQuery.textScalerOf(context);
                    final measure = TextPainter(
                      textDirection: TextDirection.rtl,
                      textScaler: textScaler,
                    );
                    var unitWidth = 0.0;
                    // Size for every option, so selecting a longer unit does
                    // not resize the row or truncate its Arabic label.
                    for (final unit in _units) {
                      measure.text = TextSpan(text: unit, style: fieldStyle);
                      measure.layout();
                      if (measure.width > unitWidth) unitWidth = measure.width;
                    }
                    unitWidth = (unitWidth.ceilToDouble() + 56).clamp(
                      96.0,
                      constraints.maxWidth,
                    );
                    measure.text = const TextSpan(
                      text: '999.99',
                      style: fieldStyle,
                    );
                    measure.layout();
                    final quantityWidth = (measure.width.ceilToDouble() + 24)
                        .clamp(72.0, constraints.maxWidth);
                    measure.dispose();
                    return Wrap(
                      key: _quantityRowKey,
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: quantityWidth,
                          child: TextField(
                            controller: _quantityController,
                            focusNode: _quantityFocusNode,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d{0,3}(\.\d{0,2})?$'),
                              ),
                            ],
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addItem(),
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            style: fieldStyle,
                            decoration: _decoration(hintText: 'الكمية'),
                          ),
                        ),
                        SizedBox(
                          width: unitWidth,
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedUnit,
                            isExpanded: true,
                            isDense: textScaler.scale(15) <= 20,
                            itemHeight: null,
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: AppColors.textSecondary,
                            ),
                            decoration: _decoration(hintText: ''),
                            items: _units.map((unit) {
                              return DropdownMenuItem<String>(
                                value: unit,
                                child: Text(unit, style: fieldStyle),
                              );
                            }).toList(),
                            onChanged: (unit) => setState(
                              () => _selectedUnit = unit ?? _selectedUnit,
                            ),
                          ),
                        ),
                        Tooltip(
                          message: 'إضافة المنتج',
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _addItem,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Icon(
                                Icons.add,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),

                if (_draftItems.isNotEmpty ||
                    _liveExistingItems(context).isNotEmpty) ...[
                  const Text(
                    'قائمة المشتريات',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in _liveExistingItems(context).indexed)
                    _buildItemCard(
                      item: entry.$2,
                      onIncrement: () =>
                          _updateExistingItemQuantity(context, entry.$1, 1),
                      onDecrement: () =>
                          _updateExistingItemQuantity(context, entry.$1, -1),
                      onDelete: () => _removeExistingItem(context, entry.$1),
                    ),
                  for (final entry in _draftItems.indexed)
                    _buildItemCard(
                      item: entry.$2,
                      onIncrement: () => _updateDraftItemQuantity(entry.$1, 1),
                      onDecrement: () => _updateDraftItemQuantity(entry.$1, -1),
                      onDelete: () => _removeDraftItem(entry.$1),
                    ),
                ],
              ],
            ),
            footer: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.white,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: ConstrainedBox(
                key: _addToCartButtonKey,
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 56,
                ),
                child: ElevatedButton(
                  onPressed: _isAddToCartEnabled
                      ? () => _addToCart(context)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primaryMuted.withValues(
                      alpha: 0.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'أضف للسلة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDeep,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItemCard({
    required ShopItem item,
    required VoidCallback onIncrement,
    required VoidCallback onDecrement,
    required VoidCallback onDelete,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [
            AppColors.primaryLightTint.withValues(alpha: 0.55),
            AppColors.primaryLightTint.withValues(alpha: 0.15),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 440 ||
              MediaQuery.textScalerOf(context).scale(15) > 20;
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                flex: stacked ? 0 : 1,
                child: Text(
                  item.name,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8, height: 8),
              SizedBox(
                width: stacked ? constraints.maxWidth : 220,
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'تقليل الكمية',
                              icon: const Icon(
                                Icons.remove_rounded,
                                size: 18,
                                color: AppColors.primaryDark,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              visualDensity: VisualDensity.standard,
                              onPressed: onDecrement,
                            ),
                            Expanded(
                              child: Text(
                                '${item.formattedQuantity} ${item.unit}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'زيادة الكمية',
                              icon: const Icon(
                                Icons.add_rounded,
                                size: 18,
                                color: AppColors.primaryDark,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              visualDensity: VisualDensity.standard,
                              onPressed: onIncrement,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'حذف المنتج',
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.error,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      visualDensity: VisualDensity.standard,
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
