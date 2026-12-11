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
  String? _busyRole;

  /// Resolves every switchable role other than [currentApiRole] in deterministic
  /// priority order, remaining open to multi-role accounts with 3+ roles.
  List<String> _resolveTargetRoles(List<String> availableRoles) {
    const priority = ['STORE', 'CAPTAIN', 'USER'];
    final targets = availableRoles
        .where((r) => r.isNotEmpty && r != widget.currentApiRole)
        .toSet()
        .toList();
    targets.sort((a, b) {
      final ia = priority.indexOf(a);
      final ib = priority.indexOf(b);
      if (ia == -1 && ib == -1) return a.compareTo(b);
      if (ia == -1) return 1;
      if (ib == -1) return -1;
      return ia.compareTo(ib);
    });
    return targets;
  }

  Future<void> _onTap(String targetRole) async {
    if (_busyRole != null) return;

    // Switching away from CAPTAIN pauses availability without cancelling orders.
    if (widget.currentApiRole == 'CAPTAIN' && targetRole != 'CAPTAIN') {
      final confirmed = await AppDialog.confirm(
        context,
        title: targetRole == 'STORE'
            ? 'التبديل إلى حساب المتجر'
            : 'التبديل إلى حساب العميل',
        message:
            'سيتم إيقاف استقبال طلبات الكابتن الجديدة مؤقتاً أثناء التبديل، مع الاحتفاظ بأي طلبات مسندة إليك حالياً. هل تريد المتابعة؟',
        primaryLabel: targetRole == 'STORE' ? 'التبديل للمتجر' : 'التبديل للعميل',
        secondaryLabel: 'إلغاء',
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busyRole = targetRole);
    try {
      final result = await getIt<RoleSwitchService>().switchRole(targetRole);
      if (!mounted) return;
      if (result is Failure<String>) {
        AppSnackbar.error(context, result.message);
      }
    } finally {
      if (mounted) setState(() => _busyRole = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = getIt<StorageService>();
    return ListenableBuilder(
      listenable: storage,
      builder: (context, _) {
        final targetRoles = _resolveTargetRoles(storage.getAvailableRoles());
        if (targetRoles.isEmpty) return const SizedBox.shrink();

        final store = storage.getStoreSummary();
        return Padding(
          padding: widget.margin,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < targetRoles.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _buildRoleCard(targetRoles[i], store?.name),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildRoleCard(String targetRole, String? storeName) {
    final isThisBusy = _busyRole == targetRole;
    final (IconData icon, String title, String subtitle) = switch (targetRole) {
      'STORE' => (
        Icons.storefront_rounded,
        'التبديل إلى حساب المتجر',
        storeName != null && storeName.isNotEmpty
            ? 'إدارة طلبات ومنتجات $storeName'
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

    return Material(
      color: AppColors.primaryGlow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _busyRole != null ? null : () => _onTap(targetRole),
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
              if (isThisBusy)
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
    );
  }
}
