import 'package:get/get.dart';

import 'order_request_controller.dart';
import 'order_request_model.dart';
import 'order_request_repository.dart';

/// Manages the active queue of incoming order requests for the swipeable
/// bottom sheet, keeping each order's [OrderRequestController] isolated.
class IncomingOrderQueueController extends GetxController {
  IncomingOrderQueueController({
    required OrderRequestRepository repository,
    OrderRequestModel? initialOrder,
  }) : _repository = repository {
    if (initialOrder != null) {
      addOrder(initialOrder);
    }
  }

  final OrderRequestRepository _repository;
  final RxList<OrderRequestModel> orders = <OrderRequestModel>[].obs;
  final RxInt currentIndex = 0.obs;
  final Map<String, OrderRequestController> _orderControllers = {};

  /// Set by the open bottom sheet. Closes it to make way for a newer order;
  /// returns false when it can't close right now.
  bool Function()? closeSheet;

  /// Set by the open bottom sheet. Takes a cancelled order off the sheet.
  void Function(String awbNo)? onOrderCancelled;

  final Map<String, DateTime> _addedAt = {};
  final Set<String> _cancelledRefs = {};

  bool isCancelled(String awbNo) => _cancelledRefs.contains(awbNo);

  /// Drops [awbNo] after a cancellation push. An order whose response is
  /// still being sent stays until that finishes (see the sheet's submit).
  void cancelOrder(String awbNo) {
    final index = indexOfOrder(awbNo);
    if (index == -1) return;
    _cancelledRefs.add(awbNo);
    if (controllerFor(orders[index]).isSubmitting) return;
    final removeFromSheet = onOrderCancelled;
    if (removeFromSheet != null) {
      removeFromSheet(awbNo);
    } else {
      removeOrder(awbNo);
    }
  }

  /// Clears every earlier order so only [awbNo] is left. An order whose
  /// response is still being sent stays until that finishes.
  void keepOnly(String awbNo) {
    for (final order in orders.toList()) {
      if (order.awbNo != awbNo && !controllerFor(order).isSubmitting) {
        removeOrder(order.awbNo);
      }
    }
  }

  /// Drops orders that have been waiting longer than [maxAge].
  void removeOlderThan(Duration maxAge, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(maxAge);
    for (final order in orders.toList()) {
      final addedAt = _addedAt[order.awbNo];
      if (addedAt != null &&
          addedAt.isBefore(cutoff) &&
          !controllerFor(order).isSubmitting) {
        removeOrder(order.awbNo);
      }
    }
  }

  OrderRequestModel? get currentOrder {
    if (orders.isEmpty) return null;
    final safeIndex = currentIndex.value.clamp(0, orders.length - 1);
    return orders[safeIndex];
  }

  String? get currentAwbNo => currentOrder?.awbNo;

  bool hasOrder(String awbNo) => orders.any((order) => order.awbNo == awbNo);

  int indexOfOrder(String awbNo) =>
      orders.indexWhere((order) => order.awbNo == awbNo);

  OrderRequestController controllerFor(OrderRequestModel request) {
    return _orderControllers.putIfAbsent(
      request.awbNo,
      () => OrderRequestController(
        request: request,
        repository: _repository,
      ),
    );
  }

  /// Appends [request] if its order reference is not already queued.
  /// Returns true when the order was added.
  bool addOrder(OrderRequestModel request) {
    if (hasOrder(request.awbNo)) return false;
    orders.add(request);
    _addedAt[request.awbNo] = DateTime.now();
    _cancelledRefs.remove(request.awbNo);
    controllerFor(request);
    if (orders.length == 1) {
      currentIndex.value = 0;
    }
    return true;
  }

  void setCurrentIndex(int index) {
    if (orders.isEmpty) {
      currentIndex.value = 0;
      return;
    }
    final clamped = index.clamp(0, orders.length - 1);
    if (currentIndex.value != clamped) {
      currentIndex.value = clamped;
    }
  }

  /// Removes the order matching [awbNo] and adjusts [currentIndex] so the
  /// visible order stays stable when an earlier order is removed, or moves to
  /// the next pending order when the active order is removed.
  /// Returns true when the queue is now empty.
  bool removeOrder(String awbNo) {
    final removedIndex = indexOfOrder(awbNo);
    if (removedIndex == -1) return orders.isEmpty;

    // Drop our reference without closing the Rx streams synchronously so any
    // exiting animation frame can finish unsubscribing cleanly.
    _orderControllers.remove(awbNo);
    _addedAt.remove(awbNo);
    orders.removeAt(removedIndex);

    if (orders.isEmpty) {
      currentIndex.value = 0;
      return true;
    }

    if (removedIndex < currentIndex.value) {
      currentIndex.value = currentIndex.value - 1;
    } else if (currentIndex.value >= orders.length) {
      currentIndex.value = orders.length - 1;
    }
    return false;
  }

  void clearAll() {
    _orderControllers.clear();
    _addedAt.clear();
    _cancelledRefs.clear();
    orders.clear();
    currentIndex.value = 0;
  }

  @override
  void onClose() {
    _orderControllers.clear();
    super.onClose();
  }
}
