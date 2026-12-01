import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/network/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/utils/app_regex.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/full_screen_image_viewer.dart';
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
import '../widgets/shop_item_tile.dart';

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
      category: isKnownCategory ? meta!.title : 'محلات اخرى',
      existingItems: place.items,
      existingPlaceName: place.name,
      existingPlaceCategory: place.category,
    ),
  );
}

enum ShopEntryMode { catalog, freeOrder }

/// Navigation payload for `/customer/shop/items`, passed as `state.extra`.
class ShopItemEntryArgs {
  final String category;
  final List<ShopItem>? existingItems;
  final String? existingPlaceName;
  final String? existingPlaceCategory;
  final ShopEntryMode? initialEntryMode;

  const ShopItemEntryArgs({
    required this.category,
    this.existingItems,
    this.existingPlaceName,
    this.existingPlaceCategory,
    this.initialEntryMode,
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
  /// one. Passed for store-name places and custom "محلات اخرى" places alike.
  final String? existingPlaceName;

  /// The category of the place being reopened — null for legacy places
  /// saved before store names existed and for custom "محلات اخرى" places.
  final String? existingPlaceCategory;

  final ProductCatalogCubit Function()? productCatalogFactory;
  final ShopEntryMode? initialEntryMode;
  final Future<String?> Function(ImageSource source)? pickPrescriptionImage;

  const ShopItemEntryScreen({
    super.key,
    required this.category,
    this.existingItems,
    this.existingPlaceName,
    this.existingPlaceCategory,
    this.productCatalogFactory,
    this.initialEntryMode,
    this.pickPrescriptionImage,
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
  final _catalogSearchController = TextEditingController();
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
  ShopEntryMode _entryMode = ShopEntryMode.catalog;
  String? _selectedSubcategory;
  int _visibleProductCount = 30;
  Timer? _searchDebounce;
  String _debouncedSearchQuery = '';
  bool _isUploadingPrescription = false;
  String? _pendingPrescriptionUrl;

  final _storePickerKey = GlobalKey();
  final _storeBannerKey = GlobalKey();
  final _placeNameFieldKey = GlobalKey();
  final _modeSelectorKey = GlobalKey();
  final _catalogSearchKey = GlobalKey();
  final _productNameFieldKey = GlobalKey();
  final _quantityRowKey = GlobalKey();
  final _addToListButtonKey = GlobalKey();
  final _addToCartButtonKey = GlobalKey();

  bool get _isOther =>
      widget.category == 'محلات اخرى' &&
      _selectedStoreName == null &&
      widget.existingPlaceName == null;
  bool get _isPharmacy => widget.category == 'صيدلية';
  bool get _isEditingExistingPlace => widget.existingItems != null;

  List<String> get _units =>
      kCategoryUnits[widget.category] ?? kCategoryUnits['محلات اخرى']!;

  @override
  void initState() {
    super.initState();
    _selectedStoreName = widget.existingPlaceName;
    final shopCubit = context.read<ShopCubit>();
    if (_isPharmacy) {
      _pendingPrescriptionUrl = shopCubit.getPrescriptionDraftUrl();
      if (_pendingPrescriptionUrl != null && _selectedStoreName != null) {
        final storeNames = context
            .read<ShopStoresCubit>()
            .state
            .namesFor(_categoryMeta?.apiCategory);
        if (storeNames.isEmpty || storeNames.contains(_selectedStoreName)) {
          shopCubit.setPrescriptionForPlace(
            _selectedStoreName!,
            _pendingPrescriptionUrl!,
            category: widget.category,
          );
          _pendingPrescriptionUrl = null;
          unawaited(shopCubit.clearPrescriptionDraft());
        }
      }
    }

    final hasCartRx = _isPharmacy &&
        ((widget.existingItems?.any((item) => item.isPrescription) ?? false) ||
            shopCubit.state.cart.any(
              (p) =>
                  (p.category == widget.category || p.name == (_selectedStoreName ?? widget.category)) &&
                  p.items.any((item) => item.isPrescription),
            ));

    if (widget.initialEntryMode != null) {
      _entryMode = widget.initialEntryMode!;
    } else if (_isOther || (_isPharmacy && (hasCartRx || _pendingPrescriptionUrl != null))) {
      _entryMode = ShopEntryMode.freeOrder;
    }
    _productCatalog =
        widget.productCatalogFactory?.call() ?? ProductCatalogCubit.empty();
    final apiCategory = _categoryMeta?.apiCategory;
    if (apiCategory != null) {
      final initialStoreId = context.read<ShopStoresCubit>().state.storeIdFor(
            apiCategory,
            widget.existingPlaceName,
          );
      unawaited(_productCatalog.load(apiCategory, storeId: initialStoreId));
    }
    // No-op when the shell already loaded the store names.
    context.read<ShopStoresCubit>().load();
    startTourOnce(
      tourId: 'shop_item_entry_screen_tour',
      prepare: _waitForStoreNames,
      steps: _buildTourSteps,
    );
  }

  List<AppTourStep> _buildTourSteps() {
    if (_entryMode == ShopEntryMode.catalog && !_isOther) {
      final storeName = _selectedStoreName ?? widget.existingPlaceName;
      final hasBanner = storeName != null;
      return [
        if (hasBanner)
          AppTourStep(
            targetKey: _storeBannerKey,
            title: 'المتجر المختار',
            description:
                'مواعيد وحالة المتجر ظاهرة هنا، وتقدر تضغط "تغيير المتجر" لاختيار متجر آخر.',
          )
        else if (_storeNamesForTour().isNotEmpty)
          AppTourStep(
            targetKey: _storePickerKey,
            title: 'اختر المتجر',
            description:
                'اختار المتجر اللي هتشتري منه الأول. النقطة الخضرا معناها متاح، والنقطة الحمرا معناها مغلق الآن ومش هتقدر تختاره.',
          ),
        AppTourStep(
          targetKey: _modeSelectorKey,
          title: 'طريقة الطلب',
          description:
              'تقدر تتصفح المنتجات الجاهزة هنا، أو تبدل لـ "الطلب الحر" لو محتاج تطلب حاجة مش موجودة في القائمة.',
        ),
        AppTourStep(
          targetKey: _catalogSearchKey,
          title: 'ابحث وأضف المنتجات',
          description:
              'ابحث بالاسم أو اختار القسم، واضغط علامة السلة أو استخدم + و − لتحديد الكمية المناسبة.',
        ),
        AppTourStep(
          targetKey: _addToCartButtonKey,
          title: 'متابعة إلى السلة',
          description:
              'لما تخلص من اختيار منتجاتك، اضغط هنا لحفظها في السلة ومتابعة الطلب.',
        ),
      ];
    } else {
      return [
        if (_isOther)
          AppTourStep(
            targetKey: _placeNameFieldKey,
            title: 'اسم المكان أو المحل',
            description:
                'اكتب اسم المكان أو المحل المطلوب الشراء منه عشان الكابتن يروحله.',
          )
        else if (_storeNamesForTour().isNotEmpty)
          AppTourStep(
            targetKey: _storePickerKey,
            title: 'اختر المتجر',
            description:
                'اختار المتجر اللي هتشتري منه الأول. النقطة الخضرا معناها متاح، والنقطة الحمرا معناها مغلق الآن ومش هتقدر تختاره.',
          ),
        AppTourStep(
          targetKey: _productNameFieldKey,
          title: 'اكتب اسم المنتج',
          description:
              'ابدأ بكتابة اسم المنتج وهتظهرلك اقتراحات بالصور من منتجات القسم لو متوفرة، وتقدر تكتب أي اسم تحبه.',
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
              'بعد ما تحدد المنتج والكمية اضغط هنا عشان يظهر في قائمة مشترياتك في هذا المحل.',
        ),
        AppTourStep(
          targetKey: _addToCartButtonKey,
          title: 'متابعة إلى السلة',
          description:
              'لما تخلص من كل منتجاتك، اضغط هنا عشان تحفظها في السلة وتكمل طلبك.',
        ),
      ];
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _placeNameController.dispose();
    _productController.dispose();
    _quantityController.dispose();
    _catalogSearchController.dispose();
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
    if (selected != null && (storeNames.isEmpty || storeNames.contains(selected))) return selected;
    final existing = widget.existingPlaceName;
    if (existing != null && (storeNames.isEmpty || storeNames.contains(existing))) return existing;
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

  bool _isCurrentStoreOpen(ShopStoresState storesState) {
    if (_isOther) return true;
    final apiCategory = _categoryMeta?.apiCategory;
    final storeNames = storesState.namesFor(apiCategory);
    final effectiveStore = _effectiveSelectedStore(storeNames);
    if (effectiveStore == null) return true;
    return storesState.isOpenFor(apiCategory, effectiveStore);
  }

  void _addItem() {
    final storesState = context.read<ShopStoresCubit>().state;
    if (!_isCurrentStoreOpen(storesState)) {
      AppSnackbar.error(context, 'المتجر مغلق حالياً ولا يمكن إضافة منتجات');
      return;
    }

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
          price: product?.effectivePrice,
          compareAtPrice: product?.compareAtPrice,
          productId: product?.id,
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
      _draftItems[index] = item.copyWith(quantity: newQuantity);
    });
  }

  void _addCatalogProduct(CatalogProduct product, {double quantity = 1.0}) {
    final storesState = context.read<ShopStoresCubit>().state;
    if (!_isCurrentStoreOpen(storesState)) {
      AppSnackbar.error(context, 'المتجر مغلق حالياً ولا يمكن إضافة منتجات');
      return;
    }

    final existingIndex = _draftItems.indexWhere(
      (item) => item.productId == product.id || item.name == product.name,
    );
    if (existingIndex != -1) {
      final existing = _draftItems[existingIndex];
      final step = kWholeUnitOnlyUnits.contains(existing.unit) ? 1.0 : 0.5;
      final newQty = existing.quantity + step;
      if (newQty <= AppRegex.maxQuantity) {
        setState(() {
          _draftItems[existingIndex] = existing.copyWith(quantity: newQty);
        });
      }
      return;
    }

    // Check if it exists in the live existing cart items for this place
    final liveCart = context.read<ShopCubit>().state.cart;
    final placeIndex = liveCart.indexWhere(
      (p) =>
          p.name == _existingPlaceLookupName &&
          p.category == _existingPlaceLookupCategory,
    );
    if (placeIndex >= 0) {
      final itemIndex = liveCart[placeIndex].items.indexWhere(
        (item) => item.productId == product.id || item.name == product.name,
      );
      if (itemIndex >= 0) {
        _updateExistingItemQuantity(context, itemIndex, 1);
        return;
      }
    }

    setState(() {
      _draftItems.add(
        ShopItem(
          name: product.name,
          quantity: quantity,
          unit: _units.first,
          imgUrl: product.imgUrl,
          price: product.effectivePrice,
          compareAtPrice: product.compareAtPrice,
          productId: product.id,
        ),
      );
    });
    unawaited(precacheProductImage(product.imgUrl));
  }

  void _decrementCatalogProduct(CatalogProduct product) {
    final draftIndex = _draftItems.indexWhere(
      (item) => item.productId == product.id || item.name == product.name,
    );
    if (draftIndex != -1) {
      final item = _draftItems[draftIndex];
      final step = kWholeUnitOnlyUnits.contains(item.unit) ? 1.0 : 0.5;
      final newQty = item.quantity - step;
      setState(() {
        if (newQty <= 0) {
          _draftItems.removeAt(draftIndex);
        } else {
          _draftItems[draftIndex] = item.copyWith(quantity: newQty);
        }
      });
      return;
    }

    final liveCart = context.read<ShopCubit>().state.cart;
    final placeIndex = liveCart.indexWhere(
      (p) =>
          p.name == _existingPlaceLookupName &&
          p.category == _existingPlaceLookupCategory,
    );
    if (placeIndex >= 0) {
      final itemIndex = liveCart[placeIndex].items.indexWhere(
        (item) => item.productId == product.id || item.name == product.name,
      );
      if (itemIndex >= 0) {
        final existingItem = liveCart[placeIndex].items[itemIndex];
        final step = kWholeUnitOnlyUnits.contains(existingItem.unit) ? 1.0 : 0.5;
        if (existingItem.quantity - step <= 0) {
          _removeExistingItem(context, itemIndex);
        } else {
          _updateExistingItemQuantity(context, itemIndex, -1);
        }
      }
    }
  }

  double _getProductQuantity(CatalogProduct product, List<ShopItem> liveExisting) {
    for (final item in _draftItems) {
      if (item.productId == product.id || item.name == product.name) {
        return item.quantity;
      }
    }
    for (final item in liveExisting) {
      if (item.productId == product.id || item.name == product.name) {
        return item.quantity;
      }
    }
    return 0.0;
  }

  void _changeStore() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _selectedStoreName = null;
      });
    }
  }

