import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/features/notifications/presentation/views/notifications_screen.dart';

const _title =
    'عنوان إشعار طويل لاختبار عرض جميع الكلمات دون إخفاء المعلومات المهمة';

void main() {
  late NotificationStore store;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = NotificationStore(await SharedPreferences.getInstance());
    getIt.registerSingleton<NotificationStore>(store);
  });
  tearDown(() => getIt.reset());

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('notifications, empty state and undo fit $size at scale 2', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await store.add(
        AppNotification(
          title: _title,
          body: '',
          receivedAt: DateTime(2026, 10, 5),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(2),
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
            ),
            child: child!,
          ),
          home: const NotificationsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.text(_title)).maxLines, isNull);
      expect(find.byTooltip('مسح الكل'), findsOneWidget);
      // RTL end-to-start dismisses toward the right.
      await tester.drag(find.byType(Dismissible), Offset(size.width, 0));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد إشعارات بعد'), findsOneWidget);
      expect(find.text('تراجع'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      expect(find.text(_title), findsOneWidget);
      expect(store.readAll(), hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
