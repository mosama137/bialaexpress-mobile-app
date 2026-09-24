import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class HomeShippingScreen extends StatelessWidget {
  const HomeShippingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        title: const Text(
          'شحن طلب',
          style: TextStyle(
            fontFamily: 'Cairo',
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: const Center(
        child: Text(
          'واجهة الشحن (قريباً)',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 18),
        ),
      ),
    );
  }
}
