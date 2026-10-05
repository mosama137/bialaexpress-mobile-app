import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../driver_home/data/collected_shops_store.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import '../../../driver_home/domain/usecases/confirm_shop_collected_usecase.dart';
import '../../../driver_home/domain/usecases/mark_order_on_the_way_usecase.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';
import '../widgets/captain_shipments_card.dart';

class ActiveOrderDetailsScreen extends StatefulWidget {
  final String orderId;

  const ActiveOrderDetailsScreen({super.key, required this.orderId});

  @override
  State<ActiveOrderDetailsScreen> createState() =>
      _ActiveOrderDetailsScreenState();
}

class _ActiveOrderDetailsScreenState extends State<ActiveOrderDetailsScreen> {
  final _collectedShopsStore = getIt<CollectedShopsStore>();
  final _confirmShopCollected = getIt<ConfirmShopCollectedUseCase>();
  final _markOnTheWay = getIt<MarkOrderOnTheWayUseCase>();
  late final Set<int> _collectedShops = _collectedShopsStore.read(
    int.tryParse(widget.orderId) ?? 0,
  );
  final Set<int> _confirmingShops = {};
  bool _markingOnTheWay = false;

  Future<void> _confirmOnTheWay(BuildContext context, int orderId) async {
    setState(() => _markingOnTheWay = true);
    final result = await _markOnTheWay();
    if (!mounted) return;
    switch (result) {
      case Success():
        if (context.mounted) {
          context.push('/driver/order_details/$orderId/complete');
        }
      case Failure(message: final message):
        if (!context.mounted) return;
        final cubit = context.read<DriverSessionCubit>();
        await cubit.reconcileActiveOrder(orderId);
        // This method's `context` is its own parameter, not State.context, so
        // the parameter is what has to still be mounted here.
        if (!context.mounted) return;
        AppSnackbar.error(context, message);
    }
    if (mounted) setState(() => _markingOnTheWay = false);
  }

  Future<void> _confirmShop(int orderIntId, CaptainShopDetail shop) async {
    if (_collectedShops.contains(shop.shopSequence) ||
        _confirmingShops.contains(shop.shopSequence)) {
      return;
    }

    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد استلام الطلب',
      message: 'هل تم استلام الطلب من ${shop.shopName}؟',
      primaryLabel: 'تأكيد',
      secondaryLabel: 'تراجع',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _confirmingShops.add(shop.shopSequence));
    final result = await _confirmShopCollected(shop.id);
    if (!mounted) return;

