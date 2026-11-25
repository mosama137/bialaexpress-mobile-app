import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/ad.dart';
import '../../domain/usecases/get_ads_usecase.dart';

@injectable
class AdsCubit extends Cubit<List<Ad>> {
  final GetAdsUseCase _getAdsUseCase;
  final CacheStore _cacheStore;
  final BaseCacheManager _cacheManager = DefaultCacheManager();

  static const _adsCacheKey = 'ads';

  AdsCubit(this._getAdsUseCase, this._cacheStore) : super(const []) {
    reload();
  }

  Future<void> reload() async {
    var baseline = state;
    if (baseline.isEmpty) {
      final persistedAds = await _loadPersistedAds();
      if (persistedAds != null && persistedAds.isNotEmpty) {
        final shuffled = List<Ad>.from(persistedAds)..shuffle();
        baseline = shuffled;
        emit(shuffled);
      }
    }

    final result = await _getAdsUseCase.call();
    switch (result) {
      case Success(data: final ads):
        await _syncCache(previous: baseline, next: ads);
        await _persistAds(ads);
        emit(List<Ad>.from(ads)..shuffle());
      case Failure():
        if (baseline.isEmpty) {
          emit(const []); // carousel already hides when empty — matches existing UX
        }
    }
  }

  Future<void> _persistAds(List<Ad> ads) async {
    await _cacheStore.save(_adsCacheKey, {'ads': ads.map((a) => a.toJson()).toList()});
  }

  Future<List<Ad>?> _loadPersistedAds() async {
    final cached = await _cacheStore.read(_adsCacheKey, (json) {
      final list = json['ads'] as List;
      return list.map((e) => Ad.fromJson(e as Map<String, dynamic>)).toList();
    });
    return cached?.value;
  }

  /// Diffs the previous and next ad lists by id and keeps the disk image
  /// cache in sync: newly added ads are pre-fetched, ads that dropped out
  /// (deleted or turned inactive) have their cached image evicted.
  Future<void> _syncCache({required List<Ad> previous, required List<Ad> next}) async {
    final previousIds = previous.map((ad) => ad.id).toSet();
    final nextIds = next.map((ad) => ad.id).toSet();

    final addedAds = next.where((ad) => !previousIds.contains(ad.id));
    final removedAds = previous.where((ad) => !nextIds.contains(ad.id));

    await Future.wait([
      for (final ad in addedAds) _cacheAd(ad.imgUrl),
      for (final ad in removedAds) _evictAd(ad.imgUrl),
    ]);
  }

  Future<void> _cacheAd(String imgUrl) async {
    final existing = await _cacheManager.getFileFromCache(imgUrl);
    if (existing != null) return;
    try {
      await _cacheManager.downloadFile(imgUrl);
    } catch (_) {
      // Non-fatal: CachedNetworkImage will retry the fetch when rendered.
    }
  }

  Future<void> _evictAd(String imgUrl) async {
    try {
      await _cacheManager.removeFile(imgUrl);
    } catch (_) {
      // Non-fatal: file may already be evicted or never cached.
    }
  }
}
