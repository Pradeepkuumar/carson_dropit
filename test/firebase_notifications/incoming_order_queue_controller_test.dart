import 'package:carson_zyppy/firebase_notifications/incoming_order_queue_controller.dart';
import 'package:carson_zyppy/firebase_notifications/order_request_model.dart';
import 'package:carson_zyppy/firebase_notifications/order_request_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IncomingOrderQueueController', () {
    late IncomingOrderQueueController queue;

    setUp(() {
      queue = IncomingOrderQueueController(
        repository: OrderRequestRepository(),
        initialOrder: OrderRequestModel.fromNotificationData({
          'awb_no': 'ORDER-1',
        }),
      );
    });

    test('adds distinct orders and ignores duplicate order references', () {
      final secondOrder = OrderRequestModel.fromNotificationData({
        'awb_number': 'ORDER-2',
      });

      expect(queue.addOrder(secondOrder), isTrue);
      expect(queue.addOrder(secondOrder), isFalse);
      expect(queue.orders.map((order) => order.awbNo), ['ORDER-1', 'ORDER-2']);
    });

    test(
      'keeps the active order selected when an earlier order is removed',
      () {
        queue.addOrder(
          OrderRequestModel.fromNotificationData({'awb_no': 'ORDER-2'}),
        );
        queue.addOrder(
          OrderRequestModel.fromNotificationData({'awb_no': 'ORDER-3'}),
        );
        queue.setCurrentIndex(2);

        expect(queue.removeOrder('ORDER-1'), isFalse);
        expect(queue.currentIndex.value, 1);
        expect(queue.currentAwbNo, 'ORDER-3');
      },
    );

    test('selects the next order after removing the active item', () {
      queue.addOrder(
        OrderRequestModel.fromNotificationData({'awb_no': 'ORDER-2'}),
      );
      queue.setCurrentIndex(0);

      expect(queue.removeOrder('ORDER-1'), isFalse);
      expect(queue.currentIndex.value, 0);
      expect(queue.currentAwbNo, 'ORDER-2');
    });

    test('reports when the last queued order is removed', () {
      expect(queue.removeOrder('ORDER-1'), isTrue);
      expect(queue.orders, isEmpty);
      expect(queue.currentIndex.value, 0);
    });
  });
}
