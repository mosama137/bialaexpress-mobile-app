import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/models/internal_shipment.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/widgets/internal_shipment_card.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';
import 'package:tawseel/features/customer_order_details/presentation/views/order_details_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

class _DetailsCubit extends MockCubit<OrderDetailsState>
    implements OrderDetailsCubit {}

const _longText =
    'نص عربي طويل لاختبار العناوين والأسماء دون اقتطاع التفاصيل المهمة';
const _legacy = ShippingOrderDetails(
  receiverName: _longText,
  receiverPhone: '00000000000',
  address: _longText,
  senderName: _longText,
  senderPhone: '00000000000',
  senderAddress: _longText,
  notes: _longText,
  shipmentType: _longText,
  collectionPrice: 99999999.99,
  captainName: _longText,
  captainPhone: '00000000000',
);

HistoryOrder _order(Object? details) => HistoryOrder(
  orderId: '12345678901234567890',
  type: details is ShoppingOrderDetails
      ? OrderType.shopping
      : OrderType.shipping,
  status: 'قيد الانتظار',
  date: '2026-10-05 12:34',
  totalPrice: 99999999.99,
  isActive: true,
  canCancel: true,
  details: details,
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'tour_completed_order_details_screen_tour': true,
    });
    getIt.registerSingleton<AppTourService>(
      AppTourService(await SharedPreferences.getInstance()),
    );
  });
  tearDown(() => getIt.reset());

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets(
      'detail variants and states fit $size at scale 2 with safe insets',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final internal = ShippingOrderDetails(
          receiverName: '',
          receiverPhone: '',
          senderName: _longText,
          senderAddress: _longText,
          vehicleType: 'MOTORCYCLE',
          shipments: List.generate(
            6,
            (i) => InternalShipment(
              id: i + 1,
              sequence: i + 1,
              receiverName: _longText,
              receiverPhone: '00000000000',
              receiverAddress: _longText,
              notes: _longText,
              collectedPrice: '99999999.99',
              status: i.isEven ? 'COMPLETED' : 'PENDING',
            ),
          ),
        );
        for (final state in <OrderDetailsState>[
          OrderDetailsLoading(),
          const OrderDetailsError(_longText),
          OrderDetailsSuccess(_order(null)),
          OrderDetailsSuccess(_order(_legacy)),
          OrderDetailsSuccess(
            _order(
              const ShippingOrderDetails(
                receiverName: _longText,
                receiverPhone: '00000000000',
                routeFrom: _longText,
                routeTo: _longText,
              ),
            ),
          ),
          OrderDetailsSuccess(_order(internal)),
          OrderDetailsSuccess(_order(_legacy), isLocalSnapshot: true),
          OrderDetailsSuccess(
            _order(internal),
            cachedAt: DateTime(2026, 10, 5),
          ),
          OrderDetailsSuccess(
            _order(
              const ShoppingOrderDetails(
                receiverName: _longText,
                receiverPhone: '00000000000',
                address: _longText,
                places: [
                  ShopPlace(
                    name: _longText,
                    status: 'COMPLETED',
                    items: [
                      ShopItem(
                        name: _longText,
                        quantity: 123456.5,
                        unit: _longText,
                      ),
                    ],
                  ),
                  ShopPlace(name: _longText, status: 'PENDING', items: []),
                  ShopPlace(name: _longText, items: []),
                ],
              ),
            ),
          ),
        ]) {
          final cubit = _DetailsCubit();
          whenListen(
            cubit,
            const Stream<OrderDetailsState>.empty(),
            initialState: state,
          );
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(2),
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: child!,
                ),
              ),
              home: BlocProvider<OrderDetailsCubit>.value(
                value: cubit,
                child: const OrderDetailsScreen(orderId: 'fixture'),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          expect(tester.takeException(), isNull);
          if (state is OrderDetailsSuccess) {
            expect(find.byType(FittedBox), findsNothing);
            if (state.order.details == internal) {
              expect(find.byType(InternalShipmentCard), findsNWidgets(6));
              expect(
                find.byType(ShipmentNumberingReminder),
                state.cachedAt == null ? findsOneWidget : findsNothing,
              );
            }
            await tester.ensureVisible(find.text('سعر التوصيل'));
            await tester.pump();
            for (final element in find.byTooltip('اتصال').evaluate()) {
              expect(
                tester.getSize(find.byWidget(element.widget)).shortestSide,
                greaterThanOrEqualTo(48),
              );
            }
          } else {
            await tester.drag(
              find.byType(SingleChildScrollView).first,
              const Offset(0, -600),
            );
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await cubit.close();
        }
      },
    );
  }
}
