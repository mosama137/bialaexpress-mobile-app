import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import '../../../customer_shop/presentation/shop_categories.dart';
import '../../../customer_shop/presentation/views/shop_item_entry_screen.dart';
import '../../domain/entities/shop_store.dart';
import '../cubit/shop_stores_cubit.dart';
import '../cubit/shop_stores_state.dart';

class StoreSelectionScreen extends StatefulWidget {
  final String categoryTitle;

  const StoreSelectionScreen({
    super.key,
    required this.categoryTitle,
  });

  @override
  State<StoreSelectionScreen> createState() => _StoreSelectionScreenState();
}

class _StoreSelectionScreenState extends State<StoreSelectionScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    context.read<ShopStoresCubit>().load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  ShopCategoryMeta? get _meta => shopCategoryMetaFor(widget.categoryTitle);

  void _onSelectStore(BuildContext context, ShopStore store) {
    if (!store.isOpen) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(Icons.info_outline, color: AppColors.error),
              SizedBox(width: 8),
              Text('المتجر مغلق الآن', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          content: Text(
            'متجر "${store.name}" مغلق حالياً'
            '${store.openTime != null && store.closeTime != null ? '\n(مواعيد العمل: من ${store.openTime} إلى ${store.closeTime})' : ''}'
            '.\n\nهل ترغب في تصفح منتجاته وإضافتها للسلة للطلب لاحقاً؟',
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _navigateToStore(context, store);
              },
              child: const Text('تصفح المتجر'),
            ),
          ],
        ),
      );
      return;
    }

    _navigateToStore(context, store);
  }

  void _navigateToStore(BuildContext context, ShopStore store) {
    final cart = context.read<ShopCubit>().state.cart;
    final existingPlace = cart.where((p) => p.name == store.name && p.category == widget.categoryTitle).firstOrNull;

    context.push(
      '/customer/shop/items',
      extra: ShopItemEntryArgs(
        category: widget.categoryTitle,
        existingItems: existingPlace?.items,
        existingPlaceName: store.name,
        existingPlaceCategory: widget.categoryTitle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    final apiCategory = meta?.apiCategory;

    return GradientScaffold(
      appBar: AppBar(
        title: Text(
          widget.categoryTitle,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            // Title Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront, color: AppColors.primary, size: 28),
                      const SizedBox(width: 10),
                      Text(
                        'عايز تشتري منين؟',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اختر المتجر المناسب لعرض أبرز العروض والأسعار المتاحة.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  // Search Box
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'ابحث عن اسم المتجر...',
                      prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                  ),
                ],
              ),
            ),
            // Stores List / Grid
            Expanded(
              child: BlocBuilder<ShopStoresCubit, ShopStoresState>(
                builder: (context, state) {
                  if (state.status == ShopStoresStatus.loading) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allStores = state.storesFor(apiCategory);
                  final stores = _searchQuery.isEmpty
                      ? allStores
                      : allStores.where((s) => s.name.toLowerCase().contains(_searchQuery)).toList();

                  if (stores.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.store_mall_directory_outlined, size: 64, color: AppColors.textSecondary.withValues(alpha: 0.5)),
                            const SizedBox(height: 16),
                            Text(
                              _searchQuery.isEmpty
                                  ? 'لا توجد متاجر مسجلة حالياً في قسم ${widget.categoryTitle}'
                                  : 'لا توجد نتائج بحث مطابقة لـ "$_searchQuery"',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final cart = context.watch<ShopCubit>().state.cart;

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: stores.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final store = stores[index];
                      final cartItemsCount = cart
                          .where((p) => p.name == store.name && p.category == widget.categoryTitle)
                          .fold<int>(0, (acc, p) => acc + p.items.length);

                      return _StoreCard(
                        store: store,
                        categoryMeta: meta,
                        cartItemsCount: cartItemsCount,
                        onTap: () => _onSelectStore(context, store),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  final ShopStore store;
  final ShopCategoryMeta? categoryMeta;
  final int cartItemsCount;
  final VoidCallback onTap;

  const _StoreCard({
    required this.store,
    required this.categoryMeta,
    required this.cartItemsCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: cartItemsCount > 0 ? AppColors.primary.withValues(alpha: 0.4) : AppColors.border,
          width: cartItemsCount > 0 ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Store Logo / Avatar
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: store.imgUrl != null && store.imgUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: store.imgUrl!,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(color: AppColors.offWhite),
                          errorWidget: (context, url, error) => _defaultPlaceholder(),
                        )
                      : _defaultPlaceholder(),
                ),
              ),
              const SizedBox(width: 14),
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            store.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (cartItemsCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$cartItemsCount بالسلة',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        // Open / Closed Badge
                        _OpenClosedBadge(isOpen: store.isOpen),
                        if (store.openTime != null && store.closeTime != null) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.access_time, size: 13, color: AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${store.openTime} - ${store.closeTime}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, size: 16, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _defaultPlaceholder() {
    return Container(
      color: AppColors.offWhite,
      child: Center(
        child: Icon(
          Icons.storefront_outlined,
          color: AppColors.primary,
          size: 32,
        ),
      ),
    );
  }
}

class _OpenClosedBadge extends StatelessWidget {
  final bool isOpen;

  const _OpenClosedBadge({required this.isOpen});

  @override
  Widget build(BuildContext context) {
    final color = isOpen ? Colors.green : AppColors.error;
    final text = isOpen ? 'مفتوح الآن' : 'مغلق الآن';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
