import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/app_tour_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../customer_products/data/models/catalog_product_model.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/domain/repositories/products_repository.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import '../../../customer_shop/presentation/shop_categories.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../widgets/home_offer_card.dart';
import '../widgets/offer_cart_actions.dart';

enum OfferSortOrder {
  featured('الافتراضي', Icons.auto_awesome_rounded),
  priceLowToHigh('الأقل سعراً', Icons.arrow_upward_rounded),
  priceHighToLow('الأعلى سعراً', Icons.arrow_downward_rounded),
  highestDiscount('أعلى خصم', Icons.local_offer_outlined);

  const OfferSortOrder(this.label, this.icon);
  final String label;
  final IconData icon;
}

class AllOffersScreen extends StatefulWidget {
  const AllOffersScreen({super.key, this.initialOffers});

  final List<CatalogProduct>? initialOffers;

  @override
  State<AllOffersScreen> createState() => _AllOffersScreenState();
}

class _AllOffersScreenState extends State<AllOffersScreen> with AppTourMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final RetryScheduler _retryScheduler = RetryScheduler(maxAttempts: 3);
  final _searchKey = GlobalKey();
  final _categoriesKey = GlobalKey();
  final _sortDropdownKey = GlobalKey();
  final _firstOfferCardKey = GlobalKey();
  Timer? _searchDebounce;
  Future<void>? _loadFuture;

  late List<CatalogProduct> _offers = widget.initialOffers != null
      ? List<CatalogProduct>.from(widget.initialOffers!)
      : [];
  late bool _isLoading =
      widget.initialOffers == null || widget.initialOffers!.isEmpty;
  String? _errorMessage;
  String _searchQuery = '';
  String? _selectedCategory;
  OfferSortOrder _sortOrder = OfferSortOrder.featured;

  @override
  void initState() {
    super.initState();
    if (getIt.isRegistered<ShopStoresCubit>()) {
      getIt<ShopStoresCubit>().load();
    }
    if (_offers.isEmpty) {
      _hydrateFromCache();
      _loadFuture = _loadOffers();
    }
    if (getIt.isRegistered<AppTourService>()) {
      startTourOnce(
        tourId: 'all_offers_screen_tour',
        prepare: () async {
          if (_loadFuture != null) {
            await _loadFuture!.timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            );
          }
          if (!mounted) return;
          if (_scrollController.hasClients && _scrollController.offset != 0) {
            _scrollController.jumpTo(
              _scrollController.position.minScrollExtent,
            );
          }
          await WidgetsBinding.instance.endOfFrame;
        },
        steps: () => [
          AppTourStep(
            targetKey: _searchKey,
            title: 'ابحث في العروض',
            description:
                'ابحث باسم المنتج أو المتجر أو القسم للوصول بسرعة للعرض اللي بتدور عليه.',
          ),
          AppTourStep(
            targetKey: _categoriesKey,
            title: 'فلترة حسب القسم',
            description: 'اختر القسم لتصفية العروض المعروضة حسب احتياجك.',
          ),
          AppTourStep(
            targetKey: _sortDropdownKey,
            title: 'رتّب العروض بسهولة',
            description:
                'رتّب العروض حسب الأقل سعراً أو الأعلى سعراً أو أعلى نسبة خصم.',
          ),
          AppTourStep(
            targetKey: _firstOfferCardKey,
            title: 'أضف للسلة مباشرة',
            description:
                'اضغط "أضف" لإضافة العرض لسلة التسوق فوراً أو عدّل الكمية بالـ + و −.',
          ),
        ],
      );
    }
  }

  @override
  void dispose() {
    _retryScheduler.dispose();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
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
        _offers = cached;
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

  Future<void> _loadOffers({bool isRetry = false}) async {
    if (!isRetry) {
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }
    if (!getIt.isRegistered<ProductsRepository>()) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = null;
        });
      }
      return;
    }
    if (_offers.isEmpty && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final result = await getIt<ProductsRepository>().getOffers();
      if (!mounted) return;
      switch (result) {
        case Success(data: final offers):
          _retryScheduler.reset();
          unawaited(_persistCache(offers));
          setState(() {
            _offers = List<CatalogProduct>.from(offers);
            _isLoading = false;
            _errorMessage = null;
          });
        case Failure(message: final message):
          setState(() {
            _isLoading = false;
            if (_offers.isEmpty) _errorMessage = message;
          });
          _retryScheduler.schedule(() {
            if (mounted) _loadOffers(isRetry: true);
          });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_offers.isEmpty) _errorMessage = 'تعذر تحميل العروض حالياً';
        });
        _retryScheduler.schedule(() {
          if (mounted) _loadOffers(isRetry: true);
        });
      }
    }
  }

  List<String> get _availableCategories {
    final seen = <String>{};
    for (final offer in _offers) {
      final title = OfferCartActions.categoryTitleFor(offer);
      if (title.isNotEmpty) seen.add(title);
    }
    // Preserve kShopCategories display order where possible.
    final ordered = <String>[];
    for (final meta in kShopCategories) {
      if (seen.remove(meta.title)) {
        ordered.add(meta.title);
      }
    }
    ordered.addAll(seen);
    return ordered;
  }

  List<CatalogProduct> get _visibleOffers {
    Iterable<CatalogProduct> result = _offers;

    if (_selectedCategory != null) {
      result = result.where(
        (p) => OfferCartActions.categoryTitleFor(p) == _selectedCategory,
      );
    }

    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      result = result.where((p) {
        final name = p.name.toLowerCase();
        final store = (p.storeName ?? '').toLowerCase();
        final cat = OfferCartActions.categoryTitleFor(p).toLowerCase();
        return name.contains(q) || store.contains(q) || cat.contains(q);
      });
    }

    final list = result.toList();
    switch (_sortOrder) {
      case OfferSortOrder.featured:
        break;
      case OfferSortOrder.priceLowToHigh:
        list.sort((a, b) {
          final pa = OfferCartActions.numericEffectivePrice(a) ?? double.infinity;
          final pb = OfferCartActions.numericEffectivePrice(b) ?? double.infinity;
          return pa.compareTo(pb);
        });
      case OfferSortOrder.priceHighToLow:
        list.sort((a, b) {
          final pa = OfferCartActions.numericEffectivePrice(a) ?? -1.0;
          final pb = OfferCartActions.numericEffectivePrice(b) ?? -1.0;
          return pb.compareTo(pa);
        });
      case OfferSortOrder.highestDiscount:
        list.sort((a, b) {
          final da = OfferCartActions.discountPercent(a) ?? -1;
          final db = OfferCartActions.discountPercent(b) ?? -1;
          return db.compareTo(da);
        });
    }
    return list;
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.isEmpty) {
      if (_searchQuery.isNotEmpty) {
        setState(() => _searchQuery = '');
      }
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted && _searchQuery != trimmed) {
        setState(() => _searchQuery = trimmed);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount = (screenWidth / 180).floor().clamp(2, 4);
    final categories = _availableCategories;
    final visible = _visibleOffers;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: GradientScaffold(
        appBar: AppBar(
          backgroundColor: AppColors.white,
          surfaceTintColor: AppColors.transparent,
          elevation: 0,
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'عروض عشانك',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(width: 6),
              Icon(
                Icons.local_fire_department_rounded,
                size: 20,
                color: AppColors.error,
              ),
            ],
          ),
          actions: [
            if (getIt.isRegistered<ShopCubit>())
              BlocBuilder<ShopCubit, ShopState>(
                bloc: getIt<ShopCubit>(),
                builder: (context, state) {
                  final itemCount = state.cart.fold<int>(
                    0,
                    (sum, place) => sum + place.items.length,
                  );
                  return IconButton(
                    tooltip: 'سلة التسوق',
                    onPressed: () {
                      stopActiveTour();
                      context.push('/customer/shop/cart');
                    },
                    icon: Badge(
                      label: Text(itemCount > 99 ? '99+' : '$itemCount'),
                      isLabelVisible: itemCount > 0,
                      backgroundColor: AppColors.primary,
                      child: const Icon(
                        Icons.shopping_cart_outlined,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  );
                },
              ),
            if (getIt.isRegistered<AppTourService>())
              AppTourHelpButton(controller: tourController),
          ],
        ),
        body: AppRefreshIndicator(
          controller: _scrollController,
          onRefresh: _loadOffers,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Search Bar
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) => TextField(
                      key: _searchKey,
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                      decoration: modernInputDecoration(
                        'ابحث عن عرض أو اسم متجر...',
                        prefixIcon: Icons.search_rounded,
                        suffixIcon: value.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'مسح البحث',
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  _searchDebounce?.cancel();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                      ).copyWith(fillColor: AppColors.white),
                    ),
                  ),
                  if (categories.length > 1) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      key: _categoriesKey,
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final isAll = index == 0;
                          final label = isAll ? 'الكل' : categories[index - 1];
                          final selected = isAll
                              ? _selectedCategory == null
                              : _selectedCategory == label;
                          return _CategoryFilterPill(
                            label: label,
                            selected: selected,
                            onTap: () => setState(
                              () => _selectedCategory = isAll ? null : label,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  // Count + Elegant Sort Dropdown Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryFaintTint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${visible.length} عرض متاح',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      const Spacer(),
                      KeyedSubtree(
                        key: _sortDropdownKey,
                        child: _OffersSortDropdown(
                          value: _sortOrder,
                          onChanged: (next) =>
                              setState(() => _sortOrder = next),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
            if (_isLoading)
              const SliverToBoxAdapter(child: ListSkeleton())
            else if (_errorMessage != null)
              SliverToBoxAdapter(
                child: _OffersFeedbackCard(
                  icon: Icons.wifi_off_rounded,
                  title: _errorMessage!,
                  actionLabel: 'إعادة المحاولة',
                  onAction: _loadOffers,
                ),
              )
            else if (visible.isEmpty)
              SliverToBoxAdapter(
                child: _OffersFeedbackCard(
                  icon: Icons.search_off_rounded,
                  title: _searchQuery.isNotEmpty || _selectedCategory != null
                      ? 'لا توجد عروض مطابقة لخيارات البحث الحالية'
                      : 'لا توجد عروض متاحة حالياً',
                  actionLabel:
                      _searchQuery.isNotEmpty || _selectedCategory != null
                          ? 'عرض كل العروض'
                          : null,
                  onAction: _searchQuery.isNotEmpty || _selectedCategory != null
                      ? () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedCategory = null;
                          });
                        }
                      : null,
                ),
              )
            else
              _OffersGridSliver(
                offers: visible,
                crossAxisCount: crossAxisCount,
                firstCardKey: _firstOfferCardKey,
              ),
          ],
        ),
      ),
    );
  }
}

