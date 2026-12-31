import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../core/theme/app_colors.dart';
import '../global/consts.dart';
import '../global/global.dart';
import '../pages/dashboard/controller/rider_dashboard_controller.dart';
import 'incoming_order_queue_controller.dart';
import 'order_request_controller.dart';
import 'order_request_model.dart';
import 'incoming_order_swipe_pager.dart';

class IncomingOrderBottomSheet extends StatefulWidget {
  const IncomingOrderBottomSheet({
    required this.queueController,
    required this.timeout,
    super.key,
  });

  final IncomingOrderQueueController queueController;
  final Duration timeout;

  @override
  State<IncomingOrderBottomSheet> createState() =>
      _IncomingOrderBottomSheetState();
}

class _IncomingOrderBottomSheetState extends State<IncomingOrderBottomSheet> {
  Timer? _countdownTimer;
  late int _secondsRemaining;
  late final AppLifecycleListener _lifecycleListener;
  // True while a card is being swiped - Accept/Reject are pinned outside the
  // pager, so they lock until the visible order has settled.
  bool _isSwiping = false;
  // This sheet's own route, so closing it never closes a dialog on top of it.
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.timeout.inSeconds;
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleLifecycleChange,
    );
    widget.queueController.closeSheet = _closeForNewOrder;
    widget.queueController.onOrderCancelled = _removeCancelledOrder;
    _startCountdown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  bool get _isSubmitting => widget.queueController.orders.any(
    (order) => widget.queueController.controllerFor(order).isSubmitting,
  );

  // Runs only while the app is in front and no response is being sent.
  void _startCountdown() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (_secondsRemaining <= 0 ||
        _countdownTimer?.isActive == true ||
        _isSubmitting ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _secondsRemaining--);
      if (_secondsRemaining <= 0) _dismiss();
    });
  }

  void _stopCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  // Full time again for the next order in the queue.
  void _restartCountdown() {
    _stopCountdown();
    setState(() => _secondsRemaining = widget.timeout.inSeconds);
    _startCountdown();
  }

  @override
  void dispose() {
    _stopCountdown();
    // A replacement sheet may already have registered its own callback.
    if (widget.queueController.closeSheet == _closeForNewOrder) {
      widget.queueController.closeSheet = null;
    }
    if (widget.queueController.onOrderCancelled == _removeCancelledOrder) {
      widget.queueController.onOrderCancelled = null;
    }
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _handleLifecycleChange(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startCountdown();
    } else {
      _stopCountdown();
    }
  }

  void _dismiss() {
    _stopCountdown();
    final route = _route;
    // Not active: this sheet is already on its way out.
    if (!mounted || route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  // Called by the manager when a newer order needs its own sheet. Returns
  // false (sheet stays) while a response is being sent.
  bool _closeForNewOrder() {
    if (!mounted || _isSubmitting || _route?.isActive != true) return false;
    _dismiss();
    return true;
  }

  void _removeOrder(OrderRequestModel request) {
    final isQueueEmpty = widget.queueController.removeOrder(request.awbNo);
    if (!mounted) return;
    if (isQueueEmpty) {
      _dismiss();
    } else {
      _restartCountdown();
    }
  }

  void _removeCancelledOrder(String awbNo) {
    final wasVisible = widget.queueController.currentAwbNo == awbNo;
    final isQueueEmpty = widget.queueController.removeOrder(awbNo);
    if (!mounted) return;
    if (isQueueEmpty) {
      _dismiss();
    } else if (wasVisible) {
      _restartCountdown();
    }
  }

  void _refreshDashboard() {
    if (!Get.isRegistered<RiderDashboardController>()) return;
    final dashboard = Get.find<RiderDashboardController>();
    unawaited(dashboard.getDashBoardData());
    unawaited(dashboard.getNextDelivery());
    unawaited(dashboard.fetchAvailableOrders());
  }

  Future<void> _submit(
    OrderRequestModel request,
    OrderRequestController controller,
    bool accept,
  ) async {
    if (controller.isSubmitting) return;
    _stopCountdown();

    final succeeded = await (accept
        ? controller.accept()
        : controller.reject());
    // The order may have been cancelled while the response was being sent.
    final cancelled = widget.queueController.isCancelled(request.awbNo);
    if (succeeded || cancelled) {
      _removeOrder(request);
      _refreshDashboard();
      if (succeeded && accept && !cancelled) {
        utils.successSnackBar(
          'Order accepted',
          'Please find the accepted order under Assigned',
        );
      }
    } else if (mounted) {
      _startCountdown();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPhone = context.isPhone;
    final hPad = isPhone ? 16.w : 24.w;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Get.isDarkMode ? AppColors.greyColor10 : AppColors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(isPhone ? 24.r : 28.r),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 0.8.sh),
          child: Obx(() {
            final orders = widget.queueController.orders.toList();
            if (orders.isEmpty) return const SizedBox.shrink();
            final index = widget.queueController.currentIndex.value.clamp(
              0,
              orders.length - 1,
            );
            final request = orders[index];
            final controller = widget.queueController.controllerFor(request);

            // Header and actions stay pinned; only the details scroll.
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 16.h, hPad, 14.h),
                  child: _header(
                    request: request,
                    index: index,
                    count: orders.length,
                    canClose: controller.processingAction.value == null,
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    child: IncomingOrderSwipePager(
                      itemCount: orders.length,
                      currentIndex: index,
                      itemKeyBuilder: (itemIndex) => orders[itemIndex].awbNo,
                      onIndexChanged: widget.queueController.setCurrentIndex,
                      onTransitionChanged: (active) =>
                          setState(() => _isSwiping = active),
                      itemBuilder: (context, itemIndex) =>
                          _orderContent(orders[itemIndex]),
                    ),
                  ),
                ),
                if (orders.length > 1) _pageDots(index, orders.length),
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 14.h, hPad, 14.h),
                  child: _actions(request, controller),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Color get _panelColor =>
      Get.isDarkMode ? AppColors.backgroundColorMain : AppColors.greyColor1;

  Color get _mutedColor =>
      Get.isDarkMode ? AppColors.greyColor2 : AppColors.greyColor5;

  // Countdown ring + title + close.
  Widget _header({
    required OrderRequestModel request,
    required int index,
    required int count,
    required bool canClose,
  }) {
    final isPhone = context.isPhone;
    return Row(
      children: [
        _countdownRing(),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              utils.tvCustom(
                request.title ?? 'New Order Received',
                AppColors.black,
                16,
                textAlignment: TextAlign.left,
                maxLines: 1,
              ),
              SizedBox(height: 2.h),
              utils.tvCustom(
                count > 1
                    ? '${index + 1} of $count · #${request.awbNo}'
                    : '#${request.awbNo}',
                AppColors.greyColor5,
                11.5,
                textAlignment: TextAlign.left,
                maxLines: 1,
              ),
            ],
          ),
        ),
        SizedBox(width: 8.w),
        Material(
          color: Get.isDarkMode
              ? AppColors.backgroundColorLight
              : AppColors.greyColor1,
          shape: const CircleBorder(),
          child: Tooltip(
            message: 'Close',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: canClose ? () => _removeOrder(request) : null,
              child: SizedBox(
                width: isPhone ? 38.r : 44.r,
                height: isPhone ? 38.r : 44.r,
                child: Icon(
                  Icons.close_rounded,
                  size: isPhone ? 20.r : 24.r,
                  color: canClose && !Get.isDarkMode
                      ? AppColors.black
                      : (canClose ? AppColors.white : _mutedColor),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Empties as time runs out and turns red for the last third.
  Widget _countdownRing() {
    final size = context.isPhone ? 46.r : 56.r;
    final total = widget.timeout.inSeconds;
    final progress = total <= 0
        ? 0.0
        : (_secondsRemaining / total).clamp(0.0, 1.0).toDouble();
    final color = progress <= 1 / 3
        ? AppColors.red
        : AppColors.primaryThemeColor;
    return Semantics(
      label: '$_secondsRemaining seconds left to respond',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: progress,
              strokeWidth: 4.r,
              color: color,
              backgroundColor: color.withValues(alpha: 0.18),
            ),
            Center(
              child: utils.tvCustom('${_secondsRemaining}s', color, 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderContent(OrderRequestModel request) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (request.distance != null || request.orderAmount != null) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (request.distance != null)
                  Expanded(
                    child: _keyFigure(
                      icon: Icons.route_outlined,
                      label: 'Distance',
                      value: request.distance!,
                      color: Get.isDarkMode
                          ? AppColors.blueLight
                          : AppColors.blue,
                    ),
                  ),
                if (request.distance != null && request.orderAmount != null)
                  SizedBox(width: 10.w),
                if (request.orderAmount != null)
                  Expanded(
                    child: _keyFigure(
                      icon: Icons.payments_outlined,
                      label: _paymentLabel(request.paymentType),
                      value: 'QAR ${request.orderAmount}',
                      color: _collectsPayment(request.paymentType)
                          ? AppColors.amber
                          : AppColors.greenLight,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: 10.h),
        ],
        _routeCard(request),
        if (request.itemName != null ||
            request.quantity != null ||
            (request.orderAmount == null && request.paymentType != null)) ...[
          SizedBox(height: 12.h),
          _packageRow(request),
        ],
        if (request.detailsUnavailable) ...[
          SizedBox(height: 10.h),
          utils.tvCustom(
            'Some order details could not be loaded. You can still respond.',
            AppColors.greyColor5,
            11.5,
            textAlignment: TextAlign.left,
          ),
        ],
      ],
    );
  }

  bool _collectsPayment(String? type) =>
      const ['cod', 'split_payment'].contains((type ?? '').toLowerCase());

  String _paymentLabel(String? type) {
    switch ((type ?? '').toLowerCase()) {
      case '':
        return 'Order amount';
      case 'cod':
        return 'COD · collect';
      case 'split_payment':
        return 'Split · collect';
      default:
        return type!;
    }
  }

  // The two numbers a rider decides on, sized to read at a glance.
  Widget _keyFigure({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: Get.isDarkMode ? 0.28 : 0.1),
        borderRadius: BorderRadius.circular(14.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 14.r,
                color: Get.isDarkMode ? AppColors.white : color,
              ),
              SizedBox(width: 5.w),
              Expanded(
                child: utils.tvCustom(
                  label,
                  color,
                  11,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          SizedBox(height: 3.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: utils.tvCustom(
              value,
              AppColors.black,
              20,
              textAlignment: TextAlign.left,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _routeCard(OrderRequestModel request) {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(14.r),
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 20.r,
                  child: Column(
                    children: [
                      Icon(
                        Icons.storefront,
                        size: 18.r,
                        color: Get.isDarkMode
                            ? AppColors.green
                            : AppColors.greenLight,
                      ),
                      Expanded(
                        child: Container(
                          width: 2.r,
                          margin: EdgeInsets.symmetric(vertical: 4.h),
                          color: _mutedColor.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 14.h),
                    child: _stop(
                      'Pickup',
                      request.merchantName ?? request.pickupLocation,
                      request.merchantName == null
                          ? null
                          : request.pickupLocation,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20.r,
                child: Icon(
                  Icons.location_on,
                  size: 20.r,
                  color: AppColors.primaryThemeColor,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(child: _stop('Drop-off', request.deliveryLocation, null)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stop(String label, String? name, String? address) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        utils.tvCustom(
          label,
          AppColors.greyColor5,
          11,
          textAlignment: TextAlign.left,
          maxLines: 1,
        ),
        SizedBox(height: 1.h),
        utils.tvCustom(
          name ?? 'Not provided',
          AppColors.black,
          14,
          textAlignment: TextAlign.left,
          maxLines: 2,
        ),
        if (address != null && address != name) ...[
          SizedBox(height: 1.h),
          utils.tvCustom(
            address,
            AppColors.greyColor5,
            11.5,
            textAlignment: TextAlign.left,
            maxLines: 2,
          ),
        ],
      ],
    );
  }

  Widget _packageRow(OrderRequestModel request) {
    final parts = [
      if (request.itemName != null) request.itemName!,
      if (request.quantity != null) 'Qty ${request.quantity}',
      if (request.orderAmount == null && request.paymentType != null)
        _paymentLabel(request.paymentType),
    ];
    return Row(
      children: [
        SizedBox(width: 14.w),
        Icon(Icons.inventory_2_outlined, size: 18.r, color: _mutedColor),
        SizedBox(width: 13.w),
        Expanded(
          child: utils.tvCustom(
            parts.join('  ·  '),
            AppColors.greyColor5,
            12.5,
            textAlignment: TextAlign.left,
            maxLines: 1,
          ),
        ),
      ],
    );
  }

  Widget _pageDots(int index, int count) {
    return Padding(
      padding: EdgeInsets.only(top: 12.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: i == index ? 18.r : 6.r,
              height: 6.r,
              margin: EdgeInsets.symmetric(horizontal: 3.r),
              decoration: BoxDecoration(
                color: i == index
                    ? AppColors.primaryThemeColor
                    : _mutedColor.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(3.r),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions(
    OrderRequestModel request,
    OrderRequestController controller,
  ) {
    final action = controller.processingAction.value;
    final error = controller.errorMessage.value;
    final enabled = action == null && !_isSwiping;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14.r),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null && error.isNotEmpty) ...[
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
            decoration: BoxDecoration(
              color: AppColors.red.withValues(
                alpha: Get.isDarkMode ? 0.3 : 0.1,
              ),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: utils.tvCustom(
              error,
              AppColors.red,
              11.5,
              textAlignment: TextAlign.left,
            ),
          ),
          SizedBox(height: 10.h),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: enabled
                    ? () => _submit(request, controller, false)
                    : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: Size.fromHeight(52.h),
                  side: BorderSide(
                    color: Get.isDarkMode
                        ? AppColors.greyColor5
                        : AppColors.greyColor2,
                  ),
                  shape: shape,
                ),
                child: action == rejectOrder
                    ? _buttonSpinner(AppColors.red)
                    : utils.tvCustom('Reject', AppColors.red, 14, maxLines: 1),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: enabled
                    ? () => _submit(request, controller, true)
                    : null,
                style: ElevatedButton.styleFrom(
                  minimumSize: Size.fromHeight(52.h),
                  elevation: 0,
                  backgroundColor: AppColors.greenLight,
                  disabledBackgroundColor: AppColors.greenLight.withValues(
                    alpha: 0.55,
                  ),
                  shape: shape,
                ),
                child: action == acceptOrder
                    ? _buttonSpinner(AppColors.white)
                    : utils.tvCustom(
                        'Accept order',
                        AppColors.white,
                        15,
                        maxLines: 1,
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buttonSpinner(Color color) => SizedBox(
    width: 20.r,
    height: 20.r,
    child: CircularProgressIndicator(strokeWidth: 2, color: color),
  );
}
