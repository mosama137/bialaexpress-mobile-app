import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/domain/usecases/create_order_usecase.dart';
import '../shop_categories.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../../data/prescription_upload_service.dart';
import 'shop_state.dart';

@lazySingleton
class ShopCubit extends Cubit<ShopState> {
  final OrdersHistoryStore _ordersHistoryStore;
  final CreateOrderUseCase _createOrderUseCase;
  final StorageService _storageService;

  bool _suppressCartPersistence = false;

  ShopCubit(this._ordersHistoryStore, this._createOrderUseCase, this._storageService)
      : super(const ShopInitial(cart: [])) {
    _restoreCart();
    addSessionInvalidationListener(_storageService, _onSessionInvalidated);
  }

  void _onSessionInvalidated() {
    if (isClosed) return;
    _suppressCartPersistence = true;
    try {
      emit(const ShopInitial(cart: []));
    } finally {
      _suppressCartPersistence = false;
    }
  }

  /// Restores the persisted cart from disk when returning to customer mode
  /// after a role switch (`USER` -> `STORE`/`CAPTAIN` -> `USER`).
  void restoreForCurrentSession() {
    if (isClosed || state.cart.isNotEmpty) return;
    _suppressCartPersistence = true;
    try {
      _restoreCart();
    } finally {
      _suppressCartPersistence = false;
    }
  }

  /// Clears the in-memory cart and persisted cart snapshot.
  void reset() {
    if (isClosed) return;
    emit(const ShopInitial(cart: []));
  }

  @override
  Future<void> close() {
    removeSessionInvalidationListener(_storageService, _onSessionInvalidated);
    return super.close();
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
    if (_suppressCartPersistence) return;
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
    int? storeId,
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
        storeId: storeId ?? existing.storeId,
      );
    } else {
      currentCart.add(
        ShopPlace(
          name: placeName,
          items: items,
          category: category,
          storeId: storeId,
        ),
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
    int? storeId,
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
        storeId: storeId ?? existing.storeId,
      );
    } else {
      currentCart.add(
        ShopPlace(
          name: placeName,
          items: [prescriptionItem],
          category: category,
          storeId: storeId,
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
        storeId: existing.storeId,
      );
    }

    emit(ShopUpdated(cart: currentCart));
  }

  Future<Result<String>> uploadPrescriptionImage(
    String filePath, {
    ApiClient? apiClient,
  }) => const PrescriptionUploadService().upload(filePath, apiClient: apiClient);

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
        storeId: place.storeId,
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
      storeId: place.storeId,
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
          .map((place) {
            int? resolvedStoreId = place.storeId;
            if (resolvedStoreId == null && getIt.isRegistered<ShopStoresCubit>()) {
              final apiCat = shopCategoryMetaFor(place.category ?? place.name)?.apiCategory;
              resolvedStoreId = getIt<ShopStoresCubit>().state.storeIdFor(apiCat, place.name);
            }
            return {
              'shopName': place.name,
              'storeId': ?resolvedStoreId,
              'items': place.items
                  .map((item) => {
                        'itemName': item.name,
                        'quantity': item.quantity,
                        'unit': item.unit,
                        if (item.imgUrl != null) 'imgUrl': item.imgUrl,
                        if (item.price != null) 'price': item.price,
                        if (item.compareAtPrice != null)
                          'compareAtPrice': item.compareAtPrice,
                        if (item.productId != null) 'productId': item.productId,
                      })
                  .toList(),
            };
          })
          .toList(),
    };

    final result = await _createOrderUseCase.call(body);
    if (isClosed) return;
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
        if (isClosed) return;
        emit(const ShopSuccess(cart: []));
      case Failure(message: final message):
        emit(ShopError(message: message, cart: currentCart));
    }
  }
}