class _OffersGridSliver extends StatelessWidget {
  const _OffersGridSliver({
    required this.offers,
    required this.crossAxisCount,
    this.firstCardKey,
  });

  final List<CatalogProduct> offers;
  final int crossAxisCount;
  final GlobalKey? firstCardKey;

  @override
  Widget build(BuildContext context) {
    if (!getIt.isRegistered<ShopCubit>()) {
      return _buildGrid(context, const []);
    }
    return BlocBuilder<ShopCubit, ShopState>(
      bloc: getIt<ShopCubit>(),
      builder: (context, state) => _buildGrid(context, state.cart),
    );
  }

  Widget _buildGrid(BuildContext context, List<ShopPlace> cart) {
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 262,
      ),
      itemCount: offers.length,
      itemBuilder: (context, index) {
        final product = offers[index];
        final qty = OfferCartActions.quantityInCart(cart, product);
        final isOpen = OfferCartActions.isStoreOpen(product);
        return HomeOfferCard(
          key: index == 0 ? firstCardKey : null,
          product: product,
          quantity: qty,
          isStoreOpen: isOpen,
          imageHeight: 126,
          onAdd: () => OfferCartActions.addToCart(context, product),
          onIncrement: () => OfferCartActions.increment(context, product),
          onDecrement: () => OfferCartActions.decrement(context, product),
        );
      },
    );
  }
}

