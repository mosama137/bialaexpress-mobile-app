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
import '../widgets/order_location_map_button.dart';

part 'active_order_details_cards_part.dart';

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
}