    switch (result) {
      case Success():
        setState(() => _collectedShops.add(shop.shopSequence));
        _collectedShopsStore.toggle(orderIntId, shop.shopSequence, true);
      case Failure(message: final message):
        if (!context.mounted) return;
        final cubit = context.read<DriverSessionCubit>();
        await cubit.reconcileActiveOrder(orderIntId);
        if (!mounted) return;
        AppSnackbar.error(context, message);
    }
    if (mounted) setState(() => _confirmingShops.remove(shop.shopSequence));
  }

  Future<void> _confirmDeliver(
    BuildContext context, {
    required bool isExternalShipping,
  }) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تسليم الطلب',
      message: isExternalShipping
          ? 'هل أنت متأكد من إتمام تسليم هذا الطلب للمكتب؟'
          : 'هل أنت متأكد من إتمام تسليم هذا الطلب للعميل؟',
      primaryLabel: 'تم التسليم',
      secondaryLabel: 'تراجع',
    );
    if (confirmed != true || !context.mounted) return;
    context.read<DriverSessionCubit>().completeActiveOrder();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final orderId = widget.orderId;
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'تفاصيل الطلب',
          style: TextStyle(
            fontFamily: 'Cairo',
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: AppContent(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: BlocBuilder<DriverSessionCubit, DriverSessionState>(
            builder: (context, state) {
              final order = context.read<DriverSessionCubit>().getOrderById(
                orderId,
              );

              if (order == null) {
                // Keep the scroll shell mounted if a refresh removes the order.
                return Column(
                  children: [
                    Expanded(
                      child: AppRefreshIndicator(
                        onRefresh: () =>
                            context.read<DriverSessionCubit>().refreshNow(),
                        slivers: const [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: Text(
                                'الطلب غير موجود',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }

              final isActive = state.activeOrder?.id == order.id;
              // `availableOffer` and `activeOrder` are meant to be mutually
              // exclusive, but a re-offered order (reassigned back to this
              // captain under the same id) can briefly leave both set to the
              // same id across a poll tick. When that happens, treat it as the
              // real active order, not an offer to accept/reject again —
              // showing Accept/Decline on an order the captain already holds
              // is the confusing, wrong screen.
              final isOffer = state.availableOffer?.id == order.id && !isActive;
              final isAccepting =
                  state is DriverSessionReady && state.isAccepting;
              // Full route/receiver/shop details only reveal once the captain has
              // accepted — a pending offer only shows what's needed to decide.
              final showFullDetails = !isOffer;
              // Shopping orders in progress go through a second confirm-and-deliver
              // page (OrderCompletionScreen / OrderInfoCard) that repeats the same
              // order id/cost/type/status/receiver/notes fields — don't show them
              // twice, this page keeps only the route + shop checklist.
              final hideInfoCardForSecondPage =
                  isActive && order.type == CaptainOrderType.shopping;

              return Column(
                children: [
                  Expanded(
                    child: AppRefreshIndicator(
                      onRefresh: () =>
                          context.read<DriverSessionCubit>().refreshNow(),
                      slivers: [
                        SliverList.list(
                          children: [
                            const SizedBox(height: 16),

                            if (showFullDetails && order.hasShipments)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: CaptainShipmentsCard(order: order),
                              ),

                            // Shipping: type+route card, hidden until the captain accepts.
                            if (showFullDetails &&
                                !order.hasShipments &&
                                order.type == CaptainOrderType.shipping) ...[
                              _buildShippingTypeCard(order),
                              const SizedBox(height: 16),
                              _buildShippingInfoCard(order),
                              const SizedBox(height: 16),
                              _buildContactCard(order),
                              const SizedBox(height: 16),
                            ],

                            // Shopping: receiver/sender contact surfaces immediately
                            // after accept (not deferred to the completion page) so
                            // the captain can call them while still collecting.
                            if (isActive &&
                                order.type == CaptainOrderType.shopping) ...[
                              _buildContactCard(order),
                              const SizedBox(height: 16),
                            ],

                            // Delivery Info — order id/cost/type/status always shown;
                            // receiver identity only once accepted. Skipped for
                            // in-progress shopping orders (repeated on the second
                            // confirm-and-deliver page) and for accepted shipping
                            // orders (already covered by the dedicated card above).
                            if (!hideInfoCardForSecondPage &&
                                !(showFullDetails &&
                                    order.type ==
                                        CaptainOrderType.shipping)) ...[
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.inactive,
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    _buildInfoRow(
                                      'رقم الطلب',
                                      order.formattedOrderId,
                                    ),
                                    const Divider(
                                      height: 24,
                                      color: AppColors.inactive,
                                    ),
                                    if (showFullDetails) ...[
                                      _buildInfoRow(
                                        'المكسب المتوقع',
                                        '${order.deliveryCost.toStringAsFixed(2)} ج.م',
                                        isHighlight: true,
                                      ),
                                      const Divider(
                                        height: 24,
                                        color: AppColors.inactive,
                                      ),
                                    ],
                                    _buildInfoRow(
                                      'نوع الطلب',
                                      order.type == CaptainOrderType.shopping
                                          ? 'طلبات الكشك'
                                          : 'شحنة',
                                    ),
                                    if (order.hasShipments) ...[
                                      _buildInfoRow(
                                        'عدد الشحنات',
                                        CaptainShipment.arabicNumber(
                                          order.shipments.length,
                                        ),
                                      ),
                                      _buildInfoRow(
                                        'المركبة',
                                        order.vehicleLabel,
                                      ),
                                    ],
                                    const Divider(
                                      height: 24,
                                      color: AppColors.inactive,
                                    ),
                                    _buildInfoRow(
                                      'حالة الطلب',
                                      order.isInProgress
                                          ? 'قيد التوصيل'
                                          : 'قيد الانتظار',
                                    ),
                                    if (showFullDetails) ...[
                                      if (_hasValue(order.senderName)) ...[
                                        const Divider(
                                          height: 24,
                                          color: AppColors.inactive,
                                        ),
                                        _buildInfoRow(
                                          'اسم الراسل',
                                          order.senderName!,
                                        ),
                                      ],
                                      if (_hasValue(order.senderPhone)) ...[
                                        const Divider(
                                          height: 24,
                                          color: AppColors.inactive,
                                        ),
                                        _buildInfoRow(
                                          'رقم هاتف الراسل',
                                          order.senderPhone!,
                                          isLtr: true,
                                          callPhoneNumber: order.senderPhone!,
                                        ),
                                      ],
                                      if (_hasValue(order.receiverName)) ...[
                                        const Divider(
                                          height: 24,
                                          color: AppColors.inactive,
                                        ),
                                        _buildInfoRow(
                                          'اسم المستلم',
                                          order.receiverName,
                                        ),
                                      ],
                                      if (_hasValue(order.receiverPhone)) ...[
                                        const Divider(
                                          height: 24,
                                          color: AppColors.inactive,
                                        ),
                                        _buildInfoRow(
                                          'رقم هاتف المستلم',
                                          order.receiverPhone,
                                          isLtr: true,
                                          callPhoneNumber: order.receiverPhone,
                                        ),
                                      ],
                                      if (_hasValue(order.notes)) ...[
                                        const Divider(
                                          height: 24,
                                          color: AppColors.inactive,
                                        ),
                                        _buildInfoRow(
                                          'ملاحظات',
                                          order.notes!,
                                          fullWidth: true,
                                        ),
                                      ],
                                    ],
                                  ],
                                ),
                              ),
                            ],

                            // Notes are otherwise deferred to the second
                            // confirm-and-deliver page along with the rest of
                            // the info card — but a client's handling
                            // instructions need to be visible immediately after
                            // accept, not just once every shop is collected.
                            if (hideInfoCardForSecondPage &&
                                _hasValue(order.notes)) ...[
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.inactive,
                                    width: 1,
                                  ),
                                ),
                                child: _buildInfoRow(
                                  'ملاحظات',
                                  order.notes!,
                                  fullWidth: true,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],

                            if (showFullDetails) ...[
                              if (order.type == CaptainOrderType.shopping &&
                                  order.shoppingDetails != null) ...[
                                const SizedBox(height: 16),
                                _buildShoppingDetails(
                                  order,
                                  order.shoppingDetails!,
                                  showConfirmButtons: isActive,
                                ),
                              ],
                            ] else
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16),
                                child: Padding(
                                  padding: EdgeInsets.only(top: 16),
                                  child: Text(
                                    'باقي تفاصيل الطلب (العنوان، بيانات المستلم، والمتاجر/الشحنة) تظهر بعد قبول الطلب',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),

                            const SizedBox(height: 16),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Bottom Action Area
                  if (isOffer || (isActive && !order.hasShipments))
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.black.withValues(alpha: 0.05),
                            blurRadius: 10,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        child: isOffer
                            ? Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: isAccepting
                                          ? null
                                          : () {
                                              context
                                                  .read<DriverSessionCubit>()
                                                  .declineCurrentOffer();
                                              context.pop();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                        ),
                                        side: const BorderSide(
                                          color: AppColors.olive,
                                          width: 1,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: const Text(
                                        'رفض',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 16,
                                          color: AppColors.olive,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: isAccepting
                                          ? null
                                          // Stay on this page after accepting — it re-renders
                                          // with the full accepted-order view automatically.
                                          : () {
                                              // A re-offered order (e.g. reassigned back to
                                              // this captain) reuses the same id — clear any
                                              // shop-collected marks from the previous accept
                                              // cycle so collection starts fresh.
                                              _collectedShopsStore.clear(
                                                int.tryParse(orderId) ?? 0,
                                              );
                                              setState(() {
                                                _collectedShops.clear();
                                                _confirmingShops.clear();
                                              });
                                              context
                                                  .read<DriverSessionCubit>()
                                                  .acceptCurrentOffer();
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: isAccepting
                                          ? const SizedBox(
                                              height: 20,
                                              width: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: AppColors.white,
                                              ),
                                            )
                                          : const Text(
                                              'قبول الطلب',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.white,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              )
                            : _buildActiveOrderButton(context, order),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildActiveOrderButton(
    BuildContext context,
    CaptainOrderEntity order,
  ) {
    final isShopping =
        order.type == CaptainOrderType.shopping &&
        order.shoppingDetails != null;
    final allCollected =
        !isShopping ||
        order.shoppingDetails!.shops.every(
          (shop) => _collectedShops.contains(shop.shopSequence),
        );

    if (isShopping) {
      return ElevatedButton(
        onPressed: allCollected && !_markingOnTheWay
            ? () => _confirmOnTheWay(context, order.id)
            : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          disabledBackgroundColor: AppColors.inactive,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _markingOnTheWay
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.white,
                ),
              )
            : Text(
                allCollected
                    ? 'تم تجميع الطلب'
                    : 'حدد كل الأماكن كمُجمَّعة أولاً',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.white,
                ),
              ),
      );
    }

    final isExternalShipping =
        order.type == CaptainOrderType.shipping &&
        order.shippingType == 'EXTERNAL';

    return ElevatedButton(
      onPressed: () =>
          _confirmDeliver(context, isExternalShipping: isExternalShipping),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        isExternalShipping ? 'تم التسليم للمكتب' : 'تم التسليم للعميل',
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppColors.white,
        ),
      ),
    );
  }

  Widget _buildShoppingDetails(
    CaptainOrderEntity order,
    CaptainShoppingDetails details, {
    required bool showConfirmButtons,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.inactive, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'تفاصيل الطلب (${details.shopCount} متجر)',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          for (final shop in details.shops) ...[
            const Divider(height: 24, color: AppColors.inactive),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGlow,
                    borderRadius: BorderRadius.circular(8),
                  ),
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
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shop.shopName,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (showConfirmButtons) _buildShopConfirmButton(order, shop),
              ],
            ),
            for (final item in shop.items)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 32),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.itemName,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      '${_formatQuantity(item.quantity)} ${item.unit}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildShopConfirmButton(
    CaptainOrderEntity order,
    CaptainShopDetail shop,
  ) {
    if (_collectedShops.contains(shop.shopSequence)) {
      return const Chip(
        avatar: Icon(Icons.check_circle, color: AppColors.primary, size: 18),
        label: Text(
          'تم التجميع',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
          ),
        ),
        backgroundColor: AppColors.primaryGlow,
        side: BorderSide.none,
      );
    }

    final isConfirming = _confirmingShops.contains(shop.shopSequence);
    return ElevatedButton(
      onPressed: isConfirming ? null : () => _confirmShop(order.id, shop),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
          : const Text(
              'تأكيد التجميع',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.white,
              ),
            ),
    );
  }

  static bool _hasValue(String? value) =>
      value != null && value.trim().isNotEmpty && value.trim() != '-';

  String _formatQuantity(double quantity) =>
      quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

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
        ],
      ),
    );
  }

  static Future<void> _call(String phoneNumber) =>
      launchUrl(Uri(scheme: 'tel', path: phoneNumber));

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

  static final _arabicRegex = RegExp(r'[؀-ۿ]');
  static bool _looksArabic(String value) => _arabicRegex.hasMatch(value);

  Widget _buildInfoRow(
    String title,
    String value, {
    bool isLtr = false,
    bool isHighlight = false,
    String? callPhoneNumber,
    bool fullWidth = false,
  }) {
    // Long free-text (notes) squeezed next to its label wraps into a narrow
    // one-word-per-line column — stack label above value across the full
    // card width instead.
    if (fullWidth) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            textDirection: _looksArabic(value)
                ? TextDirection.rtl
                : TextDirection.ltr,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      );
    }
    // Minimum height so short rows line up the same, but long values (notes)
    // can still wrap and grow the row instead of overflowing.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.max,
              children: [
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.left,
                    textDirection: isLtr
                        ? TextDirection.ltr
                        : TextDirection.rtl,
                    softWrap: true,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: isHighlight ? 18 : 14,
                      fontWeight: FontWeight.bold,
                      color: isHighlight
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                if (callPhoneNumber != null) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => _call(callPhoneNumber),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryGlow,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.call_rounded,
                        color: AppColors.primaryDark,
                        size: 14,
                      ),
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
}
