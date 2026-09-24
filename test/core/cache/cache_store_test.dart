import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';

void main() {
  late CacheStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = CacheStore(await SharedPreferences.getInstance());
  });

  test('save then read round-trips the value and sets cachedAt', () async {
    await store.save('k', {'a': 1, 'b': 'x'});

    final result = await store.read('k', (json) => json);

    expect(result, isNotNull);
    expect(result!.value, {'a': 1, 'b': 'x'});
    expect(result.cachedAt, isA<DateTime>());
  });

  test('read returns null for a missing key', () async {
    final result = await store.read('missing', (json) => json);
    expect(result, isNull);
  });

  test('cachedAt returns null for a missing key, non-null after save', () async {
    expect(await store.cachedAt('k2'), isNull);
    await store.save('k2', {});
    expect(await store.cachedAt('k2'), isA<DateTime>());
  });
}
