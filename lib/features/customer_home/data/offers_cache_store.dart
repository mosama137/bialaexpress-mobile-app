import 'dart:convert';

import '../../../core/services/storage_service.dart';
import '../../customer_products/data/models/catalog_product_model.dart';
import '../../customer_products/domain/entities/catalog_product.dart';

/// Single source of truth for hydrating and persisting cached customer product
/// offers shared between the home carousel and the full offers directory.
class OffersCacheStore {
  final StorageService _storage;

  const OffersCacheStore(this._storage);

  List<CatalogProduct> readActiveOffers({DateTime? now}) {
    final raw = _storage.getHomeOffersJson();
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final reference = now ?? DateTime.now();
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => CatalogProductModel.fromJson(e).toEntity())
          .where(
            (p) =>
                p.hasOffer &&
                (p.offerExpiresAt == null || p.offerExpiresAt!.isAfter(reference)),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveOffers(List<CatalogProduct> offers) async {
    if (offers.isEmpty) {
      await _storage.clearHomeOffersCache();
      return;
    }
    try {
      final payload = offers
          .map(
            (p) => {
              'id': p.id,
              'category': p.category,
              'subcategoryId': p.subcategoryId,
              'subcategoryName': p.subcategoryName,
              'storeId': p.storeId,
              'storeName': p.storeName,
              'name': p.name,
              'imgUrl': p.imgUrl,
              'price': p.price,
              'compareAtPrice': p.compareAtPrice,
              'offerPrice': p.offerPrice,
              'offerExpiresAt': p.offerExpiresAt?.toIso8601String(),
              'isOfferActive': p.isOfferActive,
            },
          )
          .toList();
      await _storage.saveHomeOffersJson(jsonEncode(payload));
    } catch (_) {
      // Non-critical cache write failure.
    }
  }
}
