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
import '../../../../core/widgets/section_card.dart';
import '../../../customer_history/domain/usecases/check_promo_usecase.dart';
import '../../../customer_pricing/domain/entities/client_pricing.dart'
    show ShippingRoute;
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../../../customer_shop/presentation/views/shop_cart_screen.dart'
    show UpperCaseTextFormatter;
import '../cubit/shipping_cubit.dart';
import '../cubit/shipping_state.dart';
import 'internal_shipping_screen.dart';

enum _PromoStatus { none, checking, valid, invalid }

class ShippingRequestScreen extends StatelessWidget {
  final bool isOutsideType;
  const ShippingRequestScreen({super.key, required this.isOutsideType});

  @override
  Widget build(BuildContext context) => isOutsideType
      ? const _LegacyShippingRequestScreen(isOutsideType: true)
      : const InternalShippingScreen();
}

class _LegacyShippingRequestScreen extends StatefulWidget {
  final bool isOutsideType;
  const _LegacyShippingRequestScreen({required this.isOutsideType});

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
    context.read<ShippingCubit>().init(widget.isOutsideType);

    _senderNameController.text = _storageService.getFullName() ?? '';
    _senderPhoneController.text = _storageService.getPhoneNumber() ?? '';
    _senderAddressController.text = _storageService.getAddress() ?? '';
    final generation = _storageService.sessionGeneration;
    _senderAddressController.addListener(() => _senderAddressEdited = true);
    getIt<UserProfileService>().refresh().then((updated) {
      if (updated &&
          mounted &&
          generation == _storageService.sessionGeneration &&
          !_senderAddressEdited) {
        _senderAddressController.text = _storageService.getAddress() ?? '';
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

  void _startFormTour() {
    startTourOnce(
      // The legacy ID was also completed by the old internal form.
      tourId: 'external_shipping_request_screen_tour',
      steps: () => [
        if (widget.isOutsideType) ...[
          AppTourStep(
            targetKey: _routeCardKey,
            title: 'بيانات المسار',
            description:
                'اختار مسار الشحنة هنا. مكان الراسل والمستلم بيتحددوا تلقائيًا. تغيير المسار بيمسح بيانات المستلم.',
          ),
          AppTourStep(
            targetKey: _pickupLocationKey,
            title: 'مكان الراسل',
            description:
                'اختار مكان استلام الشحنة من الراسل. المكان التاني بيتحدد للمستلم تلقائيًا، بنفس سعر المسار.',
          ),
          AppTourStep(
            targetKey: _dropoffLocationKey,
            title: 'مكان المستلم',
            description:
                'ده مكان توصيل الشحنة. لو غيرته، مكان الراسل بيتبدل تلقائيًا عشان المكانين مايبقوش نفس المكان.',
          ),
        ],
        AppTourStep(
          targetKey: _senderCardKey,
          title: 'بيانات الراسل',
          description: 'بيانات اللي هيبعت الشحنة — اسمه، رقمه، وعنوانه.',
        ),
        AppTourStep(
          targetKey: _receiverCardKey,
          title: 'بيانات المستلم',
          description: widget.isOutsideType
              ? 'اكتب اسم ورقم اللي هيستلم الشحنة في المكان المختار في بيانات المسار.'
              : 'بيانات اللي هيستلم الشحنة، اسمه ورقمه وعنوانه.',
        ),
        AppTourStep(
          targetKey: _shippingDataCardKey,
          title: 'بيانات الشحنة',
          description: 'نوع الشحنة، وصفها، وأي كود خصم أو سعر تحصيل.',
        ),
        AppTourStep(
          targetKey: _submitButtonKey,
          title: 'تأكيد الشحن',
          description: 'بعد ما تملأ البيانات، اضغط هنا لتأكيد طلب الشحن.',
        ),
      ],
    );
  }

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
        fontSize: 14,
      ),
      suffixText: suffixText,
      suffixStyle: const TextStyle(
        fontFamily: 'Cairo',
        color: AppColors.textSecondary,
        fontWeight: FontWeight.bold,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: readOnly ? AppColors.surface : AppColors.white,
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.olive, width: 1),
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

  /// Validates every field, highlights the invalid ones with a red border,
  /// and toasts the first problem found. Returns true when the form is
  /// actually ready to submit.
  bool _validateAndHighlight(bool isOutside, double? resolvedDeliveryCost) {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final senderName = _senderNameController.text.trim();
    final senderPhone = _senderPhoneController.text.trim();
    final address = _addressController.text.trim();
    final collectedPriceText = _collectedPriceController.text.trim();

    final nameError = name.isEmpty || !AppRegex.lettersOnly.hasMatch(name);
    final phoneError = !AppRegex.phone.hasMatch(phone);
    final senderNameError =
        senderName.isEmpty || !AppRegex.lettersOnly.hasMatch(senderName);
    final senderPhoneError = !AppRegex.phone.hasMatch(senderPhone);
    final addressError = !isOutside && address.isEmpty;
    final collectedPriceError =
        collectedPriceText.isNotEmpty &&
        double.tryParse(collectedPriceText) == null;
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
      _collectedPriceError = collectedPriceError;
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
      _ when collectedPriceError => 'سعر التحصيل يجب أن يكون أرقامًا فقط',
      _ when _selectedShipmentType == null => 'الرجاء اختيار نوع الشحنة',
      _ when isOutside && _selectedRoute == null => 'الرجاء اختيار المسار',
      _
          when isOutside &&
              (_pickupLocation!.trim().isEmpty ||
                  _dropoffLocation!.trim().isEmpty ||
                  _pickupLocation!.trim() == _dropoffLocation!.trim()) =>
        'المسار يجب أن يحتوي على مكانين مختلفين',
      _ when _descriptionController.text.trim().isEmpty =>
        'الرجاء إدخال وصف الشحنة',
      _ when resolvedDeliveryCost == null => 'سعر التوصيل غير متاح حاليًا',
      _ => null,
    };
    if (message != null) {
      AppSnackbar.error(context, message);
      return false;
    }
    return true;
  }

  void _submit(
    bool isOutside,
    double? resolvedDeliveryCost,
    double? effectiveDeliveryCost,
  ) {
    if (!_validateAndHighlight(isOutside, resolvedDeliveryCost)) return;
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
      collectedPrice:
          double.tryParse(_collectedPriceController.text.trim()) ?? 0.0,
      promoCode: _appliedPromoCode,
    );
  }