  String get _existingPlaceLookupName =>
      widget.existingPlaceName ?? widget.category;

  String? get _existingPlaceLookupCategory => widget.existingPlaceCategory;

  ({String name, String? category})? _activeCartPlaceKey(
    List<String> storeNames,
  ) {
    if (_isOther) {
      if (!_isEditingExistingPlace) return null;
      return (name: _existingPlaceLookupName, category: _existingPlaceLookupCategory);
    }
    if (storeNames.isNotEmpty) {
      final selected = _effectiveSelectedStore(storeNames);
      if (selected == null) return null;
      return (name: selected, category: widget.category);
    }
    if (_isEditingExistingPlace) {
      return (name: _existingPlaceLookupName, category: _existingPlaceLookupCategory);
    }
    return (name: widget.category, category: null);
  }

  /// Reads the place's items straight from the live cart (instead of the
  /// [widget.existingItems] snapshot) so a removal here is reflected
  /// immediately, and so the list stays correct if the cart changed
  /// elsewhere while this screen was open.
  List<ShopItem> _liveExistingItems(BuildContext context) {
    final storeNames = context.watch<ShopStoresCubit>().state.namesFor(
          _categoryMeta?.apiCategory,
        );
    final placeKey = _activeCartPlaceKey(storeNames);
    if (placeKey == null) return const [];
    final cart = context.watch<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) => p.name == placeKey.name && p.category == placeKey.category,
    );
    return placeIndex >= 0 ? cart[placeIndex].items : const [];
  }

  void _removeExistingItem(BuildContext context, int itemIndex) {
    final storeNames = context.read<ShopStoresCubit>().state.namesFor(
          _categoryMeta?.apiCategory,
        );
    final placeKey = _activeCartPlaceKey(storeNames);
    if (placeKey == null) return;
    final cart = context.read<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) => p.name == placeKey.name && p.category == placeKey.category,
    );
    if (placeIndex < 0) return;
    context.read<ShopCubit>().removeItem(placeIndex, itemIndex);
  }

  void _updateExistingItemQuantity(
    BuildContext context,
    int itemIndex,
    int direction,
  ) {
    final storeNames = context.read<ShopStoresCubit>().state.namesFor(
          _categoryMeta?.apiCategory,
        );
    final placeKey = _activeCartPlaceKey(storeNames);
    if (placeKey == null) return;
    final cart = context.read<ShopCubit>().state.cart;
    final placeIndex = cart.indexWhere(
      (p) => p.name == placeKey.name && p.category == placeKey.category,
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
    final shopCubit = context.read<ShopCubit>();
    if (_draftItems.isEmpty && _pendingPrescriptionUrl == null) {
      context.push('/customer/shop/cart');
      return;
    }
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
      final storesState = context.read<ShopStoresCubit>().state;
      if (!storesState.isOpenFor(_categoryMeta?.apiCategory, selected)) {
        setState(() => _storeErrorText = 'المتجر مغلق حالياً');
        AppSnackbar.error(context, 'المتجر مغلق حالياً');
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

    if (_isPharmacy && _pendingPrescriptionUrl != null) {
      shopCubit.setPrescriptionForPlace(
        placeName,
        _pendingPrescriptionUrl!,
        category: placeCategory,
      );
      _pendingPrescriptionUrl = null;
      unawaited(shopCubit.clearPrescriptionDraft());
    }

    if (_draftItems.isNotEmpty) {
      shopCubit.addOrMergePlace(
        placeName,
        List.of(_draftItems),
        category: placeCategory,
      );
    } else {
      context.push('/customer/shop/cart');
      return;
    }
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
  // preview), so back pops to the previous screen if possible (like store selection)
  // or lands on the shops list.
  void _backToShopList(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else if (widget.category != 'محلات اخرى') {
      context.go('/customer/shop/stores', extra: widget.category);
    } else {
      context.go('/customer/home');
    }
  }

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
    final effectiveStore = _effectiveSelectedStore(storeNames);
    final existingItems = _liveExistingItems(context);
    final hasPurchases = existingItems.isNotEmpty || _draftItems.isNotEmpty;

    return PopScope(
      canPop: context.canPop(),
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
            effectiveStore ?? widget.category,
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
                    _buildProductCard(),
                  ] else ...[
                    if (effectiveStore != null) ...[
                      _buildStoreBannerCard(storesState, effectiveStore),
                      const SizedBox(height: 12),
                    ] else if (_hasStoreSection(storesState, storeNames)) ...[
                      _buildStoreCard(storesState, storeNames),
                      const SizedBox(height: 12),
                    ],
                    BlocBuilder<ProductCatalogCubit, ProductCatalogState>(
                      bloc: _productCatalog,
                      builder: (context, catalogState) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildOffersSection(
                              catalogState.products,
                              existingItems,
                              isStoreOpen: _isCurrentStoreOpen(storesState),
                            ),
                            const SizedBox(height: 12),
                            _buildModeSelector(),
                            const SizedBox(height: 12),
                            if (_entryMode == ShopEntryMode.catalog)
                              _buildCatalogSection(
                                catalogState,
                                existingItems,
                                isStoreOpen: _isCurrentStoreOpen(storesState),
                              )
                            else ...[
                              if (_isPharmacy) ...[
                                _buildPrescriptionCard(
                                  existingItems,
                                  storesState,
                                  storeNames,
                                ),
                                const SizedBox(height: 12),
                              ],
                              _buildProductCard(),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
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
          key: _placeNameFieldKey,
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
            final isOpen =
                storesState.isOpenFor(_categoryMeta?.apiCategory, name);
            return DropdownMenuItem<String>(
              value: name,
              enabled: isOpen,
              child: Row(
                children: [
                  _StoreStatusDot(isOpen: isOpen),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: isOpen ? null : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (!isOpen)
                    const Text(
                      'مغلق الآن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: AppColors.error,
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
          onChanged: (name) {
            setState(() {
              _selectedStoreName = name;
              _storeErrorText = null;
            });
            _onStoreChanged(name);
          },
        ),
      ],
    );
  }

  void _onStoreChanged(String? name) {
    setState(() {
      _selectedSubcategory = null;
      _visibleProductCount = 30;
      _catalogSearchController.clear();
      _debouncedSearchQuery = '';
    });
    if (_isPharmacy && _pendingPrescriptionUrl != null && name != null) {
      final shopCubit = context.read<ShopCubit>();
      shopCubit.setPrescriptionForPlace(
        name,
        _pendingPrescriptionUrl!,
        category: widget.category,
      );
      _pendingPrescriptionUrl = null;
      unawaited(shopCubit.clearPrescriptionDraft());
    }
    final apiCategory = _categoryMeta?.apiCategory;
    if (apiCategory != null) {
      final storeId = context.read<ShopStoresCubit>().state.storeIdFor(apiCategory, name);
      unawaited(_productCatalog.load(apiCategory, storeId: storeId));
    }
  }

  String? _activePrescriptionUrl(List<ShopItem> existingItems) {
    for (final item in existingItems) {
      if (item.isPrescription && (item.imgUrl?.trim().isNotEmpty ?? false)) {
        return item.imgUrl!.trim();
      }
    }
    return _pendingPrescriptionUrl;
  }

  Future<void> _showPrescriptionSourceSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اختر طريقة إرفاق الروشتة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined, color: AppColors.primaryDark),
                  title: const Text(
                    'التقاط صورة بالكاميرا',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined, color: AppColors.primaryDark),
                  title: const Text(
                    'اختيار من المعرض',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndUploadPrescription(source);
  }

  Future<void> _pickAndUploadPrescription(ImageSource source) async {
    if (_isUploadingPrescription) return;
    final storesState = context.read<ShopStoresCubit>().state;
    if (!_isCurrentStoreOpen(storesState)) {
      AppSnackbar.error(context, 'المتجر مغلق حالياً ولا يمكن إضافة طلبات');
      return;
    }

    String? pickedPath;
    try {
      if (widget.pickPrescriptionImage != null) {
        pickedPath = await widget.pickPrescriptionImage!(source);
      } else {
        final picker = ImagePicker();
        final file = await picker.pickImage(
          source: source,
          imageQuality: 88,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        pickedPath = file?.path;
      }
    } on PlatformException {
      if (!mounted) return;
      AppSnackbar.error(context, 'يرجى السماح بصلاحية الوصول للكاميرا أو الصور');
      return;
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.error(context, 'تعذر فتح الكاميرا أو معرض الصور');
      return;
    }

    if (pickedPath == null || pickedPath.trim().isEmpty || !mounted) return;

    setState(() => _isUploadingPrescription = true);
    final shopCubit = context.read<ShopCubit>();
    final result = await shopCubit.uploadPrescriptionImage(pickedPath);
    if (!mounted) return;
    setState(() => _isUploadingPrescription = false);

    switch (result) {
      case Failure(message: final message):
        AppSnackbar.error(context, message);
      case Success(data: final imgUrl):
        unawaited(precacheProductImage(imgUrl));
        final storeNames = context.read<ShopStoresCubit>().state.namesFor(
              _categoryMeta?.apiCategory,
            );
        final placeKey = _activeCartPlaceKey(storeNames);
        if (placeKey != null) {
          shopCubit.setPrescriptionForPlace(
            placeKey.name,
            imgUrl,
            category: placeKey.category,
          );
          setState(() => _pendingPrescriptionUrl = null);
          unawaited(shopCubit.clearPrescriptionDraft());
          AppSnackbar.success(context, 'تم رفع صورة الروشتة وحفظها في السلة');
        } else {
          setState(() => _pendingPrescriptionUrl = imgUrl);
          unawaited(shopCubit.savePrescriptionDraftUrl(imgUrl));
          AppSnackbar.success(context, 'تم رفع صورة الروشتة بنجاح');
        }
    }
  }

  void _removePrescription(List<String> storeNames) {
    final shopCubit = context.read<ShopCubit>();
    final placeKey = _activeCartPlaceKey(storeNames);
    if (placeKey != null) {
      shopCubit.removePrescriptionForPlace(
        placeKey.name,
        category: placeKey.category,
      );
    }
    if (_pendingPrescriptionUrl != null) {
      setState(() => _pendingPrescriptionUrl = null);
    }
    unawaited(shopCubit.clearPrescriptionDraft());
  }

  Widget _buildPrescriptionCard(
    List<ShopItem> existingItems,
    ShopStoresState storesState,
    List<String> storeNames,
  ) {
    final prescriptionUrl = _activePrescriptionUrl(existingItems);
    return _ShopSectionCard(
      title: 'إرفاق صورة الروشتة',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.primaryFaintTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'اختياري',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
          ),
        ),
      ),
      children: [
        if (_isUploadingPrescription)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.shopSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primaryMuted),
            ),
            child: const Column(
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(height: 10),
                Text(
                  'جارٍ رفع صورة الروشتة...',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          )
        else if (prescriptionUrl != null) ...[
          GestureDetector(
            key: const Key('prescription_preview_image'),
            onTap: () => showFullScreenImage(
              context,
              prescriptionUrl,
              title: 'صورة الروشتة',
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Container(
                    height: 180,
                    width: double.infinity,
                    color: AppColors.shopSurface,
                    child: CachedNetworkImage(
                      imageUrl: prescriptionUrl,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      errorWidget: (context, url, error) => const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.broken_image_outlined, color: AppColors.textSecondary, size: 32),
                            SizedBox(height: 6),
                            Text(
                              'تعذر تحميل المعاينة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    color: Colors.black54,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'تم إرفاق الروشتة — اضغط لتكبير الصورة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showPrescriptionSourceSheet,
                  icon: const Icon(Icons.photo_camera_back_outlined, size: 17),
                  label: const Text(
                    'تغيير الصورة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryDark),
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _removePrescription(storeNames),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text(
                    'حذف الروشتة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          const Text(
            'يمكنك تصوير الروشتة أو اختيارها من المعرض، أو كتابة اسم الدواء بالأسفل.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('prescription_camera_button'),
                  onPressed: () => _pickAndUploadPrescription(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text(
                    'الكاميرا',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    backgroundColor: AppColors.primaryFaintTint,
                    side: const BorderSide(color: AppColors.primaryMuted),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('prescription_gallery_button'),
                  onPressed: () => _pickAndUploadPrescription(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text(
                    'المعرض',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    backgroundColor: AppColors.primaryFaintTint,
                    side: const BorderSide(color: AppColors.primaryMuted),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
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
          ShopCircleAction(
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
          ShopCircleAction(
            icon: Icons.remove_rounded,
            tooltip: 'تقليل كمية المنتج',
            onPressed: () => _stepQuantity(-1),
          ),
        ],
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
            ShopItemTile(
              item: entry.$2,
              category: widget.category,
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
            ShopItemTile(
              item: entry.$2,
              category: widget.category,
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
    final existingItems = _liveExistingItems(context);
    final canAdd = _isAddToCartEnabled ||
        existingItems.isNotEmpty ||
        (_isPharmacy && _pendingPrescriptionUrl != null);
    final disabledHint = _draftItems.isEmpty
        ? 'أضف منتجًا واحدًا على الأقل للقائمة'
        : (_isOther ? 'اكتب اسم المكان أولًا' : 'اختر المتجر أولًا');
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

  Widget _buildStoreBannerCard(ShopStoresState storesState, String storeName) {
    final apiCategory = _categoryMeta?.apiCategory;
    final stores = storesState.storesFor(apiCategory);
    final store = stores.where((s) => s.name == storeName).firstOrNull;
    final isOpen = storesState.isOpenFor(apiCategory, storeName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: _storeBannerKey,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOpen
                  ? AppColors.primaryMuted.withValues(alpha: 0.5)
                  : AppColors.error.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 48,
                  height: 48,
                  color: AppColors.primaryFaintTint,
                  child: (store?.imgUrl != null && store!.imgUrl!.isNotEmpty)
                      ? CachedNetworkImage(
                          imageUrl: store.imgUrl!,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (context, url, error) => const Icon(
                            Icons.storefront_outlined,
                            color: AppColors.primaryDark,
                            size: 24,
                          ),
                        )
                      : const Icon(
                          Icons.storefront_outlined,
                          color: AppColors.primaryDark,
                          size: 24,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        _StoreStatusDot(isOpen: isOpen),
                        const SizedBox(width: 6),
                        Text(
                          isOpen ? 'مفتوح الآن' : 'مغلق الآن',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isOpen ? AppColors.success : AppColors.error,
                          ),
                        ),
                        if (store?.openTime != null && store?.closeTime != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '(${store!.openTime} - ${store.closeTime})',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: _changeStore,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'تغيير',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isOpen) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.error),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'المتجر مغلق حالياً — لا يمكن إضافة طلبات إلى السلة الآن',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOffersSection(
    List<CatalogProduct> products,
    List<ShopItem> liveExisting, {
    bool isStoreOpen = true,
  }) {
    final offers = products.where((p) => p.isOfferActive).toList();

    if (offers.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.local_offer_outlined,
              size: 18,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: 8),
            Text(
              'لا توجد عروض حالياً في هذا المتجر',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return _ShopSectionCard(
      title: 'أبرز العروض والخصومات',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.local_fire_department_rounded,
              size: 14,
              color: AppColors.error,
            ),
            const SizedBox(width: 2),
            Text(
              '${offers.length}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.error,
              ),
            ),
          ],
        ),
      ),
      children: [
        _ShopOffersSlider(
          offers: offers,
          category: widget.category,
          liveExisting: liveExisting,
          isStoreOpen: isStoreOpen,
          getQuantity: _getProductQuantity,
          onAdd: _addCatalogProduct,
          onIncrement: _addCatalogProduct,
          onDecrement: _decrementCatalogProduct,
        ),
      ],
    );
  }

  Widget _buildModeSelector() {
    return Container(
      key: _modeSelectorKey,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primaryFaintTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryMuted),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeRadioTab(
              title: 'تصفح المنتجات',
              icon: Icons.grid_view_rounded,
              isSelected: _entryMode == ShopEntryMode.catalog,
              onTap: () {
                if (_entryMode != ShopEntryMode.catalog) {
                  stopActiveTour();
                  setState(() => _entryMode = ShopEntryMode.catalog);
                }
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _ModeRadioTab(
              title: 'الطلب الحر',
              icon: Icons.edit_note_rounded,
              isSelected: _entryMode == ShopEntryMode.freeOrder,
              onTap: () {
                if (_entryMode != ShopEntryMode.freeOrder) {
                  stopActiveTour();
                  setState(() => _entryMode = ShopEntryMode.freeOrder);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubcategoriesChips(List<String> subcategories) {
    if (subcategories.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: subcategories.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final isAll = index == 0;
            final subName = isAll ? null : subcategories[index - 1];
            final isSelected = isAll
                ? _selectedSubcategory == null
                : _selectedSubcategory == subName;

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  setState(() {
                    _selectedSubcategory = isSelected && !isAll ? null : subName;
                    _visibleProductCount = 30;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primaryDark : AppColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryDark : AppColors.border,
                      width: isSelected ? 1.5 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.primaryDark.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isAll ? 'الكل' : subName!,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? AppColors.white : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCatalogSection(
    ProductCatalogState catalogState,
    List<ShopItem> liveExisting, {
    bool isStoreOpen = true,
  }) {
    if (catalogState.status == ProductCatalogStatus.loading &&
        catalogState.products.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        alignment: Alignment.center,
        child: const CircularProgressIndicator(strokeWidth: 2),
      );
    }

    // Extract unique subcategories while preserving first-seen order
    final subcategories = <String>[];
    for (final p in catalogState.products) {
      final sub = p.subcategoryName?.trim();
      if (sub != null && sub.isNotEmpty && !subcategories.contains(sub)) {
        subcategories.add(sub);
      }
    }

    // 1. Filter by selected subcategory if set
    Iterable<CatalogProduct> filtered = catalogState.products;
    if (_selectedSubcategory != null) {
      filtered = filtered.where((p) => p.subcategoryName == _selectedSubcategory);
    }

    // 2. Filter by search query if set
    if (_debouncedSearchQuery.isNotEmpty) {
      filtered = searchCatalogProducts(filtered.toList(), _debouncedSearchQuery);
    } else {
      filtered = filtered.toList();
    }
    final totalFiltered = filtered as List<CatalogProduct>;
    final visibleProducts = totalFiltered.take(_visibleProductCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: _catalogSearchKey,
          controller: _catalogSearchController,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          decoration: _decoration(
            hintText: 'ابحث عن منتج في هذا المتجر...',
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            suffixIcon: _catalogSearchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    onPressed: () {
                      _catalogSearchController.clear();
                      _searchDebounce?.cancel();
                      setState(() {
                        _debouncedSearchQuery = '';
                        _visibleProductCount = 30;
                      });
                    },
                  )
                : null,
            minHeight: 44,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
          ),
          onChanged: (val) {
            _searchDebounce?.cancel();
            if (val.trim().isEmpty) {
              setState(() {
                _debouncedSearchQuery = '';
                _visibleProductCount = 30;
              });
            } else {
              setState(() {});
              _searchDebounce = Timer(const Duration(milliseconds: 250), () {
                if (mounted) {
                  setState(() {
                    _debouncedSearchQuery = val.trim();
                    _visibleProductCount = 30;
                  });
                }
              });
            }
          },
        ),
        const SizedBox(height: 12),
        _buildSubcategoriesChips(subcategories),
        if (totalFiltered.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.search_off_rounded,
                  size: 36,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  _debouncedSearchQuery.isEmpty
                      ? (_selectedSubcategory != null
                          ? 'لا توجد منتجات مسجلة في قسم "$_selectedSubcategory"'
                          : 'لا توجد منتجات مسجلة لهذا المتجر حالياً')
                      : 'لا توجد منتجات مطابقة لـ "$_debouncedSearchQuery"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'يمكنك التبديل إلى "الطلب الحر" لكتابة طلبك يدوياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.65,
            ),
            itemCount: visibleProducts.length,
            itemBuilder: (context, index) {
              final product = visibleProducts[index];
              final qty = _getProductQuantity(product, liveExisting);
              return _CatalogProductCard(
                product: product,
                category: widget.category,
                quantity: qty,
                isStoreOpen: isStoreOpen,
                onAdd: () => _addCatalogProduct(product),
                onIncrement: () => _addCatalogProduct(product),
                onDecrement: () => _decrementCatalogProduct(product),
              );
            },
          ),
          if (totalFiltered.length > _visibleProductCount) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _visibleProductCount += 30;
                });
              },
              icon: const Icon(Icons.expand_more_rounded, size: 18),
              label: Text(
                'عرض المزيد من المنتجات (متبقي ${totalFiltered.length - _visibleProductCount})',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                side: const BorderSide(color: AppColors.primaryMuted),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ],
        ],
      ],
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

class _StoreStatusDot extends StatelessWidget {
  final bool isOpen;

  const _StoreStatusDot({required this.isOpen});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: isOpen ? AppColors.success : AppColors.error,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _ShopOffersSlider extends StatefulWidget {
  final List<CatalogProduct> offers;
  final String category;
  final List<ShopItem> liveExisting;
  final bool isStoreOpen;
  final double Function(CatalogProduct product, List<ShopItem> items) getQuantity;
  final void Function(CatalogProduct product) onAdd;
  final void Function(CatalogProduct product) onIncrement;
  final void Function(CatalogProduct product) onDecrement;

  const _ShopOffersSlider({
    required this.offers,
    required this.category,
    required this.liveExisting,
    this.isStoreOpen = true,
    required this.getQuantity,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  State<_ShopOffersSlider> createState() => _ShopOffersSliderState();
}

class _ShopOffersSliderState extends State<_ShopOffersSlider> {
  final ScrollController _scrollController = ScrollController();
  Timer? _timer;
  Timer? _resumeTimer;
  bool _isUserInteracting = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _ShopOffersSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offers.length != widget.offers.length) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.offers.length < 2) return;
    _timer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!_scrollController.hasClients || _isUserInteracting || !mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

      const cardStep = 185.0 + 12.0;
      final maxScroll = _scrollController.position.maxScrollExtent;
      final currentOffset = _scrollController.offset;

      final nextOffset = currentOffset + cardStep;
      if (nextOffset >= maxScroll + 10.0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeInOut,
        );
      } else {
        _scrollController.animateTo(
          nextOffset,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _resumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 265,
      child: NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.direction != ScrollDirection.idle) {
            _isUserInteracting = true;
            _resumeTimer?.cancel();
          } else {
            _resumeTimer?.cancel();
            _resumeTimer = Timer(const Duration(seconds: 4), () {
              if (mounted) {
                _isUserInteracting = false;
              }
            });
          }
          return false;
        },
        child: ListView.separated(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: widget.offers.length,
          separatorBuilder: (context, index) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final product = widget.offers[index];
            final qty = widget.getQuantity(product, widget.liveExisting);
            return _OfferProductCard(
              product: product,
              category: widget.category,
              quantity: qty,
              isStoreOpen: widget.isStoreOpen,
              onAdd: () => widget.onAdd(product),
              onIncrement: () => widget.onIncrement(product),
              onDecrement: () => widget.onDecrement(product),
            );
          },
        ),
      ),
    );
  }
}

class _OfferProductCard extends StatelessWidget {
  final CatalogProduct product;
  final String category;
  final double quantity;
  final bool isStoreOpen;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _OfferProductCard({
    required this.product,
    required this.category,
    required this.quantity,
    this.isStoreOpen = true,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  String _formatPrice(String? p) {
    if (p == null || p.isEmpty) return '';
    final val = double.tryParse(p);
    if (val == null) return p;
    return val == val.roundToDouble()
        ? val.toInt().toString()
        : val.toStringAsFixed(2);
  }

  String _formatQty(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  @override
  Widget build(BuildContext context) {
    final origPriceStr = product.compareAtPrice ?? product.price;
    final origPrice = double.tryParse(origPriceStr ?? '');
    final offerPrice = double.tryParse(product.offerPrice ?? '');

    final int? discountPercent =
        (origPrice != null && offerPrice != null && origPrice > offerPrice)
            ? ((origPrice - offerPrice) / origPrice * 100).round()
            : null;

    final discountTag = discountPercent != null && discountPercent > 0
        ? 'خصم $discountPercent%'
        : 'عرض خاص';

    return Container(
      width: 185,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Product Image container with discount badge overlay
          Container(
            height: 135,
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ProductThumbnail(
                    imageUrl: product.imgUrl,
                    category: category,
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 16,
                  ),
                ),
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.error.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      discountTag,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.border),
          // Product Info, Price & Action
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 38,
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${_formatPrice(product.offerPrice)} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          if (origPriceStr != null && origPriceStr.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${_formatPrice(origPriceStr)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                decoration: TextDecoration.lineThrough,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  if (quantity <= 0)
                    SizedBox(
                      height: 30,
                      child: ElevatedButton(
                        onPressed: isStoreOpen
                            ? onAdd
                            : () => AppSnackbar.error(
                                  context,
                                  'المتجر مغلق حالياً ولا يمكن إضافة منتجات',
                                ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isStoreOpen
                              ? AppColors.primaryDark
                              : AppColors.border,
                          foregroundColor: isStoreOpen
                              ? AppColors.white
                              : AppColors.textSecondary,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 0,
                        ),
                        child: Icon(
                          isStoreOpen
                              ? Icons.add_shopping_cart_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppColors.primaryFaintTint,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.primaryMuted),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove,
                                size: 15, color: AppColors.primaryDark),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 30, minHeight: 30),
                            onPressed: onDecrement,
                          ),
                          Text(
                            _formatQty(quantity),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add,
                                size: 15, color: AppColors.primaryDark),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 30, minHeight: 30),
                            onPressed: onIncrement,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogProductCard extends StatelessWidget {
  final CatalogProduct product;
  final String category;
  final double quantity;
  final bool isStoreOpen;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _CatalogProductCard({
    required this.product,
    required this.category,
    required this.quantity,
    this.isStoreOpen = true,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  String _formatPrice(String? p) {
    if (p == null || p.isEmpty) return '';
    final val = double.tryParse(p);
    if (val == null) return p;
    return val == val.roundToDouble()
        ? val.toInt().toString()
        : val.toStringAsFixed(2);
  }

  String _formatQty(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  @override
  Widget build(BuildContext context) {
    final hasActiveOffer = product.isOfferActive;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ProductThumbnail(
                    imageUrl: product.imgUrl,
                    category: category,
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 12,
                  ),
                ),
                if (hasActiveOffer)
                  PositionedDirectional(
                    top: 0,
                    start: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'عرض',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          if (hasActiveOffer)
            Row(
              children: [
                if (product.price != null && product.price!.isNotEmpty) ...[
                  Text(
                    _formatPrice(product.price),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '${_formatPrice(product.offerPrice)} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
              ],
            )
          else if (product.price != null && product.price!.isNotEmpty)
            Row(
              children: [
                if (product.compareAtPrice != null &&
                    product.compareAtPrice!.isNotEmpty) ...[
                  Text(
                    _formatPrice(product.compareAtPrice),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '${_formatPrice(product.price)} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            )
          else
            const Text(
              'السعر يحدد عند التجميع',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          const SizedBox(height: 8),
          if (quantity <= 0)
            SizedBox(
              height: 32,
              child: ElevatedButton(
                onPressed: isStoreOpen
                    ? onAdd
                    : () => AppSnackbar.error(
                          context,
                          'المتجر مغلق حالياً ولا يمكن إضافة منتجات',
                        ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isStoreOpen
                      ? AppColors.primaryDark
                      : AppColors.border,
                  foregroundColor: isStoreOpen
                      ? AppColors.white
                      : AppColors.textSecondary,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Icon(
                  isStoreOpen
                      ? Icons.add_shopping_cart_rounded
                      : Icons.lock_outline_rounded,
                  size: 17,
                ),
              ),
            )
          else
            Container(
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.primaryFaintTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryMuted),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove,
                        size: 16, color: AppColors.primaryDark),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onDecrement,
                  ),
                  Text(
                    _formatQty(quantity),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add,
                        size: 16, color: AppColors.primaryDark),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onIncrement,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeRadioTab extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ModeRadioTab({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryDark : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryDark.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? AppColors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
