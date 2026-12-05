import 'package:flutter/material.dart';

import '../di/injection.dart';
import '../network/result.dart';
import '../services/role_switch_service.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import 'app_dialog.dart';
import 'app_loading_indicator.dart';
import 'app_snackbar.dart';

/// Prominent switch-account card displayed on Customer, Driver, and Store
/// profile screens whenever the signed-in account has more than one role.
class RoleSwitchCard extends StatefulWidget {
  /// The currently active backend role ('USER', 'CAPTAIN', or 'STORE').
  final String currentApiRole;
  final EdgeInsetsGeometry margin;

  const RoleSwitchCard({
    super.key,
    required this.currentApiRole,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<RoleSwitchCard> createState() => _RoleSwitchCardState();
}

class _RoleSwitchCardState extends State<RoleSwitchCard> {
  bool _busy = false;

  String? _resolveTargetRole(List<String> availableRoles) {
    if (availableRoles.length <= 1) return null;
    if (widget.currentApiRole == 'USER') {
      if (availableRoles.contains('STORE')) return 'STORE';
      if (availableRoles.contains('CAPTAIN')) return 'CAPTAIN';
      return null;
    }
    return availableRoles.contains('USER') ? 'USER' : null;
  }

  Future<void> _onTap(String targetRole) async {
    if (_busy) return;

    // Switching away from CAPTAIN pauses availability without cancelling orders.
    if (widget.currentApiRole == 'CAPTAIN' && targetRole == 'USER') {
      final confirmed = await AppDialog.confirm(
        context,
        title: 'التبديل إلى حساب العميل',
        message:
            'سيتم إيقاف استقبال طلبات الكابتن الجديدة مؤقتاً أثناء استخدام وضع العميل، مع الاحتفاظ بأي طلبات مسندة إليك حالياً. هل تريد المتابعة؟',
        primaryLabel: 'التبديل للعميل',
        secondaryLabel: 'إلغاء',
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      final result = await getIt<RoleSwitchService>().switchRole(targetRole);
      if (!mounted) return;
      if (result is Failure<String>) {
        AppSnackbar.error(context, result.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = getIt<StorageService>();
    return ListenableBuilder(
      listenable: storage,
      builder: (context, _) {
        final availableRoles = storage.getAvailableRoles();
        final targetRole = _resolveTargetRole(availableRoles);
        if (targetRole == null) return const SizedBox.shrink();

        final store = storage.getStoreSummary();
        final (IconData icon, String title, String subtitle) = switch (targetRole) {
          'STORE' => (
            Icons.storefront_rounded,
            'التبديل إلى حساب المتجر',
            store != null && store.name.isNotEmpty
                ? 'إدارة طلبات ومنتجات ${store.name}'
                : 'استقبال طلبات المتجر وإدارة المنتجات',
          ),
          'CAPTAIN' => (
            Icons.delivery_dining_rounded,
            'التبديل إلى وضع الكابتن',
            'استقبال وتوصيل الطلبات ككابتن',
          ),
          _ => (
            Icons.shopping_bag_outlined,
            'التبديل إلى حساب العميل',
            'الطلب من المتاجر واستخدام خدمات التوصيل كعميل',
          ),
        };

        return Padding(
          padding: widget.margin,
          child: Material(
            color: AppColors.primaryGlow,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: _busy ? null : () => _onTap(targetRole),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: AppColors.primaryDeep, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_busy)
                      const SizedBox(
                        width: 22,
                        height: 22,
                        child: AppLoadingIndicator(
                          size: 22,
                          strokeWidth: 2.2,
                          color: AppColors.primaryDeep,
                        ),
                      )
                    else
                      const Icon(
                        Icons.swap_horiz_rounded,
                        color: AppColors.primaryDeep,
                        size: 24,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
