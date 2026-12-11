import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/network/result.dart';
import '../../../../core/widgets/list_skeleton.dart';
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
import '../widgets/catalog_product_card.dart';
import '../widgets/shop_item_tile.dart';
import '../widgets/shop_offers_slider.dart';
import '../widgets/shop_prescription_card.dart';
import '../widgets/shop_section_card.dart';
import '../widgets/shop_store_banner_card.dart';

part 'shop_item_entry_cards_part.dart';
part 'shop_item_entry_catalog_part.dart';

const _errorBorderColor = AppColors.error;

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
  final _storeOffersKey = GlobalKey();
  final _prescriptionCardKey = GlobalKey();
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
    final storeName = _selectedStoreName ?? widget.existingPlaceName;
    final hasBanner = storeName != null;

    if (_entryMode == ShopEntryMode.catalog && !_isOther) {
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
          targetKey: _storeOffersKey,
          title: 'عروض المتجر',
          description:
              'تصفح أبرز عروض وخصومات المتجر وأضفها لطلبك مباشرة بضغطة واحدة.',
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
        else if (hasBanner)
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
        if (!_isOther) ...[
          AppTourStep(
            targetKey: _storeOffersKey,
            title: 'عروض المتجر',
            description:
                'تصفح أبرز عروض وخصومات المتجر وأضفها لطلبك مباشرة بضغطة واحدة.',
          ),
          AppTourStep(
            targetKey: _modeSelectorKey,
            title: 'طريقة الطلب',
            description:
                'تقدر تبدّل بين تصفح المنتجات الجاهزة أو كتابة طلب حر في أي وقت.',
          ),
        ],
        if (_isPharmacy)
          AppTourStep(
            targetKey: _prescriptionCardKey,
            title: 'ارفع صورة الروشتة',
            description:
                'تقدر تصور الروشتة أو تختارها من المعرض والكابتن هيصرفها لك من الصيدلية مباشرة.',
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

    final resolvedStoreId = _categoryMeta?.apiCategory != null
        ? context.read<ShopStoresCubit>().state.storeIdFor(
              _categoryMeta!.apiCategory,
              placeName,
            )
        : null;

    if (_isPharmacy && _pendingPrescriptionUrl != null) {
      shopCubit.setPrescriptionForPlace(
        placeName,
        _pendingPrescriptionUrl!,
        category: placeCategory,
        storeId: resolvedStoreId,
      );
      _pendingPrescriptionUrl = null;
      unawaited(shopCubit.clearPrescriptionDraft());
    }

    if (_draftItems.isNotEmpty) {
      shopCubit.addOrMergePlace(
        placeName,
        List.of(_draftItems),
        category: placeCategory,
        storeId: resolvedStoreId,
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
            child: BlocBuilder<ProductCatalogCubit, ProductCatalogState>(
              bloc: _productCatalog,
              builder: (context, catalogState) {
                final isStoreOpen = _isCurrentStoreOpen(storesState);
                final slivers = <Widget>[
                  if (_isOther)
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildPlaceNameCard(),
                          const SizedBox(height: 12),
                          _buildProductCard(),
                        ],
                      ),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (effectiveStore != null) ...[
                            _buildStoreBannerCard(storesState, effectiveStore),
                            const SizedBox(height: 12),
                          ] else if (_hasStoreSection(storesState, storeNames)) ...[
                            _buildStoreCard(storesState, storeNames),
                            const SizedBox(height: 12),
                          ],
                          _buildOffersSection(
                            catalogState.products,
                            existingItems,
                            isStoreOpen: isStoreOpen,
                          ),
                          const SizedBox(height: 12),
                          _buildModeSelector(),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                    if (_entryMode == ShopEntryMode.catalog)
                      ..._buildCatalogSlivers(
                        catalogState,
                        existingItems,
                        isStoreOpen: isStoreOpen,
                      )
                    else
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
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
                        ),
                      ),
                  ],
                  if (hasPurchases)
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          _buildPurchasesCard(existingItems),
                        ],
                      ),
                    ),
                ];

                return CheckoutLayout.slivers(
                  slivers: slivers,
                  footer: _buildFooter(context),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _updateState(VoidCallback fn) => setState(fn);
}
