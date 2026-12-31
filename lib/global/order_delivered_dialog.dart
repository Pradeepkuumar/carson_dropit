import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../pages/my_orders/orders/models/orders_model.dart';
import '../core/theme/app_colors.dart';
import 'global.dart';

// Confetti-only colors, not app UI tokens - the burst is meant to look
// festive/varied, not to match the brand palette like normal chrome does.
const _kConfettiExtraColors = [Color(0xFFFFC107), Color(0xFF3B82F6), Color(0xFFEC4899)];

// cashCollected: the amount actually collected for COD (half the order
// amount for split payment) - falls back to the full order amount.
void showOrderDeliveredDialog({
  required OrdersData order,
  required bool isCod,
  String? cashCollected,
  required VoidCallback onContinue,
}) {
  Get.dialog(
    _OrderDeliveredDialog(
      order: order,
      isCod: isCod,
      cashCollected: cashCollected ?? order.orderAmount ?? "0",
      onContinue: onContinue,
    ),
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.55),
  );
}

// Result dialog for a failed order - undelivered (red) or not picked
// (amber). Same card as the delivered dialog, without the celebration.
void showOrderFailedDialog({
  required OrdersData order,
  required bool notPicked,
  required VoidCallback onContinue,
}) {
  Get.dialog(
    _OrderFailedDialog(
      order: order,
      notPicked: notPicked,
      onContinue: onContinue,
    ),
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.55),
  );
}

// Shown on the active delivery screen when the order the rider is working
// on gets cancelled (push notification, or found cancelled on app resume).
// Also shown on the dashboard / order list, where there's no "next order"
// to continue to - those pass their own buttonLabel.
void showOrderCancelledDialog({
  required OrdersData order,
  String? reason,
  String buttonLabel = "Continue to next order",
  required VoidCallback onContinue,
}) {
  Get.dialog(
    _OrderCancelledDialog(
      order: order,
      reason: reason,
      buttonLabel: buttonLabel,
      onContinue: onContinue,
    ),
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.55),
  );
}

class _OrderCancelledDialog extends StatelessWidget {
  final OrdersData order;
  final String? reason;
  final String buttonLabel;
  final VoidCallback onContinue;