  Widget _fieldLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontFamily: 'Cairo',
      fontSize: 14,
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
              fontSize: 14,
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
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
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
    return SectionCard(key: key, title: title, icon: icon, children: children);
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(
        toolbarHeight:
            kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
        backgroundColor: AppColors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const BackButtonIcon(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => context.pop(),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
        title: const Text(
          'تفاصيل الشحنة',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 20,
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
            if (tourReady) _startFormTour();

            return CheckoutLayout(
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isOutside) ...[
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
                              fontSize: 14,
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
                                          fontSize: 15,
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
                          fontSize: 15,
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
                          fontSize: 15,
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
                          fontSize: 15,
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
                          fontSize: 15,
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
                          fontSize: 15,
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
                                      fontSize: 15,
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
                            fontSize: 14,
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
                                fontSize: 15,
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
                          fontSize: 15,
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
                                    fontSize: 15,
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
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        onChanged: (_) {
                          if (_collectedPriceError) {
                            setState(() => _collectedPriceError = false);
                          }
                        },
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                        ),
                        decoration: _buildInputDecoration(
                          hintText: '0.00',
                          suffixText: 'ج.م',
                          hasError: _collectedPriceError,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              footer: Container(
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        const Text(
                          'سعر التوصيل',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${effectiveDeliveryCost.toStringAsFixed(2)} ج.م',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    if (resolvedDeliveryCost == null &&
                        (pricingState is PricingLoading ||
                            pricingState is PricingInitial)) ...[
                      const SizedBox(height: 6),
                      const Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            'جاري تحميل الأسعار...',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: AppLoadingIndicator(
                              color: AppColors.primaryDark,
                              size: 14,
                              strokeWidth: 2,
                            ),
                          ),
                        ],
                      ),
                    ] else if (pricingState is PricingError) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.read<PricingCubit>().load(),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size(48, 48),
                          ),
                          child: const Text(
                            'فشل تحميل الأسعار، أعد المحاولة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      key: _submitButtonKey,
                      constraints: const BoxConstraints(
                        minWidth: double.infinity,
                        minHeight: 56,
                      ),
                      child: ElevatedButton(
                        onPressed: isLoading
                            ? null
                            : () => _submit(
                                isOutside,
                                resolvedDeliveryCost,
                                effectiveDeliveryCost,
                              ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor: AppColors.primaryMuted
                              .withValues(alpha: 0.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: AppLoadingIndicator(
                                  color: AppColors.primaryDeep,
                                  size: 24,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Text(
                                    'تأكيد الشحن',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryDeep,
                                    ),
                                  ),
                                  Icon(
                                    Icons.local_shipping,
                                    color: AppColors.primaryDeep,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
