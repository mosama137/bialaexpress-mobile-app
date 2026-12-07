import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_products_cubit.dart';

/// Opens a modern bottom sheet to create, update, or remove a product's offer.
Future<void> showStoreOfferSheet(
  BuildContext context, {
  required StoreProductModel product,
}) async {
  if (!product.hasValidPrice) {
    AppSnackbar.error(context, 'أضف سعراً للمنتج أولاً قبل إضافة عرض');
    return;
  }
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
      child: _StoreOfferSheet(product: product),
    ),
  );
}

class _StoreOfferSheet extends StatefulWidget {
  final StoreProductModel product;

  const _StoreOfferSheet({required this.product});

  @override
  State<_StoreOfferSheet> createState() => _StoreOfferSheetState();
}

class _StoreOfferSheetState extends State<_StoreOfferSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _offerPriceController;
  DateTime? _expiresAt;
  bool _saving = false;
  bool _removing = false;

  static const _discountPresets = [5, 10, 15, 20, 25, 30];

  double get _basePrice => widget.product.priceValue ?? 0;

  @override
  void initState() {
    super.initState();
    _offerPriceController = TextEditingController(
      text: widget.product.hasActiveOffer
          ? formatPriceValue(widget.product.offerPrice)
          : '',
    );
    _offerPriceController.addListener(() {
      if (mounted) setState(() {});
    });
    _expiresAt = widget.product.hasActiveOffer
        ? widget.product.offerExpiresAt
        : null;
  }

  @override
  void dispose() {
    _offerPriceController.dispose();
    super.dispose();
  }

  void _applyDiscountPercent(int percent) {
    if (_basePrice <= 0) return;
    HapticFeedback.selectionClick();
    final discounted = _basePrice * (1 - percent / 100);
    // Round to nearest 0.5 or whole integer cleanly while staying strictly below basePrice.
    var rounded = double.parse(discounted.toStringAsFixed(2));
    if (rounded >= _basePrice) {
      rounded = (_basePrice - 0.5).clamp(0.5, _basePrice);
    }
    final formatted = rounded == rounded.roundToDouble()
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(2);
    _offerPriceController.text = formatted;
  }

  void _applyExpiryPreset(int? daysFromNow) {
    HapticFeedback.selectionClick();
    if (daysFromNow == null) {
      setState(() => _expiresAt = null);
      return;
    }
    final target = DateTime.now().add(Duration(days: daysFromNow));
    setState(
      () => _expiresAt = DateTime(target.year, target.month, target.day, 23, 59),
    );
  }

  Future<void> _pickCustomDate() async {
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
    HapticFeedback.lightImpact();
    AppSnackbar.success(context, 'تم حفظ العرض بنجاح');
    Navigator.of(context).pop();
  }

  Future<void> _removeOffer() async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'إلغاء العرض',
      message: 'هل تريد إلغاء العرض الحالي على "${widget.product.name}"؟',
      primaryLabel: 'إلغاء العرض',
      secondaryLabel: 'تراجع',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing = true);
    final err = await context.read<StoreProductsCubit>().deleteOffer(
      widget.product.id,
    );
    if (!mounted) return;
    setState(() => _removing = false);
    if (err != null) {
      AppSnackbar.error(context, err);
      return;
    }
    AppSnackbar.success(context, 'تم إلغاء العرض');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final enteredVal = double.tryParse(_offerPriceController.text.trim());
    final isValidPreview =
        enteredVal != null && enteredVal > 0 && enteredVal < _basePrice;
    final savings = isValidPreview ? _basePrice - enteredVal : 0.0;
    final discountPct = isValidPreview
        ? (((_basePrice - enteredVal) / _basePrice) * 100).round().clamp(1, 99)
        : 0;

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
                        widget.product.hasActiveOffer
                            ? 'تعديل العرض'
                            : 'إضافة عرض خاص',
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

                const SizedBox(height: 8),

                // Product preview card
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.shopSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primaryLightTint),
                  ),
                  child: Row(
                    children: [
                      ProductThumbnail(
                        imageUrl: widget.product.imgUrl,
                        category: widget.product.category,
                        size: 52,
                        borderRadius: 10,
                        fit: BoxFit.cover,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.product.name,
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
                            Text(
                              'السعر الأساسي: ${formatPriceValue(widget.product.price)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Quick discount percentage chips
                const Text(
                  'نسبة خصم سريعة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _discountPresets.map((pct) {
                    final selected = isValidPreview && discountPct == pct;
                    return ChoiceChip(
                      label: Text(
                        '$pct%',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? AppColors.white
                              : AppColors.primaryDark,
                        ),
                      ),
                      selected: selected,
                      selectedColor: AppColors.primaryDark,
                      backgroundColor: AppColors.primaryFaintTint,
                      side: BorderSide(
                        color: selected
                            ? AppColors.primaryDark
                            : AppColors.primaryLightTint,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => _applyDiscountPercent(pct),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),

                // Offer price input
                TextFormField(
                  controller: _offerPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                  decoration: modernInputDecoration(
                    'أدخل سعر العرض بالجنيه',
                    prefixIcon: Icons.local_offer_outlined,
                    suffixIcon: const Padding(
                      padding: EdgeInsetsDirectional.only(end: 14),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          'ج.م',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.olive,
                          ),
                        ),
                      ),
                    ),
                  ),
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                      return 'أدخل سعر عرض صحيح';
                    }
                    final offerVal = double.tryParse(trimmed) ?? 0;
                    if (offerVal <= 0 || offerVal >= _basePrice) {
                      return 'يجب أن يكون سعر العرض أقل من السعر الأساسي (${formatPriceValue(widget.product.price)} ج.م)';
                    }
                    return null;
                  },
                ),

                // Live savings banner
                if (isValidPreview) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'خصم $discountPct%',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'سيوفر العميل ${formatPriceValue(savings.toStringAsFixed(2))} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.errorDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Expiry duration presets
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'مدة العرض (اختياري)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (_expiresAt != null)
                      Text(
                        'حتى ${_expiresAt!.day}/${_expiresAt!.month}/${_expiresAt!.year}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExpiryChip(
                      label: 'بدون انتهاء',
                      selected: _expiresAt == null,
                      onTap: () => _applyExpiryPreset(null),
                    ),
                    _ExpiryChip(
                      label: 'اليوم',
                      selected: _isSameDaysFromNow(0),
                      onTap: () => _applyExpiryPreset(0),
                    ),
                    _ExpiryChip(
                      label: '3 أيام',
                      selected: _isSameDaysFromNow(3),
                      onTap: () => _applyExpiryPreset(3),
                    ),
                    _ExpiryChip(
                      label: 'أسبوع',
                      selected: _isSameDaysFromNow(7),
                      onTap: () => _applyExpiryPreset(7),
                    ),
                    _ExpiryChip(
                      label: 'شهر',
                      selected: _isSameDaysFromNow(30),
                      onTap: () => _applyExpiryPreset(30),
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.calendar_month_outlined,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      label: const Text(
                        'تاريخ مخصص',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      backgroundColor: AppColors.white,
                      side: const BorderSide(color: AppColors.border),
                      onPressed: _pickCustomDate,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Save button
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: (_saving || _removing) ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: AppColors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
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
                        : const Icon(Icons.check_rounded, size: 20),
                    label: Text(
                      _saving ? 'جارٍ الحفظ...' : 'حفظ العرض',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

                if (widget.product.hasActiveOffer) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: (_saving || _removing) ? null : _removeOffer,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.errorBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _removing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: AppLoadingIndicator(
                                size: 16,
                                strokeWidth: 2,
                                color: AppColors.error,
                              ),
                            )
                          : const Icon(
                              Icons.money_off_csred_outlined,
                              size: 18,
                            ),
                      label: const Text(
                        'إلغاء العرض الحالي',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isSameDaysFromNow(int days) {
    if (_expiresAt == null) return false;
    final expected = DateTime.now().add(Duration(days: days));
    return _expiresAt!.year == expected.year &&
        _expiresAt!.month == expected.month &&
        _expiresAt!.day == expected.day;
  }
}

class _ExpiryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ExpiryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: selected ? AppColors.white : AppColors.textSecondary,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primaryDark,
      backgroundColor: AppColors.background,
      side: BorderSide(
        color: selected ? AppColors.primaryDark : AppColors.border,
      ),
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