  const _OrderCancelledDialog({
    required this.order,
    required this.reason,
    required this.buttonLabel,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Get.isDarkMode;
    final isTablet = !context.isPhone;
    final cardBg = isDark ? AppColors.greyColor10 : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.black;
    final subtextColor = isDark
        ? Colors.white.withOpacity(0.62)
        : AppColors.greyColor4;
    final infoBg = isDark ? Colors.white.withOpacity(0.06) : AppColors.greyColor1;
    final divider = isDark
        ? Colors.white.withOpacity(0.08)
        : AppColors.greyColor2.withOpacity(0.4);
    final hasReason = (reason ?? "").trim().isNotEmpty;

    // Hardware back must not skip the dialog - the screen still shows the
    // cancelled order until Continue loads the next one.
    return PopScope(
      canPop: false,
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, (1 - t) * 24),
                child: child,
              ),
            ),
            child: Container(
              width: isTablet ? 380.0.sp : 320.0.sp,
              padding: EdgeInsets.fromLTRB(22.sp, 28.sp, 22.sp, 22.sp),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.35),
                    blurRadius: 48,
                    offset: const Offset(0, 20),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88.sp,
                    height: 88.sp,
                    decoration: BoxDecoration(
                      color: AppColors.red.withOpacity(isDark ? 0.3 : 0.15),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 72.sp,
                      height: 72.sp,
                      decoration: const BoxDecoration(
                        color: AppColors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.block_rounded,
                        color: Colors.white,
                        size: 38.sp,
                      ),
                    ),
                  ),
                  SizedBox(height: 18.h),
                  utils.tvCustom("Order cancelled", textColor, 19),
                  SizedBox(height: 6.h),
                  utils.tvCustom(
                    "This order was cancelled. You don't need to complete it.",
                    subtextColor,
                    13.5,
                    maxLines: 2,
                  ),
                  SizedBox(height: 20.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.sp,
                      vertical: 14.sp,
                    ),
                    decoration: BoxDecoration(
                      color: infoBg,
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    child: Column(
                      children: [
                        _cancelledInfoRow(
                          "AWB Number",
                          order.awbNo ?? "-",
                          textColor,
                          subtextColor,
                        ),
                        Divider(height: 20.h, thickness: 1, color: divider),
                        _cancelledInfoRow(
                          "Customer",
                          order.consigneeName ?? "-",
                          textColor,
                          subtextColor,
                        ),
                        if (hasReason) ...[
                          Divider(height: 20.h, thickness: 1, color: divider),
                          _cancelledInfoRow(
                            "Reason",
                            reason!.trim(),
                            textColor,
                            subtextColor,
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Get.back();
                        onContinue();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryThemeColor,
                        padding: EdgeInsets.symmetric(vertical: 14.sp),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: utils.tvCustom(buttonLabel, Colors.white, 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cancelledInfoRow(
    String label,
    String value,
    Color valueColor,
    Color labelColor,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        utils.tvCustom(label, labelColor, 12.5, textAlignment: TextAlign.left),
        SizedBox(width: 12.w),
        Expanded(
          child: utils.tvCustom(
            value,
            valueColor,
            13.5,
            textAlignment: TextAlign.right,
            maxLines: 2,
          ),
        ),
      ],
    );
  }
}

class _OrderFailedDialog extends StatelessWidget {
  final OrdersData order;
  final bool notPicked;
  final VoidCallback onContinue;

  const _OrderFailedDialog({
    required this.order,
    required this.notPicked,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Get.isDarkMode;
    final isTablet = !context.isPhone;
    final accent = notPicked ? AppColors.amber : AppColors.red;
    final cardBg = isDark ? AppColors.greyColor10 : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.black;
    final subtextColor = isDark
        ? Colors.white.withOpacity(0.62)
        : AppColors.greyColor4;
    final infoBg = isDark ? Colors.white.withOpacity(0.06) : AppColors.greyColor1;
    final divider = isDark
        ? Colors.white.withOpacity(0.08)
        : AppColors.greyColor2.withOpacity(0.4);

    // Same transparent Material wrapper as the delivered dialog, so Text
    // doesn't fall back to Flutter's debug style on this overlay route.
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 24),
              child: child,
            ),
          ),
          child: Container(
            width: isTablet ? 380.0.sp : 320.0.sp,
            padding: EdgeInsets.fromLTRB(22.sp, 28.sp, 22.sp, 22.sp),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20.r),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 48,
                  offset: const Offset(0, 20),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88.sp,
                  height: 88.sp,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(isDark ? 0.3 : 0.15),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 72.sp,
                    height: 72.sp,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      notPicked ? Icons.priority_high_rounded : Icons.close_rounded,
                      color: Colors.white,
                      size: 38.sp,
                    ),
                  ),
                ),
                SizedBox(height: 18.h),
                utils.tvCustom(
                  notPicked ? "Marked as not picked" : "Marked as undelivered",
                  textColor,
                  19,
                ),
                SizedBox(height: 6.h),
                utils.tvCustom(
                  notPicked
                      ? "The pickup is recorded as failed and the merchant is updated."
                      : "The order is recorded as not delivered. Return it as instructed.",
                  subtextColor,
                  13.5,
                  maxLines: 2,
                ),
                SizedBox(height: 20.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.sp,
                    vertical: 14.sp,
                  ),
                  decoration: BoxDecoration(
                    color: infoBg,
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Column(
                    children: [
                      _failedInfoRow(
                        "AWB Number",
                        order.awbNo ?? "-",
                        textColor,
                        subtextColor,
                      ),
                      Divider(height: 20.h, thickness: 1, color: divider),
                      _failedInfoRow(
                        "Reason",
                        order.reason ?? "-",
                        textColor,
                        subtextColor,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 20.h),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Get.back();
                      onContinue();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryThemeColor,
                      padding: EdgeInsets.symmetric(vertical: 14.sp),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                    ),
                    child: utils.tvCustom("Continue", Colors.white, 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _failedInfoRow(
    String label,
    String value,
    Color valueColor,
    Color labelColor,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        utils.tvCustom(label, labelColor, 12.5, textAlignment: TextAlign.left),
        SizedBox(width: 12.w),
        Expanded(
          child: utils.tvCustom(
            value,
            valueColor,
            13.5,
            textAlignment: TextAlign.right,
            maxLines: 2,
          ),
        ),
      ],
    );
  }
}

