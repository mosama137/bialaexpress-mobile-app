import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_content.dart';

class HomeShippingScreen extends StatelessWidget {
  const HomeShippingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          toolbarHeight:
              56.0 +
              (MediaQuery.textScalerOf(context).scale(18) - 18)
                      .clamp(0, double.infinity)
                      .toDouble() *
                  2,
          backgroundColor: AppColors.white,
          elevation: 0,
          title: const Text(
            'شحن طلب',
            style: TextStyle(fontFamily: 'Cairo', color: AppColors.textPrimary),
          ),
        ),
        body: const AppContent(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Text(
                'واجهة الشحن (قريباً)',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo', fontSize: 18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
