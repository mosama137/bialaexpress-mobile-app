import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';

void main() {
  test('notifies once per real state change, not per call', () {
    final notifier = MaintenanceNotifier();
    var notifications = 0;
    notifier.addListener(() => notifications++);

    expect(notifier.isDown, isFalse);

    // Every failing request calls markDown — the router must not be told to
    // re-redirect once per 503.
    notifier.markDown();
    notifier.markDown();
    expect(notifier.isDown, isTrue);
    expect(notifications, 1);

    notifier.markUp();
    notifier.markUp();
    expect(notifier.isDown, isFalse);
    expect(notifications, 2);
  });
}
