import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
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
import '../../../customer_history/domain/usecases/check_promo_usecase.dart';
import '../../../customer_pricing/domain/entities/client_pricing.dart'
    show ShippingRoute;
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../../../customer_shop/presentation/views/shop_cart_screen.dart'
    show UpperCaseTextFormatter;
import '../cubit/shipping_cubit.dart';
import '../cubit/shipping_state.dart';
import '../shipping_request_args.dart';
import '../widgets/shipping_section_card.dart';
import '../widgets/shipping_step_progress.dart';
import '../widgets/shipping_wizard_footer.dart';
import 'internal_shipping_screen.dart';
import 'shipping_scope_screen.dart';

enum _PromoStatus { none, checking, valid, invalid }

class ShippingRequestScreen extends StatelessWidget {
  final ShippingRequestArgs args;
  const ShippingRequestScreen({super.key, required this.args});

  @override
  Widget build(BuildContext context) {
    final isOutside = args.isOutside;
    if (isOutside == null) return ShippingScopeScreen(args: args);
    final offset = args.scopeHandled ? 1 : 0;
    return isOutside
        ? _LegacyShippingRequestScreen(args: args, progressOffset: offset)
        : InternalShippingScreen(args: args, progressOffset: offset);
  }
}

class _LegacyShippingRequestScreen extends StatefulWidget {
  final ShippingRequestArgs args;
  final int progressOffset;
  const _LegacyShippingRequestScreen({
    required this.args,
    this.progressOffset = 0,
  });

  @override
  State<_LegacyShippingRequestScreen> createState() =>
      _ShippingRequestScreenState();
}

