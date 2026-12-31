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
  static const Duration popupTimeout = Duration(seconds: 30);
  // Lets the previous sheet finish sliding out before the next one opens.
  static const Duration _sheetSwapDelay = Duration(milliseconds: 300);
  // Orders waiting longer than this are left out of the next sheet.
  static const Duration _maxQueueAge = Duration(minutes: 5);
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
  bool _isReplacingSheet = false;
  Timer? _sheetSwapTimer;
  // Order the next sheet should open on.
  String? _focusAwbNo;
  int _sessionGeneration = 0;
  // Goes up each time the app leaves the screen. Orders received before that
  // but not shown yet are left to their notification.
  int _backgroundCount = 0;
  String? _queueControllerTag;
  IncomingOrderQueueController? _queueController;

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> handleMessage(RemoteMessage message) async {
    initialize();
    final backgroundCount = _backgroundCount;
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
    if (type == 'OrderCancelled') {
      _handleOrderCancelled(message.data);
      return;
    }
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
    _pendingOrders.addLast(
      _PendingOrder(dedupeKey, generation, backgroundCount, resolvedRequest),
    );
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
    _sheetSwapTimer?.cancel();
    _sheetSwapTimer = null;
    _isReplacingSheet = false;
    _focusAwbNo = null;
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
      // "inactive" alone still has the app on screen (notification shade).
      if (state != AppLifecycleState.inactive) _handleLeftScreen();
    }
  }

  // The sheet is only for a rider looking at the app: anything not shown yet
  // must not pop up on return. A sheet that is already open stays.
  void _handleLeftScreen() {
    _backgroundCount++;
    if (_isSheetOpen && !_isReplacingSheet) return;
    _sheetSwapTimer?.cancel();
    _sheetSwapTimer = null;
    _isReplacingSheet = false;
    _focusAwbNo = null;
    if (_queueController?.orders.isNotEmpty == true) {
      _dismissedWithPendingOrders = true;
    }
  }

  void _handleOrderCancelled(Map<String, dynamic> data) {
    final awbNo = (data['awb_number'] ?? data['awb_no'] ?? '')
        .toString()
        .trim();
    if (awbNo.isEmpty) return;
    debugPrint('[INCOMING_POPUP][MANAGER] Order cancelled: awbNo=$awbNo');
    // The same order may be offered again later.
    _recentOrderRefs.remove(awbNo);
    for (final pending in _pendingOrders) {
      if (pending.awbNo == awbNo) pending.isCancelled = true;
    }
    _queueController?.cancelOrder(awbNo);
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
        // Stays in the queue while loading, so a cancellation can find it.
        final pending = _pendingOrders.first;
        final request = await pending.request;
        _pendingOrders.remove(pending);
        if (pending.generation != _sessionGeneration) continue;
        if (pending.isCancelled) continue;
        if (pending.backgroundCount != _backgroundCount) {
          debugPrint(
            '[INCOMING_POPUP][MANAGER] SKIPPED: app left the screen before the '
            'sheet opened; awbNo=${pending.awbNo}',
          );
          _recentOrderRefs.remove(pending.awbNo);
          continue;
        }

        // Several orders arriving together open one sheet, on the newest.
        final hasNewerOrder = _pendingOrders.any(
          (other) =>
              !other.isCancelled &&
              other.generation == _sessionGeneration &&
              other.backgroundCount == _backgroundCount,
        );
        if (hasNewerOrder) {
          debugPrint(
            '[INCOMING_POPUP][MANAGER] SKIPPED: newer order waiting; '
            'awbNo=${pending.awbNo}',
          );
          continue;
        }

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
        _presentOrder(request.awbNo);
      }
    } catch (error, stackTrace) {
      debugPrint('Unable to queue incoming orders: $error\n$stackTrace');
    } finally {
      _isResolving = false;
      if (_pendingOrders.isNotEmpty) _resolvePendingOrders();
    }
  }

  // Shows only the newest order: an open sheet is closed first and earlier
  // orders are cleared (they are still listed under New Requests). While the
  // rider's response is being sent the sheet stays, and this order comes next.
  void _presentOrder(String awbNo) {
    if (_isSheetOpen && !_isReplacingSheet) {
      if (_queueController?.closeSheet?.call() != true) {
        _queueController?.keepOnly(awbNo);
        return;
      }
      _isReplacingSheet = true;
    }
    _focusAwbNo = awbNo;
    _showQueueIfPossible();
  }

  void _showQueueIfPossible() {
    final queueController = _queueController;
    final effectiveLifecycle =
        WidgetsBinding.instance.lifecycleState ?? _lifecycleState;
    if (_isSheetOpen ||
        _isReplacingSheet ||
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

    queueController.removeOlderThan(_maxQueueAge);
    if (queueController.orders.isEmpty) return;

    _retryTimer?.cancel();
    _retryTimer = null;
    _isSheetOpen = true;
    final focusIndex = queueController.indexOfOrder(_focusAwbNo ?? '');
    if (focusIndex != -1) queueController.keepOnly(_focusAwbNo!);
    _focusAwbNo = null;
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
        } else if (_isReplacingSheet) {
          _sheetSwapTimer = Timer(_sheetSwapDelay, () {
            _isReplacingSheet = false;
            _showQueueIfPossible();
          });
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
  _PendingOrder(
    this.awbNo,
    this.generation,
    this.backgroundCount,
    this.request,
  );

  final String awbNo;
  final int generation;
  final int backgroundCount;
  bool isCancelled = false;
  final Future<OrderRequestModel> request;
}
