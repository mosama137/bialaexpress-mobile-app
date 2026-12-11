import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_products_cubit.dart';
import '../widgets/store_offer_sheet.dart';
import '../widgets/store_product_card.dart';
import '../widgets/store_product_form_sheet.dart';

enum _ProductStatusFilter { all, activeOffers, available, inactive }

class StoreProductsScreen extends StatefulWidget {
  const StoreProductsScreen({super.key});

  @override
  State<StoreProductsScreen> createState() => _StoreProductsScreenState();
}

class _StoreProductsScreenState extends State<StoreProductsScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  int? _selectedSubcategoryId;
  _ProductStatusFilter _statusFilter = _ProductStatusFilter.all;
  bool _isGridView = true;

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

  List<StoreProductModel> _filter(List<StoreProductModel> products) {
    final q = _searchQuery.trim().toLowerCase();
    return products.where((p) {
      switch (_statusFilter) {
        case _ProductStatusFilter.all:
          break;
        case _ProductStatusFilter.activeOffers:
          if (!p.hasActiveOffer) return false;
        case _ProductStatusFilter.available:
          if (!p.isActive) return false;
        case _ProductStatusFilter.inactive:
          if (p.isActive) return false;
      }
      if (_selectedSubcategoryId != null &&
          p.subcategoryId != _selectedSubcategoryId) {
        return false;
      }
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _confirmDeleteProduct(StoreProductModel product) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف المنتج',
      message: 'هل أنت متأكد من حذف "${product.name}" نهائياً؟',
      primaryLabel: 'حذف',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    final error = await context
        .read<StoreProductsCubit>()
        .deleteProduct(product.id);
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم حذف المنتج بنجاح');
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
    final error = await context
        .read<StoreProductsCubit>()
        .deleteOffer(product.id);
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم إلغاء العرض');
    }
  }

  Future<void> _toggleStatus(StoreProductModel product, bool value) async {
    final err = await context
        .read<StoreProductsCubit>()
        .toggleStatus(product.id, value);
    if (err != null && mounted) {
      AppSnackbar.error(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StoreProductsCubit, StoreProductsState>(
      builder: (context, state) {
        final filtered = _filter(state.products);
        final activeCount = state.products.where((p) => p.isActive).length;
        final inactiveCount = state.products.length - activeCount;
        final offersCount =
            state.products.where((p) => p.hasActiveOffer).length;

        return Scaffold(
          backgroundColor: AppColors.surface,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'store_add_product_fab',
            onPressed: () => showStoreProductFormSheet(
              context,
              subcategories: state.subcategories,
            ),
            backgroundColor: AppColors.primaryDark,
            foregroundColor: AppColors.white,
            elevation: 3,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'إضافة منتج',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: Column(
            children: [
              // Sticky Header: title + view toggle + search + filter chips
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'منتجات المتجر',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                '${state.products.length} منتج • $activeCount متاح • $offersCount عرض',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11.5,
                                  color: AppColors.olive,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Grid / List segmented toggle
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ViewModeButton(
                                icon: Icons.grid_view_rounded,
                                tooltip: 'عرض شبكي',
                                selected: _isGridView,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _isGridView = true);
                                },
                              ),
                              const SizedBox(width: 2),
                              _ViewModeButton(
                                icon: Icons.view_agenda_outlined,
                                tooltip: 'عرض قائمة',
                                selected: !_isGridView,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _isGridView = false);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Modern search input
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
                    // Quick status filter chips
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _FilterPill(
                            label: 'الكل (${state.products.length})',
                            selected: _statusFilter == _ProductStatusFilter.all,
                            onTap: () => setState(
                              () => _statusFilter = _ProductStatusFilter.all,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _FilterPill(
                            label: 'عروض نشطة ($offersCount)',
                            selected: _statusFilter ==
                                _ProductStatusFilter.activeOffers,
                            accentColor: AppColors.error,
                            icon: Icons.local_offer_outlined,
                            onTap: () => setState(
                              () => _statusFilter =
                                  _ProductStatusFilter.activeOffers,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _FilterPill(
                            label: 'متاح ($activeCount)',
                            selected:
                                _statusFilter == _ProductStatusFilter.available,
                            onTap: () => setState(
                              () => _statusFilter =
                                  _ProductStatusFilter.available,
                            ),
                          ),
                          if (inactiveCount > 0) ...[
                            const SizedBox(width: 8),
                            _FilterPill(
                              label: 'موقوف ($inactiveCount)',
                              selected: _statusFilter ==
                                  _ProductStatusFilter.inactive,
                              accentColor: AppColors.olive,
                              onTap: () => setState(
                                () => _statusFilter =
                                    _ProductStatusFilter.inactive,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Subcategories strip
                    if (state.subcategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _SubcategoryChip(
                              label: 'كل الأقسام',
                              selected: _selectedSubcategoryId == null,
                              onTap: () =>
                                  setState(() => _selectedSubcategoryId = null),
                            ),
                            for (final sub in state.subcategories) ...[
                              const SizedBox(width: 6),
                              _SubcategoryChip(
                                label: sub.name,
                                selected: _selectedSubcategoryId == sub.id,
                                onTap: () => setState(
                                  () => _selectedSubcategoryId =
                                      _selectedSubcategoryId == sub.id
                                      ? null
                                      : sub.id,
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

              // Content area
              Expanded(
                child: _buildBody(context, state, filtered),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    StoreProductsState state,
    List<StoreProductModel> filtered,
  ) {
    if (state.loading && state.products.isEmpty) {
      if (_isGridView) {
        return const _ProductGridSkeleton();
      }
      return const ListSkeleton(
        itemCount: 5,
        itemHeight: 142,
        padding: EdgeInsets.all(16),
        spacing: 12,
        borderRadius: 16,
      );
    }

    if (state.error != null && state.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  size: 34,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                state.error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => context.read<StoreProductsCubit>().load(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      final hasFilters =
          _searchQuery.trim().isNotEmpty ||
          _selectedSubcategoryId != null ||
          _statusFilter != _ProductStatusFilter.all;
      return AppRefreshIndicator(
        onRefresh: () => context.read<StoreProductsCubit>().load(),
        padding: const EdgeInsets.all(32),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 44),
                Container(
                  width: 82,
                  height: 82,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasFilters
                        ? Icons.search_off_rounded
                        : Icons.inventory_2_outlined,
                    size: 38,
                    color: AppColors.primaryDark.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  state.products.isEmpty
                      ? 'لا توجد منتجات مضافة لمتجرك بعد'
                      : 'لا توجد منتجات مطابقة للفلاتر الحالية',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  state.products.isEmpty
                      ? 'ابدأ بإضافة منتجاتك مع صور وأسعار واضحة ليستطيع العملاء طلبها بسهولة.'
                      : 'جرّب مسح البحث أو اختيار تصنيف آخر.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    color: AppColors.olive,
                  ),
                ),
                if (hasFilters) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedSubcategoryId = null;
                        _statusFilter = _ProductStatusFilter.all;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                      side: const BorderSide(color: AppColors.primaryLightTint),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text(
                      'إعادة ضبط الفلاتر',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    if (_isGridView) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth >= 680 ? 3 : 2;
          return AppRefreshIndicator(
            onRefresh: () => context.read<StoreProductsCubit>().load(),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
            slivers: [
              SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 266,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final product = filtered[index];
                    return StoreProductGridCard(
                      product: product,
                      onEdit: () => showStoreProductFormSheet(
                        context,
                        subcategories: state.subcategories,
                        existing: product,
                      ),
                      onManageOffer: () =>
                          showStoreOfferSheet(context, product: product),
                      onDeleteOffer: () => _confirmDeleteOffer(product),
                      onDelete: () => _confirmDeleteProduct(product),
                      onToggleActive: (v) => _toggleStatus(product, v),
                    );
                  },
                  childCount: filtered.length,
                ),
              ),
            ],
          );
        },
      );
    }

    return AppRefreshIndicator(
      onRefresh: () => context.read<StoreProductsCubit>().load(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
      slivers: [
        SliverList.separated(
          itemCount: filtered.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final product = filtered[index];
            return StoreProductListCard(
              product: product,
              onEdit: () => showStoreProductFormSheet(
                context,
                subcategories: state.subcategories,
                existing: product,
              ),
              onManageOffer: () =>
                  showStoreOfferSheet(context, product: product),
              onDeleteOffer: () => _confirmDeleteOffer(product),
              onDelete: () => _confirmDeleteProduct(product),
              onToggleActive: (v) => _toggleStatus(product, v),
            );
          },
        ),
      ],
    );
  }
}

class _ViewModeButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  const _ViewModeButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? AppColors.white : AppColors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            width: 34,
            height: 32,
            decoration: selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.black.withValues(alpha: 0.06),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  )
                : null,
            child: Icon(
              icon,
              size: 19,
              color: selected ? AppColors.primaryDark : AppColors.olive,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;
  final IconData? icon;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor = AppColors.primaryDark,
    this.icon,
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? AppColors.white : accentColor,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: selected ? AppColors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubcategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SubcategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primaryFaintTint : AppColors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.primaryDark : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.bold : FontWeight.w600,
              color: selected ? AppColors.primaryDark : AppColors.olive,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductGridSkeleton extends StatelessWidget {
  const _ProductGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: GridView.builder(
        padding: const EdgeInsets.all(14),
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 256,
        ),
        itemCount: 6,
        itemBuilder: (_, _) => const ShimmerBox(
          height: 256,
          borderRadius: 18,
        ),
      ),
    );
  }
}
