import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/cache/app_image_cache_manager.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/network/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../../../driver_home/data/collected_shops_store.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import '../../../driver_home/domain/usecases/confirm_shop_collected_usecase.dart';
import '../../../driver_home/domain/usecases/mark_order_on_the_way_usecase.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';
import '../widgets/captain_shipments_card.dart';

CaptainStoreLookup? _captainStoreLookupOverride;
const _whatsappShareChannel = MethodChannel('com.express.biala/whatsapp_share');

CaptainStoreLookup _captainStoreLookup() {
  return _captainStoreLookupOverride ?? const CaptainStoreLookupImpl();
}

@visibleForTesting
void setCaptainStoreLookupForTesting(CaptainStoreLookup? lookup) {
  _captainStoreLookupOverride = lookup;
}

abstract class CaptainStoreLookup {
  String? whatsappForStore(String name, {String? apiCategory});
}

class CaptainStoreLookupImpl implements CaptainStoreLookup {
  const CaptainStoreLookupImpl();

  @override
  String? whatsappForStore(String name, {String? apiCategory}) {
    try {
      final cubit = getIt<ShopStoresCubit>();
      return cubit.state.whatsappFor(name, apiCategory: apiCategory);
    } catch (_) {
      return null;
    }
  }
}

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

  @override
  void initState() {
    super.initState();
    try {
      getIt<ShopStoresCubit>().load();
    } catch (_) {}
  }

  Future<void> _confirmOnTheWay(BuildContext context, int orderId) async {
    setState(() => _markingOnTheWay = true);
    final result = await _markOnTheWay(orderId: orderId);
    if (!mounted) return;
    switch (result) {
      case Success():
        if (context.mounted) {
          await context.read<DriverSessionCubit>().reconcileActiveOrder(
            orderId,
          );
        }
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
    if (_confirmingShops.contains(shop.shopSequence)) return;

    final isEditing = _isShopCollected(shop);
    final paidAmount = await AppDialog.amount(
      context,
      title: isEditing ? 'تعديل المبلغ المدفوع' : 'تأكيد تجميع الطلب',
      message: 'أدخل المبلغ المدفوع في ${shop.shopName}',
      fieldLabel: 'المبلغ المدفوع في المتجر',
      initialValue: shop.paidAmount,
      primaryLabel: isEditing ? 'حفظ' : 'تأكيد',
      secondaryLabel: 'تراجع',
    );
    if (paidAmount == null || !mounted) return;

    setState(() => _confirmingShops.add(shop.shopSequence));
    final cubit = context.read<DriverSessionCubit>();
    final result = await _confirmShopCollected(shop.id, paidAmount);
    if (!mounted) return;

    switch (result) {
      case Success():
        setState(() => _collectedShops.add(shop.shopSequence));
        await _collectedShopsStore.toggle(orderIntId, shop.shopSequence, true);
        if (!mounted) return;
        await cubit.reconcileActiveOrder(orderIntId);
      case Failure(message: final message):
        if (!context.mounted) return;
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
    context.read<DriverSessionCubit>().completeActiveOrder(
      orderId: int.tryParse(widget.orderId),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final orderId = widget.orderId;
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        toolbarHeight: 56 * MediaQuery.textScalerOf(context).scale(20) / 20,
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'تفاصيل الطلب',
          maxLines: 2,
          softWrap: true,
          textAlign: TextAlign.center,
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
          child: BlocConsumer<DriverSessionCubit, DriverSessionState>(
            // Only a saved terminal snapshot proves custody has been released.
            listenWhen: (previous, current) {
              final targetId = int.tryParse(orderId);
              if (targetId == null) return false;
              return previous.isOrderActive(targetId) &&
                  !current.isOrderActive(targetId) &&
                  current.completedOrders.any(
                    (order) =>
                        order.id == targetId &&
                        order.hasShipments &&
                        order.isConfirmedTerminal,
                  );
            },
            listener: (context, state) {
              if (ModalRoute.of(context)?.isCurrent == true) {
                final completed = state.completedOrders.firstWhere(
                  (order) => order.id == int.tryParse(orderId),
                );
                if (completed.workflow.returnsConfirmedAt != null) {
                  context.go('/driver/home');
                } else {
                  context.push('/driver/order_details/$orderId/complete');
                }
              }
            },
            builder: (context, state) {
              final order = context.read<DriverSessionCubit>().getOrderById(
                orderId,
              );

              if (order == null) {
                // Keep the scroll shell mounted if a refresh removes the order.
                return AppRefreshIndicator(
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
                );
              }

              final isActive = state.isOrderActive(order.id);
              // `availableOffer` and `activeOrder` are meant to be mutually
              // exclusive, but a re-offered order (reassigned back to this
              // captain under the same id) can briefly leave both set to the
              // same id across a poll tick. When that happens, treat it as the
              // real active order, not an offer to accept/reject again —
              // showing Accept/Decline on an order the captain already holds
              // is the confusing, wrong screen.
              final isOffer = state.isOrderOffer(order.id);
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

              return AppRefreshIndicator(
                onRefresh: () =>
                    context.read<DriverSessionCubit>().refreshNow(),
                slivers: [
                  SliverList.list(
                    children: [
                      const SizedBox(height: 16),

                      if (showFullDetails && order.hasShipments)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: CaptainShipmentsCard(order: order),
                        ),
                      if (order.hasShipments &&
                          order.isConfirmedTerminal &&
                          !isActive &&
                          state.completedOrders.any(
                            (saved) => saved.id == order.id,
                          ))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: ElevatedButton(
                            onPressed: () => context.push(
                              '/driver/order_details/$orderId/complete',
                            ),
                            child: const Text('إجمالي التحصيل'),
                          ),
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

                      // Shopping: receiver info surfaces as Card 1 immediately
                      // after accept so the captain can see the name, call the phone,
                      // and see the delivery address while collecting.
                      if (isActive &&
                          order.type == CaptainOrderType.shopping) ...[
                        _buildReceiverInfoCard(order),
                        const SizedBox(height: 16),
                      ],

                      // Delivery Info — order id/cost/type/status always shown;
                      // receiver identity only once accepted. Skipped for
                      // in-progress shopping orders (repeated on the second
                      // confirm-and-deliver page) and for accepted shipping
                      // orders (already covered by the dedicated card above).
                      if (!hideInfoCardForSecondPage &&
                          !(showFullDetails &&
                              order.type == CaptainOrderType.shipping)) ...[
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16),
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
                                _buildInfoRow('المركبة', order.vehicleLabel),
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
                          margin: const EdgeInsets.symmetric(horizontal: 16),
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

                      // Keep actions in the scroll flow on short/large-text screens.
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
                            top: false,
                            child: isOffer
                                ? Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: isAccepting
                                              ? null
                                                : () {
                                                  context
                                                      .read<
                                                        DriverSessionCubit
                                                      >()
                                                      .declineCurrentOffer(
                                                        orderId: order.id,
                                                      );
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
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: const Text(
                                            'رفض',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 16,
                                              color: AppColors.textSecondary,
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
                                                      .read<
                                                        DriverSessionCubit
                                                      >()
                                                      .acceptCurrentOffer(
                                                        orderId: order.id,
                                                      );
                                                },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.primary,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: isAccepting
                                              ? const SizedBox(
                                                  height: 20,
                                                  width: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: AppColors
                                                            .primaryDeep,
                                                      ),
                                                )
                                              : const Text(
                                                  'قبول الطلب',
                                                  style: TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                    color:
                                                        AppColors.primaryDeep,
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
        order.shoppingDetails!.shops.every((shop) => _isShopCollected(shop));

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
                  color: AppColors.primaryDeep,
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
                  color: AppColors.primaryDeep,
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
          color: AppColors.primaryDeep,
        ),
      ),
    );
  }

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

  static bool _hasValue(String? value) =>
      value != null && value.trim().isNotEmpty && value.trim() != '-';

  static String _formatQuantity(double quantity) =>
      quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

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

  static Future<void> _openWhatsAppForStore(String phoneNumber, CaptainOrderEntity order, CaptainShopDetail shop) async {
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
