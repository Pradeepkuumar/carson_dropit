import 'package:carson_zyppy/core/theme/app_colors.dart';
import 'package:carson_zyppy/global/global.dart';
import 'package:carson_zyppy/pages/dashboard/controller/rider_dashboard_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../../../../app_pages/app_pages.dart';

class RiderDashboardBottomNav extends StatelessWidget {
  final RiderDashboardController controller;
  final RxInt selectedNavIndex;

  const RiderDashboardBottomNav({
    super.key,
    required this.controller,
    required this.selectedNavIndex,
  });

  @override
  Widget build(BuildContext context) {
    final isTablet = !context.isPhone;
    return Obx(() {
      final selected = selectedNavIndex.value;
      final isDark = controller.isDarkMode.value;
      return SafeArea(
        child: Container(
          padding: EdgeInsets.fromLTRB(6, isTablet ? 16.h : 10.h, 6,
              isTablet ? 16.h : 14.h),
          decoration: BoxDecoration(
            color: isDark ? AppColors.greyColor10 : Colors.white,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(isTablet ? 26.r : 20.r),
            ),
            border: isDark
                ? Border(top: BorderSide(color: Colors.white.withOpacity(0.08)))
                : null,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.5 : 0.14),
                blurRadius: isDark ? 16 : 24,
                offset: Offset(0, isDark ? -4 : -8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  controller: controller,
                  icon: Icons.home_outlined,
                  label: "Home",
                  selected: selected == 0,
                  onTap: () {
                    selectedNavIndex.value = 0;
                    controller.getDashBoardData();
                    controller.getNextDelivery();
                    controller.fetchAvailableOrders();
                    controller.fetchWalletAmount();
                  },
                ),
              ),
              Expanded(
                child: _NavItem(
                  controller: controller,
                  icon: Icons.inventory_2_outlined,
                  label: "Order",
                  selected: selected == 1,
                  onTap: () {
                    selectedNavIndex.value = 1;
                    Get.toNamed(Routes.orderListScreen)?.then((_) {
                      selectedNavIndex.value = 0;
                    });
                  },
                ),
              ),
              Expanded(
                child: _NavItem(
                  controller: controller,
                  icon: Icons.two_wheeler,
                  label: "Active Order",
                  selected: selected == 2,
                  showBadge: controller.isAnyActiveOrder.value,
                  onTap: () {
                    selectedNavIndex.value = 2;
                    Get.toNamed(Routes.activeDeliveryScreen)?.then((_) {
                      selectedNavIndex.value = 0;
                      controller.getNextDelivery();
                      controller.fetchAvailableOrders();
                    });
                  },
                ),
              ),
              Expanded(
                child: _NavItem(
                  controller: controller,
                  icon: Icons.person_outline,
                  label: "Account",
                  selected: selected == 3,
                  onTap: () {
                    selectedNavIndex.value = 3;
                    controller.getUserData();
                    controller.fetchWalletAmount();
                    Get.toNamed(Routes.accountScreen)?.then((_) {
                      selectedNavIndex.value = 0;
                    });
                  },
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _NavItem extends StatelessWidget {
  final RiderDashboardController controller;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showBadge;

  const _NavItem({
    required this.controller,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final isTablet = !context.isPhone;
    final isDark = controller.isDarkMode.value;
    final inactiveColor = isDark ? AppColors.greyColor3 : AppColors.greyColor4;
    final color = selected ? AppColors.primaryThemeColor : inactiveColor;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isTablet ? 56.w : 44.w,
              height: isTablet ? 34.h : 28.h,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primaryThemeColor.withOpacity(isDark ? 0.16 : 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: (isTablet ? 26 : 21).sp, color: color),
                  if (showBadge)
                    Positioned(
                      top: -2,
                      right: -4,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.greenLight,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? AppColors.greyColor10 : Colors.white,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            utils.tvCustom(label, color, isTablet ? 12.5 : 10.5, maxLines: 1),
          ],
        ),
      ),
    );
  }
}
