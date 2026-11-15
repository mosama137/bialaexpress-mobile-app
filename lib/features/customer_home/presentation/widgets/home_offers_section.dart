import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';

/// Represents a featured offer product card on the home screen.
class HomeOfferItem {
  final String id;
  final String title;
  final String categoryTitle;
  final String imageAsset;
  final int price;
  final int? oldPrice;
  final String discountTag;

  const HomeOfferItem({
    required this.id,
    required this.title,
    required this.categoryTitle,
    required this.imageAsset,
    required this.price,
    this.oldPrice,
    required this.discountTag,
  });
}

/// Sample products with realistic prices and discounts across categories for testing.
const List<HomeOfferItem> _kTestOffers = [
  HomeOfferItem(
    id: 'offer-1',
    title: 'شوكولاتة نوتيلا 350 جم',
    categoryTitle: 'سوبرماركت',
    imageAsset: 'assets/images/grocery.webp',
    price: 85,
    oldPrice: 105,
    discountTag: 'خصم 20%',
  ),
  HomeOfferItem(
    id: 'offer-2',
    title: 'حليب جهينة 1 لتر',
    categoryTitle: 'ألبان ومنتجاتها',
    imageAsset: 'assets/images/dairy.webp',
    price: 38,
    oldPrice: 45,
    discountTag: 'خصم 15%',
  ),
  HomeOfferItem(
    id: 'offer-3',
    title: 'فينو طازج كيس 10 قطع',
    categoryTitle: 'مخبوزات',
    imageAsset: 'assets/images/bakery.webp',
    price: 15,
    oldPrice: 20,
    discountTag: 'خصم 25%',
  ),
  HomeOfferItem(
    id: 'offer-4',
    title: 'تفاح سكري أحمر 1 كجم',
    categoryTitle: 'خضار وفاكهة',
    imageAsset: 'assets/images/vegetables.webp',
    price: 55,
    oldPrice: 70,
    discountTag: 'خصم 21%',
  ),
  HomeOfferItem(
    id: 'offer-5',
    title: 'مكسرات مشكلة محمصة 250 جم',
    categoryTitle: 'تسالي ومشروبات',
    imageAsset: 'assets/images/nuts.webp',
    price: 75,
    oldPrice: 95,
    discountTag: 'خصم 20%',
  ),
  HomeOfferItem(
    id: 'offer-6',
    title: 'بنادول إكسترا أحمر شريط',
    categoryTitle: 'صيدلية',
    imageAsset: 'assets/images/pharmacy.webp',
    price: 28,
    oldPrice: 35,
    discountTag: 'خصم 20%',
  ),
  HomeOfferItem(
    id: 'offer-7',
    title: 'شامبو لوريال إلفيف 400 مل',
    categoryTitle: 'عناية شخصية',
    imageAsset: 'assets/images/care.webp',
    price: 95,
    oldPrice: 125,
    discountTag: 'خصم 24%',
  ),
  HomeOfferItem(
    id: 'offer-8',
    title: 'وجبة برجر دبل كومبو',
    categoryTitle: 'مطاعم',
    imageAsset: 'assets/images/restaurant.webp',
    price: 110,
    oldPrice: 140,
    discountTag: 'خصم 21%',
  ),
];

class HomeOffersSection extends StatefulWidget {
  const HomeOffersSection({super.key});

  @override
  State<HomeOffersSection> createState() => _HomeOffersSectionState();
}

class _HomeOffersSectionState extends State<HomeOffersSection> {
  late final List<HomeOfferItem> _offers;

  @override
  void initState() {
    super.initState();
    // Shuffled once per session for dynamic testing experience
    _offers = List<HomeOfferItem>.from(_kTestOffers)..shuffle();
  }

  @override
  Widget build(BuildContext context) {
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
          height: 202,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: _offers.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => _buildOfferCard(context, _offers[index]),
          ),
        ),
      ],
    );
  }

  Widget _buildOfferCard(BuildContext context, HomeOfferItem item) {
    return Container(
      width: 142,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: () => context.push('/customer/shop/items', extra: item.categoryTitle),
          borderRadius: BorderRadius.circular(16),
          splashColor: AppColors.primaryGlow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Image container with discount badge overlay
              Container(
                height: 94,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Image.asset(
                          item.imageAsset,
                          fit: BoxFit.contain,
                          cacheWidth: 256,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.error.withValues(alpha: 0.25),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          item.discountTag,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Product Info & Price
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.categoryTitle,
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${item.price} ج.م',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              if (item.oldPrice != null)
                                Text(
                                  '${item.oldPrice} ج.م',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    decoration: TextDecoration.lineThrough,
                                    color: AppColors.secondary,
                                  ),
                                ),
                            ],
                          ),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: AppColors.primaryLightTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.add_rounded,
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
