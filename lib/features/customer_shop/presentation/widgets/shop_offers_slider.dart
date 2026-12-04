import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../cubit/shop_state.dart';

class ShopOffersSlider extends StatefulWidget {
  final List<CatalogProduct> offers;
  final String category;
  final List<ShopItem> liveExisting;
  final bool isStoreOpen;
  final double Function(CatalogProduct product, List<ShopItem> items)
  getQuantity;
  final void Function(CatalogProduct product) onAdd;
  final void Function(CatalogProduct product) onIncrement;
  final void Function(CatalogProduct product) onDecrement;

  const ShopOffersSlider({
    super.key,
    required this.offers,
    required this.category,
    required this.liveExisting,
    this.isStoreOpen = true,
    required this.getQuantity,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  State<ShopOffersSlider> createState() => _ShopOffersSliderState();
}

class _ShopOffersSliderState extends State<ShopOffersSlider> {
  final ScrollController _scrollController = ScrollController();
  Timer? _timer;
  Timer? _resumeTimer;
  bool _isUserInteracting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant ShopOffersSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offers.length != widget.offers.length) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (!TickerMode.valuesOf(context).enabled || widget.offers.length < 2) {
      return;
    }
    _timer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!_scrollController.hasClients || _isUserInteracting || !mounted) {
        return;
      }
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

      const cardStep = 185.0 + 12.0;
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

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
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
            itemCount: widget.offers.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final product = widget.offers[index];
              final qty = widget.getQuantity(product, widget.liveExisting);
              return OfferProductCard(
                product: product,
                category: widget.category,
                quantity: qty,
                isStoreOpen: widget.isStoreOpen,
                onAdd: () => widget.onAdd(product),
                onIncrement: () => widget.onIncrement(product),
                onDecrement: () => widget.onDecrement(product),
              );
            },
          ),
        ),
      ),
    );
  }
}

class OfferProductCard extends StatelessWidget {
  final CatalogProduct product;
  final String category;
  final double quantity;
  final bool isStoreOpen;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const OfferProductCard({
    super.key,
    required this.product,
    required this.category,
    required this.quantity,
    this.isStoreOpen = true,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    category: category,
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 16,
                  ),
                ),
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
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
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 38,
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${formatPriceValue(product.offerPrice)} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          if (origPriceStr != null &&
                              origPriceStr.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${formatPriceValue(origPriceStr)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                decoration: TextDecoration.lineThrough,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  if (quantity <= 0)
                    SizedBox(
                      height: 30,
                      child: ElevatedButton(
                        onPressed: isStoreOpen
                            ? onAdd
                            : () => AppSnackbar.error(
                                context,
                                'المتجر مغلق حالياً ولا يمكن إضافة منتجات',
                              ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isStoreOpen
                              ? AppColors.primaryDark
                              : AppColors.border,
                          foregroundColor: isStoreOpen
                              ? AppColors.white
                              : AppColors.textSecondary,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 0,
                        ),
                        child: Icon(
                          isStoreOpen
                              ? Icons.add_shopping_cart_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppColors.primaryFaintTint,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.primaryMuted),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.remove,
                              size: 15,
                              color: AppColors.primaryDark,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            onPressed: onDecrement,
                          ),
                          Text(
                            formatQuantityValue(quantity),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add,
                              size: 15,
                              color: AppColors.primaryDark,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            onPressed: onIncrement,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
