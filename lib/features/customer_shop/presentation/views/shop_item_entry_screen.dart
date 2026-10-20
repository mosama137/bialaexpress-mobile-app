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
import '../../../../core/widgets/section_card.dart';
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
  String? _productErrorText;
  String? _quantityErrorText;
  String? _placeErrorText;
  String? _storeErrorText;

  final _storePickerKey = GlobalKey();
  final _productNameFieldKey = GlobalKey();
  final _quantityRowKey = GlobalKey();
  final _addToListButtonKey = GlobalKey();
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
          description:
              'اختار الكمية والوحدة، وتقدر تستخدم − و + لتعديل الكمية بسرعة.',
        ),
        AppTourStep(
          targetKey: _addToListButtonKey,
          title: 'أضف للقائمة',
          description:
              'بعد ما تحدد المنتج والكمية اضغط هنا عشان المنتج يظهر في قائمة مشترياتك.',
        ),
        AppTourStep(
          targetKey: _addToCartButtonKey,
          title: 'أضف للسلة',
          description:
              'لما تخلص من كل المنتجات، اضغط هنا عشان تحفظها في السلة وتكمل الطلب.',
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
    final quantityText = _quantityController.text.trim();
    final quantity = double.tryParse(quantityText);

    final String? productError;
    if (name.isEmpty) {
      productError = 'الرجاء إدخال اسم المنتج';
    } else if (!AppRegex.hasLetter.hasMatch(name)) {
      productError = 'اسم المنتج يجب ألا يكون أرقامًا فقط';
    } else if (!AppRegex.productName.hasMatch(name)) {
      productError = 'برجاء إدخال اسم منتج بدون رموز أو إيموجي';
    } else {
      productError = null;
    }

    final String? quantityError;
    if (quantity == null ||
        quantity <= 0 ||
        !AppRegex.quantity.hasMatch(quantityText)) {
      quantityError = 'الرجاء إدخال كمية صحيحة أكبر من صفر';
    } else if (quantity > AppRegex.maxQuantity) {
      quantityError = 'الكمية يجب ألا تتجاوز ${AppRegex.maxQuantity}';
    } else if (kWholeUnitOnlyUnits.contains(_selectedUnit) &&
        quantity != quantity.roundToDouble()) {
      quantityError = 'الكمية يجب أن تكون رقمًا صحيحًا لهذه الوحدة';
    } else {
      quantityError = null;
    }

    if (productError != null || quantityError != null) {
      setState(() {
        _productErrorText = productError;
        _quantityErrorText = quantityError;
      });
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
        ShopItem(name: name, quantity: quantity!, unit: _selectedUnit),
      );
      _productController.clear();
      _quantityController.text = '1';
      _productErrorText = null;
      _quantityErrorText = null;
    });
    _productFocusNode.requestFocus();
  }

  /// The input-stage stepper mirrors the cart-step logic: whole units move by
  /// one, weight/volume units by 0.5, and the field stays editable.
  double get _quantityStep =>
      kWholeUnitOnlyUnits.contains(_selectedUnit) ? 1 : 0.5;

  void _stepQuantity(int direction) {
    var current = double.tryParse(_quantityController.text.trim());
    if (current == null || current <= 0) current = _quantityStep;
    var next = current + direction * _quantityStep;
    if (kWholeUnitOnlyUnits.contains(_selectedUnit)) {
      next = direction > 0 ? next.ceilToDouble() : next.floorToDouble();
    }
    next = next.clamp(_quantityStep, AppRegex.maxQuantity.toDouble());
    final text = next == next.roundToDouble()
        ? next.toInt().toString()
        : next.toString();
    _quantityController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (_quantityErrorText != null) {
      setState(() => _quantityErrorText = null);
    }
  }

  void _onUnitChanged(String? unit) {
    if (unit == null) return;
    setState(() {
      _selectedUnit = unit;
      _quantityErrorText = null;
      if (kWholeUnitOnlyUnits.contains(unit)) {
        final quantity = double.tryParse(_quantityController.text.trim());
        if (quantity != null && quantity != quantity.roundToDouble()) {
          _quantityController.text = quantity.ceil().toString();
        }
      }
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
    final storeNames = context.read<ShopStoresCubit>().state.namesFor(
      _categoryMeta?.apiCategory,
    );
    final String placeName;
    final String? placeCategory;

    if (_isOther) {
      placeName = _placeNameController.text.trim();
      if (!AppRegex.lettersOnly.hasMatch(placeName)) {
        setState(
          () => _placeErrorText = 'اسم المكان يجب أن يحتوي على حروف فقط',
        );
        AppSnackbar.error(context, 'اسم المكان يجب أن يحتوي على حروف فقط');
        return;
      }
      placeCategory = null;
    } else if (storeNames.isNotEmpty) {
      final selected = _effectiveSelectedStore(storeNames);
      if (selected == null) {
        setState(() => _storeErrorText = 'الرجاء اختيار المتجر أولاً');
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

    context.read<ShopCubit>().addOrMergePlace(
      placeName,
      List.of(_draftItems),
      category: placeCategory,
    );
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
    String? errorText,
    Widget? prefixIcon,
  }) {
    final hasError = errorText != null;
    final errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _errorBorderColor, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      errorText: errorText,
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
      prefixIcon: prefixIcon,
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

  String get _storeSectionTitle =>
      (_categoryMeta?.storePickerLabel ?? 'اختر المتجر').replaceFirst(
        'اختر ',
        '',
      );

  bool _hasStoreSection(ShopStoresState storesState, List<String> storeNames) =>
      !_isOther &&
      (storeNames.isNotEmpty ||
          storesState.status == ShopStoresStatus.loading ||
          storesState.status == ShopStoresStatus.failed);

  @override
  Widget build(BuildContext context) {
    final storesState = context.watch<ShopStoresCubit>().state;
    final storeNames = storesState.namesFor(_categoryMeta?.apiCategory);
    final existingItems = _liveExistingItems(context);
    final hasPurchases = existingItems.isNotEmpty || _draftItems.isNotEmpty;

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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isOther) ...[
                  _buildPlaceNameCard(),
                  const SizedBox(height: 16),
                ] else if (_hasStoreSection(storesState, storeNames)) ...[
                  _buildStoreCard(storesState, storeNames),
                  const SizedBox(height: 16),
                ],
                _buildProductCard(),
                if (hasPurchases) ...[
                  const SizedBox(height: 16),
                  _buildPurchasesCard(existingItems),
                ],
              ],
            ),
            footer: _buildFooter(context),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceNameCard() {
    return SectionCard(
      title: 'اسم المكان',
      icon: Icons.place_outlined,
      children: [
        TextField(
          controller: _placeNameController,
          enabled: !_isEditingExistingPlace,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _productFocusNode.requestFocus(),
          inputFormatters: [FilteringTextInputFormatter.deny(AppRegex.emoji)],
          onChanged: (_) {
            if (_placeErrorText != null) {
              setState(() => _placeErrorText = null);
            }
          },
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
          decoration: _decoration(
            hintText: 'اكتب اسم المكان',
            errorText: _placeErrorText,
          ),
        ),
      ],
    );
  }

  Widget _buildStoreCard(ShopStoresState storesState, List<String> storeNames) {
    final title = _storeSectionTitle;
    if (storesState.status == ShopStoresStatus.loading && storeNames.isEmpty) {
      return SectionCard(
        title: title,
        icon: Icons.storefront_outlined,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.olive),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'جارٍ تحميل المتاجر...',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (storesState.status == ShopStoresStatus.failed && storeNames.isEmpty) {
      return SectionCard(
        title: title,
        icon: Icons.storefront_outlined,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppColors.warning,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تعذر تحميل أسماء المتاجر.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () =>
                  context.read<ShopStoresCubit>().load(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'إعادة المحاولة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const Text(
            'يمكنك متابعة إضافة المنتجات وسيتم حفظ الطلب باسم القسم.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return SectionCard(
      title: title,
      icon: Icons.storefront_outlined,
      children: [
        DropdownButtonFormField<String>(
          key: _storePickerKey,
          initialValue: _effectiveSelectedStore(storeNames),
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textSecondary,
          ),
          decoration: _decoration(hintText: '', errorText: _storeErrorText),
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
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
              ),
            );
          }).toList(),
          onChanged: (name) => setState(() {
            _selectedStoreName = name;
            _storeErrorText = null;
          }),
        ),
      ],
    );
  }

  Widget _buildProductCard() {
    final meta = _categoryMeta;
    return SectionCard(
      title: meta?.itemLabel ?? 'اسم المنتج',
      icon: Icons.shopping_basket_outlined,
      children: [
        TextField(
          key: _productNameFieldKey,
          controller: _productController,
          focusNode: _productFocusNode,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _quantityFocusNode.requestFocus(),
          inputFormatters: [FilteringTextInputFormatter.deny(AppRegex.emoji)],
          onChanged: (_) {
            if (_productErrorText != null) {
              setState(() => _productErrorText = null);
            }
          },
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
          decoration: _decoration(
            hintText: meta?.itemHint ?? 'أدخل اسم المنتج',
            errorText: _productErrorText,
            prefixIcon: const Icon(
              Icons.shopping_basket_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _buildQuantityRow(),
        const SizedBox(height: 16),
        ConstrainedBox(
          key: _addToListButtonKey,
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 52,
          ),
          child: ElevatedButton.icon(
            onPressed: _addItem,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            icon: const Icon(Icons.add, color: AppColors.primaryDeep),
            label: const Text(
              'إضافة للقائمة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryDeep,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuantityRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const fieldStyle = TextStyle(fontFamily: 'Cairo', fontSize: 15);
        final textScaler = MediaQuery.textScalerOf(context);
        final measure = TextPainter(
          textDirection: TextDirection.rtl,
          textScaler: textScaler,
        );
        var unitWidth = 0.0;
        for (final unit in _units) {
          measure.text = TextSpan(text: unit, style: fieldStyle);
          measure.layout();
          if (measure.width > unitWidth) unitWidth = measure.width;
        }
        unitWidth = (unitWidth.ceilToDouble() + 56).clamp(
          96.0,
          constraints.maxWidth,
        );
        measure.text = const TextSpan(text: '999.99', style: fieldStyle);
        measure.layout();
        final quantityWidth = (measure.width.ceilToDouble() + 96).clamp(
          144.0,
          constraints.maxWidth,
        );
        measure.dispose();
        return Wrap(
          key: _quantityRowKey,
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            SizedBox(
              width: quantityWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'الكمية',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildQuantityStepper(),
                  if (_quantityErrorText != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _quantityErrorText!,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(
              width: unitWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'الوحدة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    key: const Key('shop_unit_field'),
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
                    onChanged: _onUnitChanged,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildQuantityStepper() {
    final hasError = _quantityErrorText != null;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasError ? _errorBorderColor : AppColors.olive,
          width: hasError ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'تقليل كمية المنتج',
            onPressed: () => _stepQuantity(-1),
            icon: const Icon(
              Icons.remove_rounded,
              size: 20,
              color: AppColors.primaryDark,
            ),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            visualDensity: VisualDensity.standard,
          ),
          Expanded(
            child: TextField(
              key: const Key('shop_quantity_field'),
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
              onChanged: (_) {
                if (_quantityErrorText != null) {
                  setState(() => _quantityErrorText = null);
                }
              },
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
                hintText: '1',
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'زيادة كمية المنتج',
            onPressed: () => _stepQuantity(1),
            icon: const Icon(
              Icons.add_rounded,
              size: 20,
              color: AppColors.primaryDark,
            ),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            visualDensity: VisualDensity.standard,
          ),
        ],
      ),
    );
  }

  Widget _buildPurchasesCard(List<ShopItem> existingItems) {
    final total = existingItems.length + _draftItems.length;
    return SectionCard(
      title: 'قائمة مشترياتي',
      icon: Icons.shopping_bag_outlined,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.primaryLightTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shopping_bag_outlined,
              size: 16,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 5),
            Text(
              '$total',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
      ),
      children: [
        if (existingItems.isNotEmpty) ...[
          _buildGroupLabel('في السلة', existingItems.length),
          const SizedBox(height: 8),
          for (final entry in existingItems.indexed)
            _buildItemCard(
              item: entry.$2,
              onIncrement: () =>
                  _updateExistingItemQuantity(context, entry.$1, 1),
              onDecrement: () =>
                  _updateExistingItemQuantity(context, entry.$1, -1),
              onDelete: () => _removeExistingItem(context, entry.$1),
            ),
        ],
        if (existingItems.isNotEmpty && _draftItems.isNotEmpty)
          const SizedBox(height: 12),
        if (_draftItems.isNotEmpty) ...[
          _buildGroupLabel('منتجات جديدة', _draftItems.length),
          const SizedBox(height: 8),
          for (final entry in _draftItems.indexed)
            _buildItemCard(
              item: entry.$2,
              onIncrement: () => _updateDraftItemQuantity(entry.$1, 1),
              onDecrement: () => _updateDraftItemQuantity(entry.$1, -1),
              onDelete: () => _removeDraftItem(entry.$1),
            ),
        ],
      ],
    );
  }

  Widget _buildGroupLabel(String label, int count) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '($count)',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final canAdd = _isAddToCartEnabled;
    final disabledHint = _draftItems.isEmpty
        ? 'أضف منتجًا واحدًا على الأقل للقائمة'
        : 'اكتب اسم المكان أولًا';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            key: _addToCartButtonKey,
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 56,
            ),
            child: ElevatedButton(
              onPressed: canAdd ? () => _addToCart(context) : null,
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
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_shopping_cart, color: AppColors.primaryDeep),
                  SizedBox(width: 8),
                  Text(
                    'أضف للسلة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDeep,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!canAdd)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                disabledHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'راجع منتجاتك قبل تأكيد الطلب',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primaryFaintTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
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
                        Icons.delete_outline_rounded,
                        size: 20,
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
