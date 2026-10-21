import 'dart:async';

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
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/domain/product_search.dart';
import '../../../customer_products/presentation/cubit/product_catalog_cubit.dart';
import '../../../customer_products/presentation/cubit/product_catalog_state.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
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

  final ProductCatalogCubit Function()? productCatalogFactory;

  const ShopItemEntryScreen({
    super.key,
    required this.category,
    this.existingItems,
    this.existingPlaceName,
    this.existingPlaceCategory,
    this.productCatalogFactory,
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
  late final ProductCatalogCubit _productCatalog;
  final List<ShopItem> _draftItems = [];
  CatalogProduct? _selectedProduct;
  bool _showSuggestions = false;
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
    _productCatalog =
        widget.productCatalogFactory?.call() ?? ProductCatalogCubit.empty();
    final apiCategory = _categoryMeta?.apiCategory;
    if (apiCategory != null) {
      unawaited(_productCatalog.load(apiCategory));
    }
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
          description:
              'ابدأ باسم المنتج وهتظهر لك اقتراحات بالصور من منتجات القسم لو موجودة، وتقدر تكتب اسم جديد برضه.',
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
          title: 'متابعة إلى السلة',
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
    _productCatalog.close();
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

  List<CatalogProduct> _suggestionsFor(ProductCatalogState state) {
    if (_isOther || !_showSuggestions) return const [];
    return searchCatalogProducts(state.products, _productController.text);
  }

  CatalogProduct? _resolveProduct(String name) {
    final selected = _selectedProduct;
    if (selected != null &&
        normalizeProductSearchText(selected.name) ==
            normalizeProductSearchText(name)) {
      return selected;
    }
    final normalizedName = normalizeProductSearchText(name);
    for (final product in _productCatalog.state.products) {
      if (normalizeProductSearchText(product.name) == normalizedName) {
        return product;
      }
    }
    return null;
  }

  void _onProductChanged(String value) {
    final selected = _selectedProduct;
    final clearSelection = selected != null &&
        normalizeProductSearchText(selected.name) !=
            normalizeProductSearchText(value);
    setState(() {
      if (_productErrorText != null) _productErrorText = null;
      if (clearSelection) _selectedProduct = null;
      _showSuggestions = value.trim().isNotEmpty;
    });
  }

  void _selectSuggestion(CatalogProduct product) {
    setState(() {
      _selectedProduct = product;
      _showSuggestions = false;
      _productController.value = TextEditingValue(
        text: product.name,
        selection: TextSelection.collapsed(offset: product.name.length),
      );
      _productErrorText = null;
    });
  }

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

    final product = _resolveProduct(name);
    setState(() {
      _draftItems.add(
        ShopItem(
          name: name,
          quantity: quantity!,
          unit: _selectedUnit,
          imgUrl: product?.imgUrl,
        ),
      );
      _selectedProduct = null;
      _showSuggestions = false;
      _productController.clear();
      _quantityController.text = '1';
      _productErrorText = null;
      _quantityErrorText = null;
    });
    if (product != null) {
      unawaited(precacheProductImage(product.imgUrl));
    }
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
        imgUrl: item.imgUrl,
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
    Widget? suffixIcon,
    double minHeight = 48,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    ),
  }) {
    final hasError = errorText != null;
    final errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _errorBorderColor, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      errorText: errorText,
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      isDense: true,
      constraints: BoxConstraints(minHeight: minHeight),
      contentPadding: contentPadding,
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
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

  InputDecoration _storeDecoration({String? errorText}) {
    final hasError = errorText != null;
    final errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _errorBorderColor, width: 1.5),
    );
    return InputDecoration(
      errorText: errorText,
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
      filled: true,
      fillColor: AppColors.white,
      isDense: false,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      prefixIcon: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: 10,
          end: 6,
          top: 8,
          bottom: 8,
        ),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.primaryFaintTint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.storefront_outlined,
            color: AppColors.primaryDark,
            size: 18,
          ),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primaryMuted),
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
      errorBorder: errorBorder,
      focusedErrorBorder: errorBorder,
    );
  }

  // This screen can be pushed again per shop on top of an already-open item
  // entry (e.g. reopening another place from the category screen's cart
  // preview), so back always lands on the shops list instead of unwinding
  // that stack one screen at a time.
  void _backToShopList(BuildContext context) => context.go('/customer/shop');

  String get _storeSectionTitle =>
      _categoryMeta?.storePickerLabel ?? 'اختر المتجر';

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
          backgroundColor: AppColors.shopSurface,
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
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: ColoredBox(
            color: AppColors.shopSurface,
            child: CheckoutLayout(
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isOther) ...[
                    _buildPlaceNameCard(),
                    const SizedBox(height: 12),
                  ] else if (_hasStoreSection(storesState, storeNames)) ...[
                    _buildStoreCard(storesState, storeNames),
                    const SizedBox(height: 12),
                  ],
                  _buildProductCard(),
                  if (hasPurchases) ...[
                    const SizedBox(height: 12),
                    _buildPurchasesCard(existingItems),
                  ],
                ],
              ),
              footer: _buildFooter(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceNameCard() {
    return _ShopSectionCard(
      title: 'اسم المكان',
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
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          decoration: _decoration(
            hintText: 'اكتب اسم المكان',
            errorText: _placeErrorText,
            minHeight: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStoreCard(ShopStoresState storesState, List<String> storeNames) {
    final title = _storeSectionTitle;
    if (storesState.status == ShopStoresStatus.loading && storeNames.isEmpty) {
      return _ShopSectionCard(
        title: title,
        backgroundColor: AppColors.primaryFaintTint,
        borderColor: null,
        titleColor: AppColors.black,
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
                      fontSize: 12,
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
      return _ShopSectionCard(
        title: title,
        backgroundColor: AppColors.primaryFaintTint,
        borderColor: null,
        titleColor: AppColors.black,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppColors.warning,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تعذر تحميل أسماء المتاجر.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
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
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'إعادة المحاولة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const Text(
            'يمكنك متابعة إضافة المنتجات وسيتم حفظ الطلب باسم القسم.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return _ShopSectionCard(
      title: title,
      backgroundColor: AppColors.primaryFaintTint,
      borderColor: null,
      titleColor: AppColors.black,
      children: [
        DropdownButtonFormField<String>(
          key: _storePickerKey,
          initialValue: _effectiveSelectedStore(storeNames),
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: AppColors.textSecondary,
          ),
          decoration: _storeDecoration(errorText: _storeErrorText),
          hint: Text(
            _categoryMeta?.storePickerLabel ?? 'اختر المتجر',
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          items: storeNames.map((name) {
            return DropdownMenuItem<String>(
              value: name,
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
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
    final selectedProduct = _selectedProduct;
    return _ShopSectionCard(
      title: meta?.itemLabel ?? 'اسم المنتج',
      children: [
        TextField(
          key: _productNameFieldKey,
          controller: _productController,
          focusNode: _productFocusNode,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) {
            setState(() => _showSuggestions = false);
            _quantityFocusNode.requestFocus();
          },
          inputFormatters: [FilteringTextInputFormatter.deny(AppRegex.emoji)],
          onChanged: _onProductChanged,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          decoration: _decoration(
            hintText: meta?.itemHint ?? 'اكتب اسم المنتج',
            errorText: _productErrorText,
            prefixIcon: selectedProduct == null
                ? null
                : SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: ProductThumbnail(
                        imageUrl: selectedProduct.imgUrl,
                        category: widget.category,
                        size: 30,
                        borderRadius: 8,
                      ),
                    ),
                  ),
            suffixIcon: const Icon(
              Icons.search_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            minHeight: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
          ),
        ),
        BlocBuilder<ProductCatalogCubit, ProductCatalogState>(
          bloc: _productCatalog,
          builder: (context, catalogState) {
            final suggestions = _suggestionsFor(catalogState);
            if (suggestions.isEmpty) return const SizedBox.shrink();
            return _buildProductSuggestions(suggestions);
          },
        ),
        const SizedBox(height: 12),
        _buildQuantityRow(),
        const SizedBox(height: 12),
        ConstrainedBox(
          key: _addToListButtonKey,
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 48,
          ),
          child: ElevatedButton.icon(
            onPressed: _addItem,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
              textStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('إضافة للقائمة'),
          ),
        ),
      ],
    );
  }

  Widget _buildProductSuggestions(List<CatalogProduct> suggestions) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in suggestions.indexed) ...[
              InkWell(
                onTap: () => _selectSuggestion(entry.$2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      ProductThumbnail(
                        imageUrl: entry.$2.imgUrl,
                        category: widget.category,
                        size: 36,
                        borderRadius: 9,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          entry.$2.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ),
              ),
              if (entry.$1 != suggestions.length - 1)
                const Divider(height: 1, color: AppColors.border),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuantityRow() {
    const labelStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    const fieldStyle = TextStyle(fontFamily: 'Cairo', fontSize: 12);
    return Row(
      key: _quantityRowKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الكمية',
                textAlign: TextAlign.center,
                style: labelStyle,
              ),
              const SizedBox(height: 6),
              _buildQuantityStepper(),
              if (_quantityErrorText != null) ...[
                const SizedBox(height: 6),
                Text(
                  _quantityErrorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الوحدة',
                textAlign: TextAlign.center,
                style: labelStyle,
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                key: const Key('shop_unit_field'),
                initialValue: _selectedUnit,
                isExpanded: true,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                decoration: _decoration(
                  hintText: '',
                  minHeight: 50,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                ),
                items: _units.map((unit) {
                  return DropdownMenuItem<String>(
                    value: unit,
                    child: Align(
                      alignment: Alignment.center,
                      child: Text(unit, style: fieldStyle),
                    ),
                  );
                }).toList(),
                onChanged: _onUnitChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuantityStepper() {
    final hasError = _quantityErrorText != null;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasError ? _errorBorderColor : AppColors.border,
          width: hasError ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          _circleAction(
            icon: Icons.add_rounded,
            tooltip: 'زيادة كمية المنتج',
            onPressed: () => _stepQuantity(1),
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
              textAlignVertical: TextAlignVertical.center,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 13.5),
                hintText: '1',
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          _circleAction(
            icon: Icons.remove_rounded,
            tooltip: 'تقليل كمية المنتج',
            onPressed: () => _stepQuantity(-1),
          ),
        ],
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color backgroundColor = AppColors.primaryLightTint,
    Color foregroundColor = AppColors.primaryDark,
  }) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 48),
          maximumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: AppColors.transparent,
          foregroundColor: foregroundColor,
        ),
        icon: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16),
        ),
      ),
    );
  }

  Widget _buildPurchasesCard(List<ShopItem> existingItems) {
    final total = existingItems.length + _draftItems.length;
    return _ShopSectionCard(
      title: 'قائمة مشترياتي',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primaryFaintTint,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shopping_bag_outlined,
              size: 14,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 4),
            Text(
              '$total',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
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
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '($count)',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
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
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      color: AppColors.shopSurface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            key: _addToCartButtonKey,
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: ElevatedButton(
              onPressed: canAdd ? () => _addToCart(context) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: AppColors.white,
                disabledBackgroundColor: AppColors.primaryMuted.withValues(
                  alpha: 0.5,
                ),
                disabledForegroundColor: AppColors.textSecondary,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
                textStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chevron_right, size: 18),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'متابعة إلى السلة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.shopping_cart_outlined, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (!canAdd)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                disabledHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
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
                      fontSize: 11,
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
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 430 ||
              MediaQuery.textScalerOf(context).scale(16) > 22;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.formattedQuantity} ${item.unit}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          );
          final thumbnail = ProductThumbnail(
            imageUrl: item.imgUrl,
            category: widget.category,
          );
          final remove = _circleAction(
            icon: Icons.delete_outline_rounded,
            tooltip: 'حذف المنتج',
            onPressed: onDelete,
            backgroundColor: AppColors.error.withValues(alpha: 0.08),
            foregroundColor: AppColors.error,
          );
          final controls = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _circleAction(
                icon: Icons.add_rounded,
                tooltip: 'زيادة الكمية',
                onPressed: onIncrement,
              ),
              const SizedBox(width: 4),
              _circleAction(
                icon: Icons.remove_rounded,
                tooltip: 'تقليل الكمية',
                onPressed: onDecrement,
              ),
            ],
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    remove,
                    const SizedBox(width: 6),
                    thumbnail,
                    const SizedBox(width: 8),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: controls,
                ),
              ],
            );
          }
          return Row(
            children: [
              remove,
              const SizedBox(width: 6),
              thumbnail,
              const SizedBox(width: 8),
              Expanded(child: details),
              const SizedBox(width: 6),
              controls,
            ],
          );
        },
      ),
    );
  }
}

class _ShopSectionCard extends StatelessWidget {
  const _ShopSectionCard({
    required this.title,
    required this.children,
    this.trailing,
    this.backgroundColor = AppColors.white,
    this.borderColor = AppColors.border,
    this.titleColor = AppColors.textPrimary,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final Color backgroundColor;
  final Color? borderColor;
  final Color titleColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}
