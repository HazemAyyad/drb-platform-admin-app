import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../../../../core/services/theme_service.dart';
import '../../../../../core/utils/app_colors.dart';
import '../../../../../routes/app_routes.dart';
import '../../../../admin/employee_section/data/models/employee_attendance_history_model.dart';
import '../../../../admin/employee_section/presentation/controllers/attendance_history_controller.dart';
import '../controllers/employee_dashbord_controller.dart';
import '../../data/models/dashbord_employee_details_model.dart';

class EmployeeHomeStatisticsCard extends GetView<EmployeeDashbordController> {
  const EmployeeHomeStatisticsCard({super.key});

  static String? _formatClock(DateTime? value) {
    if (value == null) return null;
    return DateFormat('h:mm a', Get.locale?.toString()).format(value.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ThemeService.isDark.value
            ? AppColors.customGreyColor
            : AppColors.whiteColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: AppColors.operationalPurple.withValues(alpha: .20),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.operationalPurple.withValues(alpha: .05),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(14.w, 13.h, 14.w, 8.h),
          child: Row(children: [
            Icon(Icons.schedule_rounded,
                color: AppColors.operationalPurple, size: 22.sp),
            SizedBox(width: 7.w),
            Text(
              'employeeTodayShift'.tr,
              style: TextStyle(
                fontSize: 17.sp,
                fontWeight: FontWeight.w900,
                color: ThemeService.isDark.value
                    ? Colors.white
                    : AppColors.operationalNavy,
              ),
            ),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 10.h),
          child: Obx(
            () => _CompactAttendanceStrip(
              day: controller.todayAttendance.value,
              inside: controller.isAttendanceInside,
              loading: controller.todayAttendanceLoading.value,
              startTime: controller.startTime,
              formatClock: _formatClock,
            ),
          ),
        ),
        Divider(height: 18.h, color: AppColors.operationalCardBorder),
        const _MonthlyPayrollSection(),
        Divider(height: 18.h, color: AppColors.operationalCardBorder),
        Obx(() {
          final summary = controller.employeeData.value?.todayTasksSummary;
          final total = summary?.total ?? 0;
          final completed = summary?.completed ?? 0;
          final progress = summary?.progressPercent ?? 0;
          return InkWell(
            onTap: controller.openTasksTab,
            child: Padding(
              padding: EdgeInsets.fromLTRB(13.w, 7.h, 13.w, 4.h),
              child: Row(children: [
                Icon(Icons.task_alt_rounded,
                    color: AppColors.operationalPurple, size: 20.sp),
                SizedBox(width: 7.w),
                Text(
                  'todayTasksProgress'.tr,
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10.r),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : progress / 100,
                      minHeight: 7.h,
                      color: AppColors.operationalPurple,
                      backgroundColor:
                          AppColors.operationalPurple.withValues(alpha: .10),
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                Text(
                  '$completed/$total',
                  style: TextStyle(
                    color: AppColors.operationalPurple,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ]),
            ),
          );
        }),
      ]),
    );
  }
}

class _MonthlyPayrollSection extends GetView<EmployeeDashbordController> {
  const _MonthlyPayrollSection();

  void _showBreakdown(BuildContext context, EmployeeMonthlyPayroll payroll) {
    final breakdown = payroll.breakdown;
    if (breakdown == null) return;
    final money = NumberFormat('#,##0.00', Get.locale?.toString());
    final rows = [
      ('payrollRegularWages'.tr, money.format(breakdown.normalSalary)),
      if (breakdown.normalHours case final hours?)
        ('payrollRegularHours'.tr, hours),
      ('payrollOvertimeWages'.tr, money.format(breakdown.overtimeSalary)),
      if (breakdown.overtimeHours case final hours?)
        ('payrollCalculatedOvertimeHours'.tr, hours),
      if (breakdown.approvedMinutes case final minutes?)
        (
          'payrollApprovedOvertime'.tr,
          AttendanceHistoryController.formatMinutes(minutes)
        ),
      if (breakdown.excludedMinutes case final minutes?)
        (
          'payrollExcludedOvertime'.tr,
          AttendanceHistoryController.formatMinutes(minutes)
        ),
      ('payrollBonuses'.tr, money.format(breakdown.bonuses)),
      (
        (payroll.issued ? 'employeeGrossPay' : 'employeeEstimatedPay').tr,
        money.format(payroll.grossEntitlement)
      ),
      ('employeePayrollAdvances'.tr, money.format(payroll.advances)),
      ('employeePayrollPaid'.tr, money.format(payroll.paid)),
      ('employeePayrollRemaining'.tr, money.format(payroll.remaining)),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Text('${'payrollBreakdown'.tr} · ${payroll.month}',
                  style: Theme.of(context).textTheme.titleLarge),
              for (final (label, amount) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Expanded(child: Text(label)),
                    Text(amount),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final money = NumberFormat('#,##0.00', Get.locale?.toString());
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Obx(() {
        final payroll = controller.employeeData.value?.monthlyPayroll;
        final rows = payroll == null
            ? <(String, String)>[]
            : [
                (
                  'employeeMonthWorked'.tr,
                  AttendanceHistoryController.formatMinutes(
                      payroll.workedMinutes)
                ),
                (
                  (payroll.issued ? 'employeeGrossPay' : 'employeeEstimatedPay')
                      .tr,
                  money.format(payroll.grossEntitlement)
                ),
                ('employeePayrollAdvances'.tr, money.format(payroll.advances)),
                ('employeePayrollPaid'.tr, money.format(payroll.paid)),
                (
                  'employeePayrollRemaining'.tr,
                  money.format(payroll.remaining)
                ),
              ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.payments_outlined,
                  color: AppColors.operationalPurple, size: 20.sp),
              SizedBox(width: 7.w),
              Expanded(
                child: Text('employeeMonthlyPayroll'.tr,
                    style: theme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ),
              if (payroll != null)
                Text(payroll.month, textDirection: TextDirection.ltr),
            ]),
            SizedBox(height: 6.h),
            if (payroll == null)
              Text('employeePayrollUnavailable'.tr, style: theme.bodySmall)
            else
              for (final (label, value) in rows)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3.h),
                  child: Row(children: [
                    Expanded(child: Text(label, style: theme.bodySmall)),
                    Text(value, style: theme.bodyMedium),
                  ]),
                ),
            if (payroll?.breakdown != null)
              TextButton(
                onPressed: () => _showBreakdown(context, payroll!),
                child: Text('payrollBreakdown'.tr),
              ),
          ],
        );
      }),
    );
  }
}

