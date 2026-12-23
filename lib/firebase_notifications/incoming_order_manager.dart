import 'dart:async';
import 'dart:collection';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../global/global.dart';
import 'incoming_order_bottom_sheet.dart';
import 'order_request_model.dart';
import 'order_request_repository.dart';
import 'incoming_order_queue_controller.dart';

class IncomingOrderManager with WidgetsBindingObserver {
  IncomingOrderManager._();

  static final IncomingOrderManager instance = IncomingOrderManager._();
  static const Duration popupTimeout = Duration(seconds: 05);
  static const Duration _duplicateWindow = Duration(minutes: 5);

  final Queue<_PendingOrder> _pendingOrders = Queue<_PendingOrder>();
  final Map<String, DateTime> _recentOrderRefs = {};
  final OrderRequestRepository _repository = OrderRequestRepository();

  AppLifecycleState _lifecycleState =
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
  Timer? _retryTimer;
  bool _initialized = false;
  bool _isResolving = false;
  bool _isSheetOpen = false;
  bool _dismissedWithPendingOrders = false;
  int _sessionGeneration = 0;
  String? _queueControllerTag;
  IncomingOrderQueueController? _queueController;

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> handleMessage(RemoteMessage message) async {
    initialize();
    if (message.data['type']?.toString() != 'NearByOrders') return;

    late final OrderRequestModel request;
    try {
      request = OrderRequestModel.fromNotificationData(
        message.data,
        notificationTitle: message.notification?.title,
      );
    } on FormatException catch (error) {
      debugPrint('Incoming order notification ignored: $error');
      return;
    }

    try {
      final token = (box.read(apiKeys.apiToken) ?? '').toString();
      final user = await userRepository.getUser();
      if (token.isEmpty || user == null || (user.code ?? '').isEmpty) return;
    } catch (error, stackTrace) {
      debugPrint(
        'Unable to verify incoming order session: $error\n$stackTrace',
      );
      return;
    }

    _removeExpiredDuplicates();
    final dedupeKey = request.awbNo;
    if (_recentOrderRefs.containsKey(dedupeKey) ||
        _queueController?.hasOrder(dedupeKey) == true) {
      return;
    }
    _recentOrderRefs[dedupeKey] = DateTime.now();

    final generation = _sessionGeneration;
    final resolvedRequest = _resolveDetails(request);
    _pendingOrders.addLast(_PendingOrder(generation, resolvedRequest));
    _resolvePendingOrders();
  }

  Future<OrderRequestModel> _resolveDetails(OrderRequestModel request) async {
    try {
      return await _repository.fetchOrderDetails(request);
    } catch (error, stackTrace) {
      debugPrint(
        'Could not load details for incoming order ${request.awbNo}: '
        '$error\n$stackTrace',
      );
      return request.withUnavailableDetails();
    }
  }

  void clear() {
    _sessionGeneration++;
    _pendingOrders.clear();
    _recentOrderRefs.clear();
    _dismissedWithPendingOrders = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _queueController?.clearAll();
    if (_isSheetOpen && Get.isBottomSheetOpen == true) {
      Get.back<void>();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      _showQueueIfPossible();
    } else {
      _retryTimer?.cancel();
      _retryTimer = null;
    }
  }

  void _removeExpiredDuplicates() {
    final cutoff = DateTime.now().subtract(_duplicateWindow);
    _recentOrderRefs.removeWhere(
      (_, receivedAt) => receivedAt.isBefore(cutoff),
    );
  }

  void _resolvePendingOrders() {
    if (_isResolving) return;
    _isResolving = true;
    unawaited(_drainPendingOrders());
  }

  Future<void> _drainPendingOrders() async {
    try {
      while (_pendingOrders.isNotEmpty) {
        final pending = _pendingOrders.removeFirst();
        final request = await pending.request;
        if (pending.generation != _sessionGeneration) continue;

        var queueController = _queueController;
        if (queueController == null) {
          final tag =
              'incoming-order-queue-${DateTime.now().microsecondsSinceEpoch}';
          queueController = Get.put(
            IncomingOrderQueueController(
              repository: _repository,
              initialOrder: request,
            ),
            tag: tag,
          );
          _queueController = queueController;
          _queueControllerTag = tag;
          _dismissedWithPendingOrders = false;
        } else {
          if (queueController.addOrder(request)) {
            _dismissedWithPendingOrders = false;
          }
        }
        _showQueueIfPossible();
      }
    } catch (error, stackTrace) {
      debugPrint('Unable to queue incoming orders: $error\n$stackTrace');
    } finally {
      _isResolving = false;
      if (_pendingOrders.isNotEmpty) _resolvePendingOrders();
    }
  }

  void _showQueueIfPossible() {
    final queueController = _queueController;
    if (_isSheetOpen ||
        _dismissedWithPendingOrders ||
        queueController == null ||
        queueController.orders.isEmpty ||
        _lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (Get.overlayContext == null ||
        Get.isDialogOpen == true ||
        Get.isBottomSheetOpen == true) {
      _scheduleRetry();
      return;
    }

    _retryTimer?.cancel();
    _retryTimer = null;
    _isSheetOpen = true;
    unawaited(_showQueueSheet(queueController));
  }

  Future<void> _showQueueSheet(
    IncomingOrderQueueController queueController,
  ) async {
    try {
      await Get.bottomSheet<void>(
        IncomingOrderBottomSheet(
          queueController: queueController,
          timeout: popupTimeout,
        ),
        isScrollControlled: true,
        isDismissible: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black54,
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to display incoming order popup: $error\n$stackTrace');
    } finally {
      _isSheetOpen = false;
      if (identical(_queueController, queueController)) {
        if (queueController.orders.isEmpty) {
          _dismissedWithPendingOrders = false;
          _deleteQueueController();
        } else {
          _dismissedWithPendingOrders = true;
        }
      }
    }
  }

  void _deleteQueueController() {
    final tag = _queueControllerTag;
    if (tag != null &&
        Get.isRegistered<IncomingOrderQueueController>(tag: tag)) {
      Get.delete<IncomingOrderQueueController>(tag: tag, force: true);
    }
    _queueController = null;
    _queueControllerTag = null;
  }

  void _scheduleRetry() {
    if (_retryTimer?.isActive == true ||
        _lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _retryTimer = Timer(const Duration(milliseconds: 500), () {
      _retryTimer = null;
      _showQueueIfPossible();
    });
  }
}

class _PendingOrder {
  const _PendingOrder(this.generation, this.request);

  final int generation;
  final Future<OrderRequestModel> request;
}