class _ShippingRequestScreenState extends State<_LegacyShippingRequestScreen>
    with AppTourMixin {
  final _routeCardKey = GlobalKey();
  final _pickupLocationKey = GlobalKey();
  final _dropoffLocationKey = GlobalKey();
  final _senderCardKey = GlobalKey();
  final _receiverCardKey = GlobalKey();
  final _shippingDataCardKey = GlobalKey();
  final _submitButtonKey = GlobalKey();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _senderPhoneController = TextEditingController();
  final _senderAddressController = TextEditingController();
  final _collectedPriceController = TextEditingController();
  final _promoController = TextEditingController();
  final _checkPromoUseCase = getIt<CheckPromoUseCase>();
  final _storageService = getIt<StorageService>();
  String? _selectedShipmentType;
  ShippingRoute? _selectedRoute;
  bool _routeReversed = false;
  String? get _pickupLocation =>
      _routeReversed ? _selectedRoute?.to : _selectedRoute?.from;
  String? get _dropoffLocation =>
      _routeReversed ? _selectedRoute?.from : _selectedRoute?.to;
  _PromoStatus _promoStatus = _PromoStatus.none;
  int? _promoDiscount;
  String? _appliedPromoCode;
  bool _senderAddressEdited = false;
  bool _receiverAddressEdited = false;
  int _step = 0;
  int _tourStep = -1;
  List<Map<String, String>> _recentRecipients = const [];
  final _reviewKey = GlobalKey();
  final _quickRecipientsKey = GlobalKey();

  bool get _isReceiver => widget.args.role == ShippingPartyRole.receiver;
  bool get _storeMode => widget.args.storeMode;
  bool get _isOutside => widget.args.isOutside ?? false;
  List<String> get _stepTitles => const [
    'الطرفان',
    'الشحنة والمسار',
    'المراجعة',
  ];

  final _phoneFocusNode = FocusNode();
  final _senderNameFocusNode = FocusNode();
  final _senderPhoneFocusNode = FocusNode();
  final _senderAddressFocusNode = FocusNode();
  final _nameFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();
  final _descriptionFocusNode = FocusNode();
  final _collectedPriceFocusNode = FocusNode();

  bool _nameError = false;
  bool _phoneError = false;
  bool _senderNameError = false;
  bool _senderPhoneError = false;
  bool _addressError = false;
  // NOTE: sender address is currently never validated — it can be submitted
  // empty, leaving the captain without a pickup address. Kept as a constant
  // rather than dead mutable state until it's decided whether it should be
  // required (and for internal shipments only, as with receiver address).
  static const bool _senderAddressError = false;
  bool _collectedPriceError = false;

  @override
  void initState() {
    super.initState();
    context.read<ShippingCubit>().init(widget.args.isOutside ?? false);

    final fullName = _storageService.getFullName() ?? '';
    final phone = _storageService.getPhoneNumber() ?? '';
    final address = _storageService.getAddress() ?? '';
    if (_isReceiver) {
      _nameController.text = fullName;
      _phoneController.text = phone;
      _addressController.text = address;
      _addressController.addListener(() => _receiverAddressEdited = true);
    } else {
      _senderNameController.text = fullName;
      _senderPhoneController.text = phone;
      _senderAddressController.text = address;
      _senderAddressController.addListener(() => _senderAddressEdited = true);
    }
    _recentRecipients = List.of(_storageService.getShippingRecipients());
    final generation = _storageService.sessionGeneration;
    getIt<UserProfileService>().refresh().then((updated) {
      if (!updated ||
          !mounted ||
          generation != _storageService.sessionGeneration) {
        return;
      }
      final refreshed = _storageService.getAddress() ?? '';
      if (_isReceiver && !_receiverAddressEdited) {
        _addressController.text = refreshed;
      } else if (!_isReceiver && !_senderAddressEdited) {
        _senderAddressController.text = refreshed;
      }
    });

    for (final c in [
      _nameController,
      _phoneController,
      _addressController,
      _descriptionController,
      _senderNameController,
      _senderPhoneController,
      _senderAddressController,
      _collectedPriceController,
    ]) {
      c.addListener(_onFieldChanged);
    }
  }

  void _startStepTour() => startTourOnce(
    tourId: 'external_shipping_step_${_step}_tour',
    steps: () => switch (_step) {
      0 => [
        AppTourStep(
          targetKey: _senderCardKey,
          title: _isReceiver ? 'بيانات الراسل' : 'بياناتك كراسل',
          description: _isReceiver
              ? 'بيانات الشخص اللي هنستلم الشحنة منه.'
              : 'بياناتك كراسل الشحنة.',
        ),
        AppTourStep(
          targetKey: _receiverCardKey,
          title: _isReceiver ? 'بيانات الاستلام (أنت)' : 'بيانات المستلم',
          description: _isReceiver
              ? 'بياناتك أنت كمستلم، والتوصيل هيتم على العنوان ده.'
              : 'بيانات الشخص اللي هيستلم الشحنة.',
        ),
      ],
      1 => [
        AppTourStep(
          targetKey: _shippingDataCardKey,
          title: 'بيانات الشحنة',
          description: 'نوع الشحنة ووصفها، وأي كود خصم.',
        ),
        if (_isOutside)
          AppTourStep(
            targetKey: _routeCardKey,
            title: 'بيانات المسار',
            description:
                'اختار المسار ومكان الراسل والمستلم. الاتجاه بيتحدد حسب دورك.',
          ),
        if (_isOutside) ...[
          AppTourStep(
            targetKey: _pickupLocationKey,
            title: 'مكان الراسل',
            description: 'حدد نقطة استلام الشحنة.',
          ),
          AppTourStep(
            targetKey: _dropoffLocationKey,
            title: 'مكان المستلم',
            description: 'حدد نقطة تسليم الشحنة.',
          ),
        ],
      ],
      _ => [
        AppTourStep(
          targetKey: _submitButtonKey,
          title: 'تأكيد الشحن',
          description: 'راجع البيانات واضغط تأكيد لإرسال الطلب.',
        ),
      ],
    },
  );

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _senderNameController.dispose();
    _senderPhoneController.dispose();
    _senderAddressController.dispose();
    _collectedPriceController.dispose();
    _promoController.dispose();
    _phoneFocusNode.dispose();
    _senderNameFocusNode.dispose();
    _senderPhoneFocusNode.dispose();
    _senderAddressFocusNode.dispose();
    _nameFocusNode.dispose();
    _addressFocusNode.dispose();
    _descriptionFocusNode.dispose();
    _collectedPriceFocusNode.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    setState(() {});
  }

  Future<void> _applyPromo() async {
    final code = _promoController.text.trim();
    if (code.isEmpty) return;
    setState(() => _promoStatus = _PromoStatus.checking);
    final result = await _checkPromoUseCase(code);
    if (!mounted) return;
    switch (result) {
      case Success(data: final discount):
        final isValid = discount != null;
        setState(() {
          _promoStatus = isValid ? _PromoStatus.valid : _PromoStatus.invalid;
          _appliedPromoCode = isValid ? code : null;
          _promoDiscount = isValid ? discount : null;
        });
      case Failure():
        setState(() {
          _promoStatus = _PromoStatus.invalid;
          _appliedPromoCode = null;
          _promoDiscount = null;
        });
    }
  }

  void _clearPromo() {
    setState(() {
      _promoController.clear();
      _promoStatus = _PromoStatus.none;
      _appliedPromoCode = null;
      _promoDiscount = null;
    });
  }

  static const _errorBorderColor = AppColors.error;

  InputDecoration _buildInputDecoration({
    required String hintText,
    String? suffixText,
    bool readOnly = false,
    bool hasError = false,
  }) {
    final errorBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _errorBorderColor, width: 1.5),
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      suffixText: suffixText,
      errorStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
      suffixStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: readOnly ? AppColors.surface : AppColors.white,
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border, width: 1),
            ),
      focusedBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.primaryDark,
                width: 1.5,
              ),
            ),
    );
  }

  /// Validates the current step, highlights invalid fields with a red border,
  /// and toasts the first problem found.
  bool _validateParties() {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final senderName = _senderNameController.text.trim();
    final senderPhone = _senderPhoneController.text.trim();
    final address = _addressController.text.trim();

    final nameError = name.isEmpty || !AppRegex.lettersOnly.hasMatch(name);
    final phoneError = !AppRegex.phone.hasMatch(phone);
    final senderNameError =
        senderName.isEmpty || !AppRegex.lettersOnly.hasMatch(senderName);
    final senderPhoneError = !AppRegex.phone.hasMatch(senderPhone);
    final addressError = !_isOutside && address.isEmpty;
    final samePersonError =
        !senderNameError &&
        !nameError &&
        !senderPhoneError &&
        !phoneError &&
        senderPhone == phone &&
        senderName.toLowerCase() == name.toLowerCase();

    setState(() {
      _nameError = nameError;
      _phoneError = phoneError;
      _senderNameError = senderNameError;
      _senderPhoneError = senderPhoneError;
      _addressError = addressError;
    });

    final message = switch (true) {
      _ when nameError => 'اسم المستلم يجب أن يحتوي على حروف فقط',
      _ when phoneError => 'رقم المستلم يجب أن يبدأ بـ 01 ويتكون من 11 رقم',
      _ when senderNameError => 'اسم الراسل يجب أن يحتوي على حروف فقط',
      _ when senderPhoneError =>
        'رقم الراسل يجب أن يبدأ بـ 01 ويتكون من 11 رقم',
      _ when samePersonError =>
        'برجاء التأكد من بيانات الراسل والمستلم، لا يمكن أن يكونا نفس الشخص',
      _ when addressError => 'الرجاء إدخال العنوان',
      _ => null,
    };
    if (message != null) {
      AppSnackbar.error(context, message);
      return false;
    }
    return true;
  }

  bool _validateShipment() {
    final collectedPriceText = _collectedPriceController.text.trim();
    final collectedPriceError =
        !_isReceiver &&
        collectedPriceText.isNotEmpty &&
        double.tryParse(collectedPriceText) == null;
    setState(() => _collectedPriceError = collectedPriceError);
    final promoPending =
        _promoController.text.trim().isNotEmpty && _appliedPromoCode == null;
    final message = switch (true) {
      _ when collectedPriceError => 'سعر التحصيل يجب أن يكون أرقامًا فقط',
      _ when _selectedShipmentType == null => 'الرجاء اختيار نوع الشحنة',
      _ when _descriptionController.text.trim().isEmpty =>
        'الرجاء إدخال وصف الشحنة',
      _ when promoPending => 'طبّق كود الخصم أو امسحه قبل المتابعة',
      _ => null,
    };
    if (message != null) {
      AppSnackbar.error(context, message);
      return false;
    }
    return true;
  }

  bool _validateRoute(double? resolvedDeliveryCost) {
    if (!_isOutside) return true;
    final message = switch (true) {
      _ when _selectedRoute == null => 'الرجاء اختيار المسار',
      _
          when _pickupLocation!.trim().isEmpty ||
              _dropoffLocation!.trim().isEmpty ||
              _pickupLocation!.trim() == _dropoffLocation!.trim() =>
        'المسار يجب أن يحتوي على مكانين مختلفين',
      _ when resolvedDeliveryCost == null => 'سعر التوصيل غير متاح حاليًا',
      _ => null,
    };
    if (message != null) {
      AppSnackbar.error(context, message);
      return false;
    }
    return true;
  }

  bool _validateStep(double? resolvedDeliveryCost) {
    switch (_step) {
      case 0:
        return _validateParties();
      case 1:
        return _validateShipment() &&
            (!_isOutside || _validateRoute(resolvedDeliveryCost));
      default:
        return true;
    }
  }

  void _nextStep(double? resolvedDeliveryCost) {
    if (!_validateStep(resolvedDeliveryCost)) return;
    if (_step < 2) setState(() => _step++);
  }

  void _previousStep() {
    if (_step == 0) return;
    setState(() => _step--);
  }

  void _swapParties() {
    final senderName = _senderNameController.text;
    final senderPhone = _senderPhoneController.text;
    final senderAddress = _senderAddressController.text;
    setState(() {
      _senderNameController.text = _nameController.text;
      _senderPhoneController.text = _phoneController.text;
      _senderAddressController.text = _addressController.text;
      _nameController.text = senderName;
      _phoneController.text = senderPhone;
      _addressController.text = senderAddress;
    });
  }

  Future<void> _saveRecipient() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      AppSnackbar.error(context, 'اكتب اسم ورقم المستلم قبل الحفظ');
      return;
    }
    await _storageService.saveShippingRecipient(
      name: name,
      phone: phone,
      address: _addressController.text,
    );
    if (!mounted) return;
    setState(
      () => _recentRecipients = List.of(_storageService.getShippingRecipients()),
    );
    AppSnackbar.success(context, 'تم حفظ المستلم');
  }

  void _applyRecipient(Map<String, String> recipient) {
    setState(() {
      _nameController.text = recipient['name'] ?? '';
      _phoneController.text = recipient['phone'] ?? '';
      _addressController.text = recipient['address'] ?? '';
    });
  }

  void _submit(
    bool isOutside,
    double? resolvedDeliveryCost,
    double? effectiveDeliveryCost,
  ) {
    if (!_validateParties()) {
      setState(() => _step = 0);
      return;
    }
    if (!_validateShipment()) {
      setState(() => _step = 1);
      return;
    }
    if (!_validateRoute(resolvedDeliveryCost)) {
      setState(() => _step = 1);
      return;
    }
    context.read<ShippingCubit>().submitShippingRequest(
      receiverName: _nameController.text.trim(),
      receiverPhone: _phoneController.text.trim(),
      senderName: _senderNameController.text.trim(),
      senderPhone: _senderPhoneController.text.trim(),
      senderAddress: _senderAddressController.text.trim(),
      address: isOutside ? null : _addressController.text.trim(),
      routeFrom: isOutside ? _pickupLocation : null,
      routeTo: isOutside ? _dropoffLocation : null,
      shipmentType: _selectedShipmentType!,
      notes: _descriptionController.text.trim(),
      deliveryCost: effectiveDeliveryCost!,
      collectedPrice: _isReceiver
          ? 0.0
          : (double.tryParse(_collectedPriceController.text.trim()) ?? 0.0),
      promoCode: _appliedPromoCode,
    );
  }

  Widget _fieldLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontFamily: 'Cairo',
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    ),
  );

  Widget _locationDropdown({
    required GlobalKey targetKey,
    required String label,
    required String? value,
    required bool isLoading,
    required ValueChanged<String?> onChanged,
  }) {
    final route = _selectedRoute;
    return Column(
      key: targetKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          // Recreate the form field when the other dropdown changes its value.
          key: ValueKey((label, value)),
          initialValue: value,
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          hint: const Text(
            'اختر المسار أولًا',
            style: TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textSecondary,
          ),
          decoration: _buildInputDecoration(hintText: ''),
          items: (route == null ? <String>{} : {route.from, route.to})
              .map(
                (location) => DropdownMenuItem(
                  value: location,
                  child: Text(
                    location,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ),
              )
              .toList(),
          onChanged: isLoading || route == null ? null : onChanged,
        ),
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
            ShippingSummaryRow(
              label: 'كود الخصم',
              value: _appliedPromoCode!,
            ),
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
            : 'السعر النهائي بيتأكد عند إنشاء الطلب.',
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 10,
          color: AppColors.textSecondary,
        ),
      ),
    ];
  }

  List<Widget> _footerSummary({
    required PricingState pricingState,
    required double? resolvedDeliveryCost,
  }) {
    if (resolvedDeliveryCost != null) return const [];
    if (pricingState is PricingLoading || pricingState is PricingInitial) {
      return const [
        Text(
          'جاري تحميل الأسعار...',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
        ),
      ];
    }
    return [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => context.read<PricingCubit>().load(force: true),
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(
        toolbarHeight:
            kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
        backgroundColor: AppColors.shopSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const BackButtonIcon(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => context.pop(),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
        title: Text(
          _isReceiver ? 'جلب شحنة إلى عنواني' : 'الشحن الخارجي',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: BlocConsumer<ShippingCubit, ShippingState>(
          listener: (context, state) {
            if (state is ShippingSuccess) {
              AppSnackbar.success(context, 'جار تحضير الشحن');
              context.go('/customer/history');
            } else if (state is ShippingError) {
              // Closed reception is presented full-screen by CoverageCheckHost
              // after the location check; it must not also snackbar here.
              if (getIt<CoverageController>().status !=
                  CoverageStatus.receptionClosed) {
                AppSnackbar.error(context, state.message);
              }
            }
          },
          builder: (context, state) {
            final isOutside = state.isOutside;
            final pricingState = context.watch<PricingCubit>().state;
            final resolvedDeliveryCost = isOutside
                ? _selectedRoute?.deliveryCost
                : (pricingState is PricingLoaded
                      ? pricingState.pricing.internal?.deliveryCost
                      : null);
            // Backend validates/consumes the promo but doesn't discount the
            // stored order cost itself — zero it here once a code has passed
            // check-promo, so both the client and the captain see 0 to pay.
            final double effectiveDeliveryCost =
                (_appliedPromoCode != null && _promoDiscount != null)
                ? ((resolvedDeliveryCost ?? 0.0) *
                          (1 - (_promoDiscount! / 100)))
                      .roundToDouble()
                : (resolvedDeliveryCost ?? 0.0).roundToDouble();
            final isLoading = state is ShippingLoading;
            final tourReady =
                isOutside &&
                pricingState is PricingLoaded &&
                pricingState.pricing.external.isNotEmpty &&
                !isLoading &&
                state is! ShippingSuccess &&
                _promoStatus != _PromoStatus.checking;
            setTourAvailable(tourReady);
            if (tourReady && _tourStep != _step) {
              _tourStep = _step;
              _startStepTour();
            }

            return ColoredBox(
              color: AppColors.shopSurface,
              child: CheckoutLayout(
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShippingStepProgress(
                    current: _step + 1 + widget.progressOffset,
                    total: 4,
                    title: _stepTitles[_step],
                  ),
                  const SizedBox(height: 12),
                  if (_step == 1 && isOutside) ...[
                    _sectionCard(
                      key: _routeCardKey,
                      title: 'بيانات المسار',
                      icon: Icons.route_outlined,
                      children: [
                        _fieldLabel('المسار'),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<ShippingRoute>(
                          initialValue: _selectedRoute,
                          isExpanded: true,
                          isDense: false,
                          itemHeight: null,
                          hint: const Text(
                            'اختر المسار',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: AppColors.textSecondary,
                          ),
                          decoration: _buildInputDecoration(hintText: ''),
                          items:
                              (pricingState is PricingLoaded
                                      ? pricingState.pricing.external
                                      : const <ShippingRoute>[])
                                  .toSet()
                                  .map(
                                    (route) => DropdownMenuItem(
                                      value: route,
                                      child: Text(
                                        '${route.from} - ${route.to}',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: isLoading
                              ? null
                              : (route) {
                                  if (route == null ||
                                      route == _selectedRoute) {
                                    return;
                                  }
                                  setState(() {
                                    if (_selectedRoute != null) {
                                      _nameController.clear();
                                      _phoneController.clear();
                                      _addressController.clear();
                                      _nameError = false;
                                      _phoneError = false;
                                      _addressError = false;
                                    }
                                    _selectedRoute = route;
                                    _routeReversed = false;
                                  });
                                },
                        ),
                        const SizedBox(height: 16),
                        _locationDropdown(
                          targetKey: _pickupLocationKey,
                          label: 'مكان الراسل',
                          value: _pickupLocation,
                          isLoading: isLoading,
                          onChanged: (location) {
                            if (location == null) return;
                            setState(
                              () => _routeReversed =
                                  location != _selectedRoute!.from,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _locationDropdown(
                          targetKey: _dropoffLocationKey,
                          label: 'مكان المستلم',
                          value: _dropoffLocation,
                          isLoading: isLoading,
                          onChanged: (location) {
                            if (location == null) return;
                            setState(
                              () => _routeReversed =
                                  location != _selectedRoute!.to,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_step == 0) ...[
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
                        onSubmitted: (_) =>
                            _senderPhoneFocusNode.requestFocus(),
                        inputFormatters: [
                          FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                          FilteringTextInputFormatter.deny(AppRegex.emoji),
                        ],
                        onChanged: (_) {
                          if (_senderNameError) {
                            setState(() => _senderNameError = false);
                          }
                        },
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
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
                        onSubmitted: (_) =>
                            _senderAddressFocusNode.requestFocus(),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        onChanged: (_) {
                          if (_senderPhoneError) {
                            setState(() => _senderPhoneError = false);
                          }
                        },
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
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
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
                        decoration: _buildInputDecoration(
                          hintText: 'أدخل عنوان الراسل',
                          hasError: _senderAddressError,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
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
                            setState(() => _nameError = false);
                          }
                        },
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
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
                            (isOutside
                                    ? _descriptionFocusNode
                                    : _addressFocusNode)
                                .requestFocus(),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        onChanged: (_) {
                          if (_phoneError) {
                            setState(() => _phoneError = false);
                          }
                        },
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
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
                                      FilteringTextInputFormatter.deny(
                                        AppRegex.emoji,
                                      ),
                                    ],
                                    onChanged: (_) {
                                      if (_addressError) {
                                        setState(() => _addressError = false);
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
                  if (_isReceiver) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: isLoading ? null : _swapParties,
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
                  if (_storeMode && !_isReceiver) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: isLoading ? null : _saveRecipient,
                      icon: const Icon(
                        Icons.bookmark_add_outlined,
                        size: 18,
                      ),
                      label: const Text('حفظ المستلم'),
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
                  ],
                  if (_step == 1) ...[
                  if (_storeMode && !_isReceiver &&
                      _recentRecipients.isNotEmpty) ...[
                    ShippingSectionCard(
                      key: _quickRecipientsKey,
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
                                  recipient['name'] ??
                                      recipient['phone'] ??
                                      '',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                  ),
                                ),
                                onPressed: isLoading
                                    ? null
                                    : () => _applyRecipient(recipient),
                                backgroundColor: AppColors.white,
                                side: const BorderSide(
                                  color: AppColors.border,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 16),
                  _sectionCard(
                    key: _shippingDataCardKey,
                    title: 'بيانات الشحنة',
                    icon: Icons.inventory_2_outlined,
                    children: [
                      _fieldLabel('نوع الشحنة'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedShipmentType,
                        isExpanded: true,
                        isDense: false,
                        itemHeight: null,
                        hint: const Text(
                          'اختر نوع الشحنة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textSecondary,
                        ),
                        decoration: _buildInputDecoration(hintText: ''),
                        items: ['كيس', 'طرد', 'شوال'].map((val) {
                          return DropdownMenuItem<String>(
                            value: val,
                            child: Text(
                              val,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: isLoading
                            ? null
                            : (val) =>
                                  setState(() => _selectedShipmentType = val),
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('وصف الشحنة'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _descriptionController,
                        focusNode: _descriptionFocusNode,
                        enabled: !isLoading,
                        textDirection: TextDirection.rtl,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) =>
                            _collectedPriceFocusNode.requestFocus(),
                        inputFormatters: [
                          FilteringTextInputFormatter.deny(AppRegex.emoji),
                        ],
                        maxLines: 2,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                        ),
                        decoration: _buildInputDecoration(
                          hintText: 'صف محتوى الشحنة',
                        ),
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
                            direction: stacked
                                ? Axis.vertical
                                : Axis.horizontal,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                flex: stacked ? 0 : 1,
                                child: TextField(
                                  controller: _promoController,
                                  textDirection: TextDirection.ltr,
                                  textAlign: TextAlign.right,
                                  enabled:
                                      _appliedPromoCode == null && !isLoading,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  inputFormatters: [UpperCaseTextFormatter()],
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                  ),
                                  decoration:
                                      _buildInputDecoration(
                                        hintText: 'أدخل كود الخصم',
                                        hasError:
                                            _promoStatus ==
                                            _PromoStatus.invalid,
                                      ).copyWith(
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: BorderSide(
                                            color: switch (_promoStatus) {
                                              _PromoStatus.valid =>
                                                AppColors.primaryDark,
                                              _PromoStatus.invalid =>
                                                AppColors.error,
                                              _ => AppColors.olive,
                                            },
                                          ),
                                        ),
                                      ),
                                  onChanged: (_) {
                                    if (_promoStatus != _PromoStatus.none) {
                                      setState(
                                        () => _promoStatus = _PromoStatus.none,
                                      );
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
                                          _promoStatus ==
                                                  _PromoStatus.checking ||
                                              isLoading
                                          ? null
                                          : _applyPromo,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        minimumSize: const Size(0, 48),
                                      ),
                                      child:
                                          _promoStatus == _PromoStatus.checking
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
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.]'),
                            ),
                          ],
                          onChanged: (_) {
                            if (_collectedPriceError) {
                              setState(() => _collectedPriceError = false);
                            }
                          },
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                          ),
                          decoration: _buildInputDecoration(
                            hintText: '0.00',
                            suffixText: 'ج.م',
                            hasError: _collectedPriceError,
                          ),
                        ),
                      ],
                    ],
                  ),
                  ],
                  if (_step == 2)
                    ..._reviewStep(
                      resolvedDeliveryCost: resolvedDeliveryCost,
                      effectiveDeliveryCost: effectiveDeliveryCost,
                    ),
                ],
              ),
              footer: ShippingWizardFooter(
                summary: _footerSummary(
                  pricingState: pricingState,
                  resolvedDeliveryCost: resolvedDeliveryCost,
                ),
                actionLabel: _step == 2 ? 'تأكيد الشحن' : 'التالي',
                actionKey: _step == 2 ? _submitButtonKey : null,
                onAction: _step == 2
                    ? (isLoading
                          ? null
                          : () => _submit(
                              isOutside,
                              resolvedDeliveryCost,
                              effectiveDeliveryCost,
                            ))
                    : () => _nextStep(resolvedDeliveryCost),
                onBack: _step == 0 ? null : _previousStep,
                busy: isLoading,
              ),
            ));
          },
        ),
      ),
    );
  }
}
