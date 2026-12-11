import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_products_cubit.dart';
import '../widgets/store_offer_sheet.dart';
import '../widgets/store_product_card.dart';

enum _OfferSortFilter { all, highestDiscount, expiringSoon }

class StoreOffersScreen extends StatefulWidget {
  const StoreOffersScreen({super.key});

  @override
  State<StoreOffersScreen> createState() => _StoreOffersScreenState();
}

class _StoreOffersScreenState extends State<StoreOffersScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  _OfferSortFilter _filter = _OfferSortFilter.all;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      if (_searchQuery.isNotEmpty) {
        setState(() => _searchQuery = '');
      }
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted && _searchQuery != value) {
        setState(() => _searchQuery = value);
      }
    });
  }

  List<StoreProductModel> _applyFilter(List<StoreProductModel> activeOffers) {
    final q = _searchQuery.trim().toLowerCase();
    var list = activeOffers.where((p) {
      if (_filter == _OfferSortFilter.expiringSoon && !p.isOfferExpiringSoon) {
        return false;
      }
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    if (_filter == _OfferSortFilter.highestDiscount) {
      list.sort(
        (a, b) => (b.discountPercent ?? 0).compareTo(a.discountPercent ?? 0),
      );
    }
    return list;
  }

  Future<void> _openAddOfferPicker(List<StoreProductModel> allProducts) async {
    final pricedProducts = allProducts.where((p) => p.hasValidPrice).toList();
    if (pricedProducts.isEmpty) {
      AppSnackbar.error(
        context,
        'أضف منتجات بأسعار أولاً من تبويب المنتجات لتتمكن من إنشاء عروض',
      );
      return;
    }

    // Prioritize products without an active offer first so picking is effortless.
    pricedProducts.sort((a, b) {
      if (a.hasActiveOffer == b.hasActiveOffer) {
        return a.name.compareTo(b.name);
      }
      return a.hasActiveOffer ? 1 : -1;
    });

    final selected = await showModalBottomSheet<StoreProductModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PickProductForOfferSheet(products: pricedProducts),
    );

    if (selected != null && mounted) {
      await showStoreOfferSheet(context, product: selected);
    }
  }

  Future<void> _confirmDeleteOffer(StoreProductModel product) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'إلغاء العرض',
      message: 'هل تريد إلغاء العرض الحالي على "${product.name}"؟',
      primaryLabel: 'إلغاء العرض',
      secondaryLabel: 'تراجع',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    final err = await context
        .read<StoreProductsCubit>()
        .deleteOffer(product.id);
    if (!mounted) return;
    if (err != null) {
      AppSnackbar.error(context, err);
    } else {
      AppSnackbar.success(context, 'تم إلغاء العرض بنجاح');
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StoreProductsCubit, StoreProductsState>(
      builder: (context, state) {
        final activeOffers =
            state.products.where((p) => p.hasActiveOffer).toList();
        final expiringSoonCount =
            activeOffers.where((p) => p.isOfferExpiringSoon).length;
        final pctValues = activeOffers
            .map((p) => p.discountPercent)
            .whereType<int>()
            .toList();
        final avgDiscount = pctValues.isEmpty
            ? 0
            : (pctValues.reduce((a, b) => a + b) / pctValues.length).round();

        final visibleOffers = _applyFilter(activeOffers);

        return Scaffold(
          backgroundColor: AppColors.surface,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'store_add_offer_fab',
            onPressed: () => _openAddOfferPicker(state.products),
            backgroundColor: AppColors.primaryDark,
            foregroundColor: AppColors.white,
            elevation: 3,
            icon: const Icon(Icons.local_offer_rounded),
            label: const Text(
              'إضافة عرض',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: Column(
            children: [
              // Header + Summary stats + Search + Filters
              Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  border: const Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.black.withValues(alpha: 0.025),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'عروض المتجر',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                'تظهر العروض للعملاء في قسم العروض بالرئيسية',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11.5,
                                  color: AppColors.olive,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    if (activeOffers.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _OfferStatTile(
                              label: 'عروض نشطة',
                              value: '${activeOffers.length}',
                              icon: Icons.local_offer_rounded,
                              tint: AppColors.primaryFaintTint,
                              accent: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _OfferStatTile(
                              label: 'متوسط الخصم',
                              value: avgDiscount > 0 ? '$avgDiscount%' : '—',
                              icon: Icons.percent_rounded,
                              tint: AppColors.error.withValues(alpha: 0.08),
                              accent: AppColors.errorDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _OfferStatTile(
                              label: 'تنتهي قريباً',
                              value: '$expiringSoonCount',
                              icon: Icons.timer_outlined,
                              tint: AppColors.busy.withValues(alpha: 0.09),
                              accent: AppColors.busy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Search box
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _searchController,
                        builder: (context, value, _) => TextField(
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'ابحث في العروض النشطة...',
                            hintStyle: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                              color: AppColors.olive,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: AppColors.primaryDark,
                              size: 20,
                            ),
                            suffixIcon: value.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppColors.olive,
                                    ),
                                    onPressed: () {
                                      _searchDebounce?.cancel();
                                      _searchController.clear();
                                      if (_searchQuery.isNotEmpty) {
                                        setState(() => _searchQuery = '');
                                      }
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: AppColors.shopSurface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.primaryLightTint,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.primaryLightTint,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.primaryDark,
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _OfferFilterChip(
                              label: 'الكل (${activeOffers.length})',
                              selected: _filter == _OfferSortFilter.all,
                              onTap: () =>
                                  setState(() => _filter = _OfferSortFilter.all),
                            ),
                            const SizedBox(width: 8),
                            _OfferFilterChip(
                              label: 'أعلى خصم',
                              selected:
                                  _filter == _OfferSortFilter.highestDiscount,
                              accentColor: AppColors.errorDark,
                              onTap: () => setState(
                                () => _filter = _OfferSortFilter.highestDiscount,
                              ),
                            ),
                            if (expiringSoonCount > 0) ...[
                              const SizedBox(width: 8),
                              _OfferFilterChip(
                                label: 'تنتهي قريباً ($expiringSoonCount)',
                                selected:
                                    _filter == _OfferSortFilter.expiringSoon,
                                accentColor: AppColors.busy,
                                onTap: () => setState(
                                  () => _filter = _OfferSortFilter.expiringSoon,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Expanded(
                child: state.loading && state.products.isEmpty
                    ? const ListSkeleton(
                        itemCount: 4,
                        itemHeight: 148,
                        padding: EdgeInsets.all(16),
                        spacing: 12,
                        borderRadius: 18,
                      )
                    : activeOffers.isEmpty
                    ? _buildEmptyOffersState(context, state.products)
                    : visibleOffers.isEmpty
                    ? AppRefreshIndicator(
                        onRefresh: () =>
                            context.read<StoreProductsCubit>().load(),
                        padding: const EdgeInsets.all(32),
                        slivers: [
                          SliverToBoxAdapter(
                            child: Column(
                              children: [
                                const SizedBox(height: 44),
                                Icon(
                                  Icons.search_off_rounded,
                                  size: 48,
                                  color: AppColors.olive.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'لا توجد عروض مطابقة للبحث',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : AppRefreshIndicator(
                        onRefresh: () =>
                            context.read<StoreProductsCubit>().load(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
                        slivers: [
                          SliverList.separated(
                            itemCount: visibleOffers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final product = visibleOffers[index];
                              return _StoreOfferCard(
                                product: product,
                                onEditOffer: () => showStoreOfferSheet(
                                  context,
                                  product: product,
                                ),
                                onRemoveOffer: () =>
                                    _confirmDeleteOffer(product),
                              );
                            },
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyOffersState(
    BuildContext context,
    List<StoreProductModel> allProducts,
  ) {
    return AppRefreshIndicator(
      onRefresh: () => context.read<StoreProductsCubit>().load(),
      padding: const EdgeInsets.all(28),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              const SizedBox(height: 36),
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.local_offer_outlined,
                  size: 42,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'لا توجد عروض نشطة حالياً',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'أنشئ عروضاً مميزة على منتجاتك لزيادة المبيعات والظهور في قسم العروض أمام العملاء.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: AppColors.olive,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _openAddOfferPicker(allProducts),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'أضف أول عرض لمتجرك',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OfferStatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color tint;
  final Color accent;

  const _OfferStatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _OfferFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;

  const _OfferFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor = AppColors.primaryDark,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accentColor : AppColors.shopSurface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accentColor : AppColors.primaryLightTint,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected ? AppColors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreOfferCard extends StatelessWidget {
  final StoreProductModel product;
  final VoidCallback onEditOffer;
  final VoidCallback onRemoveOffer;

  const _StoreOfferCard({
    required this.product,
    required this.onEditOffer,
    required this.onRemoveOffer,
  });

  @override
  Widget build(BuildContext context) {
    final discountPct = product.discountPercent;
    final savings = product.savingsAmount;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: product.isOfferExpiringSoon
              ? AppColors.busy.withValues(alpha: 0.45)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: ProductThumbnail(
                            imageUrl: product.imgUrl,
                            category: product.category,
                            size: 84,
                            borderRadius: 11,
                            fit: BoxFit.cover,
                            enableFullScreenOnTap: true,
                            fullScreenTitle: product.name,
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 4,
                        start: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            discountPct != null ? 'خصم $discountPct%' : 'عرض',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (!product.isActive)
                            Container(
                              margin: const EdgeInsetsDirectional.only(start: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'منتج موقوف',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.errorDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Prices
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${formatPriceValue(product.offerPrice)} ج.م',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.errorDark,
                            ),
                          ),
                          if (product.price != null)
                            Text(
                              '${formatPriceValue(product.price)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                decoration: TextDecoration.lineThrough,
                                color: AppColors.olive,
                              ),
                            ),
                          if (savings != null && savings > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryFaintTint,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                'توفير ${formatPriceValue(savings.toStringAsFixed(2))} ج.م',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: product.isOfferExpiringSoon
                                ? AppColors.busy
                                : AppColors.olive,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            product.offerExpiresAt == null
                                ? 'عرض مفتوح المدة'
                                : formatOfferExpiryShort(
                                    product.offerExpiresAt!,
                                  ),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: product.isOfferExpiringSoon
                                  ? AppColors.busy
                                  : AppColors.olive,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: AppColors.border),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onEditOffer,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryFaintTint,
                      foregroundColor: AppColors.primaryDark,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text(
                      'تعديل العرض',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRemoveOffer,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.errorDark,
                      side: const BorderSide(color: AppColors.errorBorder),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.money_off_csred_outlined, size: 16),
                    label: const Text(
                      'إلغاء العرض',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PickProductForOfferSheet extends StatefulWidget {
  final List<StoreProductModel> products;

  const _PickProductForOfferSheet({required this.products});

  @override
  State<_PickProductForOfferSheet> createState() =>
      _PickProductForOfferSheetState();
}

class _PickProductForOfferSheetState extends State<_PickProductForOfferSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matches = q.isEmpty
        ? widget.products
        : widget.products
              .where((p) => p.name.toLowerCase().contains(q))
              .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.inactive,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'اختر منتجاً لإضافة عرض',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'المنتجات المسعّرة فقط متاحة للعروض',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: AppColors.olive,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.olive,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المنتج...',
                    hintStyle: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      color: AppColors.olive,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.primaryDark,
                      size: 20,
                    ),
                    filled: true,
                    fillColor: AppColors.shopSurface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppColors.primaryLightTint,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppColors.primaryLightTint,
                      ),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: AppColors.border),
              Expanded(
                child: matches.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد منتجات مطابقة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: AppColors.olive,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(14),
                        itemCount: matches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final p = matches[index];
                          return Material(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => Navigator.of(context).pop(p),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    ProductThumbnail(
                                      imageUrl: p.imgUrl,
                                      category: p.category,
                                      size: 48,
                                      borderRadius: 10,
                                      fit: BoxFit.cover,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${formatPriceValue(p.price)} ج.م',
                                            style: const TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (p.hasActiveOffer)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.error.withValues(
                                            alpha: 0.1,
                                          ),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          'عرض حالي ${formatPriceValue(p.offerPrice)} ج.م',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.errorDark,
                                          ),
                                        ),
                                      )
                                    else
                                      const Icon(
                                        Icons.chevron_left_rounded,
                                        color: AppColors.olive,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
