import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/update_required_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  const market = 'market://details?id=com.express.biala';
  const play =
      'https://play.google.com/store/apps/details?id=com.express.biala';
  const apple = 'https://apps.apple.com/eg/app/id6808827771';
  late List<MethodCall> launches;
  late List<Object> results;

  setUp(() {
    dotenv.testLoad(fileInput: '');
    launches = [];
    results = [true];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'launch');
          launches.add(call);
          final result = results.removeAt(0);
          if (result is Exception) throw result;
          return result;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    dotenv.clean();
  });

  Future<void> tapUpdate(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: UpdateRequiredScreen()));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    for (final launch in launches) {
      expect(launch.arguments['useWebView'], isFalse);
      expect(launch.arguments['useSafariVC'], isFalse);
    }
  }

  testWidgets('Android opens the native Play Store listing first', (
    tester,
  ) async {
    await tapUpdate(tester);
    expect(launches.map((call) => call.arguments['url']), [market]);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(UpdateRequiredScreen), findsOneWidget);
  });

  for (final failure in <Object>[false, PlatformException(code: 'NO_STORE')]) {
    testWidgets(
      'Android falls back to web when native launch returns $failure',
      (tester) async {
        results = [failure, true];
        await tapUpdate(tester);
        expect(launches.map((call) => call.arguments['url']), [market, play]);
        expect(find.byType(SnackBar), findsNothing);
      },
    );
  }

  testWidgets('Android web fallback respects the configured Play Store URL', (
    tester,
  ) async {
    const configured = '$play&hl=ar';
    dotenv.testLoad(fileInput: 'PLAY_STORE_URL=$configured');
    results = [false, true];
    await tapUpdate(tester);
    expect(launches.map((call) => call.arguments['url']), [market, configured]);
  });

  testWidgets(
    'iOS opens the App Store URL and ignores Android configuration',
    (tester) async {
      dotenv.testLoad(
        fileInput: 'PLAY_STORE_URL=https://example.invalid/android',
      );
      await tapUpdate(tester);
      expect(launches.map((call) => call.arguments['url']), [apple]);
      expect(find.byType(SnackBar), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final failure in <Object>[
      false,
      PlatformException(code: 'LAUNCH_FAILED'),
    ]) {
      testWidgets(
        '$platform failed launch $failure shows fallback and preserves gate',
        (tester) async {
          results = [if (platform == TargetPlatform.android) false, failure];
          await tapUpdate(tester);
          expect(
            launches.map((call) => call.arguments['url']),
            platform == TargetPlatform.android ? [market, play] : [apple],
          );
          expect(find.byType(SnackBar), findsOneWidget);
          expect(find.byType(UpdateRequiredScreen), findsOneWidget);
          expect(find.byType(FilledButton), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  }

  testWidgets(
    'system back and maybePop cannot dismiss a pushed update screen',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('Previous screen')),
        ),
      );
      navigator.currentState!.push<void>(
        MaterialPageRoute(builder: (_) => const UpdateRequiredScreen()),
      );
      await tester.pumpAndSettle();
      expect(navigator.currentState!.canPop(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      await navigator.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      expect(find.text('Previous screen'), findsNothing);
      expect(launches, isEmpty);
    },
  );
}
