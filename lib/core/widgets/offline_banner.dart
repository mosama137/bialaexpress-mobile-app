import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../di/injection.dart';
import '../network/connectivity_cubit.dart';
import '../theme/app_colors.dart';

/// Slim, non-blocking strip shown at the top of a screen while offline —
/// wrap once per app shell (customer/driver layout) so every route inside
/// gets it automatically, no per-screen wiring.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ConnectivityCubit, ConnectivityState>(
      bloc: getIt<ConnectivityCubit>(),
      builder: (context, state) {
        if (state is! ConnectivityOffline) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          color: AppColors.error,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, color: AppColors.white, size: 16),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'لا يوجد اتصال بالإنترنت',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
