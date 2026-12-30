import 'package:carson_zyppy/core/theme/app_colors.dart';
import 'package:carson_zyppy/global/global.dart';
import 'package:carson_zyppy/pages/dashboard/controller/rider_dashboard_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

class RiderDashboardStatsCard extends StatelessWidget {
  final RiderDashboardController controller;

  const RiderDashboardStatsCard({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => _buildStatsCard(context);

  Widget _buildStatsCard(BuildContext context) {
    final isTablet = !context.isPhone;
    return Obx(() {
      final b2c = controller.dashBoardData.value;
      final c2c = controller.c2cDashBoardData.value;
      final wa = controller.whatsAppDashBoardData.value;

      int todayAssigned =
          (b2c.todayOrdersCount?.aSSIGNED ?? 0) +
              (c2c.todayOrdersCount?.aSSIGNED ?? 0) +
              (wa.todayOrdersCount?.aSSIGNED ?? 0);
      int todayPicked =
          (b2c.todayOrdersCount?.pICKED ?? 0) +
              (c2c.todayOrdersCount?.pICKED ?? 0) +
              (wa.todayOrdersCount?.pICKED ?? 0);
      int todayOfd =
          (b2c.todayOrdersCount?.oFD ?? 0) +
              (c2c.todayOrdersCount?.oFD ?? 0) +
              (wa.todayOrdersCount?.oFD ?? 0);
      int todayDelivered =
          (b2c.todayOrdersCount?.dELIVERED ?? 0) +
              (c2c.todayOrdersCount?.dELIVERED ?? 0) +
              (wa.todayOrdersCount?.dELIVERED ?? 0);

      final isDark = controller.isDarkMode.value;
      final isLoading = controller.isDashboardStatsLoading.value;
      final error = controller.dashboardStatsError.value;
      final cardBg = isDark ? AppColors.backgroundColorLight : Colors.white;

      return Container(
        padding: EdgeInsets.all(isTablet ? 22.w : 10.w),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(isTablet ? 20.r : 16.r),
          border: isDark ? Border.all(color: Colors.white.withOpacity(0.06)) : null,
          boxShadow: isDark ? [] : [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                utils.tvCustom(
                  "Today's Orders",
                  AppColors.black,
                  15,
                  textAlignment: TextAlign.left,
                ),
                if (!isLoading &&
                    (error == null || b2c.todayOrdersCount != null))
                  utils.tvCustom(
                    "${todayAssigned + todayPicked + todayOfd + todayDelivered} total",
                    AppColors.greyColor4,
                    11,
                    textAlignment: TextAlign.left,
                  ),
              ],
            ),
            SizedBox(height: isTablet ? 16.h : 14.h),
            if (isLoading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: isTablet ? 22.h : 16.h),
                child: Center(
                  child: SizedBox(
                    width: 24.w,
                    height: 24.w,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.primaryThemeColor,
                    ),
                  ),
                ),
              )
            else if (error != null && b2c.todayOrdersCount == null)
              Padding(
                padding: EdgeInsets.symmetric(vertical: isTablet ? 12.h : 8.h),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: isDark ? AppColors.white : AppColors.red,
                      size: 18.sp,
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: utils.tvCustom(
                        error,
                        AppColors.greyColor4,
                        11.5,
                        textAlignment: TextAlign.left,
                        maxLines: 2,
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          controller.getDashBoardData(showLoader: true),
                      child: utils.tvCustom(
                        "Retry",
                        AppColors.primaryThemeColor,
                        12,
                      ),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _statTile(
                      context,
                      Icons.assignment_outlined,
                      AppColors.primaryThemeColor,
                      todayAssigned,
                      "Assigned",
                    ),
                  ),
                  SizedBox(width: isTablet ? 14.w : 8.w),
                  Expanded(
                    child: _statTile(
                      context,
                      Icons.shopping_bag_outlined,
                      isDark ? AppColors.blueLight : AppColors.blue,
                      todayPicked,
                      "Picked",
                    ),
                  ),
                  SizedBox(width: isTablet ? 14.w : 8.w),
                  Expanded(
                    child: _statTile(
                      context,
                      Icons.local_shipping_outlined,
                      isDark ? AppColors.secondryThemeColor : AppColors.amber,
                      todayOfd,
                      "OFD",
                    ),
                  ),
                  SizedBox(width: isTablet ? 14.w : 8.w),
                  Expanded(
                    child: _statTile(
                      context,
                      Icons.check_circle_outline,
                      isDark ? AppColors.green : AppColors.greenLight,
                      todayDelivered,
                      "Delivered",
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    });
  }

  Widget _statTile(
      BuildContext context,
      IconData icon,
      Color color,
      int value,
      String label,
      ) {
    final isTablet = !context.isPhone;
    final isDark = controller.isDarkMode.value;
    return Container(
      padding: EdgeInsets.symmetric(vertical: isTablet ? 18.h : 10.h),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(isTablet ? 16.r : 12.r),
        border: isDark ? Border.all(color: color.withOpacity(0.28)) : null,
      ),
      child: Column(
        children: [
          Icon(icon, size: (isTablet ? 24 : 18).sp, color: color),
          SizedBox(height: isTablet ? 10.h : 2.h),
          utils.tvCustom(value.toString(), AppColors.black, 14),
          const SizedBox(height: 2),
          utils.tvCustom(label, AppColors.greyColor5, 9.5),
        ],
      ),
    );
  }



  // ---------------------------------------------------------------------
}
