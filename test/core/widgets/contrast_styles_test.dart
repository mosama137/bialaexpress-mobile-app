import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:tawseel/core/models/shipment_workflow.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/models/internal_shipment.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/theme/order_status_colors.dart';
import 'package:tawseel/core/widgets/app_input_decoration.dart';
import 'package:tawseel/core/widgets/app_loading_indicator.dart';
import 'package:tawseel/core/widgets/internal_shipment_card.dart';
import 'package:tawseel/core/widgets/network_state_view.dart';
import 'package:tawseel/core/widgets/otp_input_field.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_state.dart';
import 'package:tawseel/features/driver_earnings/presentation/views/driver_earnings_screen.dart';

class _StatsCubit extends MockCubit<DriverStatsState>
    implements DriverStatsCubit {}

// WCAG sRGB relative luminance; composite translucent paint before measuring.
double contrast(Color foreground, Color background) {
  final a = Color.alphaBlend(foreground, background).computeLuminance();
  final b = background.computeLuminance();
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

void main() {
  test('enabled resting theme foregrounds meet text and progress contrast', () {
    final theme = AppTheme.lightTheme;
    final scheme = theme.colorScheme;
    expect(
      contrast(scheme.onPrimary, scheme.primary),
      greaterThanOrEqualTo(4.5),
    );
    for (final style in [
      theme.elevatedButtonTheme.style!,
      theme.filledButtonTheme.style!,
    ]) {
      expect(
        contrast(
          style.foregroundColor!.resolve({})!,
          style.backgroundColor?.resolve({}) ?? scheme.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    }
    for (final surface in [scheme.surface, AppColors.primaryLightTint]) {
      expect(
        contrast(
          theme.textButtonTheme.style!.foregroundColor!.resolve({})!,
          surface,
        ),
        greaterThanOrEqualTo(4.5),
      );
    }
    expect(
      contrast(
        theme.progressIndicatorTheme.color!,
        theme.progressIndicatorTheme.linearTrackColor!,
      ),
      greaterThanOrEqualTo(3),
    );
  });

  test('shared field outlines meet 3:1 and focused errors remain red', () {
    final decoration = appInputDecoration('Hint');
    expect(decoration.enabledBorder!.borderSide.color, AppColors.olive);
    expect(decoration.focusedBorder!.borderSide.color, AppColors.primaryDark);
    expect(decoration.errorBorder!.borderSide.color, AppColors.error);
    expect(decoration.focusedErrorBorder!.borderSide.color, AppColors.error);
    for (final border in [
      decoration.enabledBorder!,
      decoration.focusedBorder!,
      decoration.errorBorder!,
      decoration.focusedErrorBorder!,
    ]) {
      for (final surface in [decoration.fillColor!, AppColors.surface]) {
        expect(
          contrast(border.borderSide.color, surface),
          greaterThanOrEqualTo(3),
        );
      }
    }
  });

  testWidgets('OTP fields keep readable enabled and focused outlines', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: OtpInputField(length: 6, onCompleted: (_) {})),
      ),
    );
    expect(find.byType(InputDecorator), findsNWidgets(6));
    for (final field in tester.widgetList<InputDecorator>(
      find.byType(InputDecorator),
    )) {
      final decoration = field.decoration;
      expect(decoration.enabledBorder!.borderSide.color, AppColors.olive);
      expect(decoration.focusedBorder!.borderSide.color, AppColors.primaryDark);
      expect(
        contrast(
          decoration.enabledBorder!.borderSide.color,
          decoration.fillColor!,
        ),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrast(
          decoration.focusedBorder!.borderSide.color,
          decoration.fillColor!,
        ),
        greaterThanOrEqualTo(3),
      );
    }
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    expect(
      tester
          .widget<InputDecorator>(find.byType(InputDecorator).first)
          .isFocused,
      isTrue,
    );
  });

  testWidgets('earnings labels and icon contrast across the painted gradient', (
    tester,
  ) async {
    final cubit = _StatsCubit();
    addTearDown(cubit.close);
    when(() => cubit.state).thenReturn(
      const DriverStatsLoaded([
        CaptainStatsPeriod(
          period: 'today',
          totalOrders: 2,
          totalDeliveryCost: 50,
        ),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: BlocProvider<DriverStatsCubit>.value(
            value: cubit,
            child: const DriverEarningsScreen(),
          ),
        ),
      ),
    );
    final card = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).gradient is LinearGradient,
    );
    expect(card, findsOneWidget);
    final gradient =
        (tester.widget<Container>(card).decoration! as BoxDecoration).gradient!
            as LinearGradient;
    final labels = tester
        .widgetList<Text>(
          find.descendant(of: card, matching: find.byType(Text)),
        )
        .toList();
    expect(labels, hasLength(3));
    final icon = tester.widget<Icon>(
      find.descendant(of: card, matching: find.byType(Icon)),
    );
    final iconContainer = tester.widget<Container>(
      find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).color != null,
        ),
      ),
    );
    final iconFill = (iconContainer.decoration! as BoxDecoration).color!;
    for (var step = 0; step <= 20; step++) {
      final background = Color.lerp(
        gradient.colors.first,
        gradient.colors.last,
        step / 20,
      )!;
      for (final label in labels) {
        expect(
          contrast(label.style!.color!, background),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(
        contrast(icon.color!, Color.alphaBlend(iconFill, background)),
        greaterThanOrEqualTo(3),
      );
    }
  });

  test('normal text and button foregrounds meet 4.5:1', () {
    for (final surface in [
      AppColors.white,
      AppColors.surface,
      AppColors.background,
      AppColors.primaryLightTint,
    ]) {
      for (final text in [AppColors.primaryDark, AppColors.textSecondary]) {
        expect(contrast(text, surface), greaterThanOrEqualTo(4.5));
      }
    }
    expect(
      contrast(AppColors.primaryDeep, AppColors.primary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppColors.white, AppColors.error),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('status labels meet 4.5:1 on unchanged translucent chip fills', () {
    final accents = [
      for (final label in kOrderStatusLabels) orderStatusColorForLabel(label),
      AppColors.success,
      orderStatusColorForLabel('unknown'),
      orderStatusColorForLabel('unknown', fallbackIsActive: true),
    ];
    // Home/history/shop chips sit on white; order details uses background.
    for (final surface in [AppColors.white, AppColors.background]) {
      for (final accent in accents) {
        final fill = Color.alphaBlend(accent.withAlpha(30), surface);
        expect(
          contrast(statusLabelColor(accent), fill),
          greaterThanOrEqualTo(4.5),
          reason: 'accent=$accent surface=$surface',
        );
      }
    }
    expect(
      contrast(statusLabelColor(AppColors.busy), AppColors.white),
      greaterThanOrEqualTo(4.5),
    );
  });

  test(
    'default loading foreground meets non-text contrast on light surfaces',
    () {
      const indicator = AppLoadingIndicator();
      for (final surface in [AppColors.white, AppColors.primaryLightTint]) {
        expect(contrast(indicator.color, surface), greaterThanOrEqualTo(3));
      }
    },
  );

  testWidgets('retry label uses a readable foreground on its green button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NetworkStateView(kind: NetworkViewKind.error, onRetry: () {}),
        ),
      ),
    );
    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    final label = button.child! as Text;
    final background = button.style!.backgroundColor!.resolve({})!;
    expect(
      contrast(label.style!.color!, background),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
    'completed shipment status uses the readable success foreground',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InternalShipmentCard(
              workflow: ShipmentWorkflow(),
              parentStatus: 'COMPLETED',
              shipment: InternalShipment(
                id: 1,
                sequence: 1,
                receiverName: 'Receiver',
                receiverPhone: '',
                receiverAddress: 'Address',
                notes: '',
                collectedPrice: '0.00',
                status: 'COMPLETED',
              ),
            ),
          ),
        ),
      );
      final label = tester.widget<Text>(find.text('تم التوصيل'));
      expect(label.style!.color, AppColors.primaryDark);
      expect(
        contrast(label.style!.color!, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
    },
  );
}
