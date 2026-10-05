import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_snackbar.dart';
import 'package:tawseel/core/widgets/branded_app_bar.dart';
import 'package:tawseel/core/widgets/customer_service_card.dart';
import 'package:tawseel/core/widgets/network_state_view.dart';
import 'package:tawseel/core/widgets/offline_banner.dart';
import 'package:tawseel/core/widgets/webview_screen.dart';
// The existing WebView dependency exposes its test platform through this package.
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class _Storage extends Mock implements StorageService {}

class _Api extends Mock implements ApiClient {}

class _Dio extends Mock implements Dio {}

class _WebPlatform extends WebViewPlatform {
  late _WebDelegate delegate;
  Uri? requestedUrl;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _WebController(params, (uri) => requestedUrl = uri);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _WebDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _WebWidget(params);
}

class _WebController extends PlatformWebViewController {
  _WebController(super.params, this.onLoad) : super.implementation();
  final ValueChanged<Uri> onLoad;

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      onLoad(params.uri);

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class _WebDelegate extends PlatformNavigationDelegate {
  _WebDelegate(super.params) : super.implementation();
  late PageEventCallback finished;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    finished = onPageFinished;
  }
}

class _WebWidget extends PlatformWebViewWidget {
  _WebWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(key: ValueKey('fake-webview'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Storage storage;
  late _Dio dio;

  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await font.load();
  });

