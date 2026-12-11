import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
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
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../../core/models/client_service_area.dart';
import '../../../../core/widgets/order_pressure_banner.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../customer_history/domain/usecases/check_promo_usecase.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../cubit/shop_cubit.dart';
import '../cubit/shop_state.dart';
import '../shop_categories.dart';
import '../widgets/shop_item_tile.dart';
import 'shop_item_entry_screen.dart';

part 'shop_cart_sections_part.dart';

const _errorBorderColor = AppColors.error;

enum _PromoStatus { none, checking, valid, invalid }

typedef _CartRecipient = ({String name, String phone, String address});

/// Promo codes are matched case-sensitively against what's stored on the
/// backend, which is always uppercase — force it here rather than rely on
/// every user to type it that way.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class ShopCartScreen extends StatefulWidget {
  const ShopCartScreen({super.key});

  @override
  State<ShopCartScreen> createState() => _ShopCartScreenState();
}

class _ShopCartScreenState extends State<ShopCartScreen> with AppTourMixin {
  final _storageService = getIt<StorageService>();
  final _notesController = TextEditingController();
  final _promoController = TextEditingController();
  final _checkPromoUseCase = getIt<CheckPromoUseCase>();
  int? _promoDiscount;
  final _notesFocusNode = FocusNode();
  final _scrollController = ScrollController();

  final _firstPlaceCardKey = GlobalKey();
  final _promoKey = GlobalKey();
  final _submitButtonKey = GlobalKey();
  bool _tourStarted = false;

  _PromoStatus _promoStatus = _PromoStatus.none;
  String? _appliedPromoCode;
  late final int _sessionGeneration;
  Timer? _notesDebounce;
  bool _hasPendingNotesSave = false;

  @override
  void initState() {
    super.initState();
    _sessionGeneration = _storageService.sessionGeneration;
    _notesController.text = _storageService.getCartNotes() ?? '';
    unawaited(getIt<UserProfileService>().refresh());
    if (getIt.isRegistered<OrderPressureController>()) {
      getIt<OrderPressureController>().refresh();
    }
    _notesController.addListener(_onNotesChanged);
  }

  void _onNotesChanged() {
    if (_sessionGeneration != _storageService.sessionGeneration) return;
    _hasPendingNotesSave = true;
    _notesDebounce?.cancel();
    _notesDebounce = Timer(const Duration(milliseconds: 400), _flushNotesSave);
  }

  void _flushNotesSave() {
    if (!_hasPendingNotesSave) return;
    _hasPendingNotesSave = false;
    if (_sessionGeneration != _storageService.sessionGeneration) return;
    _storageService.saveCartNotes(_notesController.text);
  }

  @override
  void dispose() {
    _notesDebounce?.cancel();
    _flushNotesSave();
    _notesController.dispose();
    _promoController.dispose();
    _notesFocusNode.dispose();
    _scrollController.dispose();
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


  InputDecoration _decoration({
    required String hintText,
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
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: AppColors.white,
      enabledBorder: hasError
          ? errorBorder
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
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

  bool _isValidName(String name) =>
      name.isNotEmpty &&
      name.length <= 100 &&
      AppRegex.lettersOnly.hasMatch(name);

  bool _isValidPhone(String phone) => AppRegex.phone.hasMatch(phone);

  bool _isValidAddress(String address) =>
      address.isNotEmpty && address.length <= 255;

  bool _isValidRecipient(_CartRecipient recipient) =>
      _isValidName(recipient.name) &&
      _isValidPhone(recipient.phone) &&
      _isValidAddress(recipient.address);

  _CartRecipient _profileRecipient() => (
    name: (_storageService.getFullName() ?? '').trim(),
    phone: (_storageService.getPhoneNumber() ?? '').trim(),
    address: (_storageService.getAddress() ?? '').trim(),
  );

  _CartRecipient _draftRecipient() => (
    name: (_storageService.getCartRecipientName() ?? '').trim(),
    phone: (_storageService.getCartRecipientPhone() ?? '').trim(),
    address: (_storageService.getCartRecipientAddress() ?? '').trim(),
  );

  _CartRecipient _recipientForOrder() {
    final profile = _profileRecipient();
    final draft = _draftRecipient();
    return (
      name: _isValidName(profile.name) ? profile.name : draft.name,
      phone: _isValidPhone(profile.phone) ? profile.phone : draft.phone,
      address: _isValidAddress(profile.address)
          ? profile.address
          : draft.address,
    );
  }

  Future<_CartRecipient?> _showRecipientSheet(_CartRecipient initial) {
    return showModalBottomSheet<_CartRecipient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.shopSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => _RecipientSheet(initial: initial),
    );
  }

  Future<void> _submit(
    double? deliveryCost,
    double? effectiveDeliveryCost,
  ) async {
    if (deliveryCost == null) {
      AppSnackbar.error(context, 'سعر التوصيل غير متاح حاليًا');
      return;
    }
    var recipient = _recipientForOrder();
    if (!_isValidRecipient(recipient)) {
      final edited = await _showRecipientSheet(recipient);
      if (edited == null || !mounted) return;
      recipient = edited;
      await _storageService.saveCartRecipientInfo(
        name: recipient.name,
        phone: recipient.phone,
        address: recipient.address,
        notes: _notesController.text,
      );
      if (!mounted) return;
    }
    if (_sessionGeneration != _storageService.sessionGeneration) return;
    context.read<ShopCubit>().submitOrder(
      receiverName: recipient.name,
      receiverPhone: recipient.phone,
      address: recipient.address,
      notes: _notesController.text.trim(),
      deliveryCost: effectiveDeliveryCost ?? deliveryCost,
      promoCode: _appliedPromoCode,
    );
  }

  Future<void> _confirmRemovePlace(BuildContext context, int placeIndex) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف المكان',
      message: 'هل أنت متأكد أنك تريد حذف هذا المكان وكل ما بداخله من طلبات؟',
      primaryLabel: 'حذف',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted) {
      context.read<ShopCubit>().removePlace(placeIndex);
    }
  }

