import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

InputDecoration appInputDecoration(String hintText) => InputDecoration(
  hintText: hintText,
  hintStyle: const TextStyle(
    fontFamily: 'Cairo',
    color: AppColors.textSecondary,
    fontSize: 14,
  ),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  filled: true,
  fillColor: AppColors.white,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.olive),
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

/// Modern filled input decoration used on redesigned customer forms.
InputDecoration modernInputDecoration(
  String hintText, {
  IconData? prefixIcon,
  Widget? suffixIcon,
  bool alignIconTop = false,
}) => InputDecoration(
  hintText: hintText,
  hintStyle: const TextStyle(
    fontFamily: 'Cairo',
    color: AppColors.olive,
    fontSize: 13.5,
  ),
  prefixIcon: prefixIcon == null
      ? null
      : Padding(
          padding: EdgeInsets.only(
            right: 14,
            left: 10,
            top: alignIconTop ? 12 : 0,
          ),
          child: Icon(prefixIcon, size: 20, color: AppColors.primaryDark),
        ),
  prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
  suffixIcon: suffixIcon,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  filled: true,
  fillColor: AppColors.shopSurface,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.primaryLightTint),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.primaryLightTint, width: 1),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.6),
  ),
  errorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.error, width: 1.5),
  ),
  focusedErrorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AppColors.error, width: 1.5),
  ),
);
