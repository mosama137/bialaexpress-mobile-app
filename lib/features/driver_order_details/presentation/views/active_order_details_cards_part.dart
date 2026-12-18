part of 'active_order_details_screen.dart';

final _arabicRegex = RegExp(r'[؀-ۿ]');
bool _looksArabic(String value) => _arabicRegex.hasMatch(value);
bool _hasValue(String? value) =>
    value != null && value.trim().isNotEmpty && value.trim() != '-';
String _formatQuantity(double quantity) =>
    quantity == quantity.roundToDouble()
    ? quantity.toInt().toString()
    : quantity.toString();
Future<void> _call(String phoneNumber) =>
    launchUrl(Uri(scheme: 'tel', path: phoneNumber));

extension _ActiveOrderDetailsCards on _ActiveOrderDetailsScreenState {
  Widget _buildShoppingDetails(
    CaptainOrderEntity order,
    CaptainShoppingDetails details, {
    required bool showConfirmButtons,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'تفاصيل الطلب (${details.shopCount} متجر)',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        for (final shop in details.shops) ...[
          const SizedBox(height: 10),
          _buildShoppingShopCard(
            order,
            shop,
            showConfirmButtons: showConfirmButtons,
          ),
        ],
      ],
    );
  }

  Widget _buildShoppingShopCard(
    CaptainOrderEntity order,
    CaptainShopDetail shop, {
    required bool showConfirmButtons,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.inactive, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: AppColors.primaryGlow,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${shop.shopSequence}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.shopName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      shop.items.length == 1
                          ? 'منتج واحد'
                          : '${shop.items.length} منتجات',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (shop.isPrepared) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.green.shade300),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 13,
                              color: Colors.green.shade700,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'جاهز للاستلام من المتجر',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Builder(
                builder: (context) {
                  final storesState = context.watch<ShopStoresCubit?>()?.state;
                  final storePhone = storesState != null
                      ? storesState.whatsappFor(shop.shopName)
                      : _captainStoreLookup().whatsappForStore(shop.shopName);
                  if (storePhone == null || storePhone.trim().isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Semantics(
                      button: true,
                      label: 'مشاركة القائمة عبر واتساب',
                      child: IconButton(
                        tooltip: 'مشاركة عبر واتساب',
                        onPressed: () => _openWhatsAppForStore(storePhone, order, shop),
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        padding: const EdgeInsets.all(6),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primaryGlow,
                        ),
                        icon: const Icon(
                          Icons.share_rounded,
                          color: AppColors.primaryDark,
                          size: 18,
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (showConfirmButtons) ...[
                const SizedBox(width: 8),
                _buildShopConfirmButton(order, shop),
              ],
            ],
          ),
          for (final item in shop.items) _buildShoppingItemTile(shop, item),
          if (shop.paidAmount != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'المدفوع: ${_formatPaidAmount(shop.paidAmount!)} ج.م',
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildShoppingItemTile(CaptainShopDetail shop, CaptainShopItem item) {
    final hasImage = item.imgUrl != null && item.imgUrl!.trim().isNotEmpty;
    final isPrescription =
        item.itemName == 'شراء الأدوية حسب الروشتة' ||
        (item.imgUrl?.contains('/temp-prescriptions/') ?? false);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProductThumbnail(
            imageUrl: item.imgUrl,
            category: shop.shopName,
            size: isPrescription ? 56 : 44,
            borderRadius: 10,
            enableFullScreenOnTap: true,
            fullScreenTitle: item.itemName,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.itemName,
                  softWrap: true,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatQuantity(item.quantity)} ${item.unit}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (hasImage) ...[
                  const SizedBox(height: 3),
                  Text(
                    isPrescription ? 'اضغط على صورة الروشتة للتكبير' : 'اضغط على الصورة للتكبير',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShopConfirmButton(
    CaptainOrderEntity order,
    CaptainShopDetail shop,
  ) {
    if (_isShopCollected(shop)) {
      final hasAmount =
          shop.paidAmount != null && shop.paidAmount!.trim().isNotEmpty;
      return Semantics(
        button: true,
        label: hasAmount ? 'تعديل المبلغ المدفوع' : 'إضافة المبلغ المدفوع',
        child: TextButton.icon(
          onPressed: () => _confirmShop(order.id, shop),
          icon: const Icon(Icons.check_circle, size: 16),
          label: const Text('تم التجميع'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primaryDark,
            backgroundColor: AppColors.primaryGlow,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            textStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    final isConfirming = _confirmingShops.contains(shop.shopSequence);
    return ElevatedButton(
      onPressed: isConfirming ? null : () => _confirmShop(order.id, shop),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: AppColors.white,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      child: isConfirming
          ? const SizedBox(
              height: 14,
              width: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.white,
              ),
            )
          : const Text('تم', textAlign: TextAlign.center),
    );
  }

  bool _isShopCollected(CaptainShopDetail shop) =>
      shop.status == 'COMPLETED' || _collectedShops.contains(shop.shopSequence);


  String _formatPaidAmount(String value) {
    try {
      return centsMoney(moneyCents(value));
    } on FormatException {
      return value;
    }
  }

  Widget _cardContainer(Widget child) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.inactive, width: 1),
    ),
    child: child,
  );

  /// Card 1 — نوع الشحن + من/إلى (external) أو عنوان المستلم (internal).
  Widget _buildShippingTypeCard(CaptainOrderEntity order) {
    final isExternal = order.shippingType == 'EXTERNAL';
    return _cardContainer(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'نوع الشحن: ${isExternal ? 'خارجي' : 'داخلي'}',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (isExternal) ...[
            _buildRouteRow(title: 'من', value: order.from ?? 'غير محدد'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11.0),
              child: Container(height: 20, width: 2, color: AppColors.inactive),
            ),
            _buildRouteRow(title: 'إلى', value: order.to ?? 'غير محدد'),
          ] else
            _buildRouteRow(
              title: 'عنوان المستلم',
              value: order.address ?? 'غير محدد',
            ),
        ],
      ),
    );
  }

  /// Card 2 — رقم الطلب / [نوع الطرد للداخلي] / سعر التوصيل / سعر التحصيل / حالة الطلب / الملاحظات.
  Widget _buildShippingInfoCard(CaptainOrderEntity order) {
    final isInternal = order.shippingType != 'EXTERNAL';
    return _cardContainer(
      Column(
        children: [
          _buildInfoRow('رقم الطلب', order.formattedOrderId),
          if (isInternal && _hasValue(order.shipmentType)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('نوع الطرد', order.shipmentType!),
          ],
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'سعر التوصيل',
            '${order.deliveryCost.toStringAsFixed(2)} ج.م',
            isHighlight: true,
          ),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'سعر التحصيل',
            '${order.collectedPrice.toStringAsFixed(2)} ج.م',
            isHighlight: true,
          ),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'حالة الطلب',
            order.isInProgress ? 'قيد التوصيل' : 'قيد الانتظار',
          ),
          if (_hasValue(order.notes)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('ملاحظات', order.notes!, fullWidth: true),
          ],
        ],
      ),
    );
  }

  Widget _buildReceiverInfoCard(CaptainOrderEntity order) {
    return _cardContainer(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'بيانات المستلم',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            'اسم المستلم',
            _hasValue(order.receiverName) ? order.receiverName : 'غير محدد',
          ),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'رقم المستلم',
            _hasValue(order.receiverPhone) ? order.receiverPhone : 'غير محدد',
            isLtr: true,
            callPhoneNumber: _hasValue(order.receiverPhone) ? order.receiverPhone : null,
          ),
          if (_hasValue(order.serviceAreaName)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('المنطقة', order.serviceAreaName!),
          ],
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'العنوان',
            _hasValue(order.address) ? order.address! : 'غير محدد',
            fullWidth: true,
          ),
          if (order.orderLocation != null) ...[
            const SizedBox(height: 12),
            OrderLocationMapButton(location: order.orderLocation!),
          ],
        ],
      ),
    );
  }

  /// Card 3 — اسم/رقم المستلم (قابل للاتصال) + اسم/رقم الراسل (قابل للاتصال).
  Widget _buildContactCard(CaptainOrderEntity order) {
    return _cardContainer(
      Column(
        children: [
          if (_hasValue(order.senderName))
            _buildInfoRow('اسم الراسل', order.senderName!),
          if (_hasValue(order.senderPhone)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'رقم الراسل',
              order.senderPhone!,
              isLtr: true,
              callPhoneNumber: order.senderPhone!,
            ),
          ],
          if (_hasValue(order.senderAddress)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'عنوان الراسل',
              order.senderAddress!,
              fullWidth: true,
            ),
          ],
          if (_hasValue(order.receiverName)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('اسم المستلم', order.receiverName),
          ],
          if (_hasValue(order.receiverPhone)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'رقم المستلم',
              order.receiverPhone,
              isLtr: true,
              callPhoneNumber: order.receiverPhone,
            ),
          ],
          if (_hasValue(order.address)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('عنوان المستلم', order.address!, fullWidth: true),
          ],
          if (order.orderLocation != null) ...[
            const Divider(height: 24, color: AppColors.inactive),
            OrderLocationMapButton(location: order.orderLocation!),
          ],
        ],
      ),
    );
  }


  Future<void> _openWhatsAppForStore(String phoneNumber, CaptainOrderEntity order, CaptainShopDetail shop) async {
    final digits = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final international = digits.startsWith('0') ? '2$digits' : digits;

    final buffer = StringBuffer();
    buffer.writeln('ع السريع بيلا ${order.formattedOrderId}');
    buffer.writeln('------------------------');
    String? prescriptionUrl;
    for (final item in shop.items) {
      buffer.writeln('• ${_formatQuantity(item.quantity)}x ${item.itemName}');
      final url = item.imgUrl?.trim();
      final isPrescription =
          item.itemName == 'شراء الأدوية حسب الروشتة' ||
          (url?.contains('/temp-prescriptions/') ?? false);
      if (isPrescription && url != null && url.isNotEmpty) {
        prescriptionUrl ??= url;
      }
    }
    final text = buffer.toString().trim();

    if (prescriptionUrl != null) {
      try {
        final file = await AppImageCacheManager.active.getSingleFile(prescriptionUrl);
        await _whatsappShareChannel.invokeMethod<void>('sharePrescription', {
          'phoneNumber': international,
          'imagePath': file.path,
          'text': text,
        });
        return;
      } catch (_) {
        // Fall back to the store chat with the prescription link if direct
        // WhatsApp image sharing is unavailable on this platform/device.
      }
    }

    final fallbackText = prescriptionUrl != null ? '$text\n$prescriptionUrl' : text;
    final url = Uri.parse(
      'https://wa.me/$international?text=${Uri.encodeComponent(fallbackText)}',
    );
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Widget _buildRouteRow({required String title, required String value}) {
    return Row(
      children: [
        const Icon(
          Icons.location_on_rounded,
          color: AppColors.primary,
          size: 24,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }


  Widget _buildInfoRow(
    String title,
    String value, {
    bool isLtr = false,
    bool isHighlight = false,
    String? callPhoneNumber,
    bool fullWidth = false,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            fullWidth ||
            constraints.maxWidth < 420 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        final label = Text(
          title,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        );
        final content = Row(
          children: [
            Expanded(
              child: Text(
                value,
                textAlign: stacked ? TextAlign.start : TextAlign.left,
                textDirection: isLtr || (fullWidth && !_looksArabic(value))
                    ? TextDirection.ltr
                    : TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: isHighlight ? 18 : 14,
                  fontWeight: FontWeight.bold,
                  color: isHighlight
                      ? AppColors.primaryDark
                      : AppColors.textPrimary,
                ),
              ),
            ),
            if (callPhoneNumber != null) ...[
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'اتصال',
                onPressed: () => _call(callPhoneNumber),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primaryGlow,
                ),
                icon: const Icon(
                  Icons.call_rounded,
                  color: AppColors.primaryDark,
                  size: 20,
                ),
              ),
            ],
          ],
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [label, const SizedBox(height: 6), content],
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              Flexible(child: label),
              const SizedBox(width: 12),
              Expanded(child: content),
            ],
          ),
        );
      },
    );
  }
}
