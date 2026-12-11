part of 'order_details_screen.dart';

extension _OrderDetailsSections on _OrderDetailsScreenState {
  List<Widget> _buildFlatSummary(HistoryOrder order) {
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: AppColors.olive,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'الحالة: ${order.status}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'تفاصيل إضافية غير متاحة لهذا الطلب',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                color: AppColors.olive,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildShippingDetails(
    ShippingOrderDetails d,
    String date, {
    bool pending = false,
  }) {
    final senderRows = <_InfoRowData>[
      if (d.senderName != null)
        (label: 'الاسم', value: d.senderName!, phone: null),
      if (d.senderPhone != null)
        (label: 'رقم الهاتف', value: d.senderPhone!, phone: d.senderPhone),
      if (d.senderAddress != null && d.senderAddress!.isNotEmpty)
        (label: 'العنوان', value: d.senderAddress!, phone: null),
    ];
    final receiverRows = <_InfoRowData>[
      (label: 'الاسم', value: d.receiverName, phone: null),
      (label: 'رقم الهاتف', value: d.receiverPhone, phone: d.receiverPhone),
      (
        label: d.address != null ? 'العنوان' : 'المسار',
        value: d.address ?? 'من ${d.routeFrom} إلى ${d.routeTo}',
        phone: null,
      ),
    ];

    if (d.shipments.isNotEmpty) {
      return [
        if (pending) ...[
          const ShipmentNumberingReminder(),
          const SizedBox(height: 14),
        ],
        if (senderRows.isNotEmpty) ...[
          _sectionCard(
            title: 'بيانات الراسل المشتركة',
            icon: Icons.person_outline_rounded,
            rows: senderRows,
          ),
          const SizedBox(height: 14),
        ],
        _sectionCard(
          title: 'بيانات الطلب',
          icon: Icons.local_shipping_outlined,
          rows: [
            (
              label: 'المركبة',
              value: shippingVehicleLabel(d.vehicleType ?? ''),
              phone: null,
            ),
            (
              label: 'إجمالي مبالغ التحصيل المطلوبة (ليس إثبات سداد)',
              value: '${centsMoney(d.collectionTotalCents)} ج.م',
              phone: null,
            ),
            (label: 'تاريخ الطلب', value: date, phone: null),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primaryFaintTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primaryLightTint),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تم توصيل ${d.shipments.where((s) => s.isCompleted).length} من ${d.shipments.length}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
              if (!d.workflow.isLegacy)
                Text(
                  d.workflow.label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              if (d.workflow.phase == 'RETURNS')
                Text(
                  'الإرجاع إلى عنوان الراسل الأصلي: ${d.senderAddress ?? 'غير محدد'}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.busy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        for (final child in d.shipments)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: InternalShipmentCard(
              shipment: child,
              workflow: d.workflow,
              parentStatus: d.parentStatus,
              action: TextButton.icon(
                onPressed: () => _call(child.receiverPhone),
                icon: const Icon(Icons.call_outlined),
                label: const Text(
                  'اتصال بالمستلم',
                  style: TextStyle(fontFamily: 'Cairo'),
                ),
              ),
            ),
          ),
      ];
    }

    final shippingRows = <_InfoRowData>[
      if (d.shipmentType != null)
        (label: 'نوع الشحنة', value: d.shipmentType!, phone: null),
      if (d.notes != null && d.notes!.isNotEmpty)
        (label: 'ملاحظات', value: d.notes!, phone: null),
      if (d.collectionPrice != null)
        (
          label: 'سعر التحصيل',
          value: '${d.collectionPrice!.toStringAsFixed(2)} ج.م',
          phone: null,
        ),
      (label: 'تاريخ الطلب', value: date, phone: null),
    ];

    return [
      if (senderRows.isNotEmpty) ...[
        _sectionCard(
          title: 'بيانات الراسل',
          icon: Icons.person_outline_rounded,
          rows: senderRows,
        ),
        const SizedBox(height: 14),
      ],
      _sectionCard(
        title: 'بيانات المستلم',
        icon: Icons.person_pin_circle_outlined,
        rows: receiverRows,
        rowKey: (i) => i == 1 ? _receiverCallButtonKey : null,
      ),
      const SizedBox(height: 14),
      _sectionCard(
        title: 'بيانات الشحنة',
        icon: Icons.inventory_2_outlined,
        rows: shippingRows,
      ),
    ];
  }

  List<Widget> _buildShoppingDetails(
    ShoppingOrderDetails d,
    double deliveryCost,
  ) {
    final receiverRows = <_InfoRowData>[
      (label: 'الاسم', value: d.receiverName, phone: null),
      (label: 'رقم الهاتف', value: d.receiverPhone, phone: d.receiverPhone),
      (label: 'العنوان', value: d.address, phone: null),
    ];

    return [
      // Places & items cards (styled cleanly like StoreOrderDetailsScreen items card)
      for (final place in d.places)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primaryFaintTint,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.storefront_outlined,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        place.name,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (place.status != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _buildShopStatusChip(place.status!),
                  ),
                ],
                if (place.items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  for (int i = 0; i < place.items.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 16, color: AppColors.border),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: ProductThumbnail(
                            imageUrl: place.items[i].imgUrl,
                            category: place.category ?? place.name,
                            size: place.items[i].isPrescription ? 56 : 50,
                            borderRadius: 11,
                            fit: BoxFit.cover,
                            enableFullScreenOnTap: true,
                            fullScreenTitle: place.items[i].name,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                place.items[i].name,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryFaintTint,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '×${place.items[i].formattedQuantity} ${place.items[i].unit}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ),
                              if (place.items[i].isPrescription &&
                                  (place.items[i].imgUrl?.trim().isNotEmpty ??
                                      false)) ...[
                                const SizedBox(height: 4),
                                const Text(
                                  'اضغط على الصورة للتكبير',
                                  style: TextStyle(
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
                  ],
                ],
                if (place.paidAmount != null &&
                    place.paidAmount!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFaintTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      children: [
                        const Text(
                          'المدفوع في المتجر',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        Text(
                          '${_formatPaidAmount(place.paidAmount!)} ج.م',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

      // Receiver card
      _sectionCard(
        title: 'بيانات المستلم',
        icon: Icons.person_pin_circle_outlined,
        rows: receiverRows,
        rowKey: (i) => i == 1 ? _receiverCallButtonKey : null,
      ),
      const SizedBox(height: 14),

      // Totals card
      _buildShoppingTotalsCard(d, deliveryCost),
    ];
  }

  String _formatPaidAmount(String value) {
    try {
      return centsMoney(moneyCents(value));
    } on FormatException {
      return value;
    }
  }

  Widget _buildShoppingTotalsCard(
    ShoppingOrderDetails details,
    double deliveryCost,
  ) {
    final paid = details.paidTotalCents;
    int delivery;
    int? total;
    try {
      delivery = moneyCents(deliveryCost.toStringAsFixed(2));
      total = paid == null ? null : paid + delivery;
    } on FormatException {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryFaintTint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primaryLightTint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ملخص المشتريات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(height: 10),
          _totalsRow(
            'قيمة المشتريات',
            paid == null ? 'غير مسجل' : '${centsMoney(paid)} ج.م',
          ),
          _totalsRow('تكلفة التوصيل', '${centsMoney(delivery)} ج.م'),
          const Divider(height: 20, color: AppColors.primaryLightTint),
          _totalsRow(
            'الإجمالي شامل التوصيل',
            total == null ? 'غير متاح' : '${centsMoney(total)} ج.م',
            emphasize: true,
          ),
        ],
      ),
    );
  }

  Widget _totalsRow(String label, String value, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 6,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: emphasize ? 14 : 13,
              fontWeight: emphasize ? FontWeight.bold : FontWeight.w600,
              color: emphasize
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: emphasize ? 16 : 13.5,
              fontWeight: FontWeight.bold,
              color: emphasize
                  ? AppColors.primaryDark
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShopStatusChip(String status) {
    final isCompleted = status == 'COMPLETED';
    final color = isCompleted ? AppColors.success : AppColors.busy;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isCompleted ? 'تم التجميع' : 'قيد التجميع',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: statusLabelColor(color),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<_InfoRowData> rows,
    Key? Function(int index)? rowKey,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primaryFaintTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AppColors.primaryDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          for (int i = 0; i < rows.length; i++)
            _buildInfoRow(
              rows[i],
              isLast: i == rows.length - 1,
              callButtonKey: rowKey?.call(i),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    _InfoRowData row, {
    required bool isLast,
    Key? callButtonKey,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.label,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      color: AppColors.olive,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    row.value,
                    textDirection: row.phone != null ? TextDirection.ltr : null,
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
            if (row.phone != null)
              IconButton(
                key: callButtonKey,
                tooltip: 'اتصال',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _call(row.phone!),
                icon: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLightTint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.call_rounded,
                    color: AppColors.primaryDark,
                    size: 18,
                  ),
                ),
              ),
          ],
        ),
        if (!isLast) ...[
          const SizedBox(height: 10),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildDeliveryPriceCard(double deliveryCost) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryFaintTint,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.primaryDark,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سعر التوصيل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.olive,
                  ),
                ),
                Text(
                  '${deliveryCost.toStringAsFixed(2)} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildBottomBar(BuildContext context, OrderDetailsState state) {
    if (state is! OrderDetailsSuccess || !minimumDelayElapsed) return null;
    final order = state.order;
    if (!order.canCancel || state.cachedAt != null || state.isLocalSnapshot) {
      return null;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: state.isCancelling
                  ? null
                  : () => _confirmCancelOrder(context, order),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                backgroundColor: AppColors.error.withValues(alpha: 0.04),
                side: const BorderSide(color: AppColors.errorBorder, width: 1.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: state.isCancelling
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: AppLoadingIndicator(
                        size: 18,
                        strokeWidth: 2,
                        color: AppColors.error,
                      ),
                    )
                  : const Icon(Icons.cancel_outlined, size: 19),
              label: Text(
                state.isCancelling ? 'جارٍ إلغاء الطلب...' : 'إلغاء الطلب',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerOrderProgressStrip extends StatelessWidget {
  final HistoryOrder order;

  const _CustomerOrderProgressStrip({required this.order});

  @override
  Widget build(BuildContext context) {
    final isInProgress = !order.canCancel;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          flex: 2,
          child: _ProgressNode(label: 'تم الإرسال', done: true, active: false),
        ),
        Expanded(child: _ProgressConnector(filled: isInProgress)),
        Expanded(
          flex: 2,
          child: _ProgressNode(
            label: 'قيد التنفيذ',
            done: isInProgress,
            active: !isInProgress,
          ),
        ),
        const Expanded(child: _ProgressConnector(filled: false)),
        Expanded(
          flex: 2,
          child: _ProgressNode(
            label: 'تم التوصيل',
            done: false,
            active: isInProgress,
          ),
        ),
      ],
    );
  }
}

class _ProgressNode extends StatelessWidget {
  final String label;
  final bool done;
  final bool active;

  const _ProgressNode({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final color = done
        ? AppColors.primaryDark
        : active
        ? AppColors.busy
        : AppColors.primaryMuted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: done
                ? AppColors.primaryDark
                : active
                ? AppColors.busy.withValues(alpha: 0.14)
                : AppColors.background,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.6),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 13, color: AppColors.white)
              : active
              ? Center(
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.busy,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10.5,
            fontWeight: done || active ? FontWeight.bold : FontWeight.w500,
            color: done || active ? AppColors.textPrimary : AppColors.olive,
          ),
        ),
      ],
    );
  }
}

class _ProgressConnector extends StatelessWidget {
  final bool filled;

  const _ProgressConnector({required this.filled});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2.5,
      margin: const EdgeInsets.only(top: 10, left: 2, right: 2),
      decoration: BoxDecoration(
        color: filled ? AppColors.primaryDark : AppColors.border,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _OrderDetailsSkeleton extends StatelessWidget {
  const _OrderDetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ShimmerBox(height: 92, borderRadius: 18),
            const SizedBox(height: 14),
            const ShimmerBox(height: 76, borderRadius: 18),
            const SizedBox(height: 14),
            _sectionSkeleton(rowCount: 3),
            const SizedBox(height: 14),
            _sectionSkeleton(rowCount: 2),
            const SizedBox(height: 14),
            const ShimmerBox(height: 76, borderRadius: 18),
          ],
        ),
      ),
    );
  }

  Widget _sectionSkeleton({required int rowCount}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              ShimmerBox(width: 34, height: 34, borderRadius: 10),
              SizedBox(width: 10),
              ShimmerBox(width: 110, height: 15, borderRadius: 4),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < rowCount; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            const ShimmerBox(width: 60, height: 11, borderRadius: 4),
            const SizedBox(height: 6),
            const ShimmerBox(width: 140, height: 14, borderRadius: 4),
          ],
        ],
      ),
    );
  }
}
