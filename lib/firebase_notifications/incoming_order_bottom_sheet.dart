import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../core/theme/app_colors.dart';
import '../global/consts.dart';
import '../global/global.dart';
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

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.timeout.inSeconds;
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleLifecycleChange,
    );
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _startCountdown();
    }
  }
  void _startCountdown() {
    if (_secondsRemaining <= 0 || _countdownTimer?.isActive == true) {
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

  @override
  void dispose() {
   _countdownTimer?.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _handleLifecycleChange(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  void _dismiss() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _removeOrder(OrderRequestModel request) {
    if (widget.queueController.removeOrder(request.awbNo)) {
      _dismiss();
    }
  }

  Future<void> _submit(
    OrderRequestModel request,
    OrderRequestController controller,
    bool accept,
  ) async {
    if (controller.isSubmitting) return;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    final succeeded = await (accept
        ? controller.accept()
        : controller.reject());
    if (succeeded) {
      _removeOrder(request);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPhone = context.isPhone;
    final hPad = isPhone ? 16.w : 24.w;
    final backgroundColor = Get.isDarkMode
        ? AppColors.greyColor10
        : AppColors.white;
    final detailsColor = Get.isDarkMode
        ? AppColors.backgroundColorMain
        : AppColors.greyColor1;
    final chipColor = Get.isDarkMode
        ? AppColors.backgroundColorLight
        : AppColors.white;
    final closeBgColor = Get.isDarkMode
        ? AppColors.backgroundColorLight
        : AppColors.greyColor1;
    final textColor = Get.isDarkMode ? AppColors.white : AppColors.black;
    final secondaryColor = Get.isDarkMode
        ? AppColors.greyColor2
        : AppColors.greyColor5;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(isPhone ? 20.r : 26.r),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 0.68.sh),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isPhone ? 600.w : 720.w),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 14.h, hPad, 14.h),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Obx(() {
                      final orders = widget.queueController.orders.toList();
                      if (orders.isEmpty) return const SizedBox.shrink();
                      final index = widget.queueController.currentIndex.value
                          .clamp(0, orders.length - 1);
                      final request = orders[index];
                      final controller = widget.queueController.controllerFor(
                        request,
                      );
                      final canClose =
                          controller.processingAction.value == null;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: isPhone ? 38.r : 44.r,
                                height: isPhone ? 38.r : 44.r,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryThemeColor.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(12.r),
                                ),
                                child: Icon(
                                  Icons.local_shipping_outlined,
                                  color: AppColors.primaryThemeColor,
                                  size: isPhone ? 20.r : 24.r,
                                ),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: utils.tvCustom(
                                  request.title ?? 'New Order Received',
                                  textColor,
                                  16,
                                  textAlignment: TextAlign.left,
                                  maxLines: 1,
                                ),
                              ),
                              if (orders.length > 1)
                                Padding(
                                  padding: EdgeInsets.only(right: 8.w),
                                  child: utils.tvCustom(
                                    '${index + 1}/${orders.length}',
                                    secondaryColor,
                                    11,
                                    maxLines: 1,
                                  ),
                                ),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 9.w,
                                  vertical: 4.h,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryThemeColor,
                                  borderRadius: BorderRadius.circular(12.r),
                                ),
                                child: utils.tvCustom(
                                  '$_secondsRemaining s',
                                  AppColors.white,
                                  12,
                                  maxLines: 1,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Material(
                                color: closeBgColor,
                                shape: const CircleBorder(),
                                child: Tooltip(
                                  message: 'Close',
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: canClose
                                        ? () => _removeOrder(request)
                                        : null,
                                    child: SizedBox(
                                      width: isPhone ? 32.r : 38.r,
                                      height: isPhone ? 32.r : 38.r,
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: isPhone ? 18.r : 22.r,
                                        color: canClose
                                            ? textColor
                                            : secondaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12.h),
                          IncomingOrderSwipePager(
                            itemCount: orders.length,
                            currentIndex: index,
                            itemKeyBuilder: (itemIndex) =>
                                orders[itemIndex].awbNo,
                            onIndexChanged:
                                widget.queueController.setCurrentIndex,
                            itemBuilder: (context, itemIndex) {
                              final item = orders[itemIndex];
                              return _buildOrderContent(
                                context: context,
                                request: item,
                                controller: widget.queueController
                                    .controllerFor(item),
                                backgroundColor: detailsColor,
                                chipColor: chipColor,
                                textColor: textColor,
                                secondaryColor: secondaryColor,
                              );
                            },
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderContent({
    required BuildContext context,
    required OrderRequestModel request,
    required OrderRequestController controller,
    required Color backgroundColor,
    required Color chipColor,
    required Color textColor,
    required Color secondaryColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _detailCard(
          context: context,
          request: request,
          backgroundColor: backgroundColor,
          chipColor: chipColor,
          textColor: textColor,
          secondaryColor: secondaryColor,
        ),
        if (request.detailsUnavailable) ...[
          SizedBox(height: 8.h),
          utils.tvCustom(
            'Some order details could not be loaded. You can still respond.',
            secondaryColor,
            11.5,
            textAlignment: TextAlign.left,
          ),
        ],
        Obx(() {
          final error = controller.errorMessage.value;
          if (error == null || error.isEmpty) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: EdgeInsets.only(top: 10.h),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: utils.tvCustom(
                error,
                AppColors.red,
                11.5,
                textAlignment: TextAlign.left,
              ),
            ),
          );
        }),
        SizedBox(height: 14.h),
        Obx(() {
          final action = controller.processingAction.value;
          return Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: action == null
                      ? () => _submit(request, controller, false)
                      : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: BorderSide(color: AppColors.red, width: 1.3.w),
                    padding: EdgeInsets.symmetric(vertical: 11.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                  ),
                  child: action == rejectOrder
                      ? SizedBox(
                          width: 18.r,
                          height: 18.r,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.red,
                          ),
                        )
                      : utils.tvCustom('REJECT', AppColors.red, 13.5),
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: ElevatedButton(
                  onPressed: action == null
                      ? () => _submit(request, controller, true)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.greenLight,
                    disabledBackgroundColor: AppColors.greenLight.withValues(
                      alpha: 0.55,
                    ),
                    padding: EdgeInsets.symmetric(vertical: 11.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                  ),
                  child: action == acceptOrder
                      ? SizedBox(
                          width: 18.r,
                          height: 18.r,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.white,
                          ),
                        )
                      : utils.tvCustom('ACCEPT', AppColors.white, 13.5),
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _detailCard({
    required BuildContext context,
    required OrderRequestModel request,
    required Color backgroundColor,
    required Color chipColor,
    required Color textColor,
    required Color secondaryColor,
  }) {
    final metaChips = <Widget>[
      if (request.merchantName != null)
        _infoChip(
          label: request.merchantName!,
          icon: Icons.storefront_outlined,
          backgroundColor: chipColor,
          textColor: textColor,
          iconColor: secondaryColor,
        ),
      if (request.itemName != null)
        _infoChip(
          label: request.itemName!,
          icon: Icons.inventory_2_outlined,
          backgroundColor: chipColor,
          textColor: textColor,
          iconColor: secondaryColor,
        ),
      if (request.quantity != null)
        _infoChip(
          label: 'Qty: ${request.quantity!}',
          backgroundColor: chipColor,
          textColor: textColor,
          iconColor: secondaryColor,
        ),
      if (request.paymentType != null)
        _infoChip(
          label: request.paymentType!,
          icon: Icons.payments_outlined,
          backgroundColor: chipColor,
          textColor: textColor,
          iconColor: secondaryColor,
        ),
      if (request.orderAmount != null)
        _infoChip(
          label: 'QAR ${request.orderAmount}',
          backgroundColor: AppColors.greenLight.withValues(
            alpha: Get.isDarkMode ? 0.22 : 0.12,
          ),
          textColor: AppColors.greenLight,
          iconColor: AppColors.greenLight,
        ),
    ];

    return Container(
      padding: EdgeInsets.all(context.isPhone ? 12.w : 16.w),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: secondaryColor.withValues(alpha: Get.isDarkMode ? 0.2 : 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: utils.tvCustom(
                  'Order #${request.awbNo}',
                  textColor,
                  13.5,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
              ),
              if (request.distance != null) ...[
                SizedBox(width: 8.w),
                _infoChip(
                  label: request.distance!,
                  icon: Icons.route_outlined,
                  backgroundColor: chipColor,
                  textColor: secondaryColor,
                  iconColor: AppColors.primaryThemeColor,
                ),
              ],
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8.h),
            child: Divider(
              height: 1,
              color: secondaryColor.withValues(alpha: 0.25),
            ),
          ),
          _routeSection(
            pickup: request.pickupLocation ?? 'Not provided',
            delivery: request.deliveryLocation ?? 'Not provided',
            textColor: textColor,
            secondaryColor: secondaryColor,
          ),
          if (metaChips.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h),
              child: Divider(
                height: 1,
                color: secondaryColor.withValues(alpha: 0.25),
              ),
            ),
            Wrap(spacing: 6.w, runSpacing: 6.h, children: metaChips),
          ],
        ],
      ),
    );
  }

  Widget _routeSection({
    required String pickup,
    required String delivery,
    required Color textColor,
    required Color secondaryColor,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 16.w,
            child: Column(
              children: [
                SizedBox(height: 5.h),
                Icon(Icons.circle, size: 8.r, color: AppColors.greenLight),
                Expanded(
                  child: Container(
                    width: 1.5.w,
                    margin: EdgeInsets.symmetric(vertical: 2.h),
                    color: secondaryColor.withValues(alpha: 0.35),
                  ),
                ),
                Icon(
                  Icons.location_on,
                  size: 14.r,
                  color: AppColors.primaryThemeColor,
                ),
                SizedBox(height: 3.h),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                utils.tvCustom(
                  'Pickup',
                  secondaryColor,
                  10,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
                utils.tvCustom(
                  pickup,
                  textColor,
                  12.5,
                  textAlignment: TextAlign.left,
                  maxLines: 2,
                ),
                SizedBox(height: 8.h),
                utils.tvCustom(
                  'Delivery',
                  secondaryColor,
                  10,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
                utils.tvCustom(
                  delivery,
                  textColor,
                  12.5,
                  textAlignment: TextAlign.left,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip({
    required String label,
    required Color backgroundColor,
    required Color textColor,
    required Color iconColor,
    IconData? icon,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.r, color: iconColor),
            SizedBox(width: 4.w),
          ],
          Flexible(
            child: utils.tvCustom(
              label,
              textColor,
              11,
              textAlignment: TextAlign.left,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}