class _ConfettiPiece {
  final double leftFraction;
  final double width;
  final double height;
  final bool isCircle;
  final Color color;
  final double dx;
  final double dy;
  final double rotation;
  final double delay;
  final double duration;

  _ConfettiPiece({
    required this.leftFraction,
    required this.width,
    required this.height,
    required this.isCircle,
    required this.color,
    required this.dx,
    required this.dy,
    required this.rotation,
    required this.delay,
    required this.duration,
  });
}

class _OrderDeliveredDialog extends StatefulWidget {
  final OrdersData order;
  final bool isCod;
  final String cashCollected;
  final VoidCallback onContinue;

  const _OrderDeliveredDialog({
    required this.order,
    required this.isCod,
    required this.cashCollected,
    required this.onContinue,
  });

  @override
  State<_OrderDeliveredDialog> createState() => _OrderDeliveredDialogState();
}

class _OrderDeliveredDialogState extends State<_OrderDeliveredDialog>
    with TickerProviderStateMixin {
  late final AnimationController _cardController;
  late final AnimationController _confettiController;
  late final AnimationController _pulseController;
  late final List<_ConfettiPiece> _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = _buildConfetti();
    _cardController =
        AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
          ..forward();
    // Both loop for as long as the dialog stays open, so the celebration
    // keeps going instead of freezing once the one-shot entrance finishes.
    _confettiController =
        AnimationController(vsync: this, duration: const Duration(milliseconds: 2000))
          ..repeat();
    _pulseController =
        AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
          ..repeat();
  }

  @override
  void dispose() {
    _cardController.dispose();
    _confettiController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  List<_ConfettiPiece> _buildConfetti() {
    final colors = [
      AppColors.primaryThemeColor,
      AppColors.green,
      _kConfettiExtraColors[0],
      _kConfettiExtraColors[1],
      _kConfettiExtraColors[2],
      AppColors.greenLight,
    ];
    return List.generate(24, (i) {
      final isCircle = i % 3 == 0;
      return _ConfettiPiece(
        leftFraction: (6 + (i * 37) % 88) / 100.0,
        width: (isCircle ? 7 : 6 + (i % 3) * 2).toDouble(),
        height: (isCircle ? 7 : 12 + (i % 4) * 3).toDouble(),
        isCircle: isCircle,
        color: colors[i % colors.length],
        dx: ((i % 2 == 0 ? 1 : -1) * (30 + (i * 13) % 90)).toDouble(),
        dy: (240 + (i * 29) % 220).toDouble(),
        rotation: (220 + (i * 47) % 360) * math.pi / 180,
        delay: ((i * 7) % 30) / 100.0 / 2.0,
        duration: (0.75 + (i * 11) % 60 / 100.0 / 2.0).clamp(0.2, 1.0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Get.isDarkMode;
    final isTablet = !context.isPhone;
    final cardWidth = isTablet ? 380.0.sp : 320.0.sp;

    // Get.dialog() shows this as a standalone overlay route, not nested
    // under the screen behind it, so it has no ambient Material/
    // DefaultTextStyle unless one is provided here - without it, Text
    // falls back to Flutter's debug style (yellow with an underline).
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Center(child: _buildCard(context, isDark, isTablet, cardWidth)),
          Positioned.fill(
            child: IgnorePointer(child: _buildConfettiLayer(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, bool isDark, bool isTablet, double cardWidth) {
    final cardBg = isDark ? AppColors.greyColor10 : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.black;
    final subtextColor = isDark ? Colors.white.withOpacity(0.62) : AppColors.greyColor4;
    final infoBg = isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFFAFAFA);
    final divider = isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFEDEDED);

    return AnimatedBuilder(
      animation: Listenable.merge([_cardController, _pulseController]),
      builder: (context, child) {
        final t = _cardController.value;
        final cardT = Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - cardT) * 24),
            child: Container(
              width: cardWidth,
              padding: EdgeInsets.fromLTRB(22.sp, 28.sp, 22.sp, 22.sp),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.35),
                    blurRadius: 48,
                    offset: const Offset(0, 20),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildBadge(t, _pulseController.value),
                  SizedBox(height: 18.h),
                  utils.tvCustom("Order Delivered!", textColor, 19),
                  SizedBox(height: 6.h),
                  utils.tvCustom(
                    "Great job — the package was handed over successfully.",
                    subtextColor,
                    13.5,
                    maxLines: 2,
                  ),
                  SizedBox(height: 20.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 16.sp, vertical: 14.sp),
                    decoration: BoxDecoration(
                      color: infoBg,
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    child: Column(
                      children: [
                        _infoRow("AWB Number", widget.order.awbNo ?? "-", textColor,
                            subtextColor),
                        Divider(height: 20.h, thickness: 1, color: divider),
                        _infoRow("Consignee", widget.order.consigneeName ?? "-", textColor,
                            subtextColor),
                        if (widget.isCod) ...[
                          Divider(height: 20.h, thickness: 1, color: divider),
                          _infoRow(
                            "Cash Collected",
                            "QAR ${widget.cashCollected}",
                            AppColors.greenLight,
                            subtextColor,
                            valueBold: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Get.back();
                        widget.onContinue();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryThemeColor,
                        padding: EdgeInsets.symmetric(vertical: 14.sp),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: utils.tvCustom("Continue", Colors.white, 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _infoRow(String label, String value, Color valueColor, Color labelColor,
      {bool valueBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        utils.tvCustom(label, labelColor, 12.5, textAlignment: TextAlign.left),
        Flexible(
          child: utils.tvCustom(
            value,
            valueColor,
            valueBold ? 14 : 13.5,
            textAlignment: TextAlign.right,
            maxLines: 1,
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(double t, double pulseT) {
    final popT = Curves.elasticOut.transform(((t - 0.08) / 0.5).clamp(0.0, 1.0));
    final checkT = ((t - 0.42) / 0.35).clamp(0.0, 1.0);
    final isDark = Get.isDarkMode;
    // Second ring half a cycle behind the first, so they pulse staggered
    // instead of in lockstep, for as long as the dialog stays open.
    final ring2T = (pulseT + 0.5) % 1.0;

    return SizedBox(
      width: 88.sp,
      height: 88.sp,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _ring(pulseT, maxScale: 1.9, maxOpacity: 0.55, isDark: isDark),
          _ring(ring2T, maxScale: 2.6, maxOpacity: 0.4, isDark: isDark),
          Transform.scale(
            scale: popT,
            child: Container(
              width: 72.sp,
              height: 72.sp,
              decoration:
                  const BoxDecoration(color: AppColors.greenLight, shape: BoxShape.circle),
              child: Center(
                child: CustomPaint(
                  size: Size(34.sp, 34.sp),
                  painter: _CheckmarkPainter(checkT, Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ring(double t, {required double maxScale, required double maxOpacity, required bool isDark}) {
    final scale = 0.4 + (maxScale - 0.4) * t;
    final opacity = (maxOpacity * (1 - t)).clamp(0.0, 1.0);
    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: 88.sp,
          height: 88.sp,
          decoration: BoxDecoration(
            color: AppColors.greenLight.withOpacity(isDark ? 0.35 : 0.18),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _buildConfettiLayer(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final originTop = size.height * 0.38;
    return AnimatedBuilder(
      animation: _confettiController,
      builder: (context, child) {
        final overall = _confettiController.value;
        return Stack(
          children: _confetti.map((piece) {
            if (overall < piece.delay) return const SizedBox.shrink();
            final localT = ((overall - piece.delay) / piece.duration).clamp(0.0, 1.0);
            final fallT = Curves.easeIn.transform(localT);
            final opacity = localT < 0.75 ? 1.0 : (1 - (localT - 0.75) / 0.25).clamp(0.0, 1.0);
            return Positioned(
              left: size.width * piece.leftFraction,
              top: originTop,
              child: Opacity(
                opacity: opacity,
                child: Transform.translate(
                  offset: Offset(piece.dx.w * fallT, piece.dy.h * fallT),
                  child: Transform.rotate(
                    angle: piece.rotation * fallT,
                    child: Container(
                      width: piece.width.w,
                      height: piece.height.w,
                      decoration: BoxDecoration(
                        color: piece.color,
                        borderRadius:
                            BorderRadius.circular(piece.isCircle ? 100 : 2.r),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _CheckmarkPainter extends CustomPainter {
  final double progress;
  final Color color;

  _CheckmarkPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.22, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.80, size.height * 0.30);
    final metric = path.computeMetrics().first;
    final extracted = metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0));
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(extracted, paint);
  }

  @override
  bool shouldRepaint(covariant _CheckmarkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// Shown after a finished order's result dialog, once the next order is
// loaded, so the rider knows the screen has moved on to a different order.
// ordersAfterThis: how many assigned orders are left behind this one.
void showNextOrderDialog({
  required OrdersData order,
  required int ordersAfterThis,
  required bool isPickup,
  required String distance,
  required String eta,
  required bool isCod,
  required String amountToCollect,
  VoidCallback? onChooseAnother,
}) {
  Get.dialog(
    _NextOrderDialog(
      order: order,
      ordersAfterThis: ordersAfterThis,
      isPickup: isPickup,
      distance: distance,
      eta: eta,
      isCod: isCod,
      amountToCollect: amountToCollect,
      onChooseAnother: onChooseAnother,
    ),
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.55),
  );
}

class _NextOrderDialog extends StatelessWidget {
  final OrdersData order;
  final int ordersAfterThis;
  final bool isPickup;
  final String distance;
  final String eta;
  final bool isCod;
  final String amountToCollect;
  final VoidCallback? onChooseAnother;

  const _NextOrderDialog({
    required this.order,
    required this.ordersAfterThis,
    required this.isPickup,
    required this.distance,
    required this.eta,
    required this.isCod,
    required this.amountToCollect,
    this.onChooseAnother,
  });

  Color get _muted =>
      Get.isDarkMode ? AppColors.greyColor2 : AppColors.greyColor5;

  @override
  Widget build(BuildContext context) {
    final isTablet = !context.isPhone;
    final hasTravel = distance.isNotEmpty && distance != "-";
    final hasEta = eta.isNotEmpty && eta != "-";
    return PopScope(
      canPop: false,
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Center(
            child: Container(
              width: isTablet ? 330.w : 335.w,
              margin: EdgeInsets.symmetric(vertical: 16.h),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Get.isDarkMode ? AppColors.greyColor10 : AppColors.white,
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _titleBand(),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _firstAction(),
                          SizedBox(height: 12.h),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (hasTravel) ...[
                                  Expanded(
                                    child: _figure(
                                      isPickup ? "To pickup" : "To customer",
                                      distance,
                                      hasEta ? eta : null,
                                      Get.isDarkMode
                                          ? AppColors.blueLight
                                          : AppColors.blue,
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                ],
                                Expanded(
                                  child: isCod
                                      ? _figure(
                                          "Collect",
                                          "QAR $amountToCollect",
                                          "COD order",
                                          AppColors.amber,
                                        )
                                      : _figure(
                                          "Payment",
                                          "Paid",
                                          "Nothing to collect",
                                          AppColors.greenLight,
                                        ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 10.h),
                          _route(),
                          if ((order.itemName ?? "").isNotEmpty) ...[
                            SizedBox(height: 12.h),
                            _itemRow(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  _buttons(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _titleBand() {
    final timeLeft = (order.sla_time_left ?? "").trim();
    return Container(
      color: AppColors.primaryThemeColor,
      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 14.h),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                utils.tvCustom(
                  "Your next order",
                  AppColors.white,
                  12.5,
                  textAlignment: TextAlign.left,
                ),
                SizedBox(height: 2.h),
                utils.tvCustom(
                  "#${order.awbNo ?? order.orderRefNumber ?? '-'}",
                  AppColors.white,
                  19,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
              ],
            ),
          ),
          if (timeLeft.isNotEmpty) ...[
            SizedBox(width: 10.w),
            Icon(Icons.access_time, color: AppColors.white, size: 15.r),
            SizedBox(width: 4.w),
            utils.tvCustom(timeLeft, AppColors.white, 12.5, maxLines: 1),
          ],
        ],
      ),
    );
  }

  // What the rider does first, plus the PRIORITY tag.
  Widget _firstAction() {
    return Row(
      children: [
        Expanded(
          child: utils.tvCustom(
            isPickup ? "Go to pickup" : "Deliver to customer",
            AppColors.black,
            16,
            textAlignment: TextAlign.left,
            maxLines: 1,
          ),
        ),
        if (order.isPriorityOrder)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
            decoration: BoxDecoration(
              color: AppColors.secondryThemeColor,
              borderRadius: BorderRadius.circular(6.r),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bolt,
                  color: Get.isDarkMode ? AppColors.white : AppColors.black,
                  size: 12.r,
                ),
                SizedBox(width: 2.w),
                utils.tvCustom("PRIORITY", AppColors.black, 10),
              ],
            ),
          )
        else if (ordersAfterThis > 0)
          utils.tvCustom("$ordersAfterThis more after this", _muted, 11.5),
      ],
    );
  }

  Widget _figure(String label, String value, String? note, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withOpacity(Get.isDarkMode ? 0.28 : 0.1),
        borderRadius: BorderRadius.circular(14.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          utils.tvCustom(
            label,
            color,
            11,
            textAlignment: TextAlign.left,
            maxLines: 1,
          ),
          SizedBox(height: 2.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: utils.tvCustom(value, AppColors.black, 19, maxLines: 1),
          ),
          if (note != null)
            utils.tvCustom(
              note,
              _muted,
              11,
              textAlignment: TextAlign.left,
              maxLines: 1,
            ),
        ],
      ),
    );
  }

  // The stop to go to now is solid; the other one is dimmed.
  Widget _route() {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: Get.isDarkMode
            ? AppColors.backgroundColorMain
            : AppColors.greyColor1,
        borderRadius: BorderRadius.circular(14.r),
      ),
      child: Column(
        children: [
          _stop(
            Icons.storefront,
            Get.isDarkMode ? AppColors.green : AppColors.greenLight,
            isPickup ? "Pickup" : "Picked up from",
            order.merchantName,
            order.pickupLocationName ?? order.pickupAddress,
            active: isPickup,
          ),
          SizedBox(height: 12.h),
          _stop(
            Icons.location_on,
            AppColors.primaryThemeColor,
            "Drop-off",
            order.consigneeName,
            order.consigneeAddress,
            active: !isPickup,
          ),
        ],
      ),
    );
  }

  Widget _stop(
    IconData icon,
    Color color,
    String label,
    String? name,
    String? address, {
    required bool active,
  }) {
    final hasName = (name ?? "").trim().isNotEmpty;
    final hasAddress = (address ?? "").trim().isNotEmpty;
    return Opacity(
      opacity: active ? 1 : 0.6,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20.r, color: color),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                utils.tvCustom(
                  label,
                  _muted,
                  11,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
                utils.tvCustom(
                  hasName ? name : (hasAddress ? address : "Not provided"),
                  AppColors.black,
                  14,
                  textAlignment: TextAlign.left,
                  maxLines: 1,
                ),
                if (hasName && hasAddress)
                  utils.tvCustom(
                    address,
                    _muted,
                    11.5,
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

  Widget _itemRow() {
    final quantity = order.quantity ?? 1;
    return Row(
      children: [
        SizedBox(width: 14.w),
        Icon(Icons.inventory_2_outlined, size: 18.r, color: _muted),
        SizedBox(width: 13.w),
        Expanded(
          child: utils.tvCustom(
            "${order.itemName} · $quantity ${quantity == 1 ? 'item' : 'items'}",
            _muted,
            12.5,
            textAlignment: TextAlign.left,
            maxLines: 1,
          ),
        ),
      ],
    );
  }

  Widget _buttons() {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 14.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton(
            onPressed: () => Get.back(),
            style: ElevatedButton.styleFrom(
              minimumSize: Size.fromHeight(50.h),
              elevation: 0,
              backgroundColor: AppColors.primaryThemeColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14.r),
              ),
            ),
            child: utils.tvCustom("Proceed to this order", AppColors.white, 15),
          ),
          if (onChooseAnother != null)
            TextButton(
              onPressed: () {
                Get.back();
                onChooseAnother!();
              },
              style: TextButton.styleFrom(minimumSize: Size.fromHeight(44.h)),
              child: utils.tvCustom("Choose another order", _muted, 13),
            ),
        ],
      ),
    );
  }
}
