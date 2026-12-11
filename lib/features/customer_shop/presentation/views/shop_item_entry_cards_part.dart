part of 'shop_item_entry_screen.dart';

extension _ShopItemEntryCards on _ShopItemEntryScreenState {
  Widget _buildPlaceNameCard() {
    return ShopSectionCard(
      title: 'اسم المكان',
      children: [
        TextField(
          key: _placeNameFieldKey,
          controller: _placeNameController,
          enabled: !_isEditingExistingPlace,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _productFocusNode.requestFocus(),
          inputFormatters: [FilteringTextInputFormatter.deny(AppRegex.emoji)],
          onChanged: (_) {
            if (_placeErrorText != null) {
              _updateState(() => _placeErrorText = null);
            }
          },
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          decoration: _decoration(
            hintText: 'اكتب اسم المكان',
            errorText: _placeErrorText,
            minHeight: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStoreCard(ShopStoresState storesState, List<String> storeNames) {
    final title = _storeSectionTitle;
    if (storesState.status == ShopStoresStatus.loading && storeNames.isEmpty) {
      return ShopSectionCard(
        title: title,
        backgroundColor: AppColors.primaryFaintTint,
        borderColor: null,
        titleColor: AppColors.black,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.olive),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'جارٍ تحميل المتاجر...',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (storesState.status == ShopStoresStatus.failed && storeNames.isEmpty) {
      return ShopSectionCard(
        title: title,
        backgroundColor: AppColors.primaryFaintTint,
        borderColor: null,
        titleColor: AppColors.black,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppColors.warning,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تعذر تحميل أسماء المتاجر.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () =>
                  context.read<ShopStoresCubit>().load(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'إعادة المحاولة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const Text(
            'يمكنك متابعة إضافة المنتجات وسيتم حفظ الطلب باسم القسم.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return ShopSectionCard(
      title: title,
      backgroundColor: AppColors.primaryFaintTint,
      borderColor: null,
      titleColor: AppColors.black,
      children: [
        DropdownButtonFormField<String>(
          key: _storePickerKey,
          initialValue: _effectiveSelectedStore(storeNames),
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: AppColors.textSecondary,
          ),
          decoration: _storeDecoration(errorText: _storeErrorText),
          hint: Text(
            _categoryMeta?.storePickerLabel ?? 'اختر المتجر',
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          items: storeNames.map((name) {
            final isOpen =
                storesState.isOpenFor(_categoryMeta?.apiCategory, name);
            return DropdownMenuItem<String>(
              value: name,
              enabled: isOpen,
              child: Row(
                children: [
                  StoreStatusDot(isOpen: isOpen),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: isOpen ? null : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (!isOpen)
                    const Text(
                      'مغلق الآن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: AppColors.error,
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
          onChanged: (name) {
            _updateState(() {
              _selectedStoreName = name;
              _storeErrorText = null;
            });
            _onStoreChanged(name);
          },
        ),
      ],
    );
  }

  void _onStoreChanged(String? name) {
    _updateState(() {
      _selectedSubcategory = null;
      _visibleProductCount = 30;
      _catalogSearchController.clear();
      _debouncedSearchQuery = '';
    });
    if (_isPharmacy && _pendingPrescriptionUrl != null && name != null) {
      final shopCubit = context.read<ShopCubit>();
      shopCubit.setPrescriptionForPlace(
        name,
        _pendingPrescriptionUrl!,
        category: widget.category,
      );
      _pendingPrescriptionUrl = null;
      unawaited(shopCubit.clearPrescriptionDraft());
    }
    final apiCategory = _categoryMeta?.apiCategory;
    if (apiCategory != null) {
      final storeId = context.read<ShopStoresCubit>().state.storeIdFor(apiCategory, name);
      unawaited(_productCatalog.load(apiCategory, storeId: storeId));
    }
  }

  String? _activePrescriptionUrl(List<ShopItem> existingItems) {
    for (final item in existingItems) {
      if (item.isPrescription && (item.imgUrl?.trim().isNotEmpty ?? false)) {
        return item.imgUrl!.trim();
      }
    }
    return _pendingPrescriptionUrl;
  }

  Future<void> _showPrescriptionSourceSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اختر طريقة إرفاق الروشتة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined, color: AppColors.primaryDark),
                  title: const Text(
                    'التقاط صورة بالكاميرا',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined, color: AppColors.primaryDark),
                  title: const Text(
                    'اختيار من المعرض',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndUploadPrescription(source);
  }

  Future<void> _pickAndUploadPrescription(ImageSource source) async {
    if (_isUploadingPrescription) return;
    final storesState = context.read<ShopStoresCubit>().state;
    if (!_isCurrentStoreOpen(storesState)) {
      AppSnackbar.error(context, 'المتجر مغلق حالياً ولا يمكن إضافة طلبات');
      return;
    }

    String? pickedPath;
    try {
      if (widget.pickPrescriptionImage != null) {
        pickedPath = await widget.pickPrescriptionImage!(source);
      } else {
        final picker = ImagePicker();
        final file = await picker.pickImage(
          source: source,
          imageQuality: 88,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        pickedPath = file?.path;
      }
    } on PlatformException {
      if (!mounted) return;
      AppSnackbar.error(context, 'يرجى السماح بصلاحية الوصول للكاميرا أو الصور');
      return;
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.error(context, 'تعذر فتح الكاميرا أو معرض الصور');
      return;
    }

    if (pickedPath == null || pickedPath.trim().isEmpty || !mounted) return;

    _updateState(() => _isUploadingPrescription = true);
    final shopCubit = context.read<ShopCubit>();
    final result = await shopCubit.uploadPrescriptionImage(pickedPath);
    if (!mounted) return;
    _updateState(() => _isUploadingPrescription = false);

    switch (result) {
      case Failure(message: final message):
        AppSnackbar.error(context, message);
      case Success(data: final imgUrl):
        unawaited(precacheProductImage(imgUrl));
        final storeNames = context.read<ShopStoresCubit>().state.namesFor(
              _categoryMeta?.apiCategory,
            );
        final placeKey = _activeCartPlaceKey(storeNames);
        if (placeKey != null) {
          shopCubit.setPrescriptionForPlace(
            placeKey.name,
            imgUrl,
            category: placeKey.category,
          );
          _updateState(() => _pendingPrescriptionUrl = null);
          unawaited(shopCubit.clearPrescriptionDraft());
          AppSnackbar.success(context, 'تم رفع صورة الروشتة وحفظها في السلة');
        } else {
          _updateState(() => _pendingPrescriptionUrl = imgUrl);
          unawaited(shopCubit.savePrescriptionDraftUrl(imgUrl));
          AppSnackbar.success(context, 'تم رفع صورة الروشتة بنجاح');
        }
    }
  }

  void _removePrescription(List<String> storeNames) {
    final shopCubit = context.read<ShopCubit>();
    final placeKey = _activeCartPlaceKey(storeNames);
    if (placeKey != null) {
      shopCubit.removePrescriptionForPlace(
        placeKey.name,
        category: placeKey.category,
      );
    }
    if (_pendingPrescriptionUrl != null) {
      _updateState(() => _pendingPrescriptionUrl = null);
    }
    unawaited(shopCubit.clearPrescriptionDraft());
  }

  Widget _buildPrescriptionCard(
    List<ShopItem> existingItems,
    ShopStoresState storesState,
    List<String> storeNames,
  ) {
    return KeyedSubtree(
      key: _prescriptionCardKey,
      child: ShopPrescriptionCard(
        isUploading: _isUploadingPrescription,
        prescriptionUrl: _activePrescriptionUrl(existingItems),
        onChangeImage: _showPrescriptionSourceSheet,
        onRemoveImage: () => _removePrescription(storeNames),
        onPickSource: _pickAndUploadPrescription,
      ),
    );
  }

  Widget _buildProductCard() {
    final meta = _categoryMeta;
    final selectedProduct = _selectedProduct;
    return ShopSectionCard(
      title: meta?.itemLabel ?? 'اسم المنتج',
      children: [
        TextField(
          key: _productNameFieldKey,
          controller: _productController,
          focusNode: _productFocusNode,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) {
            _updateState(() => _showSuggestions = false);
            _quantityFocusNode.requestFocus();
          },
          inputFormatters: [FilteringTextInputFormatter.deny(AppRegex.emoji)],
          onChanged: _onProductChanged,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          decoration: _decoration(
            hintText: meta?.itemHint ?? 'اكتب اسم المنتج',
            errorText: _productErrorText,
            prefixIcon: selectedProduct == null
                ? null
                : SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: ProductThumbnail(
                        imageUrl: selectedProduct.imgUrl,
                        category: widget.category,
                        size: 30,
                        borderRadius: 8,
                      ),
                    ),
                  ),
            suffixIcon: const Icon(
              Icons.search_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            minHeight: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
          ),
        ),
        BlocBuilder<ProductCatalogCubit, ProductCatalogState>(
          bloc: _productCatalog,
          builder: (context, catalogState) {
            final suggestions = _suggestionsFor(catalogState);
            if (suggestions.isEmpty) return const SizedBox.shrink();
            return _buildProductSuggestions(suggestions);
          },
        ),
        const SizedBox(height: 12),
        _buildQuantityRow(),
        const SizedBox(height: 12),
        ConstrainedBox(
          key: _addToListButtonKey,
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 48,
          ),
          child: ElevatedButton.icon(
            onPressed: _addItem,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
              textStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('إضافة للقائمة'),
          ),
        ),
      ],
    );
  }

  Widget _buildProductSuggestions(List<CatalogProduct> suggestions) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in suggestions.indexed) ...[
              InkWell(
                onTap: () => _selectSuggestion(entry.$2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      ProductThumbnail(
                        imageUrl: entry.$2.imgUrl,
                        category: widget.category,
                        size: 36,
                        borderRadius: 9,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          entry.$2.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ),
              ),
              if (entry.$1 != suggestions.length - 1)
                const Divider(height: 1, color: AppColors.border),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuantityRow() {
    const labelStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    const fieldStyle = TextStyle(fontFamily: 'Cairo', fontSize: 12);
    return Row(
      key: _quantityRowKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الكمية',
                textAlign: TextAlign.center,
                style: labelStyle,
              ),
              const SizedBox(height: 6),
              _buildQuantityStepper(),
              if (_quantityErrorText != null) ...[
                const SizedBox(height: 6),
                Text(
                  _quantityErrorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الوحدة',
                textAlign: TextAlign.center,
                style: labelStyle,
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                key: const Key('shop_unit_field'),
                initialValue: _selectedUnit,
                isExpanded: true,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                decoration: _decoration(
                  hintText: '',
                  minHeight: 50,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                ),
                items: _units.map((unit) {
                  return DropdownMenuItem<String>(
                    value: unit,
                    child: Align(
                      alignment: Alignment.center,
                      child: Text(unit, style: fieldStyle),
                    ),
                  );
                }).toList(),
                onChanged: _onUnitChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuantityStepper() {
    final hasError = _quantityErrorText != null;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasError ? _errorBorderColor : AppColors.border,
          width: hasError ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          ShopCircleAction(
            icon: Icons.add_rounded,
            tooltip: 'زيادة كمية المنتج',
            onPressed: () => _stepQuantity(1),
          ),
          Expanded(
            child: TextField(
              key: const Key('shop_quantity_field'),
              controller: _quantityController,
              focusNode: _quantityFocusNode,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'^\d{0,3}(\.\d{0,2})?$'),
                ),
              ],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addItem(),
              onChanged: (_) {
                if (_quantityErrorText != null) {
                  _updateState(() => _quantityErrorText = null);
                }
              },
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 13.5),
                hintText: '1',
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          ShopCircleAction(
            icon: Icons.remove_rounded,
            tooltip: 'تقليل كمية المنتج',
            onPressed: () => _stepQuantity(-1),
          ),
        ],
      ),
    );
  }

  Widget _buildPurchasesCard(List<ShopItem> existingItems) {
    final total = existingItems.length + _draftItems.length;
    return ShopSectionCard(
      title: 'قائمة مشترياتي',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primaryFaintTint,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shopping_bag_outlined,
              size: 14,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 4),
            Text(
              '$total',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
      ),
      children: [
        if (existingItems.isNotEmpty) ...[
          _buildGroupLabel('في السلة', existingItems.length),
          const SizedBox(height: 8),
          for (final entry in existingItems.indexed)
            ShopItemTile(
              item: entry.$2,
              category: widget.category,
              onIncrement: () =>
                  _updateExistingItemQuantity(context, entry.$1, 1),
              onDecrement: () =>
                  _updateExistingItemQuantity(context, entry.$1, -1),
              onDelete: () => _removeExistingItem(context, entry.$1),
            ),
        ],
        if (existingItems.isNotEmpty && _draftItems.isNotEmpty)
          const SizedBox(height: 12),
        if (_draftItems.isNotEmpty) ...[
          _buildGroupLabel('منتجات جديدة', _draftItems.length),
          const SizedBox(height: 8),
          for (final entry in _draftItems.indexed)
            ShopItemTile(
              item: entry.$2,
              category: widget.category,
              onIncrement: () => _updateDraftItemQuantity(entry.$1, 1),
              onDecrement: () => _updateDraftItemQuantity(entry.$1, -1),
              onDelete: () => _removeDraftItem(entry.$1),
            ),
        ],
      ],
    );
  }

  Widget _buildGroupLabel(String label, int count) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '($count)',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final existingItems = _liveExistingItems(context);
    final canAdd = _isAddToCartEnabled ||
        existingItems.isNotEmpty ||
        (_isPharmacy && _pendingPrescriptionUrl != null);
    final disabledHint = _draftItems.isEmpty
        ? 'أضف منتجًا واحدًا على الأقل للقائمة'
        : (_isOther ? 'اكتب اسم المكان أولًا' : 'اختر المتجر أولًا');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      color: AppColors.shopSurface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            key: _addToCartButtonKey,
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: ElevatedButton(
              onPressed: canAdd ? () => _addToCart(context) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: AppColors.white,
                disabledBackgroundColor: AppColors.primaryMuted.withValues(
                  alpha: 0.5,
                ),
                disabledForegroundColor: AppColors.textSecondary,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
                textStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chevron_right, size: 18),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'متابعة إلى السلة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.shopping_cart_outlined, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (!canAdd)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                disabledHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'راجع منتجاتك قبل تأكيد الطلب',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

}
