import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/domain/repositories/products_repository.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../../customer_shop/presentation/shop_categories.dart';
import '../../../customer_shop/presentation/views/shop_item_entry_screen.dart';

class HomeOffersSection extends StatefulWidget {
  const HomeOffersSection({super.key});

  @override
  State<HomeOffersSection> createState() => HomeOffersSectionState();
}

class HomeOffersSectionState extends State<HomeOffersSection> {
  List<CatalogProduct> _offers = [];
  bool _isLoading = true;

  final ScrollController _scrollController = ScrollController();
  Timer? _timer;
  Timer? _resumeTimer;
  bool _isUserInteracting = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (!getIt.isRegistered<ProductsRepository>()) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }
    try {
      final result = await getIt<ProductsRepository>().getOffers();
      if (!mounted) return;
      switch (result) {
        case Success(data: final offers):
          setState(() {
            _offers = offers;
            _isLoading = false;
          });
          _updateTimer();
        case Failure():
          setState(() {
            _isLoading = false;
          });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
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
      if (!_scrollController.hasClients || _isUserInteracting || !mounted) return;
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
    _timer?.cancel();
    _resumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatPrice(String? p) {
    if (p == null || p.isEmpty) return '';
    final val = double.tryParse(p);
    if (val == null) return p;
    return val == val.roundToDouble()
        ? val.toInt().toString()
        : val.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _offers.isEmpty) {
      return const SizedBox.shrink();
    }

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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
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
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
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
              itemBuilder: (context, index) => _buildOfferCard(context, _offers[index]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOfferCard(BuildContext context, CatalogProduct product) {
    final meta = shopCategoryMetaFor(product.category);
    final categoryTitle = meta?.title ?? product.category;

    final origPriceStr = product.compareAtPrice ?? product.price;
    final origPrice = double.tryParse(origPriceStr ?? '');
    final offerPrice = double.tryParse(product.offerPrice ?? '');

    final int? discountPercent =
        (origPrice != null && offerPrice != null && origPrice > offerPrice)
            ? ((origPrice - offerPrice) / origPrice * 100).round()
            : null;

    final discountTag = discountPercent != null && discountPercent > 0
        ? 'خصم $discountPercent%'
        : 'عرض خاص';

    return Container(
      width: 185,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: () {
            context.push(
              '/customer/shop/items',
              extra: ShopItemEntryArgs(
                category: categoryTitle,
                existingPlaceName: product.storeName,
              ),
            );
          },
          borderRadius: BorderRadius.circular(16),
          splashColor: AppColors.primaryGlow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Image container with discount badge overlay
              Container(
                height: 135,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ProductThumbnail(
                        imageUrl: product.imgUrl,
                        category: product.category,
                        width: double.infinity,
                        height: double.infinity,
                        borderRadius: 16,
                      ),
                    ),
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.error.withValues(alpha: 0.25),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          discountTag,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: AppColors.border),
              // Product Info & Price
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.storeName != null && product.storeName!.isNotEmpty
                                ? product.storeName!
                                : categoryTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          SizedBox(
                            height: 38,
                            child: Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_formatPrice(product.offerPrice)} ج.م',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                                if (origPriceStr != null && origPriceStr.isNotEmpty)
                                  Text(
                                    '${_formatPrice(origPriceStr)} ج.م',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      decoration: TextDecoration.lineThrough,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: AppColors.primaryLightTint,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
