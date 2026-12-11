part of 'shop_item_entry_screen.dart';

extension _ShopItemEntryCatalog on _ShopItemEntryScreenState {
  Widget _buildStoreBannerCard(ShopStoresState storesState, String storeName) {
    final apiCategory = _categoryMeta?.apiCategory;
    final stores = storesState.storesFor(apiCategory);
    final store = stores.where((s) => s.name == storeName).firstOrNull;
    final isOpen = storesState.isOpenFor(apiCategory, storeName);
    return ShopStoreBannerCard(
      bannerKey: _storeBannerKey,
      storeName: storeName,
      store: store,
      isOpen: isOpen,
      onChangeStore: _changeStore,
    );
  }

  Widget _buildOffersSection(
    List<CatalogProduct> products,
    List<ShopItem> liveExisting, {
    bool isStoreOpen = true,
  }) {
    final offers = products.where((p) => p.isOfferActive).toList();

    if (offers.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.local_offer_outlined,
              size: 18,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: 8),
            Text(
              'لا توجد عروض حالياً في هذا المتجر',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return KeyedSubtree(
      key: _storeOffersKey,
      child: ShopSectionCard(
        title: 'أبرز العروض والخصومات',
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 14,
                color: AppColors.error,
              ),
              const SizedBox(width: 2),
              Text(
                '${offers.length}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
        ),
        children: [
          ShopOffersSlider(
            offers: offers,
            category: widget.category,
            liveExisting: liveExisting,
            isStoreOpen: isStoreOpen,
            getQuantity: _getProductQuantity,
            onAdd: _addCatalogProduct,
            onIncrement: _addCatalogProduct,
            onDecrement: _decrementCatalogProduct,
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector() {
    return Container(
      key: _modeSelectorKey,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primaryFaintTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryMuted),
      ),
      child: Row(
        children: [
          Expanded(
            child: ModeRadioTab(
              title: 'تصفح المنتجات',
              icon: Icons.grid_view_rounded,
              isSelected: _entryMode == ShopEntryMode.catalog,
              onTap: () {
                if (_entryMode != ShopEntryMode.catalog) {
                  stopActiveTour();
                  _updateState(() => _entryMode = ShopEntryMode.catalog);
                }
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ModeRadioTab(
              title: 'الطلب الحر',
              icon: Icons.edit_note_rounded,
              isSelected: _entryMode == ShopEntryMode.freeOrder,
              onTap: () {
                if (_entryMode != ShopEntryMode.freeOrder) {
                  stopActiveTour();
                  _updateState(() => _entryMode = ShopEntryMode.freeOrder);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubcategoriesChips(List<String> subcategories) {
    if (subcategories.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: subcategories.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final isAll = index == 0;
            final subName = isAll ? null : subcategories[index - 1];
            final isSelected = isAll
                ? _selectedSubcategory == null
                : _selectedSubcategory == subName;

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  _updateState(() {
                    _selectedSubcategory = isSelected && !isAll ? null : subName;
                    _visibleProductCount = 30;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primaryDark : AppColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryDark : AppColors.border,
                      width: isSelected ? 1.5 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.primaryDark.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isAll ? 'الكل' : subName!,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? AppColors.white : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildCatalogSlivers(
    ProductCatalogState catalogState,
    List<ShopItem> liveExisting, {
    bool isStoreOpen = true,
  }) {
    if (catalogState.status == ProductCatalogStatus.loading &&
        catalogState.products.isEmpty) {
      return const [SliverToBoxAdapter(child: ListSkeleton())];
    }

    if (catalogState.status == ProductCatalogStatus.failed &&
        catalogState.products.isEmpty) {
      final apiCategory = _categoryMeta?.apiCategory;
      final storeName = _selectedStoreName ?? widget.existingPlaceName;
      final storeId = apiCategory != null
          ? context.read<ShopStoresCubit>().state.storeIdFor(
                apiCategory,
                storeName,
              )
          : null;
      return [
        SliverToBoxAdapter(
          child: Container(
            key: const Key('catalog_error_card'),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 40,
                  color: AppColors.error,
                ),
                const SizedBox(height: 10),
                Text(
                  catalogState.errorMessage ??
                      'تعذر تحميل المنتجات. تحقق من اتصالك بالإنترنت وحاول مرة أخرى.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: apiCategory == null
                      ? null
                      : () => _productCatalog.load(
                            apiCategory,
                            storeId: storeId,
                            forceRefresh: true,
                          ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'إعادة المحاولة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.primaryDeep,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'أو يمكنك التبديل إلى "الطلب الحر" لكتابة طلبك يدوياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    // Extract unique subcategories in O(N) while preserving first-seen order
    final subcategorySet = <String>{};
    for (final p in catalogState.products) {
      final sub = p.subcategoryName?.trim();
      if (sub != null && sub.isNotEmpty) {
        subcategorySet.add(sub);
      }
    }
    final subcategories = subcategorySet.toList(growable: false);

    // 1. Filter by selected subcategory if set
    Iterable<CatalogProduct> filtered = catalogState.products;
    if (_selectedSubcategory != null) {
      filtered = filtered.where((p) => p.subcategoryName == _selectedSubcategory);
    }

    // 2. Filter by search query if set
    if (_debouncedSearchQuery.isNotEmpty) {
      filtered = searchCatalogProducts(filtered.toList(), _debouncedSearchQuery);
    } else {
      filtered = filtered.toList();
    }
    final totalFiltered = filtered as List<CatalogProduct>;
    final visibleProducts = totalFiltered.take(_visibleProductCount).toList();

    return [
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _catalogSearchController,
              builder: (context, value, _) => TextField(
                key: _catalogSearchKey,
                controller: _catalogSearchController,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                decoration: _decoration(
                  hintText: 'ابحث عن منتج في هذا المتجر...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  suffixIcon: value.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _catalogSearchController.clear();
                            _searchDebounce?.cancel();
                            _updateState(() {
                              _debouncedSearchQuery = '';
                              _visibleProductCount = 30;
                            });
                          },
                        )
                      : null,
                  minHeight: 44,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                onChanged: (val) {
                  _searchDebounce?.cancel();
                  if (val.trim().isEmpty) {
                    if (_debouncedSearchQuery.isNotEmpty) {
                      _updateState(() {
                        _debouncedSearchQuery = '';
                        _visibleProductCount = 30;
                      });
                    }
                  } else {
                    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
                      if (mounted) {
                        _updateState(() {
                          _debouncedSearchQuery = val.trim();
                          _visibleProductCount = 30;
                        });
                      }
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            _buildSubcategoriesChips(subcategories),
          ],
        ),
      ),
      if (totalFiltered.isEmpty)
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.search_off_rounded,
                  size: 36,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  _debouncedSearchQuery.isEmpty
                      ? (_selectedSubcategory != null
                          ? 'لا توجد منتجات مسجلة في قسم "$_selectedSubcategory"'
                          : 'لا توجد منتجات مسجلة لهذا المتجر حالياً')
                      : 'لا توجد منتجات مطابقة لـ "$_debouncedSearchQuery"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'يمكنك التبديل إلى "الطلب الحر" لكتابة طلبك يدوياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        )
      else ...[
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.65,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final product = visibleProducts[index];
              final qty = _getProductQuantity(product, liveExisting);
              return CatalogProductCard(
                product: product,
                category: widget.category,
                quantity: qty,
                isStoreOpen: isStoreOpen,
                onAdd: () => _addCatalogProduct(product),
                onIncrement: () => _addCatalogProduct(product),
                onDecrement: () => _decrementCatalogProduct(product),
              );
            },
            childCount: visibleProducts.length,
          ),
        ),
        if (totalFiltered.length > _visibleProductCount)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                onPressed: () {
                  _updateState(() {
                    _visibleProductCount += 30;
                  });
                },
                icon: const Icon(Icons.expand_more_rounded, size: 18),
                label: Text(
                  'عرض المزيد من المنتجات (متبقي ${totalFiltered.length - _visibleProductCount})',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                  side: const BorderSide(color: AppColors.primaryMuted),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
      ],
    ];
  }
}
