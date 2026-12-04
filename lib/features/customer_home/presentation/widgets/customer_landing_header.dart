import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/ad.dart';
import '../cubit/ads_cubit.dart';

/// Keeps the heading and ads aligned across both entry tabs.
class CustomerLandingHeader extends StatelessWidget {
  const CustomerLandingHeader({super.key, this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final hasTitle = title != null && title!.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasTitle) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              title!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ] else ...[
          const SizedBox(height: 4),
        ],
        BlocBuilder<AdsCubit, List<Ad>>(
          builder: (context, ads) =>
              ads.isEmpty ? const SizedBox.shrink() : _AdsCarousel(ads: ads),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _AdsCarousel extends StatefulWidget {
  const _AdsCarousel({required this.ads});

  final List<Ad> ads;

  @override
  State<_AdsCarousel> createState() => _AdsCarouselState();
}

class _AdsCarouselState extends State<_AdsCarousel> {
  final _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateTimer();
  }

  @override
  void didUpdateWidget(covariant _AdsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateTimer();
  }

  void _updateTimer() {
    _timer?.cancel();
    // Indexed-stack tabs remain mounted; do not animate an offstage carousel.
    if (!TickerMode.valuesOf(context).enabled || widget.ads.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_controller.hasClients &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        _controller.nextPage(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = widget.ads;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: PageView.builder(
                controller: _controller,
                onPageChanged: (index) => setState(() => _page = index),
                itemBuilder: (context, index) {
                  final memWidth = (MediaQuery.sizeOf(context).width *
                          MediaQuery.devicePixelRatioOf(context))
                      .round()
                      .clamp(320, 1280);
                  return CachedNetworkImage(
                    imageUrl:
                        ads[((index % ads.length) + ads.length) % ads.length]
                            .imgUrl,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                    memCacheWidth: memWidth,
                    errorWidget: (context, url, error) =>
                        const SizedBox.shrink(),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          runSpacing: 8,
          children: List.generate(ads.length, (index) {
            final active = index == _page % ads.length;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: active ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: active ? AppColors.primary : AppColors.inactive,
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
      ],
    );
  }
}
