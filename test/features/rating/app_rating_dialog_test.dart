import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/widgets/app_rating_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppRatingService rating;

  Future<void> pumpHost(WidgetTester tester, {required bool isCustomer}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    rating = AppRatingService(prefs);
    getIt.registerSingleton<AppRatingService>(rating);
    getIt.registerSingleton<StorageService>(StorageService(prefs));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showAppRatingDialog(context, isCustomer: isCustomer),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    await getIt.reset();
  });

  testWidgets('high rating shows the store action', (tester) async {
    await pumpHost(tester, isCustomer: true);

    expect(find.text('قيّم تجربتك في تطبيق بيلا'), findsOneWidget);
    await tester.tap(find.byTooltip('5 نجوم'));
    await tester.pumpAndSettle();

    expect(find.text('قيّم على المتجر'), findsOneWidget);
    expect(find.text('تواصل مع خدمة العملاء'), findsNothing);
  });

  testWidgets('low rating offers support only for customers', (tester) async {
    await pumpHost(tester, isCustomer: true);

    await tester.tap(find.byTooltip('2 نجوم'));
    await tester.pumpAndSettle();

    expect(find.text('تواصل مع خدمة العملاء'), findsOneWidget);
    expect(find.text('قيّم على المتجر'), findsNothing);
  });

  testWidgets('captain low rating shows thanks without support', (
    tester,
  ) async {
    await pumpHost(tester, isCustomer: false);

    await tester.tap(find.byTooltip('2 نجوم'));
    await tester.pumpAndSettle();

    expect(find.text('شكراً لملاحظتك، هنحاول نتحسن.'), findsOneWidget);
    expect(find.text('تواصل مع خدمة العملاء'), findsNothing);
  });

  testWidgets('opting out is persisted', (tester) async {
    await pumpHost(tester, isCustomer: true);

    await tester.tap(find.text('لا تسألني تاني'));
    await tester.pumpAndSettle();

    expect(rating.isDismissedForever, isTrue);
    expect(find.text('قيّم تجربتك في تطبيق بيلا'), findsNothing);
  });
}