  setUp(() {
    storage = _Storage();
    dio = _Dio();
    final api = _Api();
    when(
      () => storage.getFullName(),
    ).thenReturn('عبدالرحمنعبدالرحمن عبدالرحمنعبدالرحمن');
    when(() => storage.getCustomerServicePhone()).thenReturn(null);
    when(
      () => storage.saveCustomerServicePhone(any()),
    ).thenAnswer((_) async {});
    when(() => api.dio).thenReturn(dio);
    when(() => dio.get(ApiEndpoints.customerService)).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: ApiEndpoints.customerService),
        data: {
          'data': {'phone': '01000000000'},
        },
      ),
    );
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<ApiClient>(api);
  });

  tearDown(() => getIt.reset());

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(320, 568),
    double scale = 2,
    double keyboard = 0,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: screen,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('branded header keeps three actions usable at $size/$scale', (
        tester,
      ) async {
        var taps = 0;
        await show(
          tester,
          Scaffold(
            appBar: BrandedAppBar(
              trailingActions: List.generate(
                3,
                (index) => IconButton(
                  tooltip: 'action-$index',
                  onPressed: () => taps++,
                  icon: const Icon(Icons.help_outline),
                ),
              ),
            ),
          ),
          size: size,
          scale: scale,
        );
        expect(find.byType(FittedBox), findsNothing);
        final brand = tester.widget<RichText>(
          find.descendant(
            of: find.text('ع السريع بيلا'),
            matching: find.byType(RichText),
          ),
        );
        expect(brand.textScaler.scale(18), 18 * scale);
        for (var index = 0; index < 3; index++) {
          final action = find.byTooltip('action-$index');
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
          await tester.tapAt(tester.getTopLeft(action) + const Offset(2, 2));
        }
        expect(taps, 3);
        await tester.ensureVisible(find.textContaining('مرحباً'));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in [const Size(320, 568), const Size(640, 320)]) {
    testWidgets('context-sized header accommodates scale 2 at $size', (
      tester,
    ) async {
      when(() => storage.getFullName()).thenReturn('أحمد محمد');
      await show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            appBar: BrandedAppBar(
              toolbarHeight: BrandedAppBar.heightFor(context),
              trailingActions: List.generate(
                3,
                (_) => IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.help_outline),
                ),
              ),
            ),
          ),
        ),
        size: size,
      );
      final header = tester.widget<BrandedAppBar>(find.byType(BrandedAppBar));
      expect(header.preferredSize.height, greaterThan(116));
      expect(header.preferredSize.height, lessThanOrEqualTo(size.height / 2));
      final scroll = find.descendant(
        of: find.byType(BrandedAppBar),
        matching: find.byType(Scrollable),
      );
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
      expect(find.text('مرحباً، أحمد محمد').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('header retains an awaiting action across breakpoints', (
    tester,
  ) async {
    final navigation = Completer<void>();
    var returned = false;
    await show(
      tester,
      Builder(
        builder: (context) => Scaffold(
          appBar: BrandedAppBar(
            toolbarHeight: BrandedAppBar.heightFor(context),
            trailingActions: [
              StatefulBuilder(
                builder: (context, setState) => IconButton(
                  tooltip: 'notifications',
                  onPressed: () async {
                    await navigation.future;
                    setState(() => returned = true);
                  },
                  icon: const Icon(Icons.notifications_none),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final actionState = tester.state(find.byType(StatefulBuilder));
    await tester.tap(find.byTooltip('notifications'));
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(StatefulBuilder)), same(actionState));
    navigation.complete();
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline message wraps and disappears on reconnect', (
    tester,
  ) async {
    final stream = StreamController<List<ConnectivityResult>>();
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.none,
      stream: stream.stream,
    );
    getIt.registerSingleton<ConnectivityCubit>(connectivity);
    addTearDown(() async {
      await connectivity.close();
      await stream.close();
    });
    await show(
      tester,
      const Scaffold(body: Column(children: [OfflineBanner()])),
    );
    final message = find.text('لا يوجد اتصال بالإنترنت');
    final bounds = tester.getRect(message);
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(320));
    final online = connectivity.stream.firstWhere(
      (state) => state is ConnectivityOnline,
    );
    stream.add([ConnectivityResult.wifi]);
    await online;
    expect(connectivity.state, isA<ConnectivityOnline>());
    await tester.pump();
    expect(message, findsNothing);
  });

  testWidgets('support phone reflows above 48px actions without shrinking', (
    tester,
  ) async {
    await show(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: CustomerServiceCard(),
        ),
      ),
    );
    final phone = find.text('01000000000');
    expect(tester.widget<Text>(phone).textDirection, TextDirection.ltr);
    for (final label in ['واتساب', 'اتصال']) {
      final action = find.byTooltip(label);
      expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
      expect(
        tester.getRect(action).top,
        greaterThan(tester.getRect(phone).bottom),
      );
      expect(action.hitTestable(), findsOneWidget);
    }
    verify(() => storage.saveCustomerServicePhone('01000000000')).called(1);
  });

  testWidgets('support loading and error fit without phantom actions', (
    tester,
  ) async {
    final response = Completer<Response<dynamic>>();
    when(
      () => dio.get(ApiEndpoints.customerService),
    ).thenAnswer((_) => response.future);
    await show(
      tester,
      const Scaffold(body: SingleChildScrollView(child: CustomerServiceCard())),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    response.completeError(StateError('fixture failure'));
    await tester.pump();
    expect(find.text('تعذر تحميل رقم خدمة العملاء'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cached support remains usable when refresh fails', (
    tester,
  ) async {
    when(() => storage.getCustomerServicePhone()).thenReturn('01000000000');
    when(
      () => dio.get(ApiEndpoints.customerService),
    ).thenAnswer((_) async => throw StateError('fixture offline'));
    await show(
      tester,
      const Scaffold(body: SingleChildScrollView(child: CustomerServiceCard())),
    );
    expect(find.text('01000000000'), findsOneWidget);
    expect(find.byTooltip('اتصال').hitTestable(), findsOneWidget);
    expect(find.text('تعذر تحميل رقم خدمة العملاء'), findsNothing);
  });

  for (final host in ['bounded', 'scroll', 'sliver', 'adapter']) {
    testWidgets('network retry remains reachable in $host host', (
      tester,
    ) async {
      var retries = 0;
      final content = NetworkStateView(
        kind: NetworkViewKind.error,
        message: List.filled(
          8,
          'تعذر تحميل البيانات يرجى إعادة المحاولة',
        ).join(' '),
        onRetry: () => retries++,
      );
      final body = switch (host) {
        'scroll' => SingleChildScrollView(child: content),
        'sliver' => CustomScrollView(
          slivers: [SliverFillRemaining(hasScrollBody: false, child: content)],
        ),
        'adapter' => CustomScrollView(
          slivers: [SliverToBoxAdapter(child: content)],
        ),
        _ => content,
      };
      await show(tester, Scaffold(body: body), size: const Size(320, 240));
      expect(find.byType(Scrollable), findsOneWidget);
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.pump();
      await tester.tap(find.byType(ElevatedButton));
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, keyboard) in [
    (const Size(640, 320), 0.0),
    (const Size(640, 320), 200.0),
    (const Size(320, 568), 350.0),
  ]) {
    testWidgets(
      'long snackbar is bounded and scrollable at $size with inset $keyboard',
      (tester) async {
        late BuildContext screenContext;
        await show(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) {
                screenContext = context;
                return const SizedBox.expand();
              },
            ),
            bottomNavigationBar: const SizedBox(height: 56),
          ),
          size: size,
          keyboard: keyboard,
        );
        final message = List.filled(
          30,
          'تعذر إتمام الطلب يرجى المحاولة لاحقاً',
        ).join(' ');
        AppSnackbar.error(screenContext, message);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        final bar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(bar.behavior, SnackBarBehavior.fixed);
        final scroll = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scroll).position;
        expect(position.maxScrollExtent, greaterThan(0));
        await tester.drag(scroll, const Offset(0, -40));
        await tester.pump();
        expect(position.pixels, greaterThan(0));
        expect(
          tester.getRect(find.byType(SnackBar)).top,
          greaterThanOrEqualTo(0),
        );
        ScaffoldMessenger.of(screenContext).removeCurrentSnackBar();
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('normal snackbar stays floating and re-bounds after resizing', (
    tester,
  ) async {
    late BuildContext screenContext;
    final screen = Scaffold(
      body: Builder(
        builder: (context) {
          screenContext = context;
          return const SizedBox.expand();
        },
      ),
    );
    await show(tester, screen);
    AppSnackbar.success(
      screenContext,
      List.filled(20, 'تم تحديث البيانات').join(' '),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
      SnackBarBehavior.floating,
    );
    await show(tester, screen, size: const Size(640, 320), keyboard: 200);
    expect(tester.getRect(find.byType(SnackBar)).top, greaterThanOrEqualTo(0));
    ScaffoldMessenger.of(screenContext).removeCurrentSnackBar();
    await tester.pumpAndSettle();
  });

  testWidgets('WebView toolbar measures scaled title without native services', (
    tester,
  ) async {
    final previous = WebViewPlatform.instance;
    final platform = _WebPlatform();
    WebViewPlatform.instance = platform;
    addTearDown(() {
      if (previous != null) WebViewPlatform.instance = previous;
    });
    const title = 'سياسة الخصوصية وحماية بيانات العملاء';
    await show(
      tester,
      const WebViewScreen(url: 'https://example.invalid/privacy', title: title),
    );
    expect(platform.requestedUrl, Uri.parse('https://example.invalid/privacy'));
    platform.delegate.finished('https://example.invalid/privacy');
    await tester.pumpAndSettle();
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    final richTitle = tester.widget<RichText>(
      find.descendant(of: find.text(title), matching: find.byType(RichText)),
    );
    expect(richTitle.textScaler.scale(16), 32);
    expect(appBar.toolbarHeight, greaterThan(kToolbarHeight));
    expect(
      tester.getSize(find.text(title)).height,
      lessThanOrEqualTo(appBar.toolbarHeight!),
    );
    expect(find.byType(IconButton).hitTestable(), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('fake-webview'))).height,
      greaterThan(0),
    );
    expect(tester.takeException(), isNull);
  });
}
