import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

InputDecoration appInputDecoration(String hintText) => InputDecoration(
  hintText: hintText,
  hintStyle: const TextStyle(
    fontFamily: 'Cairo',
    color: AppColors.primaryMuted,
    fontSize: 14,
  ),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  filled: true,
  fillColor: AppColors.white,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.primaryMuted),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
  ),
);
