import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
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

  String get _searchHint {
    final title = widget.categoryTitle;
    final apiCategory = _meta?.apiCategory;
    switch (apiCategory) {
      case 'SUPERMARKET':
        return 'ابحث عن اسم السوبرماركت / الماركت...';
      case 'PHARMACY':
        return 'ابحث عن اسم الصيدلية...';
      case 'RESTAURANT':
        return 'ابحث عن اسم المطعم...';
      case 'BAKERY':
        return 'ابحث عن اسم المخبز...';
      case 'VEGETABLES':
        return 'ابحث عن محل الخضار والفاكهة...';
      case 'DAIRY':
        return 'ابحث عن محل الألبان...';
      case 'NUTS':
        return 'ابحث عن محل التسالي...';
      case 'CARE':
        return 'ابحث عن محل العناية الشخصية...';
      default:
        if (title.contains('سوبرماركت') || title.contains('ماركت')) {
          return 'ابحث عن اسم السوبرماركت / الماركت...';
        } else if (title.contains('صيدلية')) {
          return 'ابحث عن اسم الصيدلية...';
        } else if (title.contains('مطعم') || title.contains('مطاعم')) {
          return 'ابحث عن اسم المطعم...';
        } else if (title.contains('مخبز') || title.contains('مخبوزات')) {
          return 'ابحث عن اسم المخبز...';
        } else if (title.contains('خضار') || title.contains('خضروات')) {
          return 'ابحث عن محل الخضار والفاكهة...';
        } else if (title.contains('ألبان') || title.contains('لبن')) {
          return 'ابحث عن محل الألبان...';
        } else if (title.contains('تسالي')) {
          return 'ابحث عن محل التسالي...';
        } else if (title.contains('عناية')) {
          return 'ابحث عن محل العناية الشخصية...';
        }
        return 'ابحث في متاجر $title...';
    }
  }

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
                  Text(
                    'عايز تشتري منين؟',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'اختر المتجر المناسب لعرض أبرز العروض والأسعار المتاحة.',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Search Box
                  TextField(
                    controller: _searchController,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: _searchHint,
                      hintStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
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

                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.88,
                    ),
                    itemCount: stores.length,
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
          color: cartItemsCount > 0
              ? AppColors.primary.withValues(alpha: 0.5)
              : AppColors.border,
          width: cartItemsCount > 0 ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 66,
                        height: 66,
                        color: AppColors.surface,
                        child: store.imgUrl != null && store.imgUrl!.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: store.imgUrl!,
                                fit: BoxFit.cover,
                                placeholder: (context, url) =>
                                    Container(color: AppColors.surface),
                                errorWidget: (context, url, error) =>
                                    _defaultPlaceholder(),
                              )
                            : _defaultPlaceholder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    store.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Center(
                    child: _OpenClosedBadge(isOpen: store.isOpen),
                  ),
                  if (store.openTime != null && store.closeTime != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      '${store.openTime} - ${store.closeTime}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (cartItemsCount > 0)
              PositionedDirectional(
                top: 8,
                start: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$cartItemsCount بالسلة',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _defaultPlaceholder() {
    return Container(
      color: AppColors.surface,
      child: const Center(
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
              fontFamily: 'Cairo',
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}
