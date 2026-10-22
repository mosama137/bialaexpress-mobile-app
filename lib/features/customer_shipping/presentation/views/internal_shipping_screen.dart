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
import '../../../customer_history/data/datasources/order_remote_datasource.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../shipping_request_args.dart';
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
  const InternalShippingScreen({
    super.key,
    this.args = const ShippingRequestArgs(isOutside: false),
  });

  final ShippingRequestArgs args;

  @override
  State<InternalShippingScreen> createState() => _InternalShippingScreenState();
}

class _InternalShippingScreenState extends State<InternalShippingScreen>
    with AppTourMixin {
  final _senderKey = GlobalKey();
  final _receiverKey = GlobalKey();
  final _firstShipmentKey = GlobalKey();
  final _addShipmentKey = GlobalKey();
  final _vehicleKey = GlobalKey();
  final _promoKey = GlobalKey();
  final _submitKey = GlobalKey();
  final _storeRecipientsKey = GlobalKey();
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
  late final bool _storeMode = widget.args.storeMode;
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
  List<Map<String, String>> _recentRecipients = const [];

  bool get _current => mounted && _session == _storage.sessionGeneration;
  bool get _isReceiver => _role == ShippingPartyRole.receiver;

  List<String> get _stepTitles => _isReceiver
      ? const ['الطرفان', 'الشحنة', 'التوصيل', 'المراجعة']
      : const ['الراسل', 'الشحنات', 'التوصيل', 'المراجعة'];

  void _startStepTour() => startTourOnce(
    tourId: 'internal_shipping_step_${_step}_tour',
    steps: () => switch (_step) {
      0 => [
        AppTourStep(
          targetKey: _senderKey,
          title: _isReceiver ? 'بيانات الراسل' : 'بياناتك',
          description: _isReceiver
              ? 'بيانات الشخص اللي هنستلم منه الشحنة.'
              : 'بياناتك كراسل، وممكن تفعّل وضع المتجر لو عندك شحنات كتير.',
        ),
        if (_isReceiver)
          AppTourStep(
            targetKey: _receiverKey,
            title: 'بيانات الاستلام',
            description: 'بياناتك أنت كمستلم، والتوصيل هيتم على العنوان ده.',
          ),
      ],
      1 => [
        AppTourStep(
          targetKey: _firstShipmentKey,
          title: _isReceiver ? 'تفاصيل الشحنة' : 'الشحنة ١',
          description: _isReceiver
              ? 'اكتب وصف الشحنة اللي هنستلمها من الراسل.'
              : 'اكتب بيانات المستلم ووصف الشحنة ومبلغ التحصيل إن وجد.',
        ),
      ],
      2 => [
        AppTourStep(
          targetKey: _vehicleKey,
          title: 'المركبة',
          description: 'اختار المركبة المناسبة لكل الشحنات في الطلب.',
        ),
        AppTourStep(
          targetKey: _promoKey,
          title: 'كود الخصم',
          description: 'اختياري، والخصم على التوصيل فقط.',
        ),
      ],
      _ => [
        AppTourStep(
          targetKey: _submitKey,
          title: 'تأكيد الشحن',
          description: 'راجع البيانات واضغط تأكيد لإرسال الطلب.',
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
    _recentRecipients = List.of(_storage.getShippingRecipients());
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

  Future<void> _saveRecipient(_ShipmentDraft draft) async {
    final name = draft.name.text.trim();
    final phone = draft.phone.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      AppSnackbar.error(context, 'اكتب اسم ورقم المستلم قبل الحفظ');
      return;
    }
    await _storage.saveShippingRecipient(
      name: name,
      phone: phone,
      address: draft.address.text,
    );
    if (!mounted || !_current) return;
    setState(() => _recentRecipients = List.of(_storage.getShippingRecipients()));
    AppSnackbar.success(context, 'تم حفظ المستلم');
  }

  void _applyRecipient(Map<String, String> recipient) {
    final draft = _drafts.first;
    setState(() {
      draft.name.text = recipient['name'] ?? '';
      draft.phone.text = recipient['phone'] ?? '';
      draft.address.text = recipient['address'] ?? '';
    });
  }

  bool _validateStep() {
    if (!(_form.currentState?.validate() ?? true)) {
      AppSnackbar.error(
        context,
        _step == 0 ? 'راجع بيانات الطرفين' : 'راجع بيانات الشحنة',
      );
      return false;
    }
    if (_step == 2) {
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

  void _nextStep() {
    if (_busy || _confirmed != null) return;
    if (!_validateStep()) return;
    if (_step < 3) setState(() => _step++);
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
    final senderValid =
        RegExp(r'^\+?[0-9]{7,15}$').hasMatch(_senderPhone.text.trim());
    if (!senderValid) {
      setState(() => _step = 0);
      AppSnackbar.error(context, 'راجع بيانات الراسل');
      return;
    }
    for (final draft in _drafts) {
      final phone = draft.phone.text.trim();
      var collectionValid = true;
      try {
        moneyCents(draft.collection.text.trim());
      } on FormatException {
        collectionValid = false;
      }
      if (draft.name.text.trim().isEmpty ||
          !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone) ||
          draft.address.text.trim().isEmpty ||
          draft.notes.text.trim().isEmpty ||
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
        unitCents != null &&
        _vehicle != null;
    final confirmed = _confirmed;
    final tourReady = !_busy && !_catalogLoading && confirmed == null && _current;
    setTourAvailable(tourReady);
    if (tourReady && _tourStep != _step) {
      _tourStep = _step;
      _startStepTour();
    }
    final collectionTotal = _isReceiver ? 0 : _collectionTotal;
    return PopScope(
      canPop: !_busy,
      child: GradientScaffold(
        appBar: AppBar(
          toolbarHeight:
              kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
          backgroundColor: AppColors.shopSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            confirmed == null
                ? (_isReceiver ? 'جلب شحنة إلى عنواني' : 'الشحن الداخلي')
                : 'تم تأكيد الطلب',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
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
                          ShippingStepProgress(
                            current: _step + 1,
                            total: 4,
                            title: _stepTitles[_step],
                          ),
                          const SizedBox(height: 12),
                          if (_step == 0) ..._partyStep(),
                          if (_step == 1) ..._shipmentsStep(),
                          if (_step == 2) ..._deliveryStep(unitCents),
                          if (_step == 3)
                            ..._reviewStep(unitCents, total, collectionTotal),
                        ],
                      ),
                      footer: ShippingWizardFooter(
                        summary: _footerSummary(
                          pricing: pricing,
                          unitCents: unitCents,
                          total: total,
                          collectionTotal: collectionTotal,
                        ),
                        actionLabel: _step == 3 ? 'تأكيد الشحن' : 'التالي',
                        actionKey: _step == 3 ? _submitKey : null,
                        onAction: _step == 3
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
    final draft = _drafts.first;
    return [
      ShippingSectionCard(
        key: _senderKey,
        title: _isReceiver
            ? 'بيانات الراسل (الطرف الآخر)'
            : (_storeMode ? 'بيانات المتجر' : 'بياناتك كراسل'),
        icon: Icons.person_outline,
        children: [
          _field('اسم الراسل', _senderName, limit: 100),
          _field('رقم الراسل', _senderPhone, limit: 20, phone: true),
          _field('عنوان الاستلام', _senderAddress, limit: 255, lines: 2),
        ],
      ),
      if (_storeMode && !_isReceiver) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(
              Icons.storefront_outlined,
              size: 16,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'وضع المتجر: تقدر تحفظ المستلمين وتضيف شحنات بسرعة من الخطوة الجاية.',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
      if (_isReceiver) ...[
        const SizedBox(height: 10),
        ShippingSectionCard(
          key: _receiverKey,
          title: 'بيانات الاستلام (أنت)',
          icon: Icons.person_pin_circle_outlined,
          children: [
            _field('اسمك', draft.name, limit: 100),
            _field(
              'رقمك',
              draft.phone,
              limit: 11,
              phone: true,
              inputFormatters: AppRegex.phoneFormatters(),
            ),
            _field('عنوان التوصيل', draft.address, limit: 255, lines: 2),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _swapParties,
          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
          label: const Text('تبديل بيانات الراسل والمستلم'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: AppColors.primaryDark,
            side: const BorderSide(color: AppColors.primaryMuted),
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

  List<Widget> _shipmentsStep() {
    return [
      if (_storeMode && !_isReceiver && _recentRecipients.isNotEmpty) ...[
        ShippingSectionCard(
          key: _storeRecipientsKey,
          title: 'آخر المستلمين',
          icon: Icons.history_rounded,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final recipient in _recentRecipients)
                  ActionChip(
                    avatar: const Icon(
                      Icons.person_outline,
                      size: 16,
                      color: AppColors.primaryDark,
                    ),
                    label: Text(
                      recipient['name'] ?? recipient['phone'] ?? '',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                    ),
                    onPressed: _busy ? null : () => _applyRecipient(recipient),
                    backgroundColor: AppColors.white,
                    side: const BorderSide(color: AppColors.border),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'اضغط على مستلم لملء بياناته، أو احفظ مستلم جديد من علامة الحفظ في كارت الشحنة.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ],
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
                      if (_storeMode)
                        IconButton(
                          tooltip: 'حفظ المستلم',
                          color: AppColors.primaryDark,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          onPressed: _busy
                              ? null
                              : () => _saveRecipient(entry.$2),
                          icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                        ),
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
                    ? 'وصف الشحنة المطلوب جلبها'
                    : 'وصف الشحنة وملاحظات التوصيل',
                entry.$2.notes,
                limit: 300,
                lines: 2,
                hintText: 'صف محتوى الشحنة',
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
          label: const Text('إضافة شحنة'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: AppColors.primaryDark,
            side: const BorderSide(color: AppColors.primaryMuted),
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
            ShippingSummaryRow(
              label: 'عدد الشحنات',
              value: '${_drafts.length}',
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _reviewStep(
    int? unitCents,
    int? total,
    int? collectionTotal,
  ) {
    return [
      const ShipmentNumberingReminder(),
      const SizedBox(height: 10),
      ShippingSectionCard(
        title: 'ملخص الطلب',
        icon: Icons.receipt_long_outlined,
        highlighted: false,
        children: [
          ShippingSummaryRow(label: 'الراسل', value: _senderName.text.trim()),
          ShippingSummaryRow(label: 'رقم الراسل', value: _senderPhone.text.trim()),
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
            const Text(
              'جاري تحميل الأسعار...',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        _isReceiver
            ? 'هنستلم الشحنة من الراسل ونوصلها لعنوانك. السعر النهائي عند التأكيد.'
            : 'مبالغ التحصيل منفصلة عن سعر التوصيل. السعر النهائي عند التأكيد.',
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 10,
          color: AppColors.textSecondary,
        ),
      ),
    ];
  }

  List<Widget> _footerSummary({
    required PricingState pricing,
    required int? unitCents,
    required int? total,
    required int? collectionTotal,
  }) {
    return [
      if (_step < 1)
        ShippingSummaryRow(
          label: 'نوع الشحنة',
          value: _isReceiver ? 'جلب إلى عنواني' : 'إرسال شحنة',
        ),
      if (!_isReceiver && _step < 2)
        ShippingSummaryRow(
          label: 'عدد الشحنات',
          value: '${_drafts.length}',
        ),
      if (unitCents != null && _step >= 1)
        ShippingSummaryRow(
          label: 'سعر الشحنة',
          value: '${centsMoney(unitCents)} ج.م',
        ),
      if (total != null && _step >= 1)
        ShippingSummaryRow(
          label: 'إجمالي التوصيل',
          value: '${centsMoney(total)} ج.م',
          emphasized: true,
        )
      else if (pricing is PricingLoading || pricing is PricingInitial)
        const Text(
          'جاري تحميل الأسعار...',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
        )
      else if (_step >= 2)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => context.read<PricingCubit>().load(force: true),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 40),
              padding: EdgeInsets.zero,
              foregroundColor: AppColors.error,
              textStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
              ),
            ),
            child: const Text('تعذر تحميل الأسعار، إعادة المحاولة'),
          ),
        ),
      if (!_isReceiver && _step >= 1)
        ShippingSummaryRow(
          label: 'إجمالي التحصيل',
          value: collectionTotal == null
              ? '—'
              : '${centsMoney(collectionTotal)} ج.م',
        ),
    ];
  }

  void _swapParties() {
    final draft = _drafts.first;
    if (_drafts.length != 1) return;
    final senderName = _senderName.text;
    final senderPhone = _senderPhone.text;
    final senderAddress = _senderAddress.text;
    setState(() {
      _senderName.text = draft.name.text;
      _senderPhone.text = draft.phone.text;
      _senderAddress.text = draft.address.text;
      draft.name.text = senderName;
      draft.phone.text = senderPhone;
      draft.address.text = senderAddress;
    });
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
