import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/maintenance_notifier.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_loading_indicator.dart';

/// ponytail: 20s poll, not a push signal — backend rate limit is 8 req/10s
/// per IP, so this is well clear of it. Swap for an FCM topic message if the
/// backend ever announces "maintenance over" itself.
const _recheckInterval = Duration(seconds: 20);

/// Shown while the backend answers 503 on every /api/v1 route. Nothing in the
/// app works in that state, so this is a terminal screen: it only leaves when
/// a probe confirms the API is back, at which point the router's redirect
/// sends the user to wherever they were.
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_recheckInterval, (_) => _recheck());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _recheck() async {
    if (_checking) return;
    setState(() => _checking = true);
    final isUp = await getIt<ApiClient>().isBackendUp();
    if (!mounted) return;
    setState(() => _checking = false);
    // Navigation is the router's job: markUp notifies the refreshListenable,
    // which re-runs the redirect and pops us back to returnLocation.
    if (isUp) maintenanceNotifier.markUp();
  }

  @override
  Widget build(BuildContext context) {
    // System back must not escape to a screen whose every request 503s.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.build_circle_outlined,
                      size: 88,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'الخدمة متوقفة مؤقتاً',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 24,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'الخادم قيد الصيانة حالياً.\nسنعود قريباً وسيتم إشعارك فور انتهاء الصيانة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        height: 1.6,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _checking ? null : _recheck,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: _checking
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: AppLoadingIndicator(
                                  color: AppColors.primaryDeep,
                                  size: 20,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'إعادة المحاولة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDeep,
                                ),
                              ),
                      ),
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
