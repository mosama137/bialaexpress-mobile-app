import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_logo.dart';
import '../../domain/entities/auth_user.dart';

class RoleSelectionScreen extends StatefulWidget {
  final AuthUser user;
  final Future<void> Function(String apiRole) onSelectRole;

  const RoleSelectionScreen({
    super.key,
    required this.user,
    required this.onSelectRole,
  });

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  String? _selectingRole;

  Future<void> _select(String role) async {
    if (_selectingRole != null) return;
    setState(() => _selectingRole = role);
    try {
      await widget.onSelectRole(role);
    } finally {
      if (mounted) setState(() => _selectingRole = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasStore = widget.user.availableRoles.contains('STORE');
    final hasCaptain = widget.user.availableRoles.contains('CAPTAIN');
    final storeName = widget.user.store?.name;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AppLogo()),
                    const SizedBox(height: 28),
                    const Text(
                      'اختر طريقة الدخول',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'مرحباً ${widget.user.fullName}، يمكنك التبديل بين الحسابات في أي وقت من صفحة البروفايل.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (hasStore) ...[
                      _RoleChoiceCard(
                        icon: Icons.storefront_rounded,
                        title: 'الدخول كمتجر',
                        subtitle: storeName != null && storeName.isNotEmpty
                            ? 'إدارة طلبات ومنتجات $storeName'
                            : 'استقبال وتجهيز الطلبات وإدارة المنتجات',
                        highlighted: true,
                        busy: _selectingRole == 'STORE',
                        disabled: _selectingRole != null,
                        onTap: () => _select('STORE'),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (hasCaptain) ...[
                      _RoleChoiceCard(
                        icon: Icons.delivery_dining_rounded,
                        title: 'الدخول ككابتن',
                        subtitle: 'استقبال الطلبات وتوصيلها ومتابعة أرباحك',
                        highlighted: true,
                        busy: _selectingRole == 'CAPTAIN',
                        disabled: _selectingRole != null,
                        onTap: () => _select('CAPTAIN'),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _RoleChoiceCard(
                      icon: Icons.shopping_bag_outlined,
                      title: 'الدخول كعميل',
                      subtitle: 'الطلب من المتاجر وخدمات الشحن والتوصيل',
                      highlighted: false,
                      busy: _selectingRole == 'USER',
                      disabled: _selectingRole != null,
                      onTap: () => _select('USER'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;

  const _RoleChoiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.highlighted,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted ? AppColors.primaryGlow : AppColors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlighted
                  ? AppColors.primary
                  : AppColors.textSecondary.withValues(alpha: 0.22),
              width: highlighted ? 1.6 : 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: highlighted
                      ? AppColors.primary
                      : AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: AppColors.primaryDeep,
                  size: 28,
                ),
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
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: AppLoadingIndicator(
                    size: 24,
                    strokeWidth: 2.2,
                    color: AppColors.primaryDeep,
                  ),
                )
              else
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
