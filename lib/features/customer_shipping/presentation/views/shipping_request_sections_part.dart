part of 'shipping_request_screen.dart';

extension _ShippingRequestSections on _ShippingRequestScreenState {
  Widget _fieldLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontFamily: 'Cairo',
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    ),
  );


  InputDecorationTheme _menuInputDecorationTheme() => InputDecorationTheme(
    filled: true,
    fillColor: AppColors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    hintStyle: const TextStyle(
      fontFamily: 'Cairo',
      color: AppColors.textSecondary,
      fontSize: 12,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
  );

  Widget _shipmentTypeDropdown({required bool isLoading}) {
    return DropdownMenu<String>(
      key: ValueKey(('external-shipment-type', _selectedShipmentType)),
      initialSelection: _selectedShipmentType,
      enabled: !isLoading,
      selectOnly: true,
      expandedInsets: EdgeInsets.zero,
      menuHeight: _dropdownMenuMaxHeight,
      hintText: 'اختر نوع الشحنة',
      textStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
      inputDecorationTheme: _menuInputDecorationTheme(),
      dropdownMenuEntries: [
        for (final type in const ['كيس', 'طرد', 'شوال'])
          DropdownMenuEntry<String>(value: type, label: type),
      ],
      onSelected: (val) {
        if (val == null) return;
        _updateState(() => _selectedShipmentType = val);
      },
    );
  }

  Widget _placeDropdown({
    required GlobalKey targetKey,
    required List<_ExternalPlace> places,
    required bool isLoading,
  }) {
    final label = _isReceiver ? 'مكان الراسل' : 'مكان المستلم';
    return Column(
      key: targetKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 6),
        DropdownMenu<String>(
          key: ValueKey(('external-place', _selectedPlace, places.length)),
          initialSelection: _selectedPlace,
          enabled: !isLoading && places.isNotEmpty,
          enableFilter: true,
          requestFocusOnTap: true,
          expandedInsets: EdgeInsets.zero,
          menuHeight: _dropdownMenuMaxHeight,
          hintText: 'ابحث عن المكان',
          textStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          inputDecorationTheme: _menuInputDecorationTheme(),
          dropdownMenuEntries: [
            for (final place in places)
              DropdownMenuEntry<String>(value: place.name, label: place.name),
          ],
          onSelected: (name) {
            if (name == null) return;
            final place = places.firstWhere((item) => item.name == name);
            _updateState(() {
              if (_selectedPlace != null && _selectedPlace != name && !_isReceiver) {
                _nameController.clear();
                _phoneController.clear();
                _addressController.clear();
                _nameError = false;
                _phoneError = false;
                _addressError = false;
              }
              _selectedPlace = place.name;
              _selectedRoute = place.route;
            });
          },
        ),
        if (_selectedPlace != null) ...[
          const SizedBox(height: 8),
          Text(
            _isReceiver
                ? 'من $_selectedPlace إلى $_shippingHub'
                : 'من $_shippingHub إلى $_selectedPlace',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  /// One titled section of the form (sender / receiver / shipping data) —
  /// splitting the single long form into smaller cards so each group of
  /// related fields reads as its own step instead of one long scroll.
  Widget _sectionCard({
    Key? key,
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return ShippingSectionCard(
      key: key,
      title: title,
      icon: icon,
      children: children,
    );
  }

  List<Widget> _reviewStep({
    required double? resolvedDeliveryCost,
    required double effectiveDeliveryCost,
  }) {
    final pickup = _pickupLocation;
    final dropoff = _dropoffLocation;
    return [
      _sectionCard(
        key: _reviewKey,
        title: 'ملخص الطلب',
        icon: Icons.receipt_long_outlined,
        children: [
          ShippingSummaryRow(
            label: 'الراسل',
            value: _senderNameController.text.trim(),
          ),
          ShippingSummaryRow(
            label: 'رقم الراسل',
            value: _senderPhoneController.text.trim(),
          ),
          ShippingSummaryRow(
            label: _isReceiver ? 'المستلم (أنت)' : 'المستلم',
            value: _nameController.text.trim(),
          ),
          if (_isOutside && pickup != null)
            ShippingSummaryRow(label: 'من', value: pickup),
          if (_isOutside && dropoff != null)
            ShippingSummaryRow(label: 'إلى', value: dropoff),
          ShippingSummaryRow(
            label: 'نوع الشحنة',
            value: _selectedShipmentType ?? '—',
          ),
          if (_appliedPromoCode != null)
            ShippingSummaryRow(label: 'كود الخصم', value: _appliedPromoCode!),
        ],
      ),
      const SizedBox(height: 10),
      _sectionCard(
        title: 'التكلفة',
        icon: Icons.payments_outlined,
        children: [
          ShippingSummaryRow(
            label: _appliedPromoCode == null
                ? 'سعر التوصيل'
                : 'سعر التوصيل بعد الخصم',
            value: '${effectiveDeliveryCost.toStringAsFixed(2)} ج.م',
            emphasized: true,
          ),
          if (!_isReceiver)
            ShippingSummaryRow(
              label: 'سعر التحصيل',
              value:
                  '${(double.tryParse(_collectedPriceController.text.trim()) ?? 0).toStringAsFixed(2)} ج.م',
            ),
          if (resolvedDeliveryCost == null)
            _storageService.isOtherServiceArea
                ? const AreaUnavailableBanner(message: kAreaUnavailableMessage)
                : const Text(
                    'جاري تحميل الأسعار...',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                  ),
        ],
      ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _buildPartyDetailsStep({
    required bool isOutside,
    required bool isLoading,
  }) {
    return [
      if (_isReceiver)
        _sectionCard(
          key: _senderCardKey,
          title: 'بيانات الراسل',
          icon: Icons.person_outline_rounded,
          children: [
            _fieldLabel('اسم الراسل'),
            const SizedBox(height: 6),
            TextField(
              controller: _senderNameController,
              focusNode: _senderNameFocusNode,
              enabled: !isLoading,
              textDirection: TextDirection.rtl,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _senderPhoneFocusNode.requestFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                FilteringTextInputFormatter.deny(AppRegex.emoji),
              ],
              onChanged: (_) {
                if (_senderNameError) {
                  _updateState(() => _senderNameError = false);
                }
              },
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: 'أدخل اسم الراسل',
                hasError: _senderNameError,
              ),
            ),
            const SizedBox(height: 16),
            _fieldLabel('رقم الراسل'),
            const SizedBox(height: 6),
            TextField(
              controller: _senderPhoneController,
              focusNode: _senderPhoneFocusNode,
              enabled: !isLoading,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _senderAddressFocusNode.requestFocus(),
              inputFormatters: AppRegex.phoneFormatters(),
              onChanged: (_) {
                if (_senderPhoneError) {
                  _updateState(() => _senderPhoneError = false);
                }
              },
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: '01xxxxxxxxx',
                hasError: _senderPhoneError,
              ),
            ),
            const SizedBox(height: 16),
            _fieldLabel('عنوان الراسل'),
            const SizedBox(height: 6),
            TextField(
              controller: _senderAddressController,
              focusNode: _senderAddressFocusNode,
              enabled: !isLoading,
              textDirection: TextDirection.rtl,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _nameFocusNode.requestFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.deny(AppRegex.emoji),
              ],
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: 'أدخل عنوان الراسل',
                hasError: _senderAddressError,
              ),
            ),
          ],
        ),
      if (!_isReceiver)
        _sectionCard(
          key: _receiverCardKey,
          title: 'بيانات المستلم',
          icon: Icons.person_pin_circle_outlined,
          children: [
            _fieldLabel('اسم المستلم'),
            const SizedBox(height: 6),
            TextField(
              controller: _nameController,
              focusNode: _nameFocusNode,
              enabled: !isLoading,
              textDirection: TextDirection.rtl,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _phoneFocusNode.requestFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                FilteringTextInputFormatter.deny(AppRegex.emoji),
              ],
              onChanged: (_) {
                if (_nameError) {
                  _updateState(() => _nameError = false);
                }
              },
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: 'أدخل اسم المستلم',
                hasError: _nameError,
              ),
            ),
            const SizedBox(height: 16),
            _fieldLabel('رقم المستلم'),
            const SizedBox(height: 6),
            TextField(
              controller: _phoneController,
              focusNode: _phoneFocusNode,
              enabled: !isLoading,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) =>
                  (isOutside ? _descriptionFocusNode : _addressFocusNode)
                      .requestFocus(),
              inputFormatters: AppRegex.phoneFormatters(),
              onChanged: (_) {
                if (_phoneError) {
                  _updateState(() => _phoneError = false);
                }
              },
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: '01xxxxxxxxx',
                hasError: _phoneError,
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: isOutside
                  ? const SizedBox.shrink()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('عنوان المستلم'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _addressController,
                          focusNode: _addressFocusNode,
                          enabled: !isLoading,
                          textDirection: TextDirection.rtl,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) =>
                              _descriptionFocusNode.requestFocus(),
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(AppRegex.emoji),
                          ],
                          onChanged: (_) {
                            if (_addressError) {
                              _updateState(() => _addressError = false);
                            }
                          },
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                          ),
                          decoration: _buildInputDecoration(
                            hintText: 'أدخل العنوان',
                            hasError: _addressError,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
            ),
          ],
        ),
    ];
  }

  List<Widget> _buildShipmentDetailsStep({
    required bool isOutside,
    required bool isLoading,
    required double? resolvedDeliveryCost,
    required double effectiveDeliveryCost,
  }) {
    return [
      const SizedBox(height: 16),
      _sectionCard(
        key: _shippingDataCardKey,
        title: 'بيانات الشحنة',
        icon: Icons.inventory_2_outlined,
        children: [
          _fieldLabel('نوع الشحنة'),
          const SizedBox(height: 6),
          _shipmentTypeDropdown(isLoading: isLoading),
          const SizedBox(height: 16),
          _fieldLabel('وصف الشحنة'),
          const SizedBox(height: 6),
          TextField(
            controller: _descriptionController,
            focusNode: _descriptionFocusNode,
            enabled: !isLoading,
            textDirection: TextDirection.rtl,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _collectedPriceFocusNode.requestFocus(),
            inputFormatters: [
              FilteringTextInputFormatter.deny(AppRegex.emoji),
            ],
            maxLines: 2,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            decoration: _buildInputDecoration(hintText: 'صف محتوى الشحنة'),
          ),
          const SizedBox(height: 16),
          _fieldLabel('كود الخصم (اختياري)'),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked =
                  constraints.maxWidth < 360 ||
                  MediaQuery.textScalerOf(context).scale(15) > 20;
              return Flex(
                direction: stacked ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    flex: stacked ? 0 : 1,
                    child: TextField(
                      controller: _promoController,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      enabled: _appliedPromoCode == null && !isLoading,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [UpperCaseTextFormatter()],
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                      decoration:
                          _buildInputDecoration(
                            hintText: 'أدخل كود الخصم',
                            hasError: _promoStatus == _PromoStatus.invalid,
                          ).copyWith(
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: switch (_promoStatus) {
                                  _PromoStatus.valid => AppColors.primaryDark,
                                  _PromoStatus.invalid => AppColors.error,
                                  _ => AppColors.olive,
                                },
                              ),
                            ),
                          ),
                      onChanged: (_) {
                        if (_promoStatus != _PromoStatus.none) {
                          _updateState(() => _promoStatus = _PromoStatus.none);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8, height: 8),
                  _appliedPromoCode != null
                      ? OutlinedButton(
                          onPressed: _clearPromo,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          child: const Text(
                            'إلغاء',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                        )
                      : ElevatedButton(
                          onPressed:
                              _promoStatus == _PromoStatus.checking || isLoading
                              ? null
                              : _applyPromo,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize: const Size(0, 48),
                          ),
                          child: _promoStatus == _PromoStatus.checking
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: AppLoadingIndicator(
                                    color: AppColors.primaryDeep,
                                    size: 18,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'تطبيق',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: AppColors.primaryDeep,
                                  ),
                                ),
                        ),
                ],
              );
            },
          ),
          if (_promoStatus == _PromoStatus.valid) ...[
            const SizedBox(height: 6),
            const Text(
              'تم تطبيق كود الخصم بنجاح',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.primaryDark,
              ),
            ),
          ] else if (_promoStatus == _PromoStatus.invalid) ...[
            const SizedBox(height: 6),
            const Text(
              'كود الخصم غير صالح',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.error,
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (!_isReceiver) ...[
            _fieldLabel('سعر التحصيل (اختياري)'),
            const SizedBox(height: 6),
            TextField(
              controller: _collectedPriceController,
              focusNode: _collectedPriceFocusNode,
              enabled: !isLoading,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(
                isOutside,
                resolvedDeliveryCost,
                effectiveDeliveryCost,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: (_) {
                if (_collectedPriceError) {
                  _updateState(() => _collectedPriceError = false);
                }
              },
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
              decoration: _buildInputDecoration(
                hintText: '0.00',
                suffixText: 'ج.م',
                hasError: _collectedPriceError,
              ),
            ),
          ],
        ],
      ),
    ];
  }
}