class _CompactAttendanceStrip extends StatelessWidget {
  const _CompactAttendanceStrip({
    required this.day,
    required this.inside,
    required this.loading,
    required this.startTime,
    required this.formatClock,
  });

  final EmployeeAttendanceDay? day;
  final bool inside;
  final bool loading;
  final DateTime? startTime;
  final String? Function(DateTime?) formatClock;

  void _openQrCheckout() => Get.toNamed(AppRoutes.FULLSCREENQRSCANNER);

  BoxDecoration _cardDecoration({Color? accent}) {
    final isDark = ThemeService.isDark.value;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(10.r),
      color: isDark ? AppColors.customGreyColor : AppColors.whiteColor2,
      border: Border.all(
        color: accent ??
            (isDark
                ? AppColors.customGreyColor7
                : AppColors.customGreyColor4.withValues(alpha: 0.35)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Container(
        height: 52.h,
        padding: EdgeInsets.symmetric(horizontal: 10.w),
        decoration: _cardDecoration(),
        alignment: Alignment.center,
        child: SizedBox(
          width: 18.r,
          height: 18.r,
          child: const CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final theme = Theme.of(context).textTheme;
    final checkIn = day?.firstCheckIn ?? day?.firstCheckInServer ?? startTime;
    final checkInLabel = formatClock(checkIn);

    if (inside) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
        decoration: _cardDecoration(accent: Colors.green.shade200),
        child: Row(
          children: [
            Container(
              width: 8.r,
              height: 8.r,
              decoration: BoxDecoration(
                color: Colors.green.shade600,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    day == null
                        ? '—'
                        : AttendanceHistoryController.formatMinutes(
                            day!.actualWorkedMinutes),
                    style: theme.titleMedium?.copyWith(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Colors.green.shade800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    [
                      if (checkInLabel != null)
                        '${'firstCheckInLabel'.tr} $checkInLabel',
                      'stillInside'.tr,
                      if (day != null && day!.expectedWorkMinutes > 0)
                        '${'employeeShiftRequired'.tr} ${AttendanceHistoryController.formatMinutes(day!.expectedWorkMinutes)}',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodySmall?.copyWith(
                      fontSize: 10.sp,
                      color: AppColors.customGreyColor5,
                    ),
                  ),
                ],
              ),
            ),
            Tooltip(
              message: 'leaveWork'.tr,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _openQrCheckout,
                  borderRadius: BorderRadius.circular(8.r),
                  child: Container(
                    width: 34.r,
                    height: 34.r,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Icon(
                      Icons.logout_rounded,
                      size: 18.sp,
                      color: Colors.red.shade700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (day != null &&
        (checkIn != null ||
            day!.lastCheckOut != null ||
            day!.actualWorkedMinutes > 0)) {
      final checkOut = day!.lastCheckOut ?? day!.lastCheckOutServer;
      final checkOutLabel = formatClock(checkOut);
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
        decoration: _cardDecoration(
            accent: AppColors.secondaryColor.withValues(alpha: 0.25)),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 18.sp,
              color: AppColors.secondaryColor,
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    day!.attendanceStatusLabel ?? 'todayAttendanceTitle'.tr,
                    style: theme.labelMedium?.copyWith(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryColor,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    [
                      if (checkInLabel != null) checkInLabel,
                      if (checkOutLabel != null) '→ $checkOutLabel',
                      AttendanceHistoryController.formatMinutes(
                          day!.actualWorkedMinutes),
                      if (day!.expectedWorkMinutes > 0)
                        '${'employeeShiftRequired'.tr} ${AttendanceHistoryController.formatMinutes(day!.expectedWorkMinutes)}',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodySmall?.copyWith(
                      fontSize: 10.sp,
                      color: AppColors.customGreyColor5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openQrCheckout,
        borderRadius: BorderRadius.circular(10.r),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          decoration: _cardDecoration(accent: Colors.green.shade200),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_scanner_rounded,
                  size: 18.sp, color: Colors.green.shade700),
              SizedBox(width: 6.w),
              Text(
                day?.isWeeklyOff == true
                    ? '${day!.attendanceStatusLabel ?? ''} · ${'startWork'.tr}'
                    : 'startWork'.tr,
                style: theme.labelLarge?.copyWith(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.green.shade800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
