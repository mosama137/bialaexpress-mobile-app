import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';

/// Displays the customer's captured order coordinates and opens Google Maps.
/// Should only be rendered for accepted (`IN_PROGRESS`) orders.
class OrderLocationMapButton extends StatelessWidget {
  final CaptainOrderLocation location;

  const OrderLocationMapButton({super.key, required this.location});

  Future<void> _openMaps(BuildContext context) async {
    final uri = location.googleMapsUri;
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      launched = false;
    }
    if (!launched && context.mounted) {
      AppSnackbar.error(context, 'تعذر فتح خرائط جوجل');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accuracyMeters = location.accuracy?.round();
    final isApprox = location.isApproximate;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryGlow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.location_on_rounded,
                size: 18,
                color: isApprox ? AppColors.busy : AppColors.primaryDark,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'موقع العميل وقت الطلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (accuracyMeters != null)
                Text(
                  isApprox ? 'تقريبي ±$accuracyMeters م' : '±$accuracyMeters م',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isApprox ? AppColors.busy : AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _openMaps(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryDark,
              backgroundColor: AppColors.white,
              side: const BorderSide(color: AppColors.primaryDark),
              minimumSize: const Size(double.infinity, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text(
              'فتح الموقع على خرائط جوجل',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
