import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../customer_products/data/models/catalog_product_model.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/domain/repositories/products_repository.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import 'home_offer_card.dart';
import 'offer_cart_actions.dart';

class HomeOffersSection extends StatefulWidget {
  const HomeOffersSection({super.key});

  @override
  State<HomeOffersSection> createState() => HomeOffersSectionState();
}

class HomeOffersSectionState extends State<HomeOffersSection> {
  List<CatalogProduct> _offers = [];
  bool _isLoading = true;

  bool get hasOffers => _offers.isNotEmpty;

  final ScrollController _scrollController = ScrollController();
  final RetryScheduler _retryScheduler = RetryScheduler(maxAttempts: 3);
  Timer? _timer;
  Timer? _resumeTimer;
  bool _isUserInteracting = false;

  @override
  void initState() {
    super.initState();
    _hydrateFromCache();
    if (!getIt.isRegistered<ProductsRepository>()) {
      _isLoading = false;
      return;
    }
    reload();
  }

  void _hydrateFromCache() {
    if (!getIt.isRegistered<StorageService>()) return;
    final raw = getIt<StorageService>().getHomeOffersJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final now = DateTime.now();
      final cached = decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => CatalogProductModel.fromJson(e).toEntity())
          .where(
            (p) =>
                p.hasOffer &&
                (p.offerExpiresAt == null || p.offerExpiresAt!.isAfter(now)),
          )
          .toList();
      if (cached.isNotEmpty) {
        _offers = cached..shuffle();
        _isLoading = false;
      }
    } catch (_) {
      // Ignore corrupt cache; network reload will overwrite it.
    }
  }

  Future<void> _persistCache(List<CatalogProduct> offers) async {
    if (!getIt.isRegistered<StorageService>()) return;
    final storage = getIt<StorageService>();
    if (offers.isEmpty) {
      await storage.clearHomeOffersCache();
      return;
    }
    try {
      final payload = offers
          .map(
            (p) => {
              'id': p.id,
              'category': p.category,
              'subcategoryId': p.subcategoryId,
              'subcategoryName': p.subcategoryName,
              'storeId': p.storeId,
              'storeName': p.storeName,
              'name': p.name,
              'imgUrl': p.imgUrl,
              'price': p.price,
              'compareAtPrice': p.compareAtPrice,
              'offerPrice': p.offerPrice,
              'offerExpiresAt': p.offerExpiresAt?.toIso8601String(),
              'isOfferActive': p.isOfferActive,
            },
          )
          .toList();
      await storage.saveHomeOffersJson(jsonEncode(payload));
    } catch (_) {
      // Non-critical cache write failure.
    }
  }

  Future<void> reload({bool isRetry = false}) async {
    if (!isRetry) {
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }
    if (!getIt.isRegistered<ProductsRepository>()) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }
    if (_offers.isEmpty && !_isLoading && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final result = await getIt<ProductsRepository>().getOffers();
      if (!mounted) return;
      switch (result) {
        case Success(data: final offers):
          _retryScheduler.reset();
          unawaited(_persistCache(offers));
          setState(() {
            _offers = List<CatalogProduct>.from(offers)..shuffle();
            _isLoading = false;
          });
          _updateTimer();
        case Failure():
          setState(() {
            _isLoading = false;
          });
          _retryScheduler.schedule(() {
            if (mounted) reload(isRetry: true);
          });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        _retryScheduler.schedule(() {
          if (mounted) reload(isRetry: true);
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateTimer();
  }

  void _updateTimer() {
    _timer?.cancel();
    if (!TickerMode.valuesOf(context).enabled || _offers.length < 2) return;
    _timer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!_scrollController.hasClients || _isUserInteracting || !mounted) {
        return;
      }
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

      const cardStep = 185.0 + 14.0;
      final maxScroll = _scrollController.position.maxScrollExtent;
      final currentOffset = _scrollController.offset;

      final nextOffset = currentOffset + cardStep;
      if (nextOffset >= maxScroll + 10.0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeInOut,
        );
      } else {
        _scrollController.animateTo(
          nextOffset,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _retryScheduler.dispose();
    _timer?.cancel();
    _resumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _pauseAutoScrollTemporarily() {
    _isUserInteracting = true;
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        _isUserInteracting = false;
      }
    });
  }

  void _openAllOffers(BuildContext context) {
    context.push('/customer/offers', extra: List<CatalogProduct>.from(_offers));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _offers.isEmpty) {
      return const _HomeOffersSkeleton();
    }
    if (_offers.isEmpty) {
      return const SizedBox.shrink();
    }

    if (!getIt.isRegistered<ShopCubit>()) {
      return _buildContent(context, const []);
    }

    return BlocBuilder<ShopCubit, ShopState>(
      bloc: getIt<ShopCubit>(),
      builder: (context, state) => _buildContent(context, state.cart),
    );
  }

  Widget _buildContent(BuildContext context, List<ShopPlace> cart) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'عروض عشانك',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primaryFaintTint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primaryLightTint),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    size: 14,
                    color: AppColors.error,
                  ),
                  SizedBox(width: 2),
                  Text(
                    'عروض حصرية',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            Material(
              color: AppColors.transparent,
              child: InkWell(
                key: const Key('home_offers_show_more_button'),
                onTap: () => _openAllOffers(context),
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'عرض المزيد',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 12,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RepaintBoundary(
          child: SizedBox(
            height: 265,
            child: NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle) {
                  _isUserInteracting = true;
                  _resumeTimer?.cancel();
                } else {
                  _resumeTimer?.cancel();
                  _resumeTimer = Timer(const Duration(seconds: 4), () {
                    if (mounted) {
                      _isUserInteracting = false;
                    }
                  });
                }
                return false;
              },
              child: ListView.separated(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: _offers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final product = _offers[index];
                  final qty = OfferCartActions.quantityInCart(cart, product);
                  final isOpen = OfferCartActions.isStoreOpen(product);
                  return HomeOfferCard(
                    width: 185,
                    product: product,
                    quantity: qty,
                    isStoreOpen: isOpen,
                    onAdd: () {
                      _pauseAutoScrollTemporarily();
                      OfferCartActions.addToCart(context, product);
                    },
                    onIncrement: () {
                      _pauseAutoScrollTemporarily();
                      OfferCartActions.increment(context, product);
                    },
                    onDecrement: () {
                      _pauseAutoScrollTemporarily();
                      OfferCartActions.decrement(context, product);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeOffersSkeleton extends StatelessWidget {
  const _HomeOffersSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      key: const Key('home_offers_skeleton'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              ShimmerBox(width: 112, height: 22, borderRadius: 8),
              SizedBox(width: 8),
              ShimmerBox(width: 72, height: 20, borderRadius: 12),
              Spacer(),
              ShimmerBox(width: 68, height: 18, borderRadius: 8),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 265,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, _) => Container(
                width: 185,
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ShimmerBox(
                      width: double.infinity,
                      height: 132,
                      borderRadius: 0,
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const ShimmerBox(
                            width: 135,
                            height: 14,
                            borderRadius: 6,
                          ),
                          const SizedBox(height: 8),
                          const ShimmerBox(
                            width: 85,
                            height: 12,
                            borderRadius: 6,
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              ShimmerBox(
                                width: 64,
                                height: 18,
                                borderRadius: 6,
                              ),
                              ShimmerBox(
                                width: 34,
                                height: 34,
                                borderRadius: 10,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
