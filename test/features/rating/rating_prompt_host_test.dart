import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/widgets/rating_prompt_host.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late GoRouter router;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'app_rating_first_launch_at': DateTime.now()
          .subtract(const Duration(days: 8))
          .toIso8601String(),
      'app_rating_completed_order_ids': jsonEncode(['1', '2', '3']),
    });
    prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.setUserRole('customer');
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<AppRatingService>(AppRatingService(prefs));
    getIt.registerSingleton<OrdersHistoryStore>(OrdersHistoryStore(prefs));
    router = GoRouter(
      initialLocation: '/customer/home',
      routes: [
        GoRoute(
          path: '/customer/home',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
      ],
    );
  });

  tearDown(() async {
    await getIt.reset();
    router.dispose();
  });

  testWidgets('shows the prompt above the router navigator', (tester) async {
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => RatingPromptHost(
          router: router,
          promptDelay: Duration.zero,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('قيّم تجربتك في تطبيق بيلا'), findsOneWidget);
    expect(find.text('قيّم على المتجر'), findsNothing);

    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('قيّم تجربتك في تطبيق بيلا'), findsNothing);
  });
}
