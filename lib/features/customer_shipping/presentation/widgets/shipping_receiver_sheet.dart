import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_regex.dart';

class ShippingReceiverDetails {
  final String name;
  final String phone;
  final String address;

  const ShippingReceiverDetails({
    required this.name,
    required this.phone,
    required this.address,
  });
}

Future<ShippingReceiverDetails?> showShippingReceiverSheet(
  BuildContext context, {
  required ShippingReceiverDetails initial,
  required bool requireAddress,
}) {
  return showModalBottomSheet<ShippingReceiverDetails>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.shopSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => _ShippingReceiverSheet(
      initial: initial,
      requireAddress: requireAddress,
    ),
  );
}

class _ShippingReceiverSheet extends StatefulWidget {
  const _ShippingReceiverSheet({
    required this.initial,
    required this.requireAddress,
  });

  final ShippingReceiverDetails initial;
  final bool requireAddress;

  @override
  State<_ShippingReceiverSheet> createState() => _ShippingReceiverSheetState();
}

class _ShippingReceiverSheetState extends State<_ShippingReceiverSheet> {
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
    if (!widget.requireAddress) return null;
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
    Navigator.of(context).pop(
      ShippingReceiverDetails(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        address: _addressController.text.trim(),
      ),
    );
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
                  'البيانات المحفوظة في حسابك ناقصة أو غير صالحة. عدّلها لإتمام الشحن الحالي.',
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
                  textInputAction: widget.requireAddress
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onFieldSubmitted: widget.requireAddress
                      ? null
                      : (_) => _save(),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                  ],
                  validator: _validatePhone,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  decoration: _decoration('01xxxxxxxxx'),
                ),
                if (widget.requireAddress) ...[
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
                ],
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
                    child: const Text('حفظ ومتابعة'),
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
