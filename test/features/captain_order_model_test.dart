import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/driver_home/data/models/captain_order_model.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';

void main() {
  test('parses full shoppingDetails (shops + items) from a SHOPPING offer', () {
    final json = {
      "id": 330012,
      "type": "SHOPPING",
      "DeliveryCost": "35.00",
      "receiverPhone": "01029872506",
      "receiverName": "محمد اسامه",
      "notes": "الرجاء الاتصال عند الوصول إلى المتجر الثاني",
      "shoppingDetails": {
        "id": 330008,
        "shopCount": 3,
        "shops": [
          {
            "id": 330022,
            "shopSequence": 1,
            "shopName": "سوبرماركت",
            "items": [
              {
                "itemName": "حليب طازج",
                "quantity": 2,
                "unit": "لتر",
                "imgUrl": "https://example.test/milk.webp",
              },
              {"itemName": "خبز أبيض", "quantity": 1, "unit": "كيس"},
            ],
            "status": "COMPLETED",
            "paidAmount": "125.50",
          },
          {
            "id": 330023,
            "shopSequence": 2,
            "shopName": "خضروات",
            "items": [
              {"itemName": "طماطم", "quantity": 2, "unit": "كيلو"},
              {"itemName": "خيار", "quantity": 1, "unit": "كيلو"},
            ],
            "status": "PENDING",
          },
          {
            "id": 330024,
            "shopSequence": 3,
            "shopName": "صيدلية ",
            "items": [
              {"itemName": "بنادول إكسترا", "quantity": 1, "unit": "علبة"},
              {"itemName": "مضاد حيوي", "quantity": 1, "unit": "شريط"},
            ],
            "status": "PENDING",
          },
        ],
      },
    };

    final model = CaptainOrderModel.fromJson(json);
    final entity = model.toEntity();

    expect(entity.type, CaptainOrderType.shopping);
    expect(entity.deliveryCost, 35.00);
    expect(entity.shoppingDetails, isNotNull);
    expect(entity.shoppingDetails!.shopCount, 3);
    expect(entity.shoppingDetails!.shops, hasLength(3));
    expect(entity.shoppingDetails!.shops[0].shopName, 'سوبرماركت');
    expect(entity.shoppingDetails!.shops[0].items, hasLength(2));
    expect(entity.shoppingDetails!.shops[0].items[0].itemName, 'حليب طازج');
    expect(entity.shoppingDetails!.shops[0].items[0].quantity, 2);
    expect(entity.shoppingDetails!.shops[0].items[0].unit, 'لتر');
    expect(
      entity.shoppingDetails!.shops[0].items[0].imgUrl,
      'https://example.test/milk.webp',
    );
    expect(entity.shoppingDetails!.shops[0].paidAmount, '125.50');
    expect(entity.shoppingDetails!.paidTotalCents, isNull);
  });

  test('parses shipping-specific fields from a SHIPPING offer', () {
    final json = {
      "id": 330010,
      "type": "SHIPPING",
      "DeliveryCost": "35.00",
      "receiverPhone": "01029872506",
      "receiverName": "محمد اسامه",
      "notes": "الرجاء الاتصال عند الوصول",
      "ShippingType": "EXTERNAL",
      "ShipmentType": "طرد",
      "senderPhone": "01029872506",
      "senderName": "محمد اسامه",
    };

    final entity = CaptainOrderModel.fromJson(json).toEntity();

    expect(entity.type, CaptainOrderType.shipping);
    expect(entity.shoppingDetails, isNull);
    expect(entity.shippingType, 'EXTERNAL');
    expect(entity.shipmentType, 'طرد');
    expect(entity.senderName, 'محمد اسامه');
    expect(entity.senderPhone, '01029872506');
  });

  test('sums every collected shop paid amount for the customer total', () {
    final entity = CaptainOrderModel.fromJson({
      "id": 2,
      "type": "SHOPPING",
      "DeliveryCost": "35.00",
      "receiverPhone": "01029872506",
      "receiverName": "test",
      "shoppingDetails": {
        "id": 2,
        "shopCount": 2,
        "shops": [
          {
            "id": 1,
            "shopSequence": 1,
            "shopName": "سوبرماركت",
            "items": const [],
            "status": "COMPLETED",
            "paidAmount": "120.00",
          },
          {
            "id": 2,
            "shopSequence": 2,
            "shopName": "صيدلية",
            "items": const [],
            "status": "COMPLETED",
            "paidAmount": "35.50",
          },
        ],
      },
    }).toEntity();

    expect(entity.shoppingDetails!.paidTotalCents, 15550);
  });

  test(
    'round-trips shoppingDetails through toJson so ActiveOrderStore persistence keeps it',
    () {
      final original = CaptainOrderModel.fromJson({
        "id": 1,
        "type": "SHOPPING",
        "DeliveryCost": "35.00",
        "receiverPhone": "01029872506",
        "receiverName": "test",
        "shoppingDetails": {
          "id": 1,
          "shopCount": 1,
          "shops": [
            {
              "id": 1,
              "shopSequence": 1,
              "shopName": "shop",
              "items": [
                {
                  "itemName": "item",
                  "quantity": 1,
                  "unit": "قطعة",
                  "imgUrl": "https://example.test/item.webp",
                },
              ],
              "status": "COMPLETED",
              "paidAmount": "10.00",
            },
          ],
        },
      });

      final roundTripped = CaptainOrderModel.fromJson(
        original.toJson(),
      ).toEntity();

      expect(roundTripped.shoppingDetails!.shops[0].items[0].itemName, 'item');
      expect(
        roundTripped.shoppingDetails!.shops[0].items[0].imgUrl,
        'https://example.test/item.webp',
      );
      expect(roundTripped.shoppingDetails!.shops[0].paidAmount, '10.00');
      expect(roundTripped.shoppingDetails!.paidTotalCents, 1000);
    },
  );
}
