import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Compact banner meant to sit above still-visible cached content
/// (a list, a detail card) to flag it as possibly stale — unlike
/// [NetworkStateView], this never replaces the content underneath it.
class CachedDataBanner extends StatelessWidget {
  final DateTime cachedAt;
  final VoidCallback? onRetry;

  const CachedDataBanner({super.key, required this.cachedAt, this.onRetry});

  String _formatTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'بيانات محفوظة، آخر تحديث ${_formatTime(cachedAt)}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          if (onRetry != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.primaryDark),
              onPressed: onRetry,
              tooltip: 'إعادة المحاولة',
            ),
        ],
      ),
    );
  }
}
