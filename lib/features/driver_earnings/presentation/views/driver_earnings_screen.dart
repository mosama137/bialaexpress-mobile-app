import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
import '../../domain/entities/captain_stats_entity.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubit/driver_stats_cubit.dart';
import '../cubit/driver_stats_state.dart';

class DriverEarningsScreen extends StatelessWidget {
  const DriverEarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: AppRefreshIndicator(
          onRefresh: () =>
              context.read<DriverStatsCubit>().loadStats(refresh: true),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      'الاجمالي',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),

                  BlocBuilder<DriverStatsCubit, DriverStatsState>(
                    builder: (context, statsState) => switch (statsState) {
                      DriverStatsLoading() => const NetworkStateView(
                        kind: NetworkViewKind.loading,
                      ),
                      DriverStatsError(:final message) => NetworkStateView(
                        kind: NetworkViewKind.error,
                        message: message,
                        onRetry: () =>
                            context.read<DriverStatsCubit>().loadStats(),
                      ),
                      DriverStatsLoaded(:final stats, :final cachedAt) =>
                        Column(
                          children: [
                            if (cachedAt != null)
                              CachedDataBanner(
                                cachedAt: cachedAt,
                                onRetry: () => context
                                    .read<DriverStatsCubit>()
                                    .loadStats(),
                              ),
                            _buildStatsCards(stats),
                          ],
                        ),
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _periodOrder = ['today', 'yesterday', 'this_week'];

  Widget _buildStatsCards(List<CaptainStatsPeriod> stats) {
    final ordered = [...stats]
      ..sort(
        (a, b) => _periodOrder
            .indexOf(a.period)
            .compareTo(_periodOrder.indexOf(b.period)),
      );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        children: [
          for (final period in ordered) ...[
            _buildStatCard(period, isPrimary: period.period == 'today'),
            if (period != ordered.last) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(CaptainStatsPeriod period, {required bool isPrimary}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
      decoration: BoxDecoration(
        gradient: isPrimary
            ? const LinearGradient(
                colors: [AppColors.primaryDark, AppColors.primaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isPrimary ? null : AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: isPrimary
            ? null
            : Border.all(color: AppColors.inactive, width: 1),
        boxShadow: isPrimary
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isPrimary
                      ? AppColors.white.withValues(alpha: 0.08)
                      : AppColors.primaryFaintTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.monetization_on_rounded,
                  color: isPrimary ? AppColors.white : AppColors.primaryDark,
                  size: 26,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      period.label,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isPrimary
                            ? AppColors.white
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${period.totalOrders} طلب',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: isPrimary
                            ? AppColors.white
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${period.totalDeliveryCost.toStringAsFixed(0)} ج.م',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isPrimary ? 24 : 20,
              fontWeight: FontWeight.bold,
              color: isPrimary ? AppColors.white : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
