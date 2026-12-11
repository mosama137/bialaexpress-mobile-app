part of 'shop_cart_screen.dart';

extension _ShopCartSections on _ShopCartScreenState {
  Widget _buildPromoField() {
    final borderColor = switch (_promoStatus) {
      _PromoStatus.valid => AppColors.primaryDark,
      _PromoStatus.invalid => AppColors.error,
      _ => AppColors.olive,
    };
    final field = TextField(
      controller: _promoController,
      enabled: _appliedPromoCode == null,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [UpperCaseTextFormatter()],
      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
      onChanged: (_) {
        if (_promoStatus != _PromoStatus.none) {
          _updateState(() => _promoStatus = _PromoStatus.none);
        }
      },
      decoration:
          _decoration(
            hintText: 'أدخل كود الخصم',
            hasError: _promoStatus == _PromoStatus.invalid,
          ).copyWith(
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor, width: 1),
            ),
          ),
    );
    final action = _appliedPromoCode != null
        ? OutlinedButton(
            onPressed: _clearPromo,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'إزالة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          )
        : ElevatedButton(
            onPressed: _promoStatus == _PromoStatus.checking
                ? null
                : _applyPromo,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: AppColors.white,
              disabledBackgroundColor: AppColors.primaryMuted.withValues(
                alpha: 0.5,
              ),
              disabledForegroundColor: AppColors.textSecondary,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            child: _promoStatus == _PromoStatus.checking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: AppLoadingIndicator(
                      color: AppColors.white,
                      size: 18,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'تطبيق',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      color: AppColors.white,
                    ),
                  ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 360 ||
                MediaQuery.textScalerOf(context).scale(15) > 20;
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [field, const SizedBox(height: 8), action],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 8),
                  action,
                ],
              ),
            );
          },
        ),
        if (_promoStatus == _PromoStatus.valid) ...[
          const SizedBox(height: 6),
          const Text(
            'تم تطبيق كود الخصم بنجاح',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: AppColors.primaryDark,
            ),
          ),
        ] else if (_promoStatus == _PromoStatus.invalid) ...[
          const SizedBox(height: 6),
          const Text(
            'كود الخصم غير صالح',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: AppColors.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaceCard(
    BuildContext context,
    ShopPlace place,
    int placeIndex,
  ) {
    final meta = shopCategoryMetaFor(place.category ?? place.name);
    final itemCount = place.items.length;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: AppColors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => openShopPlace(context, place),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 4, 6),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryLightTint,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: meta?.svg != null
                            ? SvgPicture.asset(
                                meta!.svg!,
                                width: 16,
                                height: 16,
                                colorFilter: const ColorFilter.mode(
                                  AppColors.primaryDark,
                                  BlendMode.srcIn,
                                ),
                              )
                            : Icon(
                                meta?.icon ?? Icons.storefront_outlined,
                                size: 16,
                                color: AppColors.primaryDark,
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            place.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            (itemCount == 1 ? 'منتج واحد' : '$itemCount منتجات') +
                                (place.hasAnyPricedItems
                                    ? ' · التقديري: ${place.estimatedGoodsTotal.toStringAsFixed(2)} ج.م'
                                    : ''),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    IconButton(
                      tooltip: 'حذف المكان',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.error,
                        size: 18,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      visualDensity: VisualDensity.standard,
                      onPressed: () => _confirmRemovePlace(context, placeIndex),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                children: [
                  for (
                    int itemIndex = 0;
                    itemIndex < place.items.length;
                    itemIndex++
                  )
                    ShopItemTile(
                      item: place.items[itemIndex],
                      category: place.category ?? place.name,
                      margin: const EdgeInsets.only(top: 6),
                      onIncrement: () => context
                          .read<ShopCubit>()
                          .updateItemQuantity(placeIndex, itemIndex, 1),
                      onDecrement: () => context
                          .read<ShopCubit>()
                          .updateItemQuantity(placeIndex, itemIndex, -1),
                      onDelete: () =>
                          _confirmRemoveItem(context, placeIndex, itemIndex),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecipientSheet extends StatefulWidget {
  const _RecipientSheet({required this.initial});

  final _CartRecipient initial;

  @override
  State<_RecipientSheet> createState() => _RecipientSheetState();
}

class _RecipientSheetState extends State<_RecipientSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initial.name);
    _phoneController = TextEditingController(text: widget.initial.phone);
    _addressController = TextEditingController(text: widget.initial.address);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'الرجاء إدخال اسم المستلم';
    if (name.length > 100 || !AppRegex.lettersOnly.hasMatch(name)) {
      return 'اسم المستلم يجب أن يحتوي على حروف فقط';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';
    if (phone.isEmpty) return 'الرجاء إدخال رقم المستلم';
    if (!AppRegex.phone.hasMatch(phone)) {
      return 'رقم المستلم يجب أن يبدأ بـ 01 ويتكون من 11 رقم';
    }
    return null;
  }

  String? _validateAddress(String? value) {
    final address = value?.trim() ?? '';
    if (address.isEmpty) return 'الرجاء إدخال العنوان';
    if (address.length > 255) return 'العنوان طويل جدًا';
    return null;
  }

  InputDecoration _decoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop<_CartRecipient>((
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      address: _addressController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.primaryMuted,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.person_pin_circle_outlined,
                      size: 20,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'استكمال بيانات الاستلام',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Text(
                  'البيانات المحفوظة في حسابك ناقصة أو غير صالحة. عدّلها لإتمام الطلب الحالي.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                _label('اسم المستلم'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                    FilteringTextInputFormatter.deny(AppRegex.emoji),
                    LengthLimitingTextInputFormatter(100),
                  ],
                  validator: _validateName,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  decoration: _decoration('أدخل اسم المستلم'),
                ),
                const SizedBox(height: 10),
                _label('رقم المستلم'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  textInputAction: TextInputAction.next,
                  inputFormatters: AppRegex.phoneFormatters(),
                  validator: _validatePhone,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  decoration: _decoration('01xxxxxxxxx'),
                ),
                const SizedBox(height: 10),
                _label('عنوان المستلم'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _addressController,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(AppRegex.emoji),
                    LengthLimitingTextInputFormatter(255),
                  ],
                  validator: _validateAddress,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  decoration: _decoration('أدخل العنوان'),
                ),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: ElevatedButton(
                    onPressed: _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                      textStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    child: const Text('متابعة وتأكيد الطلب'),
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
