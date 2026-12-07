import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_products_cubit.dart';

/// Opens a modern bottom sheet to create or edit a store product.
Future<void> showStoreProductFormSheet(
  BuildContext context, {
  required List<StoreSubcategoryModel> subcategories,
  StoreProductModel? existing,
}) async {
  final cubit = context.read<StoreProductsCubit>();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _StoreProductFormSheet(
        subcategories: subcategories,
        existing: existing,
      ),
    ),
  );
}

class _StoreProductFormSheet extends StatefulWidget {
  final List<StoreSubcategoryModel> subcategories;
  final StoreProductModel? existing;

  const _StoreProductFormSheet({required this.subcategories, this.existing});

  @override
  State<_StoreProductFormSheet> createState() => _StoreProductFormSheetState();
}

class _StoreProductFormSheetState extends State<_StoreProductFormSheet> {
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
    _priceController = TextEditingController(
      text: widget.existing?.price != null
          ? formatPriceValue(widget.existing!.price)
          : '',
    );
    _comparePriceController = TextEditingController(
      text: widget.existing?.compareAtPrice != null
          ? formatPriceValue(widget.existing!.compareAtPrice)
          : '',
    );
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

    HapticFeedback.lightImpact();
    AppSnackbar.success(
      context,
      _isEdit ? 'تم تحديث المنتج بنجاح' : 'تم إضافة المنتج بنجاح',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final existingImg = !_removeExistingImage ? widget.existing?.imgUrl : null;
    final hasAnyImage =
        _pickedImagePath != null ||
        (existingImg != null && existingImg.isNotEmpty);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.inactive,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'تعديل المنتج' : 'إضافة منتج جديد',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.olive,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Image picker card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.shopSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primaryLightTint),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _pickImage(ImageSource.gallery),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: _pickedImagePath != null
                                  ? Image.file(
                                      File(_pickedImagePath!),
                                      width: 88,
                                      height: 88,
                                      fit: BoxFit.cover,
                                    )
                                  : (existingImg != null &&
                                        existingImg.isNotEmpty)
                                  ? CachedNetworkImage(
                                      imageUrl: existingImg,
                                      width: 88,
                                      height: 88,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(
                                      width: 88,
                                      height: 88,
                                      color: AppColors.white,
                                      child: const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                            color: AppColors.primaryDark,
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            'صورة',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.olive,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                            PositionedDirectional(
                              bottom: 4,
                              end: 4,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryDark,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.white,
                                    width: 1.5,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 13,
                                  color: AppColors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'صورة المنتج',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'الصورة الواضحة تزيد من طلبات العملاء',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.olive,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _ImageSourceChip(
                                  icon: Icons.photo_library_outlined,
                                  label: 'المعرض',
                                  onTap: () => _pickImage(ImageSource.gallery),
                                ),
                                _ImageSourceChip(
                                  icon: Icons.camera_alt_outlined,
                                  label: 'الكاميرا',
                                  onTap: () => _pickImage(ImageSource.camera),
                                ),
                                if (hasAnyImage)
                                  _ImageSourceChip(
                                    icon: Icons.delete_outline_rounded,
                                    label: 'إزالة',
                                    isDestructive: true,
                                    onTap: () => setState(() {
                                      _pickedImagePath = null;
                                      _removeExistingImage = true;
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Product Name
                const _FieldLabel('اسم المنتج *'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: modernInputDecoration(
                    'مثال: وجبة شاورما عربي كبير',
                    prefixIcon: Icons.shopping_bag_outlined,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل اسم المنتج' : null,
                ),

                const SizedBox(height: 14),

                // Price & Compare Price
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _FieldLabel('السعر (ج.م)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _priceController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textDirection: TextDirection.ltr,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.]'),
                              ),
                            ],
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: modernInputDecoration(
                              '0.00',
                              prefixIcon: Icons.payments_outlined,
                            ),
                            validator: (v) {
                              final trimmed = v?.trim() ?? '';
                              if (trimmed.isEmpty) return null;
                              if (!RegExp(
                                r'^\d+(\.\d{1,2})?$',
                              ).hasMatch(trimmed)) {
                                return 'سعر غير صالح';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _FieldLabel('قبل الخصم (اختياري)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _comparePriceController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textDirection: TextDirection.ltr,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.]'),
                              ),
                            ],
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: modernInputDecoration(
                              '0.00',
                              prefixIcon: Icons.sell_outlined,
                            ),
                            validator: (v) {
                              final trimmed = v?.trim() ?? '';
                              if (trimmed.isEmpty) return null;
                              if (!RegExp(
                                r'^\d+(\.\d{1,2})?$',
                              ).hasMatch(trimmed)) {
                                return 'سعر غير صالح';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (widget.subcategories.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const _FieldLabel('التصنيف الفرعي'),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: _subcategoryId,
                    decoration: modernInputDecoration(
                      'اختر التصنيف الفرعي',
                      prefixIcon: Icons.category_outlined,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          'بدون تصنيف فرعي',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 14),
                        ),
                      ),
                      ...widget.subcategories.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(
                            s.name,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _subcategoryId = v),
                  ),
                ],

                const SizedBox(height: 14),

                // Availability toggle container
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isActive
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                        color: _isActive
                            ? AppColors.primaryDark
                            : AppColors.olive,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'متاح للعملاء',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'يمكنك إيقاف المنتج مؤقتاً عند نفاد الكمية',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.olive,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: _isActive,
                        activeTrackColor: AppColors.primary,
                        activeThumbColor: AppColors.white,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _isActive = v);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Save CTA
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: AppLoadingIndicator(
                              size: 18,
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : Icon(
                            _isEdit ? Icons.save_rounded : Icons.add_rounded,
                            size: 20,
                          ),
                    label: Text(
                      _saving
                          ? 'جارٍ الحفظ...'
                          : _isEdit
                          ? 'حفظ التعديلات'
                          : 'إضافة المنتج',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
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

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 12.5,
        fontWeight: FontWeight.bold,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _ImageSourceChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDestructive;
  final VoidCallback onTap;

  const _ImageSourceChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isDestructive ? AppColors.error : AppColors.primaryDark;
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDestructive
                  ? AppColors.errorBorder
                  : AppColors.primaryLightTint,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