class _OffersSortDropdown extends StatelessWidget {
  const _OffersSortDropdown({
    required this.value,
    required this.onChanged,
  });

  final OfferSortOrder value;
  final ValueChanged<OfferSortOrder> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<OfferSortOrder>(
      key: const Key('offers_sort_dropdown'),
      initialValue: value,
      onSelected: onChanged,
      color: AppColors.white,
      elevation: 6,
      shadowColor: AppColors.primaryDeep.withValues(alpha: 0.14),
      offset: const Offset(0, 42),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      itemBuilder: (context) => [
        for (final order in OfferSortOrder.values)
          PopupMenuItem<OfferSortOrder>(
            value: order,
            child: Row(
              children: [
                Icon(
                  order.icon,
                  size: 18,
                  color: order == value
                      ? AppColors.primaryDark
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    order.label,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight:
                          order == value ? FontWeight.bold : FontWeight.w500,
                      color: order == value
                          ? AppColors.primaryDark
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                if (order == value)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: AppColors.primaryDark,
                  ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: value == OfferSortOrder.featured
                ? AppColors.primaryLightTint
                : AppColors.primaryDark,
            width: value == OfferSortOrder.featured ? 1 : 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDeep.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.swap_vert_rounded,
              size: 17,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 5),
            Text(
              'ترتيب: ${value.label}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppColors.primaryDark,
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryFilterPill extends StatelessWidget {
  const _CategoryFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryDark : AppColors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AppColors.primaryDark
                  : AppColors.primaryLightTint,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OffersFeedbackCard extends StatelessWidget {
  const _OffersFeedbackCard({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: AppColors.textSecondary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(140, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
