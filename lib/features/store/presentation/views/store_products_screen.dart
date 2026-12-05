import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_products_cubit.dart';

class StoreProductsScreen extends StatefulWidget {
  const StoreProductsScreen({super.key});

  @override
  State<StoreProductsScreen> createState() => _StoreProductsScreenState();
}

class _StoreProductsScreenState extends State<StoreProductsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  int? _selectedSubcategoryId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<StoreProductModel> _filter(List<StoreProductModel> products) {
    final q = _searchQuery.trim().toLowerCase();
    return products.where((p) {
      if (_selectedSubcategoryId != null &&
          p.subcategoryId != _selectedSubcategoryId) {
        return false;
      }
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openProductSheet(
    List<StoreSubcategoryModel> subcategories, {
    StoreProductModel? existing,
  }) async {
    final cubit = context.read<StoreProductsCubit>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _AddEditStoreProductSheet(
          subcategories: subcategories,
          existing: existing,
        ),
      ),
    );
  }

  Future<void> _openOfferDialog(StoreProductModel product) async {
    if (product.price == null || product.price!.trim().isEmpty) {
      AppSnackbar.error(context, 'أضف سعراً للمنتج أولاً قبل إضافة عرض');
      return;
    }
    final cubit = context.read<StoreProductsCubit>();
    await showDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _SetProductOfferDialog(product: product),
      ),
    );
  }

  Future<void> _confirmDeleteProduct(StoreProductModel product) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف المنتج',
      message: 'هل أنت متأكد من حذف "${product.name}" نهائياً؟',
      primaryLabel: 'حذف',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    final error = await context
        .read<StoreProductsCubit>()
        .deleteProduct(product.id);
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم حذف المنتج بنجاح');
    }
  }

  Future<void> _confirmDeleteOffer(StoreProductModel product) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف العرض',
      message: 'هل تريد إلغاء العرض الحالي على "${product.name}"؟',
      primaryLabel: 'إلغاء العرض',
      secondaryLabel: 'تراجع',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    final error = await context
        .read<StoreProductsCubit>()
        .deleteOffer(product.id);
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم حذف العرض');
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StoreProductsCubit, StoreProductsState>(
      builder: (context, state) {
        final filtered = _filter(state.products);
        return Scaffold(
          backgroundColor: AppColors.white,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openProductSheet(state.subcategories),
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.primaryDeep,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'إضافة منتج',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'إدارة المنتجات',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${state.products.length} منتج',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم المنتج...',
                        hintStyle: const TextStyle(fontFamily: 'Cairo'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (state.subcategories.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: const Text(
                                  'الكل',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                                ),
                                selected: _selectedSubcategoryId == null,
                                selectedColor: AppColors.primary,
                                onSelected: (_) =>
                                    setState(() => _selectedSubcategoryId = null),
                              ),
                            ),
                            for (final sub in state.subcategories)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(
                                    sub.name,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                    ),
                                  ),
                                  selected: _selectedSubcategoryId == sub.id,
                                  selectedColor: AppColors.primary,
                                  onSelected: (sel) => setState(
                                    () => _selectedSubcategoryId =
                                        sel ? sub.id : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: state.loading && state.products.isEmpty
                    ? const Center(child: AppLoadingIndicator())
                    : state.error != null && state.products.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              state.error!,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                color: AppColors.error,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () =>
                                  context.read<StoreProductsCubit>().load(),
                              child: const Text(
                                'إعادة المحاولة',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          ],
                        ),
                      )
                    : filtered.isEmpty
                    ? AppRefreshIndicator(
                        onRefresh: () =>
                            context.read<StoreProductsCubit>().load(),
                        padding: const EdgeInsets.all(32),
                        slivers: [
                          SliverToBoxAdapter(
                            child: Column(
                              children: [
                                const SizedBox(height: 48),
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 54,
                                  color: AppColors.textSecondary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  state.products.isEmpty
                                      ? 'لا توجد منتجات مضافة لمتجرك بعد'
                                      : 'لا توجد منتجات مطابقة للبحث',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : AppRefreshIndicator(
                        onRefresh: () =>
                            context.read<StoreProductsCubit>().load(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
                        slivers: [
                          SliverList.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) => _buildProductCard(
                              filtered[index],
                              state.subcategories,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProductCard(
    StoreProductModel product,
    List<StoreSubcategoryModel> subcategories,
  ) {
    final hasImage = product.imgUrl != null && product.imgUrl!.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: product.isActive
              ? AppColors.textSecondary.withValues(alpha: 0.18)
              : AppColors.error.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: hasImage
                    ? CachedNetworkImage(
                        imageUrl: product.imgUrl!,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => _placeholderThumb(),
                      )
                    : _placeholderThumb(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (product.subcategoryName != null &&
                        product.subcategoryName!.isNotEmpty)
                      Text(
                        product.subcategoryName!,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (product.hasActiveOffer) ...[
                          Text(
                            '${product.offerPrice} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.error,
                            ),
                          ),
                          if (product.price != null)
                            Text(
                              '${product.price} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                decoration: TextDecoration.lineThrough,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ] else if (product.price != null)
                          Text(
                            '${product.price} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          )
                        else
                          const Text(
                            'بدون سعر',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Switch(
                value: product.isActive,
                activeThumbColor: AppColors.primary,
                onChanged: (v) async {
                  final err = await context
                      .read<StoreProductsCubit>()
                      .toggleStatus(product.id, v);
                  if (err != null && mounted) {
                    AppSnackbar.error(context, err);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            color: AppColors.textSecondary.withValues(alpha: 0.14),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                onPressed: () =>
                    _openProductSheet(subcategories, existing: product),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text(
                  'تعديل',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => _openOfferDialog(product),
                icon: const Icon(Icons.local_offer_outlined, size: 17),
                label: Text(
                  product.hasActiveOffer ? 'تعديل العرض' : 'إضافة عرض',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                ),
              ),
              if (product.hasActiveOffer)
                IconButton(
                  tooltip: 'إلغاء العرض',
                  icon: const Icon(
                    Icons.money_off_csred_outlined,
                    size: 18,
                    color: Colors.orange,
                  ),
                  onPressed: () => _confirmDeleteOffer(product),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'حذف المنتج',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: AppColors.error,
                ),
                onPressed: () => _confirmDeleteProduct(product),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _placeholderThumb() => Container(
    width: 64,
    height: 64,
    color: AppColors.primaryGlow,
    child: const Icon(
      Icons.image_outlined,
      color: AppColors.primaryDark,
      size: 26,
    ),
  );
}

class _AddEditStoreProductSheet extends StatefulWidget {
  final List<StoreSubcategoryModel> subcategories;
  final StoreProductModel? existing;

  const _AddEditStoreProductSheet({
    required this.subcategories,
    this.existing,
  });

  @override
  State<_AddEditStoreProductSheet> createState() =>
      _AddEditStoreProductSheetState();
}

class _AddEditStoreProductSheetState extends State<_AddEditStoreProductSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _comparePriceController;

  int? _subcategoryId;
  bool _isActive = true;
  String? _pickedImagePath;
  bool _removeExistingImage = false;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _priceController = TextEditingController(text: widget.existing?.price ?? '');
    _comparePriceController =
        TextEditingController(text: widget.existing?.compareAtPrice ?? '');
    _subcategoryId = widget.existing?.subcategoryId;
    if (_subcategoryId != null &&
        !widget.subcategories.any((s) => s.id == _subcategoryId)) {
      _subcategoryId = null;
    }
    _isActive = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _comparePriceController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          _pickedImagePath = picked.path;
          _removeExistingImage = false;
        });
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.error(context, 'تعذر اختيار الصورة');
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final cubit = context.read<StoreProductsCubit>();
    final String? error;
    if (_isEdit) {
      error = await cubit.updateProduct(
        widget.existing!.id,
        name: _nameController.text.trim(),
        price: _priceController.text.trim(),
        compareAtPrice: _comparePriceController.text.trim(),
        subcategoryId: _subcategoryId,
        isActive: _isActive,
        imagePath: _pickedImagePath,
        removeImage: _removeExistingImage,
      );
    } else {
      error = await cubit.createProduct(
        name: _nameController.text.trim(),
        price: _priceController.text.trim(),
        compareAtPrice: _comparePriceController.text.trim(),
        subcategoryId: _subcategoryId,
        isActive: _isActive,
        imagePath: _pickedImagePath,
      );
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (error != null) {
      AppSnackbar.error(context, error);
      return;
    }

    AppSnackbar.success(
      context,
      _isEdit ? 'تم تحديث المنتج بنجاح' : 'تم إضافة المنتج بنجاح',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final existingImg = !_removeExistingImage ? widget.existing?.imgUrl : null;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEdit ? 'تعديل المنتج' : 'إضافة منتج جديد',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),

                // Image picker preview
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _pickedImagePath != null
                          ? Image.file(
                              File(_pickedImagePath!),
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            )
                          : (existingImg != null && existingImg.isNotEmpty)
                          ? CachedNetworkImage(
                              imageUrl: existingImg,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 72,
                              height: 72,
                              color: AppColors.primaryGlow,
                              child: const Icon(
                                Icons.add_a_photo_outlined,
                                color: AppColors.primaryDark,
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined, size: 17),
                            label: const Text(
                              'المعرض',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined, size: 17),
                            label: const Text(
                              'الكاميرا',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                            ),
                          ),
                          if (_pickedImagePath != null ||
                              (existingImg != null && existingImg.isNotEmpty))
                            TextButton(
                              onPressed: () => setState(() {
                                _pickedImagePath = null;
                                _removeExistingImage = true;
                              }),
                              child: const Text(
                                'إزالة الصورة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _nameController,
                  style: const TextStyle(fontFamily: 'Cairo'),
                  decoration: const InputDecoration(
                    labelText: 'اسم المنتج',
                    labelStyle: TextStyle(fontFamily: 'Cairo'),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل اسم المنتج' : null,
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'السعر (ج.م)',
                          labelStyle: TextStyle(fontFamily: 'Cairo'),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty) return null;
                          if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                            return 'سعر غير صالح';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _comparePriceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'السعر قبل الخصم',
                          labelStyle: TextStyle(fontFamily: 'Cairo'),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty) return null;
                          if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                            return 'سعر غير صالح';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                if (widget.subcategories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: _subcategoryId,
                    decoration: const InputDecoration(
                      labelText: 'التصنيف الفرعي (اختياري)',
                      labelStyle: TextStyle(fontFamily: 'Cairo'),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          'بدون تصنيف فرعي',
                          style: TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                      ...widget.subcategories.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(
                            s.name,
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _subcategoryId = v),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'المنتج متاح للعملاء',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 14),
                  ),
                  value: _isActive,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.primaryDeep,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: AppLoadingIndicator(
                            size: 20,
                            strokeWidth: 2,
                            color: AppColors.primaryDeep,
                          ),
                        )
                      : Text(
                          _isEdit ? 'حفظ التعديلات' : 'إضافة المنتج',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetProductOfferDialog extends StatefulWidget {
  final StoreProductModel product;

  const _SetProductOfferDialog({required this.product});

  @override
  State<_SetProductOfferDialog> createState() => _SetProductOfferDialogState();
}

class _SetProductOfferDialogState extends State<_SetProductOfferDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _offerPriceController;
  DateTime? _expiresAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _offerPriceController = TextEditingController(
      text: widget.product.offerPrice ?? '',
    );
    _expiresAt = widget.product.offerExpiresAt;
  }

  @override
  void dispose() {
    _offerPriceController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresAt != null && _expiresAt!.isAfter(now)
          ? _expiresAt!
          : now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(
        () => _expiresAt = DateTime(picked.year, picked.month, picked.day, 23, 59),
      );
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final err = await context.read<StoreProductsCubit>().setOffer(
      widget.product.id,
      offerPrice: _offerPriceController.text.trim(),
      offerExpiresAt: _expiresAt,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      AppSnackbar.error(context, err);
      return;
    }
    AppSnackbar.success(context, 'تم حفظ العرض بنجاح');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final basePrice = double.tryParse(widget.product.price ?? '') ?? 0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'عرض على ${widget.product.name}',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'السعر الأساسي: ${widget.product.price} ج.م',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _offerPriceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'سعر العرض (ج.م)',
                  labelStyle: TextStyle(fontFamily: 'Cairo'),
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final trimmed = v?.trim() ?? '';
                  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                    return 'أدخل سعر عرض صحيح';
                  }
                  final offerVal = double.tryParse(trimmed) ?? 0;
                  if (offerVal <= 0 || offerVal >= basePrice) {
                    return 'يجب أن يكون سعر العرض أقل من السعر الأساسي';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickExpiryDate,
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(
                  _expiresAt == null
                      ? 'تاريخ انتهاء العرض (اختياري)'
                      : 'ينتهي في: ${_expiresAt!.day}/${_expiresAt!.month}/${_expiresAt!.year}',
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          ElevatedButton(
            onPressed: _saving ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.primaryDeep,
              elevation: 0,
            ),
            child: const Text(
              'حفظ العرض',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
