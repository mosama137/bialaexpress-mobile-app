import 'package:flutter/material.dart';
import '../../../../core/widgets/coverage_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../../../../core/widgets/section_card.dart';
import '../../../customer_history/domain/usecases/check_promo_usecase.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../cubit/shop_cubit.dart';
import '../cubit/shop_state.dart';
import '../shop_categories.dart';
import 'shop_item_entry_screen.dart';

enum _PromoStatus { none, checking, valid, invalid }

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
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  final _promoController = TextEditingController();
  final _checkPromoUseCase = getIt<CheckPromoUseCase>();
  int? _promoDiscount;
  final _phoneFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();
  final _notesFocusNode = FocusNode();
  final _scrollController = ScrollController();

  final _firstPlaceCardKey = GlobalKey();
  final _recipientSectionKey = GlobalKey();
  final _submitButtonKey = GlobalKey();
  bool _tourStarted = false;

  _PromoStatus _promoStatus = _PromoStatus.none;
  String? _appliedPromoCode;

  bool _nameError = false;
  bool _phoneError = false;
  bool _addressError = false;
  late final int _sessionGeneration;

  @override
  void initState() {
    super.initState();
    _sessionGeneration = _storageService.sessionGeneration;
    _nameController.text =
        _storageService.getCartRecipientName() ??
        _storageService.getFullName() ??
        '';
    _phoneController.text =
        _storageService.getCartRecipientPhone() ??
        _storageService.getPhoneNumber() ??
        '';
    _addressController.text =
        _storageService.getCartRecipientAddress() ??
        _storageService.getAddress() ??
        '';
    _notesController.text = _storageService.getCartRecipientNotes() ?? '';
    final initialAddress = _addressController.text;
    getIt<UserProfileService>().refresh().then((updated) {
      if (updated &&
          mounted &&
          _sessionGeneration == _storageService.sessionGeneration &&
          _storageService.getCartRecipientAddress() == null &&
          _addressController.text == initialAddress) {
        _addressController.text = _storageService.getAddress() ?? '';
      }
    });

    for (final c in [
      _nameController,
      _phoneController,
      _addressController,
      _notesController,
    ]) {
      c.addListener(_onRecipientFieldChanged);
    }
  }

  void _onRecipientFieldChanged() {
    if (_sessionGeneration != _storageService.sessionGeneration) return;
    setState(() {
      _nameError = false;
      _phoneError = false;
      _addressError = false;
    });
    _storageService.saveCartRecipientInfo(
      name: _nameController.text,
      phone: _phoneController.text,
      address: _addressController.text,
      notes: _notesController.text,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    _promoController.dispose();
    _phoneFocusNode.dispose();
    _addressFocusNode.dispose();
    _notesFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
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
        fontSize: 14,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: AppColors.white,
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

  /// Validates the recipient fields, highlights the invalid ones with a red
  /// border, and toasts the first problem found. Returns true when ready.
  bool _validateAndHighlight(double? deliveryCost) {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final address = _addressController.text.trim();

    final nameError = name.isEmpty || !AppRegex.lettersOnly.hasMatch(name);
    final phoneError = !AppRegex.phone.hasMatch(phone);
    final addressError = address.isEmpty;

    setState(() {
      _nameError = nameError;
      _phoneError = phoneError;
      _addressError = addressError;
    });

    final message = switch (true) {
      _ when nameError => 'اسم المستلم يجب أن يحتوي على حروف فقط',
      _ when phoneError => 'رقم المستلم يجب أن يبدأ بـ 01 ويتكون من 11 رقم',
      _ when addressError => 'الرجاء إدخال العنوان',
      _ when deliveryCost == null => 'سعر التوصيل غير متاح حاليًا',
      _ => null,
    };
    if (message != null) {
      AppSnackbar.error(context, message);
      return false;
    }
    return true;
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

  void _submit(double? deliveryCost, double? effectiveDeliveryCost) {
    if (!_validateAndHighlight(deliveryCost)) return;
    context.read<ShopCubit>().submitOrder(
      receiverName: _nameController.text.trim(),
      receiverPhone: _phoneController.text.trim(),
      address: _addressController.text.trim(),
      notes: _notesController.text.trim(),
      deliveryCost: effectiveDeliveryCost!,
      promoCode: _appliedPromoCode,
    );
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
          backgroundColor: AppColors.transparent,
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
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: Directionality(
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
              final canSubmit = cart.isNotEmpty && !isLoading;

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
                            size: 64,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'لم تقم بإضافة أي طلبات بعد',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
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
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: double.infinity,
                              minHeight: 52,
                            ),
                            child: ElevatedButton(
                              onPressed: () => context.go('/customer/home'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 0,
                              ),
                              child: const Text(
                                'تسوق الآن',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 16,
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
                          'اضغط على أي متجر عشان تضيف منتجات أكتر، أو استخدم + و - لتعديل الكمية.',
                    ),
                    AppTourStep(
                      targetKey: _recipientSectionKey,
                      title: 'بيانات الاستلام',
                      description:
                          'أدخل بيانات الشخص اللي هيستلم الطلب: الاسم، الرقم، والعنوان.',
                    ),
                    AppTourStep(
                      targetKey: _submitButtonKey,
                      title: 'أكد طلبك',
                      description:
                          'بعد ما تتأكد من كل حاجة، اضغط هنا لتأكيد الطلب.',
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
                    const CoverageBanner(),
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
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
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
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'سيقوم الكابتن بالتواصل معك لتأكيد إجمالي المبلغ قبل الشراء',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SectionCard(
                      key: _recipientSectionKey,
                      title: 'بيانات الاستلام',
                      icon: Icons.person_pin_circle_outlined,
                      children: [
                        const Text(
                          'اسم المستلم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => _phoneFocusNode.requestFocus(),
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                            FilteringTextInputFormatter.deny(AppRegex.emoji),
                          ],
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                          ),
                          decoration: _decoration(
                            hintText: 'أدخل اسم المستلم',
                            hasError: _nameError,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'رقم المستلم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _phoneController,
                          focusNode: _phoneFocusNode,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => _addressFocusNode.requestFocus(),
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(11),
                          ],
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                          ),
                          decoration: _decoration(
                            hintText: '01xxxxxxxxx',
                            hasError: _phoneError,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'عنوان المستلم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _addressController,
                          focusNode: _addressFocusNode,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => _notesFocusNode.requestFocus(),
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(AppRegex.emoji),
                          ],
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                          ),
                          decoration: _decoration(
                            hintText: 'أدخل العنوان',
                            hasError: _addressError,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ملاحظات (اختياري)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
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
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                      decoration: _decoration(hintText: 'أضف ملاحظة إن وجدت'),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'كود الخصم (اختياري)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildPromoField(),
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
                          if (isPricingLoading)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: AppLoadingIndicator(
                                color: AppColors.primaryDark,
                                size: 16,
                                strokeWidth: 2,
                              ),
                            )
                          else if (pricingFailed)
                            TextButton(
                              onPressed: () =>
                                  context.read<PricingCubit>().load(),
                              child: const Text(
                                'فشل التحميل، أعد المحاولة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  color: AppColors.error,
                                ),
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
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ],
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
                        ],
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        key: _submitButtonKey,
                        constraints: const BoxConstraints(
                          minWidth: double.infinity,
                          minHeight: 56,
                        ),
                        child: ElevatedButton(
                          onPressed: canSubmit
                              ? () =>
                                    _submit(deliveryCost, effectiveDeliveryCost)
                              : null,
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
                              : const Text(
                                  'تأكيد الطلب',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDeep,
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
    );
  }

  Widget _buildPromoField() {
    final borderColor = switch (_promoStatus) {
      _PromoStatus.valid => AppColors.primaryDark,
      _PromoStatus.invalid => AppColors.error,
      _ => AppColors.olive,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 360 ||
                MediaQuery.textScalerOf(context).scale(15) > 20;
            return Flex(
              direction: stacked ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  flex: stacked ? 0 : 1,
                  child: TextField(
                    controller: _promoController,
                    enabled: _appliedPromoCode == null,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [UpperCaseTextFormatter()],
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                    onChanged: (_) {
                      if (_promoStatus != _PromoStatus.none) {
                        setState(() => _promoStatus = _PromoStatus.none);
                      }
                    },
                    decoration:
                        _decoration(
                          hintText: 'أدخل كود الخصم',
                          hasError: _promoStatus == _PromoStatus.invalid,
                        ).copyWith(
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: borderColor,
                              width: 1,
                            ),
                          ),
                        ),
                  ),
                ),
                const SizedBox(width: 8, height: 8),
                _appliedPromoCode != null
                    ? OutlinedButton(
                        onPressed: _clearPromo,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'إزالة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : ElevatedButton(
                        onPressed: _promoStatus == _PromoStatus.checking
                            ? null
                            : _applyPromo,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _promoStatus == _PromoStatus.checking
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
                                  fontWeight: FontWeight.bold,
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
      ],
    );
  }

  Widget _buildPlaceCard(
    BuildContext context,
    ShopPlace place,
    int placeIndex,
  ) {
    final meta = shopCategoryMetaFor(place.category ?? place.name);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(6),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => openShopPlace(context, place),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryLightTint,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: meta?.svg != null
                          ? SvgPicture.asset(
                              meta!.svg!,
                              width: 20,
                              height: 20,
                              colorFilter: const ColorFilter.mode(
                                AppColors.primaryDark,
                                BlendMode.srcIn,
                              ),
                            )
                          : Icon(
                              meta?.icon ?? Icons.storefront_outlined,
                              size: 20,
                              color: AppColors.primaryDark,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      place.name,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.textSecondary,
                  ),
                  IconButton(
                    tooltip: 'حذف المكان',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.error,
                      size: 20,
                    ),
                    onPressed: () => _confirmRemovePlace(context, placeIndex),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              children: [
                for (
                  int itemIndex = 0;
                  itemIndex < place.items.length;
                  itemIndex++
                )
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                        colors: [
                          AppColors.primaryLightTint.withValues(alpha: 0.55),
                          AppColors.primaryLightTint.withValues(alpha: 0.15),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final stacked =
                            constraints.maxWidth < 440 ||
                            MediaQuery.textScalerOf(context).scale(14) > 20;
                        return Flex(
                          direction: stacked ? Axis.vertical : Axis.horizontal,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(
                              flex: stacked ? 0 : 1,
                              child: Row(
                                children: [
                                  ProductThumbnail(
                                    imageUrl: place.items[itemIndex].imgUrl,
                                    category: place.category ?? place.name,
                                    size: 36,
                                    borderRadius: 9,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      place.items[itemIndex].name,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 14,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8, height: 8),
                            SizedBox(
                              width: stacked ? constraints.maxWidth : 220,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: AppColors.white,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'تقليل الكمية',
                                            icon: const Icon(
                                              Icons.remove_rounded,
                                              size: 18,
                                              color: AppColors.primaryDark,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            visualDensity:
                                                VisualDensity.standard,
                                            onPressed: () => context
                                                .read<ShopCubit>()
                                                .updateItemQuantity(
                                                  placeIndex,
                                                  itemIndex,
                                                  -1,
                                                ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              '${place.items[itemIndex].formattedQuantity} ${place.items[itemIndex].unit}',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'زيادة الكمية',
                                            icon: const Icon(
                                              Icons.add_rounded,
                                              size: 18,
                                              color: AppColors.primaryDark,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            visualDensity:
                                                VisualDensity.standard,
                                            onPressed: () => context
                                                .read<ShopCubit>()
                                                .updateItemQuantity(
                                                  placeIndex,
                                                  itemIndex,
                                                  1,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'حذف المنتج',
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppColors.error,
                                    ),
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    visualDensity: VisualDensity.standard,
                                    onPressed: () => _confirmRemoveItem(
                                      context,
                                      placeIndex,
                                      itemIndex,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
