import 'dart:async';
import 'dart:collection';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../global/global.dart';
import '../pages/dashboard/controller/rider_dashboard_controller.dart';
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
    final type = (message.data['type'] ??
            message.data['notification_type'] ??
            message.data['notificationType'] ??
            '')
        .toString()
        .trim();
    debugPrint(
      '[INCOMING_POPUP][MANAGER] handleMessage started: type="$type"; '
      'messageId=${message.messageId}; route=${Get.currentRoute}; data=${message.data}',
    );
    if (type != 'NearByOrders') {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] IGNORED: type="$type" != "NearByOrders"',
      );
      return;
    }

    late final OrderRequestModel request;
    try {
      request = OrderRequestModel.fromNotificationData(
        message.data,
        notificationTitle: message.notification?.title,
      );
      debugPrint(
        '[INCOMING_POPUP][MANAGER] Payload parsed OK: awbNo=${request.awbNo}; title=${request.title}',
      );
    } on FormatException catch (error) {
      debugPrint('[INCOMING_POPUP][MANAGER] IGNORED (parse error): $error');
      return;
    }

    try {
      final token = (box.read(apiKeys.apiToken) ?? '').toString();
      final user = await userRepository.getUser();
      debugPrint(
        '[INCOMING_POPUP][MANAGER] Session check: authTokenPresent=${token.isNotEmpty}; '
        'userFound=${user != null}; feCode=${user?.code}',
      );
      if (token.isEmpty || user == null || (user.code ?? '').isEmpty) {
        debugPrint('[INCOMING_POPUP][MANAGER] IGNORED: missing auth token or user');
        return;
      }
    } catch (error, stackTrace) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] IGNORED (session error): $error\n$stackTrace',
      );
      return;
    }

    if (Get.isRegistered<RiderDashboardController>()) {
      final dashboard = Get.find<RiderDashboardController>();
      debugPrint(
        '[INCOMING_POPUP][MANAGER] Duty check: attendanceLoaded=${dashboard.isAttendanceLoaded.value}; '
        'onDuty=${dashboard.isAttendanceMarked.value}',
      );
      if (dashboard.isAttendanceLoaded.value &&
          !dashboard.isAttendanceMarked.value) {
        debugPrint('[INCOMING_POPUP][MANAGER] IGNORED: rider is Duty OFF');
        return;
      }
    } else {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] RiderDashboardController not registered; proceeding with popup',
      );
    }

    _removeExpiredDuplicates();
    final dedupeKey = request.awbNo;
    if (_recentOrderRefs.containsKey(dedupeKey) ||
        _queueController?.hasOrder(dedupeKey) == true) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] IGNORED: duplicate awbNo=$dedupeKey '
        '(recent=${_recentOrderRefs.containsKey(dedupeKey)}, '
        'inQueue=${_queueController?.hasOrder(dedupeKey) == true})',
      );
      return;
    }
    _recentOrderRefs[dedupeKey] = DateTime.now();

    final generation = _sessionGeneration;
    final resolvedRequest = _resolveDetails(request);
    _pendingOrders.addLast(_PendingOrder(generation, resolvedRequest));
    debugPrint(
      '[INCOMING_POPUP][MANAGER] Enqueued awbNo=$dedupeKey; '
      'pendingCount=${_pendingOrders.length}',
    );
    _resolvePendingOrders();
  }

  Future<OrderRequestModel> _resolveDetails(OrderRequestModel request) async {
    debugPrint(
      '[INCOMING_POPUP][MANAGER] Fetching order details for awbNo=${request.awbNo}',
    );
    try {
      final resolved = await _repository.fetchOrderDetails(request);
      debugPrint(
        '[INCOMING_POPUP][MANAGER] Order details fetched OK for awbNo=${resolved.awbNo}',
      );
      return resolved;
    } catch (error, stackTrace) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] Order details fetch failed for ${request.awbNo}: '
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
    final effectiveLifecycle =
        WidgetsBinding.instance.lifecycleState ?? _lifecycleState;
    if (_isSheetOpen ||
        _dismissedWithPendingOrders ||
        queueController == null ||
        queueController.orders.isEmpty ||
        effectiveLifecycle != AppLifecycleState.resumed) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] _showQueueIfPossible BLOCKED: '
        'isSheetOpen=$_isSheetOpen | dismissed=$_dismissedWithPendingOrders | '
        'queueNull=${queueController == null} | '
        'queueEmpty=${queueController?.orders.isEmpty ?? true} | '
        'lifecycle=$effectiveLifecycle',
      );
      return;
    }
    if (Get.overlayContext == null ||
        Get.isDialogOpen == true ||
        Get.isBottomSheetOpen == true) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] _showQueueIfPossible DEFERRED (retry in 500ms): '
        'overlayContextNull=${Get.overlayContext == null} | '
        'isDialogOpen=${Get.isDialogOpen} | isBottomSheetOpen=${Get.isBottomSheetOpen} | '
        'route=${Get.currentRoute}',
      );
      _scheduleRetry();
      return;
    }

    _retryTimer?.cancel();
    _retryTimer = null;
    _isSheetOpen = true;
    debugPrint(
      '[INCOMING_POPUP][MANAGER] OPENING Accept/Reject bottom sheet on route=${Get.currentRoute}; '
      'queuedOrders=${queueController.orders.map((o) => o.awbNo).toList()}',
    );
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
      debugPrint('[INCOMING_POPUP][MANAGER] Accept/Reject bottom sheet closed');
    } catch (error, stackTrace) {
      debugPrint(
        '[INCOMING_POPUP][MANAGER] ERROR displaying popup: $error\n$stackTrace',
      );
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
