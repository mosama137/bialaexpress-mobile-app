import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/client_service_area.dart';
import '../../../../core/network/result.dart';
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
import '../../../../core/widgets/order_pressure_banner.dart';
import '../../../../core/widgets/service_area_picker.dart';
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
import '../widgets/shipping_receiver_sheet.dart';
import '../widgets/shipping_section_card.dart';
import '../widgets/shipping_step_progress.dart';
import '../widgets/shipping_wizard_footer.dart';
import 'internal_shipping_screen.dart';
import 'shipping_scope_screen.dart';

part 'shipping_request_sections_part.dart';

const double _dropdownMenuMaxHeight = 240;
const bool _senderAddressError = false;

enum _PromoStatus { none, checking, valid, invalid }

class _ExternalPlace {
  final String name;
  final ShippingRoute route;
  const _ExternalPlace({required this.name, required this.route});
}

String _normalizeHubName(String value) =>
    value.trim().replaceFirst(RegExp(r'^مدينة\s+'), '').replaceAll(RegExp(r'\s+'), ' ');

List<_ExternalPlace> _externalPlaces(
  List<ShippingRoute> routes,
  String hubName,
) {
  final hubNorm = _normalizeHubName(hubName);
  final places = <String, ShippingRoute>{};
  for (final route in routes) {
    final from = route.from.trim();
    final to = route.to.trim();
    final fromNorm = _normalizeHubName(from);
    final toNorm = _normalizeHubName(to);
    String? name;
    if (fromNorm == hubNorm && to.isNotEmpty && toNorm != hubNorm) {
      name = to;
    } else if (toNorm == hubNorm && from.isNotEmpty && fromNorm != hubNorm) {
      name = from;
    } else if (to.isNotEmpty && toNorm != hubNorm) {
      name = to;
    } else if (from.isNotEmpty && fromNorm != hubNorm) {
      name = from;
    }
    if (name != null) places.putIfAbsent(name, () => route);
  }
  final names = places.keys.toList()..sort();
  return [
    for (final name in names) _ExternalPlace(name: name, route: places[name]!),
  ];
}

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
  final _placeKey = GlobalKey();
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
  String? _selectedPlace;
  String get _shippingHub {
    final name = _storageService.getServiceAreaName()?.trim();
    if (name != null && name.isNotEmpty && name != 'أخرى') return name;
    return 'مدينة بيلا';
  }

  String? get _pickupLocation {
    if (!_isOutside || _selectedPlace == null) return null;
    return _isReceiver ? _selectedPlace : _shippingHub;
  }

  String? get _dropoffLocation {
    if (!_isOutside || _selectedPlace == null) return null;
    return _isReceiver ? _shippingHub : _selectedPlace;
  }

  _PromoStatus _promoStatus = _PromoStatus.none;
  int? _promoDiscount;
  String? _appliedPromoCode;
  bool _senderAddressEdited = false;
  bool _receiverAddressEdited = false;
  int _step = 0;
  int _tourStep = -1;
  final _reviewKey = GlobalKey();

  bool get _isReceiver => widget.args.role == ShippingPartyRole.receiver;
  bool get _isOutside => widget.args.isOutside ?? false;
  List<String> get _stepTitles => [
    _isReceiver ? 'بيانات الراسل' : 'بيانات المستلم',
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
  // empty, leaving the captain without a pickup address. Kept as a top-level
  // constant rather than dead mutable state until it's decided whether it
  // should be required (and for internal shipments only, as with receiver address).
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
    if (getIt.isRegistered<OrderPressureController>()) {
      getIt<OrderPressureController>().refresh();
    }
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
  }

  void _startStepTour() => startTourOnce(
    tourId: 'external_shipping_step_${_step}_tour',
    steps: () => switch (_step) {
      0 => [
        if (_isReceiver)
          AppTourStep(
            targetKey: _senderCardKey,
            title: 'بيانات الراسل',
            description: 'بيانات الشخص اللي هنستلم الشحنة منه.',
          ),
        if (!_isReceiver)
          AppTourStep(
            targetKey: _receiverCardKey,
            title: 'بيانات المستلم',
            description: 'بيانات الشخص اللي هيستلم الشحنة.',
          ),
      ],
      1 => [
        if (_isOutside) ...[
          AppTourStep(
            targetKey: _routeCardKey,
            title: 'بيانات المسار',
            description: _isReceiver
                ? 'اختار مكان استلام الشحنة، والتسليم هيتم في $_shippingHub.'
                : 'اختار مكان تسليم الشحنة، والاستلام هيتم من $_shippingHub.',
          ),
          AppTourStep(
            targetKey: _placeKey,
            title: _isReceiver ? 'مكان الراسل' : 'مكان المستلم',
            description: 'ابحث واختار المكان من القائمة.',
          ),
        ],
        AppTourStep(
          targetKey: _shippingDataCardKey,
          title: 'بيانات الشحنة',
          description: 'نوع الشحنة ووصفها، وأي كود خصم.',
        ),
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

  int _promoGeneration = 0;

  Future<void> _applyPromo() async {
    final code = _promoController.text.trim();
    if (code.isEmpty || _promoStatus == _PromoStatus.checking) return;
    final generation = ++_promoGeneration;
    setState(() => _promoStatus = _PromoStatus.checking);
    final result = await _checkPromoUseCase(code);
    if (!mounted || generation != _promoGeneration) return;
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
    _promoGeneration++;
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
        _isReceiver &&
        (senderName.isEmpty || !AppRegex.lettersOnly.hasMatch(senderName));
    final senderPhoneError =
        _isReceiver && !AppRegex.phone.hasMatch(senderPhone);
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

  Future<void> _nextStep(double? resolvedDeliveryCost) async {
    if (_step == 0 && _isReceiver && !await _ensureReceiverDetails()) return;
    if (!_validateStep(resolvedDeliveryCost)) return;
    if (_step < 2) setState(() => _step++);
  }

  Future<bool> _ensureReceiverDetails() async {
    if (!_isReceiver) return true;
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final address = _addressController.text.trim();
    if (AppRegex.lettersOnly.hasMatch(name) &&
        name.length <= 100 &&
        AppRegex.phone.hasMatch(phone) &&
        (_isOutside || address.isNotEmpty)) {
      return true;
    }
    final result = await showShippingReceiverSheet(
      context,
      initial: ShippingReceiverDetails(
        name: name,
        phone: phone,
        address: address,
      ),
      requireAddress: !_isOutside,
    );
    if (!mounted || result == null) return false;
    setState(() {
      _nameController.text = result.name;
      _phoneController.text = result.phone;
      _addressController.text = result.address;
    });
    return true;
  }

  void _previousStep() {
    if (_step == 0) return;
    setState(() => _step--);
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

  void _updateState(VoidCallback fn) => setState(fn);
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
          onPressed: () => _step == 0 ? context.pop() : _previousStep(),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
        title: Text(
          _isReceiver ? 'تفاصيل الاستلام' : 'الشحن الخارجي',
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
            final areaUnavailable =
                _storageService.isOtherServiceArea ||
                (pricingState is PricingLoaded &&
                    pricingState.pricing.serviceUnavailable);
            final externalPlaces =
                (pricingState is PricingLoaded && !areaUnavailable)
                ? _externalPlaces(pricingState.pricing.external, _shippingHub)
                : const <_ExternalPlace>[];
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

            return PopScope(
              canPop: _step == 0 && !isLoading,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop || isLoading || _step == 0) return;
                _previousStep();
              },
              child: ColoredBox(
                color: AppColors.shopSurface,
                child: CheckoutLayout(
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const OrderPressureBanner(margin: EdgeInsets.only(bottom: 8)),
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
                            _placeDropdown(
                              targetKey: _placeKey,
                              places: externalPlaces,
                              isLoading: isLoading,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_step == 0)
                        ..._buildPartyDetailsStep(
                          isOutside: isOutside,
                          isLoading: isLoading,
                        ),
                      if (_step == 1)
                        ..._buildShipmentDetailsStep(
                          isOutside: isOutside,
                          isLoading: isLoading,
                          resolvedDeliveryCost: resolvedDeliveryCost,
                          effectiveDeliveryCost: effectiveDeliveryCost,
                        ),
                      if (_step == 2)
                        ..._reviewStep(
                          resolvedDeliveryCost: resolvedDeliveryCost,
                          effectiveDeliveryCost: effectiveDeliveryCost,
                        ),
                    ],
                  ),
                  footer: ShippingWizardFooter(
                    summary: const [],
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
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