  Future<void> _confirmRemoveItem(
    BuildContext context,
    int placeIndex,
    int itemIndex,
  ) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف المنتج',
      message: 'هل أنت متأكد أنك تريد حذف هذا المنتج من السلة؟',
      primaryLabel: 'حذف',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted) {
      context.read<ShopCubit>().removeItem(placeIndex, itemIndex);
    }
  }

  // Getting here can involve several nested pushes (category → item entry →
  // cart, possibly repeated per shop), so back always jumps straight to home
  // instead of unwinding that whole stack one screen at a time.
  void _backToHome(BuildContext context) => context.go('/customer/home');

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _backToHome(context);
      },
      child: GradientScaffold(
        appBar: AppBar(
          toolbarHeight:
              kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
          backgroundColor: AppColors.shopSurface,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const BackButtonIcon(),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => _backToHome(context),
          ),
          actions: [AppTourHelpButton(controller: tourController)],
          title: const Text(
            'السلة',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: ColoredBox(
          color: AppColors.shopSurface,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: BlocConsumer<ShopCubit, ShopState>(
              listener: (context, state) {
                if (state is ShopSuccess) {
                  _storageService.clearCartRecipientInfo();
                  AppSnackbar.success(context, 'تم تأكيد الطلب بنجاح');
                  context.go('/customer/history');
                } else if (state is ShopError) {
                  // Closed reception is presented full-screen by
                  // CoverageCheckHost after the location check; it must not
                  // also snackbar here.
                  if (getIt<CoverageController>().status !=
                      CoverageStatus.receptionClosed) {
                    AppSnackbar.error(context, state.message);
                  }
                }
              },
              builder: (context, state) {
                setTourAvailable(state.cart.isNotEmpty);
                final cart = state.cart;
                final isLoading = state is ShopLoading;
                final pricingState = context.watch<PricingCubit>().state;
                final tier = pricingState is PricingLoaded
                    ? pricingState.pricing.tierForPlaceCount(cart.length)
                    : null;
                final deliveryCost = tier?.deliveryCost;
                // Backend validates/consumes the promo but doesn't discount the
                // stored order cost itself — zero it here once a code has passed
                // check-promo, so both the client and the captain see 0 to pay.
                final effectiveDeliveryCost =
                    (_appliedPromoCode != null && _promoDiscount != null)
                    ? ((deliveryCost ?? 0.0) * (1 - (_promoDiscount! / 100)))
                          .roundToDouble()
                    : (deliveryCost ?? 0.0).roundToDouble();
                final isPricingLoading =
                    pricingState is PricingInitial ||
                    pricingState is PricingLoading;
                final pricingFailed = pricingState is PricingError;
                final areaUnavailable =
                    getIt<StorageService>().isOtherServiceArea ||
                    (pricingState is PricingLoaded &&
                        pricingState.pricing.serviceUnavailable);
                final unavailableMsg = pricingState is PricingLoaded &&
                        pricingState.pricing.message != null
                    ? pricingState.pricing.message!
                    : kAreaUnavailableMessage;
                final canSubmit =
                    cart.isNotEmpty && !isLoading && !areaUnavailable;

                if (cart.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.remove_shopping_cart_outlined,
                              size: 52,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'لم تقم بإضافة أي طلبات بعد',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'تصفح المتاجر وأضف ما تريد شراءه',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 24),
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: double.infinity,
                                minHeight: 48,
                              ),
                              child: ElevatedButton(
                                onPressed: () => context.go('/customer/home'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 0,
                                ),
                                child: const Text(
                                  'تسوق الآن',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDeep,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                // Deferred until the cart actually has a place card to
                // spotlight, rather than at initState — a first-ever visit to
                // this screen can land on the empty state above.
                if (!_tourStarted) {
                  _tourStarted = true;
                  startTourOnce(
                    tourId: 'shop_cart_screen_tour',
                    prepare: () async {
                      if (!_scrollController.hasClients) return;
                      // Replay starts from the first place without changing draft inputs.
                      _scrollController.jumpTo(
                        _scrollController.position.minScrollExtent,
                      );
                      await WidgetsBinding.instance.endOfFrame;
                    },
                    steps: () => [
                      AppTourStep(
                        targetKey: _firstPlaceCardKey,
                        title: 'راجع طلبك',
                        description:
                            'اضغط على أي متجر لإضافة منتجات جديدة، أو استخدم + و − لتعديل الكمية.',
                      ),
                      AppTourStep(
                        targetKey: _promoKey,
                        title: 'كود الخصم',
                        description:
                            'لو معاك كود خصم أضفه هنا واضغط تطبيق، والخصم يُطبق على قيمة التوصيل.',
                      ),
                      AppTourStep(
                        targetKey: _submitButtonKey,
                        title: 'أكد طلبك',
                        description:
                            'بعد التأكد من المنتجات والعنوان، اضغط هنا لإرسال طلبك للكابتن.',
                      ),
                    ],
                  );
                }

                return CheckoutLayout(
                  controller: _scrollController,
                  // Keep the form and tour targets mounted while moving between steps.
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OrderPressureBanner(margin: EdgeInsets.only(bottom: 8)),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.textSecondary,
                              size: 18,
                            ),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'سيقوم الكابتن بالتواصل معك لتأكيد إجمالي المبلغ قبل الشراء',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (
                        int placeIndex = 0;
                        placeIndex < cart.length;
                        placeIndex++
                      ) ...[
                        KeyedSubtree(
                          key: placeIndex == 0 ? _firstPlaceCardKey : null,
                          child: _buildPlaceCard(
                            context,
                            cart[placeIndex],
                            placeIndex,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 4),
                      const Text(
                        'ملاحظات (اختياري)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _notesController,
                        focusNode: _notesFocusNode,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) =>
                            _submit(deliveryCost, effectiveDeliveryCost),
                        inputFormatters: [
                          FilteringTextInputFormatter.deny(AppRegex.emoji),
                        ],
                        maxLines: 2,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                        ),
                        decoration: _decoration(hintText: 'أضف ملاحظة إن وجدت'),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'كود الخصم (اختياري)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      KeyedSubtree(
                        key: _promoKey,
                        child: _buildPromoField(),
                      ),
                    ],
                  ),
                  footer: Container(
                    padding: const EdgeInsets.all(12),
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
                        if (cart.any((p) => p.hasAnyPricedItems)) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'إجمالي المنتجات التقديري',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                '${cart.fold(0.0, (acc, p) => acc + p.estimatedGoodsTotal).toStringAsFixed(2)} ج.م',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                        if (areaUnavailable)
                          AreaUnavailableBanner(
                            message: unavailableMsg,
                            onChangeArea: () async {
                              final storage = getIt<StorageService>();
                              final picked = await showServiceAreaPickerDialog(
                                context,
                                initialAreaId: storage.getServiceAreaId(),
                                initialSuggestedName:
                                    storage.getSuggestedAreaName(),
                              );
                              if (picked != null) {
                                await getIt<UserProfileService>().update(
                                  serviceAreaId: picked.serviceAreaId,
                                  suggestedAreaName: picked.suggestedAreaName,
                                );
                                await getIt<PricingCubit>().load(force: true);
                              }
                            },
                          )
                        else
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
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (isPricingLoading || pricingFailed)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: AppLoadingIndicator(
                                  color: AppColors.primaryDark,
                                  size: 16,
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (_appliedPromoCode != null &&
                                      deliveryCost != null) ...[
                                    Text(
                                      '${deliveryCost.toStringAsFixed(2)} ج.م',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  ],
                                  Text(
                                    '${effectiveDeliveryCost.toStringAsFixed(2)} ج.م',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          key: _submitButtonKey,
                          constraints: const BoxConstraints(
                            minWidth: double.infinity,
                            minHeight: 48,
                          ),
                          child: ElevatedButton(
                            onPressed: canSubmit
                                ? () => _submit(
                                    deliveryCost,
                                    effectiveDeliveryCost,
                                  )
                                : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryDark,
                              foregroundColor: AppColors.white,
                              disabledBackgroundColor: AppColors.primaryMuted
                                  .withValues(alpha: 0.5),
                              disabledForegroundColor: AppColors.textSecondary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 0,
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: AppLoadingIndicator(
                                      color: AppColors.white,
                                      size: 22,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'تأكيد الطلب',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.white,
                                    ),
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
        ),
      ),
    );
  }

  void _updateState(VoidCallback fn) => setState(fn);
}
