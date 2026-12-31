import 'package:cached_network_image/cached_network_image.dart';
import 'package:carson_zyppy/core/theme/app_colors.dart';
import 'package:carson_zyppy/global/global.dart';
import 'package:carson_zyppy/pages/dashboard/controller/rider_dashboard_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../../../../app_pages/app_pages.dart';

class RiderDashboardHeader extends StatelessWidget {
  final RiderDashboardController controller;

  const RiderDashboardHeader({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => _buildHeader(context);

  Widget _buildAvatar({
    required double radius,
    required Color backgroundColor,
    required Widget fallback,
  }) {
    return Obx(() {
      if (controller.avatar.value != null) {
        return CircleAvatar(
          radius: radius,
          backgroundColor: backgroundColor,
          backgroundImage: FileImage(controller.avatar.value!),
        );
      }
      final avatarUrl = controller.userData.avatar;
      if (avatarUrl == null || avatarUrl.isEmpty) {
        return CircleAvatar(
          radius: radius,
          backgroundColor: backgroundColor,
          child: fallback,
        );
      }
      final size = radius * 2;
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: avatarUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          memCacheWidth: (size * 2).round(),
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (context, url) => Container(
            width: size,
            height: size,
            color: backgroundColor,
            alignment: Alignment.center,
            child: SizedBox(
              width: radius * 0.7,
              height: radius * 0.7,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryThemeColor,
              ),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            width: size,
            height: size,
            color: backgroundColor,
            alignment: Alignment.center,
            child: fallback,
          ),
        ),
      );
    });
  }

  // ---------------------------------------------------------------------
  /// Header: brand, on-duty toggle, profile avatar, greeting, wallet chip
  // ---------------------------------------------------------------------
  Widget _buildHeader(BuildContext context) {
    final isTablet = !context.isPhone;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, 5, 16, isTablet ? 64.h : 46.h),
      color: AppColors.backgroundColorMain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: () {
                  utils.simpleDialog(
                    "Attention!",
                    "Do you want to Sign-Off this session ?",
                        () async {
                      debugPrint('[FCM_DEBUG][UI] Rider tapped Duty OFF (Sign-Off)');
                      final isSignedOff = await controller.markAttendance(
                        false,
                      );
                      debugPrint('[FCM_DEBUG][UI] Duty OFF result: $isSignedOff');
                      if (isSignedOff) {
                        controller.isAttendanceMarked.value = false;
                      }
                    },
                        () {},
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.greenLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            margin: const EdgeInsets.all(2),
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      utils.tvCustom(
                        "On duty",
                        Colors.white,
                        11,
                        textAlignment: TextAlign.left,
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(isTablet ? 22 : 18),
                    onTap: () {
                      controller.getUserData();
                      controller.fetchWalletAmount();
                      Get.toNamed(Routes.accountScreen);
                    },
                    child: _buildAvatar(
                      radius: isTablet ? 22 : 18,
                      // tvCustom forces white text in dark mode, so the circle
                      // turns orange there to keep the initial visible.
                      backgroundColor: Get.isDarkMode
                          ? AppColors.primaryThemeColor
                          : AppColors.white,
                      fallback: utils.tvCustom(
                        controller.riderName.value.isNotEmpty
                            ? controller.riderName.value[0].toUpperCase()
                            : "R",
                        AppColors.primaryThemeColor,
                        14,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: isTablet ? 22.h : 16.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    utils.tvCustom(
                      "Good to see you",
                      Colors.white70,
                      12,
                      textAlignment: TextAlign.left,
                    ),
                    const SizedBox(height: 2),
                    Obx(() => utils.tvCustom(
                        controller.riderName.value.toUpperCase(),
                        Colors.white,
                        14,
                        textAlignment: TextAlign.left,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isTablet ? 16.w : 12.w,
                  vertical: isTablet ? 11.h : 8.h,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Colors.white,
                      size: (isTablet ? 18 : 15).sp,
                    ),
                    const SizedBox(width: 6),
                    Obx(
                          () => utils.tvCustom(
                        "QAR ${controller.walletAmount.value}",
                        Colors.white,
                        14,
                        textAlignment: TextAlign.left,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  /// Stats card: Today's Orders grid + compact All Orders summary
  // ---------------------------------------------------------------------
}
