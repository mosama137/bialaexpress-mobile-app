import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/app_image_cache_manager.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/result.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../domain/entities/ad.dart';
import '../../domain/usecases/get_ads_usecase.dart';

@injectable
class AdsCubit extends Cubit<List<Ad>> {
  final GetAdsUseCase _getAdsUseCase;
  final CacheStore _cacheStore;
  final BaseCacheManager? _customCacheManager;
  final RetryScheduler _retryScheduler;

  static const _adsCacheKey = 'ads';

  AdsCubit(
    this._getAdsUseCase,
    this._cacheStore, [
    @ignoreParam RetryScheduler? retryScheduler,
    @ignoreParam BaseCacheManager? cacheManager,
  ]) : _retryScheduler = retryScheduler ?? RetryScheduler(maxAttempts: 3),
       _customCacheManager = cacheManager,
       super(const []) {
    reload();
  }

  BaseCacheManager get _cacheManager =>
      _customCacheManager ?? AppImageCacheManager.active;

  Future<void> reload({bool isRetry = false}) async {
    if (!isRetry) {
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }

    var baseline = state;
    if (baseline.isEmpty) {
      final persistedAds = await _loadPersistedAds();
      if (isClosed) return;
      if (persistedAds != null && persistedAds.isNotEmpty) {
        final shuffled = List<Ad>.from(persistedAds)..shuffle();
        baseline = shuffled;
        emit(shuffled);
      }
    }

    final result = await _getAdsUseCase.call();
    if (isClosed) return;
    switch (result) {
      case Success(data: final ads):
        _retryScheduler.reset();
        await _persistAds(ads);
        if (isClosed) return;
        emit(List<Ad>.from(ads)..shuffle());
        // Pre-fetch/evict ad images in background so banner rendering is never
        // blocked waiting on remote image downloads.
        unawaited(_syncCache(previous: baseline, next: ads));
      case Failure():
        if (baseline.isEmpty) {
          emit(const []); // carousel already hides when empty — matches existing UX
        }
        _retryScheduler.schedule(() {
          if (!isClosed) reload(isRetry: true);
        });
    }
  }

  @override
  Future<void> close() {
    _retryScheduler.dispose();
    return super.close();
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
    final url = imgUrl.trim();
    if (url.isEmpty) return;
    try {
      final existing = await _cacheManager.getFileFromCache(url);
      if (existing != null) return;
      await _cacheManager.downloadFile(url);
    } catch (_) {
      // Non-fatal: CachedNetworkImage will retry the fetch when rendered.
    }
  }

  Future<void> _evictAd(String imgUrl) async {
    final url = imgUrl.trim();
    if (url.isEmpty) return;
    try {
      await _cacheManager.removeFile(url);
    } catch (_) {
      // Non-fatal: file may already be evicted or never cached.
    }
  }
}
