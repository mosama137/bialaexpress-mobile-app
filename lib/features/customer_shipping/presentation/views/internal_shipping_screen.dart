import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/services/coverage_controller.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/utils/app_regex.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../../core/widgets/internal_shipment_card.dart';
import '../../../../core/widgets/section_card.dart';
import '../../../customer_history/data/datasources/order_remote_datasource.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';

const shipmentLimitMessage = 'وصلت للحد الأقصى للشحنات في الطلب';

class _ShipmentDraft {
  final key = UniqueKey();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final notes = TextEditingController();
  final collection = TextEditingController(text: '0.00');

  Map<String, dynamic> toJson() => {
    'receiverName': name.text.trim(),
    'receiverPhone': phone.text.trim(),
    'receiverAddress': address.text.trim(),
    'notes': notes.text.trim(),
    'collectedPrice': centsMoney(moneyCents(collection.text.trim())),
  };

  void dispose() {
    for (final controller in [name, phone, address, notes, collection]) {
      controller.dispose();
    }
  }
}

class InternalShippingScreen extends StatefulWidget {
  const InternalShippingScreen({super.key});

  @override
  State<InternalShippingScreen> createState() => _InternalShippingScreenState();
}

class _InternalShippingScreenState extends State<InternalShippingScreen>
    with AppTourMixin {
  final _senderKey = GlobalKey();
  final _firstShipmentKey = GlobalKey();
  final _addShipmentKey = GlobalKey();
  final _vehicleKey = GlobalKey();
  final _promoKey = GlobalKey();
  final _submitKey = GlobalKey();
  final _form = GlobalKey<FormState>();
  final _senderName = TextEditingController();
  final _senderPhone = TextEditingController();
  final _senderAddress = TextEditingController();
  final _promo = TextEditingController();
  final _drafts = [_ShipmentDraft()];
  final _remote = getIt<OrderRemoteDataSource>();
  final _storage = getIt<StorageService>();
  final _store = getIt<OrdersHistoryStore>();
  late final int _session;
  late final StreamSubscription<PricingState> _pricingSubscription;
  int _catalogGeneration = 0;
  bool _addressEdited = false;
  bool _catalogLoading = true;
  ShippingVehicleCatalog? _catalog;
  String? _catalogError;
  String? _vehicle;
  bool _busy = false;
  bool _checkingPromo = false;
  int _promoGeneration = 0;
  int _discount = 0;
  String? _appliedPromo;
  String? _promoMessage;
  HistoryOrder? _confirmed;

  bool get _current => mounted && _session == _storage.sessionGeneration;

  void _startFormTour() => startTourOnce(
    tourId: 'internal_shipping_request_screen_tour',
    steps: () => [
      AppTourStep(
        targetKey: _senderKey,
        title: 'بيانات الراسل',
        description:
            'راجع اسم ورقم الراسل وعنوان الاستلام. البيانات دي مشتركة لكل الشحنات في الطلب.',
      ),
      AppTourStep(
        targetKey: _firstShipmentKey,
        title: 'الشحنة ١',
        description:
            'اكتب بيانات المستلم وعنوانه ووصف الشحنة. مبلغ التحصيل خاص بالشحنة دي، واكتب صفر لو مفيش تحصيل.',
      ),
      AppTourStep(
        targetKey: _addShipmentKey,
        title: 'إضافة شحنة',
        description:
            'تقدر تضيف لحد ٦ شحنات في نفس الطلب، لكل شحنة مستلم وبيانات مستقلة. تقدر تحذف الشحنات الزائدة قبل التأكيد.',
      ),
      AppTourStep(
        targetKey: _vehicleKey,
        title: 'اختيار المركبة',
        description: 'اختار مركبة من المتاح تكون مناسبة لكل الشحنات في الطلب.',
      ),
      AppTourStep(
        targetKey: _promoKey,
        title: 'كود الخصم (اختياري)',
        description:
            'لو معاك كود خصم اكتبه واضغط تطبيق، أو سيبه فاضي. الخصم على التوصيل، مش مبالغ التحصيل.',
      ),
      AppTourStep(
        targetKey: _submitKey,
        title: 'تأكيد الشحن',
        description:
            'راجع عدد الشحنات وإجمالي التوصيل والتحصيل قبل التأكيد. بعد تأكيد الطلب، رقّم كل شحنة بنفس الرقم الظاهر في تفاصيلها.',
      ),
    ],
  );

  int? get _collectionTotal {
    try {
      return _drafts.fold<int>(
        0,
        (total, draft) => total + moneyCents(draft.collection.text.trim()),
      );
    } on FormatException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _session = _storage.sessionGeneration;
    _senderName.text = _storage.getFullName() ?? '';
    _senderPhone.text = _storage.getPhoneNumber() ?? '';
    _senderAddress.text = _storage.getAddress() ?? '';
    _senderAddress.addListener(() => _addressEdited = true);
    getIt<UserProfileService>().refresh().then((updated) {
      if (updated && _current && !_addressEdited) {
        _senderAddress.text = _storage.getAddress() ?? '';
      }
    });
    final pricing = context.read<PricingCubit>();
    // Cover the initial price request, including one already started by the cubit.
    pricing.load(force: true);
    _pricingSubscription = pricing.stream.listen((state) {
      if (state is PricingLoading && _current && _confirmed == null) {
        _loadCatalog();
      }
    });
    _loadCatalog();
  }

  @override
  void dispose() {
    _pricingSubscription.cancel();
    for (final controller in [
      _senderName,
      _senderPhone,
      _senderAddress,
      _promo,
    ]) {
      controller.dispose();
    }
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    if (!_current) return;
    final generation = ++_catalogGeneration;
    setState(() {
      _catalogLoading = true;
      _catalogError = null;
    });
    try {
      final catalog = await _remote.shippingVehicles();
      if (!_current || generation != _catalogGeneration) return;
      setState(() {
        _catalog = catalog;
        if (!catalog.vehicleTypes.contains(_vehicle)) _vehicle = null;
      });
    } catch (error) {
      if (!_current || generation != _catalogGeneration) return;
      setState(() {
        _catalog = null;
        _catalogError =
            error is DioException && error.response?.statusCode == 404
            ? 'الشحن الداخلي الجديد غير متاح حاليًا'
            : 'تعذر تحميل المركبات. ${mapDioError(error)}';
      });
    } finally {
      if (_current && generation == _catalogGeneration) {
        setState(() => _catalogLoading = false);
      }
    }
  }

  void _addShipment() {
    if (_busy) return;
    if (_drafts.length == 6) {
      AppSnackbar.error(context, shipmentLimitMessage);
      return;
    }
    setState(() => _drafts.add(_ShipmentDraft()));
  }

  Future<void> _checkPromo() async {
    if (_checkingPromo || _busy) return;
    final code = _promo.text.trim().toUpperCase();
    if (code.isEmpty || code.length > 100) {
      setState(() => _promoMessage = 'أدخل كود خصم صحيح');
      return;
    }
    final generation = ++_promoGeneration;
    setState(() {
      _checkingPromo = true;
      _promoMessage = null;
    });
    try {
      final discount = await _remote.checkPromoCode(code);
      if (!_current || generation != _promoGeneration) return;
      setState(() {
        final valid = discount != null && discount >= 0 && discount <= 100;
        _discount = valid ? discount : 0;
        _appliedPromo = valid ? code : null;
        _promoMessage = valid ? 'تم تطبيق كود الخصم' : 'كود الخصم غير صالح';
      });
    } catch (error) {
      if (_current && generation == _promoGeneration) {
        setState(() => _promoMessage = mapDioError(error));
      }
    } finally {
      if (_current && generation == _promoGeneration) {
        setState(() => _checkingPromo = false);
      }
    }
  }

  Future<void> _submit(int? unitCents) async {
    if (_busy || _confirmed != null || !_current) return;
    if (!_form.currentState!.validate()) {
      AppSnackbar.error(context, 'راجع بيانات الراسل والشحنات');
      return;
    }
    if (_catalogLoading ||
        _catalog?.enabled != true ||
        _vehicle == null ||
        !_catalog!.vehicleTypes.contains(_vehicle) ||
        unitCents == null) {
      return;
    }
    if (_promo.text.trim().isNotEmpty && _appliedPromo == null) {
      AppSnackbar.error(context, 'طبّق كود الخصم أو امسحه قبل التأكيد');
      return;
    }
    final body = <String, dynamic>{
      'orderType': 'SHIPPING',
      'ShippingType': 'INTERNAL',
      'senderName': _senderName.text.trim(),
      'senderPhone': _senderPhone.text.trim(),
      'senderAddress': _senderAddress.text.trim(),
      'vehicleType': _vehicle,
      'shipments': _drafts.map((draft) => draft.toJson()).toList(),
      if (_appliedPromo != null) 'promoCode': _appliedPromo,
    };
    setState(() => _busy = true);
    var received = false;
    try {
      // This shared path obtains a new coverage decision/fix for this order.
      // No repository retry: an uncertain POST must never silently resend.
      final data = await _remote.createOrderData(body);
      received = true;
      if (!_current) return;
      final shipments = InternalShipment.parseList(data['shipments']);
      if (shipments.length != _drafts.length ||
          data['type'] != 'SHIPPING' ||
          data['vehicleType'] != body['vehicleType'] ||
          shipments.indexed.any((entry) => entry.$2.sequence != entry.$1 + 1)) {
        throw const FormatException('Invalid creation confirmation');
      }
      final price = moneyCents(data['DeliveryCost'] as String);
      final orderId = data['orderId'] as int;
      _store.addOrder(
        orderId: orderId,
        type: OrderType.shipping,
        totalPrice: price / 100,
        details: ShippingOrderDetails(
          receiverName: shipments.first.receiverName,
          receiverPhone: shipments.first.receiverPhone,
          senderName: body['senderName'] as String,
          senderPhone: body['senderPhone'] as String,
          senderAddress: body['senderAddress'] as String,
          shippingOrderId: data['shippingOrderId'] as int,
          vehicleType: data['vehicleType'] as String,
          workflow: ShipmentWorkflow.fromJson(data),
          parentStatus: 'PENDING',
          shipments: shipments,
        ),
      );
      setState(() => _confirmed = _store.detailFor(orderId));
    } catch (error) {
      if (!mounted || !_current) return;
      final code = error is DioException && error.response?.data is Map
          ? (error.response!.data as Map)['error']
          : null;
      final message = received
          ? 'تم استلام التأكيد لكن تعذر عرض التفاصيل. راجع سجل الطلبات قبل إنشاء طلب آخر.'
          : switch (code) {
              'VALIDATION_ERROR' =>
                'تعذر قبول بيانات الطلب. راجع بيانات الشحنات والمبالغ وكود الخصم.',
              'UNAVAILABLE_CAPTAINS' =>
                'تعذر تأكيد الطلب. راجع سجل الطلبات قبل المحاولة مجددًا.',
              _ => mapDioError(error),
            };
      // Closed reception is presented full-screen by CoverageCheckHost
      // after the location check; it must not also snackbar here.
      if (getIt<CoverageController>().status !=
          CoverageStatus.receptionClosed) {
        AppSnackbar.error(context, message);
      }
      if (received) {
        context.go('/customer/history');
      } else if (code == 'UNAVAILABLE_VEHICLE' ||
          code == 'INTERNAL_SHIPMENTS_DISABLED') {
        final pricing = context.read<PricingCubit>();
        if (pricing.state is PricingLoading) {
          // An active pricing load emits no new event to refresh the catalog.
          await _loadCatalog();
        } else {
          await pricing.load(force: true);
        }
      }
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  InputDecoration _inputDecoration({
    required String hintText,
    String? suffixText,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.olive),
    );
    final errorBorder = border.copyWith(
      borderSide: const BorderSide(color: AppColors.error, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      errorMaxLines: 4,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 14,
      ),
      suffixText: suffixText,
      suffixStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontWeight: FontWeight.bold,
      ),
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: AppColors.white,
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
      ),
      errorBorder: errorBorder,
      focusedErrorBorder: errorBorder,
    );
  }

  Widget _fieldLabel(String label) => Text(
    label,
    style: const TextStyle(
      fontFamily: 'Cairo',
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    ),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    required int limit,
    bool phone = false,
    bool money = false,
    int lines = 1,
    String? hintText,
    List<TextInputFormatter>? inputFormatters,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 6),
        TextFormField(
          key: ValueKey(label),
          controller: controller,
          enabled: !_busy,
          textDirection: phone || money ? TextDirection.ltr : TextDirection.rtl,
          textAlign: TextAlign.right,
          keyboardType: phone
              ? TextInputType.phone
              : money
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          minLines: 1,
          maxLines: lines,
          inputFormatters: inputFormatters,
          onChanged: money ? (_) => setState(() {}) : null,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
          decoration: _inputDecoration(
            hintText:
                hintText ??
                (phone
                    ? '01xxxxxxxxx'
                    : money
                    ? '0.00'
                    : 'أدخل $label'),
            suffixText: money ? 'ج.م' : null,
          ),
          validator: (raw) {
            final value = raw?.trim() ?? '';
            if (value.isEmpty) return 'هذا الحقل مطلوب';
            if ((phone ? raw!.length : value.length) > limit) {
              return 'النص أطول من المسموح';
            }
            if (phone && !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(value)) {
              return 'أدخل رقم هاتف صحيح';
            }
            if (money) {
              try {
                moneyCents(value);
              } catch (_) {
                return 'أدخل مبلغًا صحيحًا بحد أقصى منزلتين عشريتين';
              }
            }
            return null;
          },
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pricing = context.watch<PricingCubit>().state;
    final unitCents = pricing is PricingLoaded
        ? pricing.pricing.internal?.deliveryCostCents
        : null;
    final total = unitCents == null
        ? null
        : internalDeliveryCents(unitCents, _drafts.length, discount: _discount);
    final canSubmit =
        !_busy &&
        !_checkingPromo &&
        !_catalogLoading &&
        _catalog?.enabled == true &&
        _catalog!.vehicleTypes.isNotEmpty &&
        unitCents != null;
    final confirmed = _confirmed;
    setTourAvailable(canSubmit && confirmed == null && _current);
    if (canSubmit && confirmed == null && _current) _startFormTour();
    final collectionTotal = _collectionTotal;
    return PopScope(
      canPop: !_busy,
      child: GradientScaffold(
        appBar: AppBar(
          toolbarHeight:
              kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
          title: Text(
            confirmed == null ? 'الشحن الداخلي' : 'تم تأكيد الطلب',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          automaticallyImplyLeading: !_busy,
          actions: [
            if (confirmed == null)
              AppTourHelpButton(controller: tourController),
          ],
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: confirmed != null
              ? _confirmation(confirmed)
              : Form(
                  key: _form,
                  child: CheckoutLayout(
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionCard(
                          key: _senderKey,
                          title: 'بيانات الراسل',
                          icon: Icons.person_outline,
                          children: [
                            _field('اسم الراسل', _senderName, limit: 100),
                            _field(
                              'رقم الراسل',
                              _senderPhone,
                              limit: 20,
                              phone: true,
                            ),
                            _field(
                              'عنوان الاستلام',
                              _senderAddress,
                              limit: 255,
                              lines: 2,
                            ),
                          ],
                        ),
                        for (final entry in _drafts.indexed)
                          Padding(
                            key: entry.$2.key,
                            padding: const EdgeInsets.only(top: 16),
                            child: SectionCard(
                              key: entry.$1 == 0 ? _firstShipmentKey : null,
                              title: 'الشحنة ${shipmentNumber(entry.$1 + 1)}',
                              icon: Icons.inventory_2_outlined,
                              trailing: _drafts.length > 1
                                  ? IconButton(
                                      tooltip: 'حذف الشحنة',
                                      color: AppColors.error,
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () {
                                              if (_busy) return;
                                              setState(
                                                () => _drafts.remove(entry.$2),
                                              );
                                              // Dispose after the removed fields detach their listeners.
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback(
                                                    (_) => entry.$2.dispose(),
                                                  );
                                            },
                                      icon: const Icon(Icons.delete_outline),
                                    )
                                  : null,
                              children: [
                                _field(
                                  'اسم المستلم',
                                  entry.$2.name,
                                  limit: 100,
                                ),
                                _field(
                                  'رقم المستلم',
                                  entry.$2.phone,
                                  limit: 11,
                                  phone: true,
                                  inputFormatters: AppRegex.phoneFormatters(),
                                ),
                                _field(
                                  'عنوان المستلم',
                                  entry.$2.address,
                                  limit: 255,
                                  lines: 2,
                                ),
                                _field(
                                  'وصف الشحنة وملاحظات التوصيل',
                                  entry.$2.notes,
                                  limit: 300,
                                  lines: 2,
                                  hintText: 'صف محتوى الشحنة',
                                ),
                                _field(
                                  'مبلغ التحصيل',
                                  entry.$2.collection,
                                  limit: 11,
                                  money: true,
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: _addShipmentKey,
                          onPressed: _busy ? null : _addShipment,
                          icon: const Icon(Icons.add),
                          label: const Text('إضافة شحنة'),
                        ),
                        const SizedBox(height: 16),
                        SectionCard(
                          key: _vehicleKey,
                          title: _drafts.length == 1
                              ? 'اختار المركبة المناسبة للشحنة'
                              : 'اختار المركبة المناسبة للشحنات',
                          icon: Icons.local_shipping_outlined,
                          children: [
                            if (_catalogLoading)
                              const AppLoadingIndicator()
                            else if (_catalogError != null)
                              Text(_catalogError!)
                            else if (_catalog?.enabled != true)
                              const Text('الشحن الداخلي الجديد غير متاح حاليًا')
                            else if (_catalog!.vehicleTypes.isEmpty)
                              const Text(
                                'لا توجد مركبات متاحة للشحن الداخلي حاليًا',
                              )
                            else
                              DropdownButtonFormField<String>(
                                key: ValueKey((
                                  _vehicle,
                                  _catalog!.vehicleTypes.join(','),
                                )),
                                initialValue: _vehicle,
                                isExpanded: true,
                                isDense:
                                    MediaQuery.textScalerOf(
                                      context,
                                    ).scale(15) <=
                                    20,
                                itemHeight: null,
                                decoration: _inputDecoration(hintText: ''),
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  color: AppColors.textPrimary,
                                ),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: AppColors.textSecondary,
                                ),
                                hint: const Text(
                                  'اختر المركبة',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: AppColors.textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                                items: _catalog!.vehicleTypes
                                    .map(
                                      (type) => DropdownMenuItem(
                                        value: type,
                                        child: Text(shippingVehicleLabel(type)),
                                      ),
                                    )
                                    .toList(),
                                onChanged: _busy
                                    ? null
                                    : (value) =>
                                          setState(() => _vehicle = value),
                                validator: (value) => value == null
                                    ? 'اختيار المركبة مطلوب'
                                    : null,
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SectionCard(
                          key: _promoKey,
                          title: 'كود الخصم (اختياري)',
                          icon: Icons.discount_outlined,
                          children: [
                            _fieldLabel('كود الخصم'),
                            const SizedBox(height: 6),
                            TextField(
                              key: const ValueKey('كود الخصم'),
                              controller: _promo,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.right,
                              enabled: !_busy && !_checkingPromo,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                              ),
                              decoration: _inputDecoration(
                                hintText: 'أدخل كود الخصم',
                              ),
                              textCapitalization: TextCapitalization.characters,
                              onChanged: (_) => setState(() {
                                _promoGeneration++;
                                _discount = 0;
                                _appliedPromo = null;
                                _promoMessage = null;
                              }),
                            ),
                            TextButton(
                              onPressed: _busy || _checkingPromo
                                  ? null
                                  : _checkPromo,
                              child: Text(
                                _checkingPromo ? 'جاري التحقق...' : 'تطبيق',
                              ),
                            ),
                            if (_promoMessage != null) Text(_promoMessage!),
                          ],
                        ),
                      ],
                    ),
                    footer: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('عدد الشحنات: ${_drafts.length}'),
                          if (_vehicle != null)
                            Text('المركبة: ${shippingVehicleLabel(_vehicle!)}'),
                          if (unitCents != null)
                            Text(
                              'سعر الشحنة: ${centsMoney(unitCents)} ج.م',
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                          if (total != null)
                            Text(
                              'إجمالي التوصيل${_appliedPromo == null ? '' : ' بعد الخصم'}: ${centsMoney(total)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDark,
                              ),
                            )
                          else if (pricing is PricingLoading ||
                              pricing is PricingInitial)
                            const Text('جاري تحميل الأسعار...'),
                          if (!_catalogLoading &&
                              pricing is! PricingLoading &&
                              pricing is! PricingInitial &&
                              (unitCents == null ||
                                  _catalog?.enabled != true ||
                                  _catalog!.vehicleTypes.isEmpty))
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => context.read<PricingCubit>().load(
                                      force: true,
                                    ),
                              child: const Text('إعادة المحاولة'),
                            ),
                          Text(
                            collectionTotal == null
                                ? 'راجع مبالغ التحصيل لإظهار إجماليها'
                                : 'إجمالي مبالغ التحصيل المطلوبة: ${centsMoney(collectionTotal)} ج.م',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                          const Text(
                            'مبالغ التحصيل منفصلة عن سعر التوصيل. السعر النهائي عند التأكيد.',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            key: _submitKey,
                            onPressed: canSubmit
                                ? () => _submit(unitCents)
                                : null,
                            child: _busy
                                ? const AppLoadingIndicator()
                                : const Text('تأكيد الشحن'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _confirmation(HistoryOrder order) {
    final details = order.details as ShippingOrderDetails;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ShipmentNumberingReminder(),
          const SizedBox(height: 16),
          Text(
            'رقم الطلب: ${order.displayLabel}',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('الراسل: ${details.senderName}'),
          Text(
            details.senderPhone ?? '',
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
          ),
          Text(details.senderAddress ?? ''),
          Text('المركبة: ${shippingVehicleLabel(details.vehicleType!)}'),
          Text('إجمالي التوصيل: ${order.totalPrice.toStringAsFixed(2)} ج.م'),
          Text(
            'إجمالي مبالغ التحصيل المطلوبة: ${centsMoney(details.collectionTotalCents)} ج.م',
          ),
          for (final child in details.shipments)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InternalShipmentCard(shipment: child, workflow: details.workflow, parentStatus: details.parentStatus),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => context.go('/customer/history'),
            child: const Text('سجل الطلبات'),
          ),
        ],
      ),
    );
  }
}
