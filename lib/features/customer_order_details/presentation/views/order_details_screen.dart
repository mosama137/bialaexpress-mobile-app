import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../../core/widgets/network_state_view.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/widgets/internal_shipment_card.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../cubit/order_details_cubit.dart';
import '../cubit/order_details_state.dart';

typedef _InfoRowData = ({String label, String value, String? phone});

class OrderDetailsScreen extends StatefulWidget {
  final String orderId;

  const OrderDetailsScreen({super.key, required this.orderId});

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen>
    with AppTourMixin, MinimumLoadingDelay {
  // Instance fields, not module-level: a module-level GlobalKey is shared by
  // every OrderDetailsScreen that ever exists, which crashes with
  // "Duplicate GlobalKey" the moment two instances are briefly alive at once
  // (a route transition, or this screen pushed twice) — each instance now
  // owns its own keys. The receiver's phone row is unconditionally present
  // in both shipping and shopping order details, so it's always safe to
  // spotlight as the "call" example.
  final _statusChipKey = GlobalKey();
  final _receiverCallButtonKey = GlobalKey();

  bool _tourStarted = false;

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(
        backgroundColor: AppColors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        toolbarHeight:
            56.0 +
            (MediaQuery.textScalerOf(context).scale(18) - 18)
                    .clamp(0, double.infinity)
                    .toDouble() *
                4,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.textPrimary,
          ),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'تفاصيل الطلب',
          textAlign: TextAlign.center,
          maxLines: 2,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 18,
            height: 1.4,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: BlocBuilder<OrderDetailsCubit, OrderDetailsState>(
          builder: (context, state) {
            setTourAvailable(
              state is OrderDetailsSuccess && minimumDelayElapsed,
            );
            if (state is OrderDetailsLoading || !minimumDelayElapsed) {
              return const SingleChildScrollView(
                child: _OrderDetailsSkeleton(),
              );
            } else if (state is OrderDetailsSuccess) {
              final order = state.order;

              // Deferred until real data is loaded, rather than initState —
              // a first-ever visit lands on the loading state above, where
              // none of the target widgets exist yet.
              if (!_tourStarted) {
                _tourStarted = true;
                startTourOnce(
                  tourId: 'order_details_screen_tour',
                  // The receiver-phone call button only exists for
                  // shipping/shopping orders — _buildFlatSummary's fallback
                  // for unknown order types has no phone row.
                  steps: () {
                    final currentState = context
                        .read<OrderDetailsCubit>()
                        .state;
                    if (currentState is! OrderDetailsSuccess) return [];
                    final details = currentState.order.details;
                    return [
                      AppTourStep(
                        targetKey: _statusChipKey,
                        title: 'حالة الطلب',
                        description: 'من هنا تعرف حالة طلبك الحالية.',
                      ),
                      if ((details is ShippingOrderDetails &&
                              details.shipments.isEmpty) ||
                          details is ShoppingOrderDetails)
                        AppTourStep(
                          targetKey: _receiverCallButtonKey,
                          title: 'اتصل مباشرة',
                          description:
                              'اضغط على أيقونة السماعة بجانب أي رقم هاتف للاتصال مباشرة.',
                        ),
                    ];
                  },
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20.0,
                  vertical: 10.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (state.isLocalSnapshot) ...[
                      const Text(
                        'نسخة محفوظة محلياً. تعذر التحقق من الحالة الحالية.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: AppColors.textSecondary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => context
                            .read<OrderDetailsCubit>()
                            .loadOrderDetails(widget.orderId),
                        child: const Text('تحديث حالة الطلب'),
                      ),
                    ],
                    if (state.cachedAt != null) ...[
                      CachedDataBanner(
                        cachedAt: state.cachedAt!,
                        onRetry: () => context
                            .read<OrderDetailsCubit>()
                            .loadOrderDetails(widget.orderId),
                      ),
                      const SizedBox(height: 14),
                    ],
                    // Status Bento Box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20.0),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'رقم الطلب',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            order.displayLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildStatusChip(state),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (order.details is ShoppingOrderDetails)
                      ..._buildShoppingDetails(
                        order.details as ShoppingOrderDetails,
                        order.date,
                        order.totalPrice,
                      )
                    else if (order.details is ShippingOrderDetails)
                      ..._buildShippingDetails(
                        order.details as ShippingOrderDetails,
                        order.date,
                        pending:
                            order.canCancel &&
                            state.cachedAt == null &&
                            !state.isLocalSnapshot,
                      )
                    else
                      ..._buildFlatSummary(order),

                    const SizedBox(height: 14),
                    _buildDataCard(
                      label: 'سعر التوصيل',
                      value: '${order.totalPrice.toStringAsFixed(2)} ج.م',
                      icon: Icons.account_balance_wallet_rounded,
                      iconColor: AppColors.textSecondary,
                      iconBgColor: AppColors.inactive,
                      isPrice: true,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              );
            } else if (state is OrderDetailsError) {
              return SingleChildScrollView(
                child: NetworkStateView(
                  kind: NetworkViewKind.error,
                  message: state.message,
                  onRetry: () => context
                      .read<OrderDetailsCubit>()
                      .loadOrderDetails(widget.orderId),
                ),
              );
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  Widget _buildStatusChip(OrderDetailsSuccess state) {
    final color = orderStatusColor(state.order);
    return Container(
      key: _statusChipKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              state.order.status,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: statusLabelColor(color),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFlatSummary(HistoryOrder order) {
    return [
      _buildDataCard(
        label: 'الحالة',
        value: order.status,
        icon: Icons.info_outline_rounded,
        iconColor: AppColors.textSecondary,
        iconBgColor: AppColors.inactive,
      ),
      const SizedBox(height: 14),
      const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'تفاصيل إضافية غير متاحة لهذا الطلب',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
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
        if (senderRows.isNotEmpty)
          _sectionCard(
            title: 'بيانات الراسل المشتركة',
            icon: Icons.person_outline_rounded,
            rows: senderRows,
          ),
        const SizedBox(height: 14),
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
            if (d.captainName != null)
              (label: 'الكابتن', value: d.captainName!, phone: null),
            if (d.captainPhone != null)
              (
                label: 'رقم الكابتن',
                value: d.captainPhone!,
                phone: d.captainPhone,
              ),
            (label: 'تاريخ الطلب', value: date, phone: null),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'تم توصيل ${d.shipments.where((s) => s.isCompleted).length} من ${d.shipments.length}',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        if (!d.workflow.isLegacy) Text(d.workflow.label),
        if (d.workflow.phase == 'RETURNS')
          Text('الإرجاع إلى عنوان الراسل الأصلي: ${d.senderAddress ?? 'غير محدد'}'),
        for (final child in d.shipments)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: InternalShipmentCard(
              shipment: child,
              workflow: d.workflow,
              parentStatus: d.parentStatus,
              action: TextButton.icon(
                onPressed: () => _call(child.receiverPhone),
                icon: const Icon(Icons.call_outlined),
                label: const Text('اتصال بالمستلم'),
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
      if (d.captainName != null)
        (label: 'الكابتن', value: d.captainName!, phone: null),
      if (d.captainPhone != null)
        (
          label: 'رقم هاتف الكابتن',
          value: d.captainPhone!,
          phone: d.captainPhone,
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
    String date,
    double deliveryCost,
  ) {
    final receiverRows = <_InfoRowData>[
      (label: 'الاسم', value: d.receiverName, phone: null),
      (label: 'رقم الهاتف', value: d.receiverPhone, phone: d.receiverPhone),
      (label: 'العنوان', value: d.address, phone: null),
    ];
    final orderRows = <_InfoRowData>[
      if (d.captainName != null)
        (label: 'الكابتن', value: d.captainName!, phone: null),
      if (d.captainPhone != null)
        (
          label: 'رقم هاتف الكابتن',
          value: d.captainPhone!,
          phone: d.captainPhone,
        ),
      (label: 'تاريخ الطلب', value: date, phone: null),
    ];

    return [
      _sectionCard(
        title: 'بيانات المستلم',
        icon: Icons.person_pin_circle_outlined,
        rows: receiverRows,
        rowKey: (i) => i == 1 ? _receiverCallButtonKey : null,
      ),
      const SizedBox(height: 14),
      _sectionCard(
        title: 'بيانات الطلب',
        icon: Icons.receipt_long_outlined,
        rows: orderRows,
      ),
      const SizedBox(height: 14),
      for (final place in d.places)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (place.status != null) ...[
                      const SizedBox(height: 8),
                      _buildShopStatusChip(place.status!),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in place.items)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        ProductThumbnail(
                          imageUrl: item.imgUrl,
                          category: place.category ?? place.name,
                          size: item.isPrescription ? 46 : 34,
                          borderRadius: 8,
                          enableFullScreenOnTap: true,
                          fullScreenTitle: item.name,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.name} — ${item.formattedQuantity} ${item.unit}',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (item.isPrescription &&
                                  (item.imgUrl?.trim().isNotEmpty ?? false))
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
                          ),
                        ),
                      ],
                    ),
                  ),
                if (place.paidAmount != null &&
                    place.paidAmount!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      'المدفوع: ${_formatPaidAmount(place.paidAmount!)} ج.م',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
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
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryLightTint,
        borderRadius: BorderRadius.circular(16),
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
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _totalsRow(
            'قيمة المشتريات',
            paid == null ? 'غير مسجل' : '${centsMoney(paid)} ج.م',
          ),
          _totalsRow('تكلفة التوصيل', '${centsMoney(delivery)} ج.م'),
          const Divider(height: 20),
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
              fontWeight: emphasize ? FontWeight.bold : FontWeight.normal,
              color: emphasize
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: emphasize ? 16 : 13,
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
    final color = isCompleted ? AppColors.success : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80), width: 1),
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

  /// A titled group card (sender / receiver / shipping data) holding a
  /// stack of compact label-value rows — splits the flat wall of individual
  /// data cards into readable sections.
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
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.background, AppColors.white],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLightTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: AppColors.primaryDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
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
          const SizedBox(height: 14),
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
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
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
                onPressed: () => _call(row.phone!),
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLightTint,
                    shape: BoxShape.circle,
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
          const SizedBox(height: 12),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  static Future<void> _call(String phoneNumber) =>
      launchUrl(Uri(scheme: 'tel', path: phoneNumber));

  Widget _buildDataCard({
    required String label,
    required String value,
    IconData? icon,
    Color iconColor = AppColors.textSecondary,
    Color iconBgColor = AppColors.inactive,
    bool isPrice = false,
    String? callPhoneNumber,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
      decoration: BoxDecoration(
        color: AppColors.white.withAlpha(216),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: isPrice ? 24 : 14,
                    fontWeight: isPrice ? FontWeight.w900 : FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (icon != null)
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
          if (callPhoneNumber != null) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'اتصال',
              onPressed: () => _call(callPhoneNumber),
              icon: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLightTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.call_rounded,
                  color: AppColors.primaryDark,
                  size: 22,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mirrors the loaded layout's shape: the order-number bento box, then a
/// couple of section-card placeholders (sender/receiver-style groups) and
/// the delivery-price card at the bottom.
class _OrderDetailsSkeleton extends StatelessWidget {
  const _OrderDetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20.0),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: 70, height: 12, borderRadius: 4),
                  SizedBox(height: 10),
                  ShimmerBox(width: 140, height: 26, borderRadius: 4),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _sectionSkeleton(rowCount: 3),
            const SizedBox(height: 14),
            _sectionSkeleton(rowCount: 2),
            const SizedBox(height: 14),
            const ShimmerBox(height: 76, borderRadius: 16),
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              ShimmerBox(width: 32, height: 32, borderRadius: 16),
              SizedBox(width: 10),
              ShimmerBox(width: 100, height: 15, borderRadius: 4),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < rowCount; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            const ShimmerBox(width: 50, height: 11, borderRadius: 4),
            const SizedBox(height: 6),
            const ShimmerBox(width: 130, height: 14, borderRadius: 4),
          ],
        ],
      ),
    );
  }
}
