import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/app.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';

class _ApiClient extends Mock implements ApiClient {}

void main() {
  late _ApiClient api;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await configureDependencies();
    api = _ApiClient();
    when(() => api.checkAppCompatibility()).thenAnswer((_) async {});
    await getIt.unregister<ApiClient>();
    getIt.registerSingleton<ApiClient>(api);
  });

  tearDown(() async {
    await getIt.reset();
  });

  testWidgets('App starts with Splash Screen rendering title', (
    WidgetTester tester,
  ) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const App());
    verify(() => api.checkAppCompatibility()).called(1);

    // Verify that our Splash Screen renders the new app name.
    expect(find.text('ع السريع بيلا'), findsOneWidget);
    expect(find.text('الوجهة المستقبلية'), findsOneWidget);

    // Onboarding loops its animation, so pump the transition, not until idle.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
