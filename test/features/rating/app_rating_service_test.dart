import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/services/app_rating_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final oldLaunch = DateTime.now()
      .subtract(const Duration(days: 8))
      .toIso8601String();

  Future<AppRatingService> serviceWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    return AppRatingService(prefs);
  }

  test('waits for the minimum age even with three completed orders', () async {
    final service = await serviceWith({});
    await service.recordCompletedOrders([1, 2, 3]);

    expect(service.completedOrdersCount, 3);
    expect(service.canPrompt, isFalse);
  });

  test('prompts after three unique completed orders and seven days', () async {
    final service = await serviceWith({
      'app_rating_first_launch_at': oldLaunch,
    });
    await service.recordCompletedOrders([1, 2, 3]);
    await service.recordCompletedOrders([3, 4]);

    expect(service.completedOrdersCount, 4);
    expect(service.canPrompt, isTrue);
  });

  test('does not prompt with fewer than three completed orders', () async {
    final service = await serviceWith({
      'app_rating_first_launch_at': oldLaunch,
    });
    await service.recordCompletedOrders([1, 2]);

    expect(service.canPrompt, isFalse);
  });

  test('prompt interval and permanent decisions are respected', () async {
    final service = await serviceWith({
      'app_rating_first_launch_at': oldLaunch,
    });
    await service.recordCompletedOrders([1, 2, 3]);
    expect(service.canPrompt, isTrue);

    await service.markPromptShown();
    expect(service.canPrompt, isFalse);
  });

  test('rating or opting out stops future prompts', () async {
    final rated = await serviceWith({'app_rating_first_launch_at': oldLaunch});
    await rated.recordCompletedOrders([1, 2, 3]);
    await rated.markRated();
    expect(rated.isRated, isTrue);
    expect(rated.canPrompt, isFalse);

    final dismissed = await serviceWith({
      'app_rating_first_launch_at': oldLaunch,
    });
    await dismissed.recordCompletedOrders([1, 2, 3]);
    await dismissed.dismissForever();
    expect(dismissed.isDismissedForever, isTrue);
    expect(dismissed.canPrompt, isFalse);
  });
}
