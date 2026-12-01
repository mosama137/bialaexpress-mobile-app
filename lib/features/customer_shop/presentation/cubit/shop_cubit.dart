import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/domain/usecases/create_order_usecase.dart';
import 'shop_state.dart';

@lazySingleton
class ShopCubit extends Cubit<ShopState> {
  final OrdersHistoryStore _ordersHistoryStore;
  final CreateOrderUseCase _createOrderUseCase;
  final StorageService _storageService;

  ShopCubit(this._ordersHistoryStore, this._createOrderUseCase, this._storageService)
      : super(const ShopInitial(cart: [])) {
    _restoreCart();
  }

  /// Runs in the constructor of a lazySingleton, so a throw here breaks the
  /// shop for good: the unreadable cart stays in storage and takes the tab
  /// down again on every launch. Drop a cart we can't read instead — losing
  /// it is recoverable, a permanently broken shop tab is not.
  void _restoreCart() {
    final json = _storageService.getCartJson();
    if (json == null) return;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) {
        _storageService.clearCart();
        return;
      }
      final cart = decoded
          .whereType<Map<String, dynamic>>()
          .map((place) => ShopPlace.fromJson(place))
          .toList();
      if (cart.isNotEmpty) emit(ShopUpdated(cart: cart));
    } catch (_) {
      _storageService.clearCart();
    }
  }

  @override
  void onChange(Change<ShopState> change) {
    super.onChange(change);
    if (change.currentState.cart != change.nextState.cart) {
      if (change.nextState.cart.isEmpty) {
        _storageService.clearCart();
      } else {
        _storageService.saveCartJson(jsonEncode(change.nextState.cart.map((p) => p.toJson()).toList()));
      }
    }
  }

  /// Adds a new place to the cart, or appends its items to an existing
  /// place with the same name and [category] (reselecting the same store
  /// merges). A null [category] matches legacy/custom places the same way
  /// store-less carts always did, so the same store name can exist once per
  /// category without merging across categories.
  void addOrMergePlace(
    String placeName,
    List<ShopItem> items, {
    String? category,
  }) {
    final currentCart = List<ShopPlace>.from(state.cart);
    final existingIndex = currentCart.indexWhere(
      (p) => p.name == placeName && p.category == category,
    );

    if (existingIndex >= 0) {
      final existing = currentCart[existingIndex];
      currentCart[existingIndex] = ShopPlace(
        name: existing.name,
        items: [...existing.items, ...items],
        status: existing.status,
        category: existing.category,
      );
    } else {
      currentCart.add(
        ShopPlace(name: placeName, items: items, category: category),
      );
    }

    emit(ShopUpdated(cart: currentCart));
  }

  /// Persists a temporary prescription URL when no pharmacy store is selected yet.
  Future<void> savePrescriptionDraftUrl(String imgUrl) async {
    try {
      await _storageService.savePrescriptionDraft(imgUrl);
    } catch (_) {}
  }

  String? getPrescriptionDraftUrl() {
    try {
      return _storageService.getPrescriptionDraftUrl();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPrescriptionDraft() async {
    try {
      await _storageService.clearPrescriptionDraft();
    } catch (_) {}
  }

  /// Adds or replaces the prescription image item for [placeName]/[category].
  /// Persisted immediately via [onChange] so it survives app restarts.
  void setPrescriptionForPlace(
    String placeName,
    String imgUrl, {
    String? category,
  }) {
    final trimmedUrl = imgUrl.trim();
    if (trimmedUrl.isEmpty) return;

    final prescriptionItem = ShopItem(
      name: kPrescriptionItemName,
      quantity: 1,
      unit: kPrescriptionItemUnit,
      imgUrl: trimmedUrl,
    );

    final currentCart = List<ShopPlace>.from(state.cart);
    final existingIndex = currentCart.indexWhere(
      (p) => p.name == placeName && p.category == category,
    );

    if (existingIndex >= 0) {
      final existing = currentCart[existingIndex];
      final updatedItems = List<ShopItem>.from(existing.items);
      final rxIndex = updatedItems.indexWhere((item) => item.isPrescription);
      if (rxIndex >= 0) {
        updatedItems[rxIndex] = prescriptionItem;
      } else {
        updatedItems.insert(0, prescriptionItem);
      }
      currentCart[existingIndex] = ShopPlace(
        name: existing.name,
        items: updatedItems,
        status: existing.status,
        category: existing.category,
      );
    } else {
      currentCart.add(
        ShopPlace(
          name: placeName,
          items: [prescriptionItem],
          category: category,
        ),
      );
    }

    emit(ShopUpdated(cart: currentCart));
  }

  /// Removes any prescription item from [placeName]/[category], removing the
  /// place itself if no other items remain.
  void removePrescriptionForPlace(
    String placeName, {
    String? category,
  }) {
    final currentCart = List<ShopPlace>.from(state.cart);
    final existingIndex = currentCart.indexWhere(
      (p) => p.name == placeName && p.category == category,
    );
    if (existingIndex < 0) return;

    final existing = currentCart[existingIndex];
    final updatedItems = existing.items.where((item) => !item.isPrescription).toList();
    if (updatedItems.length == existing.items.length) return;

    if (updatedItems.isEmpty) {
      currentCart.removeAt(existingIndex);
    } else {
      currentCart[existingIndex] = ShopPlace(
        name: existing.name,
        items: updatedItems,
        status: existing.status,
        category: existing.category,
      );
    }

    emit(ShopUpdated(cart: currentCart));
  }

  Future<Result<String>> uploadPrescriptionImage(
    String filePath, {
    ApiClient? apiClient,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const Failure('تعذر العثور على ملف الصورة المحدد');
      }

      final lower = filePath.toLowerCase();
      final DioMediaType mediaType;
      final String filename;
      if (lower.endsWith('.png')) {
        mediaType = DioMediaType('image', 'png');
        filename = 'prescription.png';
      } else if (lower.endsWith('.webp')) {
        mediaType = DioMediaType('image', 'webp');
        filename = 'prescription.webp';
      } else {
        mediaType = DioMediaType('image', 'jpeg');
        filename = 'prescription.jpg';
      }

      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          filePath,
          filename: filename,
          contentType: mediaType,
        ),
      });

      final client = apiClient ?? getIt<ApiClient>();
      final response = await client.dio.post(
        ApiEndpoints.clientUploadPrescription,
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      final data = response.data;
      if (data is Map && data['success'] == true) {
        final payload = data['data'];
        if (payload is Map && payload['imgUrl'] is String) {
          final imgUrl = (payload['imgUrl'] as String).trim();
          if (imgUrl.isNotEmpty) {
            return Success(imgUrl);
          }
        }
      }
      return const Failure('فشل رفع صورة الروشتة، حاول مرة أخرى');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        return const Failure('تم إلغاء رفع الصورة');
      }
      final status = e.response?.statusCode;
      if (status == 413) {
        return const Failure('حجم الصورة كبير جداً (الحد الأقصى 5 ميجابايت)');
      }
      if (status == 415 || status == 422) {
        return const Failure('صيغة الصورة غير مدعومة، اختر صورة JPEG أو PNG أو WebP');
      }
      if (status == 503) {
        return const Failure('الخادم مشغول حالياً بمعالجة صور أخرى، حاول بعد لحظات');
      }
      final msg = e.response?.data is Map ? e.response?.data['message']?.toString() : null;
      return Failure(msg ?? 'تعذر رفع صورة الروشتة، تحقق من اتصالك بالإنترنت');
    } catch (_) {
      return const Failure('حدث خطأ غير متوقع أثناء رفع صورة الروشتة');
    }
  }

  /// Removes a single item; removes the whole place if it was the last item.
  void removeItem(int placeIndex, int itemIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    if (itemIndex < 0 || itemIndex >= place.items.length) return;
    final updatedItems = List<ShopItem>.from(place.items)..removeAt(itemIndex);

    if (updatedItems.isEmpty) {
      currentCart.removeAt(placeIndex);
    } else {
      currentCart[placeIndex] = ShopPlace(
        name: place.name,
        items: updatedItems,
        status: place.status,
        category: place.category,
      );
    }

    emit(ShopUpdated(cart: currentCart));
  }

  void removePlace(int placeIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart)..removeAt(placeIndex);
    emit(ShopUpdated(cart: currentCart));
  }

  /// Nudges an item's quantity by one step in [direction] (+1 or -1).
  /// Whole-unit-only items (قطعة/علبة) step by 1; weight/volume items step
  /// by 0.5. Never drops to zero or below — use [removeItem] to remove it.
  void updateItemQuantity(int placeIndex, int itemIndex, int direction) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;

    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    if (itemIndex < 0 || itemIndex >= place.items.length) return;

    final item = place.items[itemIndex];
    final step = kWholeUnitOnlyUnits.contains(item.unit) ? 1.0 : 0.5;
    final newQuantity = item.quantity + (direction * step);
    if (newQuantity <= 0) return;

    final updatedItems = List<ShopItem>.from(place.items);
    updatedItems[itemIndex] = item.copyWith(quantity: newQuantity);
    currentCart[placeIndex] = ShopPlace(
      name: place.name,
      items: updatedItems,
      status: place.status,
      category: place.category,
    );

    emit(ShopUpdated(cart: currentCart));
  }

  Future<void> submitOrder({
    required String receiverName,
    required String receiverPhone,
    required String address,
    required String notes,
    required double deliveryCost,
    String? promoCode,
  }) async {
    // See ShippingCubit.submitShippingRequest: the disabled button is a frame
    // behind the tap, so guard the duplicate order here too.
    if (state is ShopLoading) return;

    final currentCart = state.cart;
    emit(ShopLoading(cart: currentCart));

    final body = {
      'orderType': 'SHOPPING',
      'deliveryCost': deliveryCost.toStringAsFixed(2),
      'receiverAddress': address,
      'receiverPhone': receiverPhone,
      'receiverName': receiverName,
      if (notes.isNotEmpty) 'notes': notes,
      if (promoCode != null && promoCode.isNotEmpty) 'promoCode': promoCode,
      'shops': currentCart
          .map((place) => {
                'shopName': place.name,
                'items': place.items
                    .map((item) => {
                          'itemName': item.name,
                          'quantity': item.quantity,
                          'unit': item.unit,
                          if (item.imgUrl != null) 'imgUrl': item.imgUrl,
                        })
                    .toList(),
              })
          .toList(),
    };

    final result = await _createOrderUseCase.call(body);
    switch (result) {
      case Success(data: final orderId):
        _ordersHistoryStore.addOrder(
          orderId: orderId,
          type: OrderType.shopping,
          totalPrice: deliveryCost,
          details: ShoppingOrderDetails(
            receiverName: receiverName,
            receiverPhone: receiverPhone,
            address: address,
            places: currentCart,
          ),
        );
        await clearPrescriptionDraft();
        emit(const ShopSuccess(cart: []));
      case Failure(message: final message):
        emit(ShopError(message: message, cart: currentCart));
    }
  }
}
