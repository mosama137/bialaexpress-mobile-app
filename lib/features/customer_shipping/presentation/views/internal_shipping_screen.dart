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
import '../../../../core/services/order_pressure_controller.dart';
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
import '../../../../core/models/client_service_area.dart';
import '../../../../core/widgets/order_pressure_banner.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../customer_history/data/datasources/order_remote_datasource.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../shipping_request_args.dart';
import '../widgets/shipping_receiver_sheet.dart';
import '../widgets/shipping_section_card.dart';
import '../widgets/shipping_step_progress.dart';
import '../widgets/shipping_wizard_footer.dart';

const shipmentLimitMessage = 'وصلت للحد الأقصى للشحنات في الطلب';

class _ShipmentDraft {
  final key = UniqueKey();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final notes = TextEditingController();
  final collection = TextEditingController();

  String get collectionAmount {
    final value = collection.text.trim();
    return value.isEmpty ? '0.00' : value;
  }

  Map<String, dynamic> toJson() => {
    'receiverName': name.text.trim(),
    'receiverPhone': phone.text.trim(),
    'receiverAddress': address.text.trim(),
    'notes': notes.text.trim(),
    'collectedPrice': centsMoney(moneyCents(collectionAmount)),
  };

  void dispose() {
    for (final controller in [name, phone, address, notes, collection]) {
      controller.dispose();
    }
  }
}

class InternalShippingScreen extends StatefulWidget {
  const InternalShippingScreen({
    super.key,
    this.args = const ShippingRequestArgs(isOutside: false),
    this.progressOffset = 0,
  });

  final ShippingRequestArgs args;
  final int progressOffset;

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
  late final ShippingPartyRole _role = widget.args.role;
  int _catalogGeneration = 0;
  int _step = 0;
  int _tourStep = -1;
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
  bool get _isReceiver => _role == ShippingPartyRole.receiver;

  List<String> get _stepTitles => _isReceiver
      ? const ['الطرفان', 'الشحنة والتوصيل', 'المراجعة']
      : const ['الراسل', 'الشحنات والتوصيل', 'المراجعة'];

