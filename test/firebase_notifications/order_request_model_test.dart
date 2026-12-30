import 'package:flutter_test/flutter_test.dart';
import 'package:carson_zyppy/firebase_notifications/order_request_model.dart';

void main() {
  group('OrderRequestModel', () {
    test('parses order references and available notification details', () {
      final request = OrderRequestModel.fromNotificationData({
        'awb_number': 'AWB-123',
        'pickup_location_name': 'Warehouse',
        'consignee_address': 'Customer address',
        'distance_in_kms': '8.4',
        'quantity': 2,
      });

      expect(request.awbNo, 'AWB-123');
      expect(request.pickupLocation, 'Warehouse');
      expect(request.deliveryLocation, 'Customer address');
      expect(request.distance, '8.4');
      expect(request.quantity, '2');
    });

    test('accepts the existing awb_no key and merges fetched details', () {
      final request =
          OrderRequestModel.fromNotificationData({
            'awb_no': 'AWB-456',
          }).withOrderDetails({
            'pickup_address': 'Pickup street',
            'consignee_address': 'Delivery street',
            'distance': '3 km',
            'item_name': 'Package',
          });

      expect(request.awbNo, 'AWB-456');
      expect(request.pickupLocation, 'Pickup street');
      expect(request.deliveryLocation, 'Delivery street');
      expect(request.distance, '3 km');
      expect(request.itemName, 'Package');
      expect(request.detailsUnavailable, isFalse);
    });

    test('rejects notifications without an order number', () {
      expect(
        () => OrderRequestModel.fromNotificationData({'type': 'NearByOrders'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('prefers the FCM title and derives a title from order type', () {
      final fcmTitle = OrderRequestModel.fromNotificationData({
        'awb_no': 'AWB-111',
        'title': 'Payload title',
        'order_type': 'same_day_delivery',
      }, notificationTitle: 'Pickup Ready');
      final orderTypeTitle = OrderRequestModel.fromNotificationData({
        'awb_no': 'AWB-222',
        'type': 'NearByOrders',
        'order_type': 'same_day_delivery',
      });

      expect(fcmTitle.title, 'Pickup Ready');
      expect(orderTypeTitle.title, 'Same Day Delivery Order');
    });

    test(
      'uses the default title when no display title or order type exists',
      () {
        final request = OrderRequestModel.fromNotificationData({
          'type': 'NearByOrders',
          'awb_no': 'AWB-789',
        });

        expect(request.title, isNull);
      },
    );
  });
}