  void _startStepTour() => startTourOnce(
    tourId: 'internal_shipping_step_${_step}_tour',
    steps: () => switch (_step) {
      0 => [
        AppTourStep(
          targetKey: _senderKey,
          title: _isReceiver ? 'بيانات الراسل' : 'بياناتك كراسل',
          description: _isReceiver
              ? 'بيانات الشخص اللي الكابتن هيستلم منه الشحنة.'
              : 'بياناتك وعنوان استلام الشحنة منك.',
        ),
      ],
      1 => [
        AppTourStep(
          targetKey: _firstShipmentKey,
          title: _isReceiver ? 'تفاصيل الشحنة' : 'الشحنة الأولى',
          description: _isReceiver
              ? 'اكتب وصف الشحنة اللي محتاج الكابتن يستلمها ويجيبهالك.'
              : 'اكتب بيانات المستلم وملاحظات التوصيل ومبلغ التحصيل إن وجد.',
        ),
        if (!_isReceiver)
          AppTourStep(
            targetKey: _addShipmentKey,
            title: 'إضافة شحنات أخرى',
            description:
                'تقدر تضيف شحنات لعملاء آخرين في نفس الطلب (حتى 6 شحنات) لتوصيلهم في نفس المشوار.',
          ),
        AppTourStep(
          targetKey: _vehicleKey,
          title: 'المركبة',
          description: 'اختار المركبة المناسبة لحجم ونوع الشحنات.',
        ),
        AppTourStep(
          targetKey: _promoKey,
          title: 'كود الخصم',
          description: 'اختياري، والخصم يُطبق على قيمة التوصيل.',
        ),
      ],
      _ => [
        AppTourStep(
          targetKey: _submitKey,
          title: 'تأكيد الشحن',
          description:
              'راجع تفاصيل الطلب والتكلفة واضغط تأكيد لإرسال طلبك للكباتن.',
        ),
      ],
    },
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
    final fullName = _storage.getFullName() ?? '';
    final phone = _storage.getPhoneNumber() ?? '';
    final address = _storage.getAddress() ?? '';
    if (_isReceiver) {
      _drafts.first.name.text = fullName;
      _drafts.first.phone.text = phone;
      _drafts.first.address.text = address;
      _drafts.first.address.addListener(() => _addressEdited = true);
    } else {
      _senderName.text = fullName;
      _senderPhone.text = phone;
      _senderAddress.text = address;
      _senderAddress.addListener(() => _addressEdited = true);
    }
    if (getIt.isRegistered<OrderPressureController>()) {
      getIt<OrderPressureController>().refresh();
    }
    getIt<UserProfileService>().refresh().then((updated) {
      if (!updated || !_current || _addressEdited) return;
      final refreshed = _storage.getAddress() ?? '';
      if (_isReceiver) {
        _drafts.first.address.text = refreshed;
      } else {
        _senderAddress.text = refreshed;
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
    if (_busy || _isReceiver) return;
    if (_drafts.length == 6) {
      AppSnackbar.error(context, shipmentLimitMessage);
      return;
    }
    setState(() => _drafts.add(_ShipmentDraft()));
  }

  bool _validateStep() {
    if (!(_form.currentState?.validate() ?? true)) {
      AppSnackbar.error(
        context,
        _step == 0 ? 'راجع بيانات الطرفين' : 'راجع بيانات الشحنة',
      );
      return false;
    }
    if (_step == 1) {
      if (_catalogLoading || _catalog?.enabled != true || _vehicle == null) {
        AppSnackbar.error(context, 'اختار المركبة قبل المتابعة');
        return false;
      }
      if (_promo.text.trim().isNotEmpty && _appliedPromo == null) {
        AppSnackbar.error(context, 'طبّق كود الخصم أو امسحه قبل المتابعة');
        return false;
      }
    }
    return true;
  }

  Future<void> _nextStep() async {
    if (_busy || _confirmed != null) return;
    if (_step == 0 && _isReceiver && !await _ensureReceiverDetails()) {
      return;
    }
    if (!_validateStep()) return;
    if (_step < 2) setState(() => _step++);
  }

  Future<bool> _ensureReceiverDetails() async {
    if (!_isReceiver) return true;
    final draft = _drafts.first;
    final name = draft.name.text.trim();
    final phone = draft.phone.text.trim();
    final address = draft.address.text.trim();
    if (AppRegex.lettersOnly.hasMatch(name) &&
        name.length <= 100 &&
        AppRegex.phone.hasMatch(phone) &&
        address.isNotEmpty &&
        address.length <= 255) {
      return true;
    }
    final result = await showShippingReceiverSheet(
      context,
      initial: ShippingReceiverDetails(
        name: name,
        phone: phone,
        address: address,
      ),
      requireAddress: true,
    );
    if (!mounted || result == null) return false;
    setState(() {
      draft.name.text = result.name;
      draft.phone.text = result.phone;
      draft.address.text = result.address;
    });
    return true;
  }

  void _previousStep() {
    if (_busy || _step == 0) return;
    setState(() => _step--);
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
    if (_senderName.text.trim().isEmpty ||
        _senderPhone.text.trim().isEmpty ||
        _senderAddress.text.trim().isEmpty) {
      setState(() => _step = 0);
      AppSnackbar.error(context, 'راجع بيانات الراسل');
      return;
    }
    final senderValid = RegExp(
      r'^\+?[0-9]{7,15}$',
    ).hasMatch(_senderPhone.text.trim());
    if (!senderValid) {
      setState(() => _step = 0);
      AppSnackbar.error(context, 'راجع بيانات الراسل');
      return;
    }
    for (final draft in _drafts) {
      final phone = draft.phone.text.trim();
      var collectionValid = true;
      try {
        moneyCents(draft.collectionAmount);
      } on FormatException {
        collectionValid = false;
      }
      if (draft.name.text.trim().isEmpty ||
          !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone) ||
          draft.address.text.trim().isEmpty ||
          !collectionValid) {
        setState(() => _step = 1);
        AppSnackbar.error(context, 'راجع بيانات الشحنات');
        return;
      }
    }
    if (_isReceiver && _drafts.first.address.text.trim().isEmpty) {
      setState(() => _step = 0);
      AppSnackbar.error(context, 'راجع بيانات الاستلام');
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
      borderSide: const BorderSide(color: AppColors.border),
    );
    final errorBorder = border.copyWith(
      borderSide: const BorderSide(color: AppColors.error, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      errorMaxLines: 4,
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      suffixText: suffixText,
      suffixStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 11,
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
      fontSize: 11,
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
    bool optional = false,
    int lines = 1,
    String? hintText,
    List<TextInputFormatter>? inputFormatters,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 5),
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
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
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
            if (value.isEmpty) return optional ? null : 'هذا الحقل مطلوب';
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
    final areaUnavailable =
        getIt<StorageService>().isOtherServiceArea ||
        (pricing is PricingLoaded && pricing.pricing.serviceUnavailable);
    final unitCents = (pricing is PricingLoaded && !areaUnavailable)
        ? pricing.pricing.internal?.deliveryCostCents
        : null;
    final total = unitCents == null
        ? null
        : internalDeliveryCents(unitCents, _drafts.length, discount: _discount);
    final canSubmit =
        !_busy &&
        !areaUnavailable &&
        !_checkingPromo &&
        !_catalogLoading &&
        _catalog?.enabled == true &&
        _catalog!.vehicleTypes.isNotEmpty &&
        unitCents != null &&
        _vehicle != null;
    final confirmed = _confirmed;
    final tourReady =
        !_busy && !_catalogLoading && confirmed == null && _current;
    setTourAvailable(tourReady);
    if (tourReady && _tourStep != _step) {
      _tourStep = _step;
      _startStepTour();
    }
    final collectionTotal = _isReceiver ? 0 : _collectionTotal;
    return PopScope(
      canPop: !_busy && (_step == 0 || confirmed != null),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _busy || confirmed != null) return;
        _previousStep();
      },
      child: GradientScaffold(
        appBar: AppBar(
          toolbarHeight:
              kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
          backgroundColor: AppColors.shopSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            confirmed == null
                ? (_isReceiver ? 'تفاصيل الاستلام' : 'الشحن الداخلي')
                : 'تم تأكيد الطلب',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          automaticallyImplyLeading: false,
          leading: _busy
              ? null
              : IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => confirmed != null || _step == 0
                      ? context.pop()
                      : _previousStep(),
                ),
          actions: [
            if (confirmed == null)
              AppTourHelpButton(controller: tourController),
          ],
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: confirmed != null
              ? ColoredBox(
                  color: AppColors.shopSurface,
                  child: _confirmation(confirmed),
                )
              : ColoredBox(
                  color: AppColors.shopSurface,
                  child: Form(
                    key: _form,
                    child: CheckoutLayout(
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const OrderPressureBanner(margin: EdgeInsets.only(bottom: 8)),
                          ShippingStepProgress(
                            current: _step + 1 + widget.progressOffset,
                            total: 4,
                            title: _stepTitles[_step],
                          ),
                          const SizedBox(height: 12),
                          if (_step == 0) ..._partyStep(),
                          if (_step == 1) ...[
                            ..._shipmentsStep(),
                            const SizedBox(height: 10),
                            ..._deliveryStep(unitCents),
                          ],
                          if (_step == 2)
                            ..._reviewStep(unitCents, total, collectionTotal),
                        ],
                      ),
                      footer: ShippingWizardFooter(
                        summary: const [],
                        actionLabel: _step == 2 ? 'تأكيد الشحن' : 'التالي',
                        actionKey: _step == 2 ? _submitKey : null,
                        onAction: _step == 2
                            ? (canSubmit ? () => _submit(unitCents) : null)
                            : _nextStep,
                        onBack: _step == 0 ? null : _previousStep,
                        busy: _busy,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  List<Widget> _partyStep() {
    return [
      ShippingSectionCard(
        key: _senderKey,
        title: _isReceiver ? 'بيانات الراسل (الطرف الآخر)' : 'بياناتك كراسل',
        icon: Icons.person_outline,
        children: [
          _field('اسم الراسل', _senderName, limit: 100),
          _field(
            'رقم الراسل',
            _senderPhone,
            limit: 11,
            phone: true,
            inputFormatters: AppRegex.phoneFormatters(),
          ),
          _field('عنوان الاستلام', _senderAddress, limit: 255, lines: 2),
        ],
      ),
    ];
  }

  List<Widget> _shipmentsStep() {
    return [
      for (final entry in _drafts.indexed)
        Padding(
          key: entry.$2.key,
          padding: EdgeInsets.only(top: entry.$1 == 0 ? 0 : 10),
          child: ShippingSectionCard(
            key: entry.$1 == 0 ? _firstShipmentKey : null,
            title: _isReceiver
                ? 'تفاصيل الشحنة'
                : 'الشحنة ${shipmentNumber(entry.$1 + 1)}',
            icon: Icons.inventory_2_outlined,
            trailing: _isReceiver
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_drafts.length > 1)
                        IconButton(
                          tooltip: 'حذف الشحنة',
                          color: AppColors.error,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          onPressed: _busy
                              ? null
                              : () {
                                  if (_busy) return;
                                  setState(() => _drafts.remove(entry.$2));
                                  // Dispose after the removed fields detach their listeners.
                                  WidgetsBinding.instance.addPostFrameCallback(
                                    (_) => entry.$2.dispose(),
                                  );
                                },
                          icon: const Icon(Icons.delete_outline, size: 20),
                        ),
                    ],
                  ),
            children: [
              if (!_isReceiver) ...[
                _field('اسم المستلم', entry.$2.name, limit: 100),
                _field(
                  'رقم المستلم',
                  entry.$2.phone,
                  limit: 11,
                  phone: true,
                  inputFormatters: AppRegex.phoneFormatters(),
                ),
                _field('عنوان المستلم', entry.$2.address, limit: 255, lines: 2),
              ],
              _field(
                _isReceiver
                    ? 'وصف الشحنة المطلوب جلبها (اختياري)'
                    : 'وصف الشحنة وملاحظات التوصيل (اختياري)',
                entry.$2.notes,
                limit: 300,
                lines: 2,
                optional: true,
                hintText: 'صف محتوى الشحنة (اختياري)',
              ),
              if (!_isReceiver)
                _field(
                  'مبلغ التحصيل',
                  entry.$2.collection,
                  limit: 11,
                  money: true,
                ),
            ],
          ),
        ),
      if (!_isReceiver) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: _addShipmentKey,
          onPressed: _busy ? null : _addShipment,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('ابعت شحنة لعميل آخر'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: AppColors.primaryDark,
            side: const BorderSide(color: AppColors.primaryDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ];
  }

  List<Widget> _deliveryStep(int? unitCents) {
    return [
      ShippingSectionCard(
        key: _vehicleKey,
        title: _drafts.length == 1
            ? 'اختار المركبة المناسبة للشحنة'
            : 'اختار المركبة المناسبة للشحنات',
        icon: Icons.local_shipping_outlined,
        children: [
          if (_catalogLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: AppLoadingIndicator(size: 28)),
            )
          else if (_catalogError != null)
            Text(
              _catalogError!,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            )
          else if (_catalog?.enabled != true)
            const Text(
              'الشحن الداخلي الجديد غير متاح حاليًا',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
            )
          else if (_catalog!.vehicleTypes.isEmpty)
            const Text(
              'لا توجد مركبات متاحة للشحن الداخلي حاليًا',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey((_vehicle, _catalog!.vehicleTypes.join(','))),
              initialValue: _vehicle,
              isExpanded: true,
              isDense: true,
              itemHeight: null,
              decoration: _inputDecoration(hintText: ''),
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
              hint: const Text(
                'اختر المركبة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              items: _catalog!.vehicleTypes
                  .map(
                    (type) => DropdownMenuItem(
                      value: type,
                      child: Text(
                        shippingVehicleLabel(type),
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _vehicle = value),
              validator: (value) =>
                  value == null ? 'اختيار المركبة مطلوب' : null,
            ),
        ],
      ),
      const SizedBox(height: 10),
      ShippingSectionCard(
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
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            decoration: _inputDecoration(hintText: 'أدخل كود الخصم'),
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {
              _promoGeneration++;
              _discount = 0;
              _appliedPromo = null;
              _promoMessage = null;
            }),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _busy || _checkingPromo ? null : _checkPromo,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: AppColors.primaryDark,
                textStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: Text(_checkingPromo ? 'جاري التحقق...' : 'تطبيق'),
            ),
          ),
          if (_promoMessage != null)
            Text(
              _promoMessage!,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
            ),
        ],
      ),
      if (unitCents != null) ...[
        const SizedBox(height: 10),
        ShippingSectionCard(
          title: 'سعر التوصيل',
          icon: Icons.payments_outlined,
          highlighted: false,
          children: [
            ShippingSummaryRow(
              label: 'سعر الشحنة',
              value: '${centsMoney(unitCents)} ج.م',
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _reviewStep(int? unitCents, int? total, int? collectionTotal) {
    return [
      ShippingSectionCard(
        title: 'ملخص الطلب',
        icon: Icons.receipt_long_outlined,
        highlighted: false,
        children: [
          ShippingSummaryRow(label: 'الراسل', value: _senderName.text.trim()),
          ShippingSummaryRow(
            label: 'رقم الراسل',
            value: _senderPhone.text.trim(),
          ),
          ShippingSummaryRow(
            label: _isReceiver ? 'المستلم (أنت)' : 'المستلمون',
            value: _isReceiver
                ? _drafts.first.name.text.trim()
                : '${_drafts.length} مستلم',
          ),
          ShippingSummaryRow(
            label: 'المركبة',
            value: _vehicle == null ? '—' : shippingVehicleLabel(_vehicle!),
          ),
          if (_appliedPromo != null)
            ShippingSummaryRow(label: 'كود الخصم', value: _appliedPromo!),
        ],
      ),
      const SizedBox(height: 10),
      ShippingSectionCard(
        title: 'التكلفة',
        icon: Icons.payments_outlined,
        highlighted: false,
        children: [
          if (unitCents != null)
            ShippingSummaryRow(
              label: 'سعر الشحنة',
              value: '${centsMoney(unitCents)} ج.م',
            ),
          if (total != null)
            ShippingSummaryRow(
              label: _appliedPromo == null
                  ? 'إجمالي التوصيل'
                  : 'إجمالي التوصيل بعد الخصم',
              value: '${centsMoney(total)} ج.م',
              emphasized: true,
            ),
          if (!_isReceiver)
            ShippingSummaryRow(
              label: 'إجمالي التحصيل',
              value: collectionTotal == null
                  ? '—'
                  : '${centsMoney(collectionTotal)} ج.م',
            ),
          if (total == null)
            getIt<StorageService>().isOtherServiceArea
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

  Widget _confirmation(HistoryOrder order) {
    final details = order.details as ShippingOrderDetails;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ShipmentNumberingReminder(),
          const SizedBox(height: 12),
          ShippingSectionCard(
            title: 'تم إنشاء الطلب',
            icon: Icons.check_circle_outline_rounded,
            highlighted: true,
            children: [
              Text(
                'رقم الطلب: ${order.displayLabel}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
              ShippingSummaryRow(
                label: 'الراسل',
                value: details.senderName ?? '—',
              ),
              ShippingSummaryRow(
                label: 'رقم الراسل',
                value: details.senderPhone ?? '—',
              ),
              ShippingSummaryRow(
                label: 'عنوان الاستلام',
                value: details.senderAddress ?? '—',
              ),
              ShippingSummaryRow(
                label: 'المركبة',
                value: shippingVehicleLabel(details.vehicleType!),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ShippingSectionCard(
            title: 'التكلفة',
            icon: Icons.payments_outlined,
            highlighted: false,
            children: [
              Text(
                'إجمالي التوصيل: ${order.totalPrice.toStringAsFixed(2)} ج.م',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'إجمالي مبالغ التحصيل المطلوبة: ${centsMoney(details.collectionTotalCents)} ج.م',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          for (final child in details.shipments)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InternalShipmentCard(
                shipment: child,
                workflow: details.workflow,
                parentStatus: details.parentStatus,
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => context.go('/customer/history'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: const Text('سجل الطلبات'),
          ),
        ],
      ),
    );
  }
}
