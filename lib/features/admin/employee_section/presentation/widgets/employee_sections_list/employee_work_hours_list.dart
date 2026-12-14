import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:doctorbike/core/services/shared_image_cache.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../../../../core/helpers/full_screen_image_viewer.dart';
import '../../../../../../core/helpers/whatsapp_number_picker.dart';
import '../../../../../../core/services/impersonation_service.dart';
import '../../../../../../core/services/initial_bindings.dart';
import '../../../../../../core/services/theme_service.dart';
import '../../../../../../core/utils/app_colors.dart';
import '../../../../../../routes/app_routes.dart';
import '../../../domain/entities/employee_entity.dart';
import '../../../domain/entities/working_times_entity.dart';
import '../../controllers/employee_points_controller.dart';
import '../../controllers/employee_section_controller.dart';
import '../employee_advances_bottom_sheet.dart';
import '../employee_card_swipe.dart';
import '../employee_financial_details.dart';
import '../employee_points_tab.dart';

enum _ShiftStatus {
  beforeShift,
  workingOnTime,
  absentDuringShift,
  leftEarly,
  overtime,
  leftWork,
  neverCame,
}

class EmployeeWorkHoursList extends StatefulWidget {
  const EmployeeWorkHoursList({
    Key? key,
    required this.employee,
    this.workingTimes,
  }) : super(key: key);

  final EmployeeEntity employee;
  final WorkingTimesEntity? workingTimes;

  @override
  State<EmployeeWorkHoursList> createState() => _EmployeeWorkHoursListState();
}

class _EmployeeWorkHoursListState extends State<EmployeeWorkHoursList> {
  final EmployeeSectionController controller =
      Get.find<EmployeeSectionController>();
  Timer? _timer;
  Duration _timerDuration = Duration.zero;
  _ShiftStatus _status = _ShiftStatus.beforeShift;

  WorkingTimesEntity? get _work => widget.workingTimes;

  @override
  void initState() {
    super.initState();
    _update();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _update();
    });
  }

  @override
  void didUpdateWidget(covariant EmployeeWorkHoursList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workingTimes?.id != widget.workingTimes?.id ||
        oldWidget.workingTimes?.startWorkTime != _work?.startWorkTime ||
        oldWidget.workingTimes?.endWorkTime != _work?.endWorkTime) {
      _update();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  DateTime _parseTimeToday(String timeStr) {
    final now = DateTime.now();
    late DateFormat fmt;
    final upper = timeStr.toUpperCase();
    if (upper.contains('AM') || upper.contains('PM')) {
      fmt = DateFormat('h:mm a', 'en_US');
    } else if (timeStr.split(':').length == 3) {
      fmt = DateFormat('HH:mm:ss');
    } else {
      fmt = DateFormat('HH:mm');
    }
    final parsed = fmt.parse(timeStr);
    return DateTime(
      now.year,
      now.month,
      now.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
    );
  }

  void _update() {
    final work = _work;
    if (work == null) return;
    try {
      final now = DateTime.now();
      final startTime = _parseTimeToday(work.startWorkTime);
      final endTime = _parseTimeToday(work.endWorkTime);
      final isWorking = work.isWorkingNow;

      late _ShiftStatus newStatus;
      late Duration newDuration;

      if (now.isBefore(startTime)) {
        newStatus = _ShiftStatus.beforeShift;
        newDuration = startTime.difference(now);
      } else if (now.isBefore(endTime)) {
        if (isWorking) {
          newStatus = _ShiftStatus.workingOnTime;
        } else if (work.hasAttendedToday) {
          newStatus = _ShiftStatus.leftEarly;
        } else {
          newStatus = _ShiftStatus.absentDuringShift;
        }
        newDuration = endTime.difference(now);
      } else {
        if (isWorking) {
          newStatus = _ShiftStatus.overtime;
          newDuration = now.difference(endTime);
        } else if (work.hasAttendedToday) {
          newStatus = _ShiftStatus.leftWork;
          newDuration = Duration.zero;
        } else {
          newStatus = _ShiftStatus.neverCame;
          newDuration = Duration.zero;
        }
      }

      setState(() {
        _status = newStatus;
        _timerDuration = newDuration;
      });
    } catch (_) {
      setState(() => _timerDuration = Duration.zero);
    }
  }

  void _openDetails() {
    controller.getEmployeeDetails(widget.employee.id.toString());
    Get.toNamed(
      AppRoutes.EMPLOYEEDETAILSSCREEN,
    );
  }

  void _openImageViewer(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withAlpha(128),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) {
        return FullScreenZoomImage(imageUrl: widget.employee.employeeImg);
      },
    );
  }

  Future<void> _confirmImpersonate(BuildContext context) async {
    final isDark = ThemeService.isDark.value;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        backgroundColor:
            isDark ? AppColors.customGreyColor : const Color(0xFFF3F4F6),
        title: Text(
          'impersonateConfirmTitle'.tr,
          style: TextStyle(
            fontSize: 15.sp,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : const Color(0xFF1F2937),
          ),
        ),
        content: Text(
          'impersonateConfirmBody'.trParams({
            'name': widget.employee.employeeName,
          }),
          style: TextStyle(
            fontSize: 13.sp,
            color:
                isDark ? AppColors.customGreyColor5 : const Color(0xFF4B5563),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: AppColors.operationalPurple,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('impersonateConfirmAction'.tr),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.impersonateEmployee(context, widget.employee);
    }
  }

  Future<void> _showActionsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _EmployeeActionsSheet(
        employee: widget.employee,
        onView: () {
          Navigator.of(ctx).pop();
          _openDetails();
        },
        onFinancialDetails: canViewEmployeesFinancial
            ? () {
                Navigator.of(ctx).pop();
                _openFinancialDetails();
              }
            : null,
        onAdvances: canViewEmployeesFinancial || canManageEmployeesOrders
            ? () {
                Navigator.of(ctx).pop();
                _openAdvances(context);
              }
            : null,
        onPoints: canManageEmployeesPoints
            ? () {
                Navigator.of(ctx).pop();
                _openPointsDialog(context);
              }
            : null,
        onWhatsApp: () async {
          Navigator.of(ctx).pop();
          await _openWhatsApp(context);
        },
        onDelete: () async {
          Navigator.of(ctx).pop();
          final confirmed = await _confirmDelete(context);
          if (confirmed) {
            await controller.deleteEmployee(widget.employee.id.toString());
          }
        },
        onSuspend: () async {
          Navigator.of(ctx).pop();
          final confirmed = await _confirmSuspend(context);
          if (confirmed) {
            await controller.suspendEmployee(widget.employee.id.toString());
          }
        },
        onRestore: () async {
          Navigator.of(ctx).pop();
          final confirmed = await _confirmRestore(context);
          if (confirmed) {
            await controller.restoreSuspendedEmployee(
              widget.employee.id.toString(),
            );
          }
        },
        onChangePassword: () {
          Navigator.of(ctx).pop();
          _showChangePasswordDialog(context);
        },
      ),
    );
  }

  void _openFinancialDetails() {
    controller.openFinancialDetails(widget.employee.id.toString());
    Get.dialog(EmployeeFinancialDetails(controller: controller));
  }

  void _openAdvances(BuildContext context) {
    showEmployeeAdvancesBottomSheet(
      context,
      controller: controller,
      employeeId: widget.employee.id,
      employeeName: widget.employee.employeeName,
    );
  }

  Future<void> _openPointsDialog(BuildContext context) async {
    final pointsController = Get.find<EmployeePointsController>();
    if (pointsController.categories.value == null) {
      await pointsController.loadCategories();
    }
    if (!context.mounted) return;
    final saved = await showEmployeePointsMutationDialog(
      context,
      controller: pointsController,
      initialIsAdd: true,
      employeeId: widget.employee.id,
      employeeName: widget.employee.employeeName,
      allowOperationChange: true,
    );
    if (saved == true) controller.getEmployee();
  }

  void _openAttendanceHistory() {
    final employeeId = _work?.id ?? widget.employee.id;
    final employeeName = _work?.employeeName ?? widget.employee.employeeName;
    Get.toNamed(
      AppRoutes.EMPLOYEEATTENDANCEHISTORY,
      arguments: {
        'employeeId': employeeId.toString(),
        'employeeName': employeeName,
      },
    );
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    await controller.getEmployeeDetails(widget.employee.id.toString());
    final details = controller.employeeService.employeeDetails.value;
    if (details == null || details.id != widget.employee.id) return;

    final primaryPhone = details.phone.replaceAll(' ', '');
    final alternatePhone = details.subPhone.replaceAll(' ', '');
    final rawPhone = primaryPhone.isNotEmpty ? primaryPhone : alternatePhone;
    if (!context.mounted) return;
    await showWhatsAppNumberPicker(
      context,
      phone: rawPhone,
      invalidMessage: 'رقم الموظف غير صالح للتواصل عبر واتساب',
    );
  }

  Future<bool> _confirmSuspend(BuildContext context) async {
    return _confirmStatusChange(
      context,
      title: 'suspendEmployeeConfirmTitle'.tr,
      body: 'suspendEmployeeConfirmBody'.trParams({
        'name': widget.employee.employeeName,
      }),
      action: 'suspendEmployeeAction'.tr,
      color: const Color(0xFFF97316),
    );
  }

  Future<bool> _confirmRestore(BuildContext context) async {
    return _confirmStatusChange(
      context,
      title: 'restoreEmployeeConfirmTitle'.tr,
      body: 'restoreEmployeeConfirmBody'.trParams({
        'name': widget.employee.employeeName,
      }),
      action: 'restoreEmployeeAction'.tr,
      color: const Color(0xFF16A34A),
    );
  }

  Future<bool> _confirmStatusChange(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
    required Color color,
  }) async {
    final isDark = ThemeService.isDark.value;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        backgroundColor: isDark ? AppColors.customGreyColor : Colors.white,
        title: Text(
          title,
          style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800),
        ),
        content: Text(body, style: TextStyle(fontSize: 13.sp)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('cancel'.tr),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final isDark = ThemeService.isDark.value;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        backgroundColor: isDark ? AppColors.customGreyColor : Colors.white,
        title: Text(
          'deleteEmployeeConfirmTitle'.tr,
          style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'deleteEmployeeConfirmBody'.trParams({
            'name': widget.employee.employeeName,
          }),
          style: TextStyle(fontSize: 13.sp),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('cancel'.tr),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('delete'.tr),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _showChangePasswordDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final isDark = ThemeService.isDark.value;
    controller.employeePasswordController.clear();
    controller.employeePasswordConfirmationController.clear();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        backgroundColor: isDark ? AppColors.customGreyColor : Colors.white,
        title: Text(
          'changeEmployeePassword'.tr,
          style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: controller.employeePasswordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'newPassword'.tr,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return 'requiredField'.tr;
                  if (text.length < 8) return 'passwordMinLength'.tr;
                  return null;
                },
              ),
              SizedBox(height: 12.h),
              TextFormField(
                controller: controller.employeePasswordConfirmationController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'passwordConfirmation'.tr,
                  prefixIcon: const Icon(Icons.lock_reset_rounded),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return 'requiredField'.tr;
                  if (text != controller.employeePasswordController.text) {
                    return 'passwordMismatch'.tr;
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('cancel'.tr),
          ),
          Obx(() {
            final busy = controller.isChangingEmployeePassword.value;
            return ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.operationalPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
              onPressed: busy
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) {
                        return;
                      }
                      final ok = await controller.changeEmployeePassword(
                        widget.employee.id.toString(),
                      );
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    },
              child: busy
                  ? SizedBox(
                      width: 18.sp,
                      height: 18.sp,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text('save'.tr),
            );
          }),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
  }

  Color get _statusAccentColor {
    switch (_status) {
      case _ShiftStatus.beforeShift:
        return const Color(0xFF607D8B);
      case _ShiftStatus.workingOnTime:
        return const Color(0xFF16A34A);
      case _ShiftStatus.absentDuringShift:
        return const Color(0xFFDC2626);
      case _ShiftStatus.leftEarly:
        return const Color(0xFF0F766E);
      case _ShiftStatus.overtime:
        return const Color(0xFFF59E0B);
      case _ShiftStatus.leftWork:
        return const Color(0xFF737373);
      case _ShiftStatus.neverCame:
        return const Color(0xFFDC2626);
    }
  }

  Color get _boxColor => _statusAccentColor.withValues(
        alpha: ThemeService.isDark.value ? .20 : .09,
      );

  Color get _timerColor => _statusAccentColor;

  bool get _showTimer =>
      _status != _ShiftStatus.leftWork && _status != _ShiftStatus.neverCame;

  String get _statusLabel {
    switch (_status) {
      case _ShiftStatus.beforeShift:
        return 'قبل الدوام';
      case _ShiftStatus.workingOnTime:
        return 'مداوم';
      case _ShiftStatus.absentDuringShift:
        return 'معطل';
      case _ShiftStatus.leftEarly:
        return 'غادر مبكراً';
      case _ShiftStatus.overtime:
        return 'أوفر تايم';
      case _ShiftStatus.leftWork:
        return 'غادر';
      case _ShiftStatus.neverCame:
        return 'لم يبدأ الدوام';
    }
  }

  String get _timerLabel {
    switch (_status) {
      case _ShiftStatus.beforeShift:
        return 'لبداية الدوام';
      case _ShiftStatus.workingOnTime:
        return 'متبقي';
      case _ShiftStatus.absentDuringShift:
      case _ShiftStatus.leftEarly:
        return 'لانتهاء الدوام';
      case _ShiftStatus.overtime:
        return 'وقت إضافي';
      case _ShiftStatus.leftWork:
      case _ShiftStatus.neverCame:
        return '';
    }
  }

  String _pointsLabel() {
    final summary = widget.employee.pointsSummary;
    if (summary == null) return 'employeeNoPoints'.tr;
    return '${summary.netPoints} ${'employeePointsBadgeUnit'.tr}';
  }

  String? _rewardStatusLabel() {
    final label = widget.employee.pointsSummary?.rewardStatusLabel;
    if (label == null || label.isEmpty) return null;
    return label;
  }

  Color _pointsColor() {
    final color = _parseHex(widget.employee.pointsSummary?.rewardStatusColor);
    if (color != null) return color;
    final net = widget.employee.pointsSummary?.netPoints;
    if (net == null || net > 0) return AppColors.customGreen1;
    if (net < 0) return const Color(0xFFDC2626);
    return const Color(0xFF9CA3AF);
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodyMedium!;
    final work = _work;
    final swipeActions = <EmployeeCardSwipeAction>[
      EmployeeCardSwipeAction(
        icon: Icons.chat_rounded,
        label: 'تواصل واتساب',
        color: const Color(0xFF25D366),
        onTap: () => _openWhatsApp(context),
      ),
      if (work != null && canViewEmployeesAttendance)
        EmployeeCardSwipeAction(
          icon: Icons.history_rounded,
          label: 'employeeAttendanceHistory'.tr,
          color: const Color(0xFF0F766E),
          onTap: _openAttendanceHistory,
        ),
      if (ImpersonationService.canImpersonateEmployees &&
          controller.canShowImpersonateFor(widget.employee.id))
        EmployeeCardSwipeAction(
          icon: Icons.switch_account_rounded,
          label: 'impersonateEmployee'.tr,
          color: AppColors.operationalPurple,
          onTap: () => _confirmImpersonate(context),
        ),
      EmployeeCardSwipeAction(
        icon: Icons.more_horiz_rounded,
        label: 'options'.tr,
        color: AppColors.primaryColor,
        onTap: () => _showActionsSheet(context),
      ),
    ];

    return EmployeeCardSwipe(
      actions: swipeActions,
      backgroundColor: ThemeService.isDark.value
          ? AppColors.customGreyColor4
          : AppColors.whiteColor2,
      child: InkWell(
        borderRadius: BorderRadius.circular(12.r),
        onTap: _openDetails,
        child: Padding(
          padding: EdgeInsetsDirectional.only(end: work == null ? 0 : 74.w),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: GestureDetector(
                      onTap: () => _openImageViewer(context),
                      child: SizedBox(
                        height: 58.h,
                        width: 58.w,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: Container(
                                decoration:
                                    const BoxDecoration(shape: BoxShape.circle),
                                clipBehavior: Clip.antiAlias,
                                child: CachedNetworkImage(
                                  cacheManager: sharedImageCache,
                                  imageUrl: widget.employee.employeeImg,
                                  fit: BoxFit.cover,
                                  fadeInDuration:
                                      const Duration(milliseconds: 200),
                                  fadeOutDuration:
                                      const Duration(milliseconds: 200),
                                  placeholder: (context, url) => const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                  errorWidget: (context, url, error) =>
                                      const Icon(Icons.error),
                                ),
                              ),
                            ),
                            PositionedDirectional(
                              end: -1.w,
                              bottom: 1.h,
                              child: _WifiStatusDot(
                                employee: widget.employee,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                widget.employee.employeeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textStyle.copyWith(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.customGreyColor5,
                                ),
                              ),
                            ),
                            if (work?.isCameOnTime ??
                                widget.employee.isCameOnTime)
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4.w),
                                child: Icon(
                                  Icons.star,
                                  color: Colors.amber,
                                  size: 18.sp,
                                ),
                              ),
                          ],
                        ),
                        Wrap(
                          spacing: 6.w,
                          runSpacing: 3.h,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _InlineChip(
                              label: _pointsLabel(),
                              color: _pointsColor(),
                              icon: Icons.stars_rounded,
                            ),
                            if (_rewardStatusLabel() != null)
                              _IconChip(
                                tooltip: _rewardStatusLabel()!,
                                color: _pointsColor(),
                                icon: Icons.redeem_rounded,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (work != null) ...[
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: -74.w,
                  child: _ShiftTimerBox(
                    boxColor: _boxColor,
                    timerColor: _timerColor,
                    statusLabel: _statusLabel,
                    showTimer: _showTimer,
                    timerText: _formatDuration(_timerDuration),
                    timerLabel: _timerLabel,
                    status: _status,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineChip extends StatelessWidget {
  const _InlineChip({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4.r),
        border: Border.all(color: color, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.sp, color: color),
          SizedBox(width: 3.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.sp,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({
    required this.tooltip,
    required this.color,
    required this.icon,
  });

  final String tooltip;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 22.w,
        height: 22.h,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(4.r),
          border: Border.all(color: color, width: 0.5),
        ),
        child: Icon(icon, size: 13.sp, color: color),
      ),
    );
  }
}

class _WifiStatusDot extends StatelessWidget {
  const _WifiStatusDot({required this.employee});

  final EmployeeEntity employee;

  @override
  Widget build(BuildContext context) {
    final state = employee.wifiPresenceState;
    final color = state == 'green'
        ? const Color(0xFF16A34A)
        : state == 'orange'
            ? const Color(0xFFF59E0B)
            : const Color(0xFFDC2626);
    final ssid = employee.wifiSsid?.trim();
    final message = state == 'green'
        ? (ssid == null || ssid.isEmpty
            ? 'متصل بشبكة العمل'
            : 'متصل بشبكة العمل: $ssid')
        : state == 'orange'
            ? (ssid == null || ssid.isEmpty
                ? 'متصل بشبكة أخرى'
                : 'متصل بشبكة أخرى: $ssid')
            : 'غير متصل بالإنترنت الآن';

    return Tooltip(
      message: message,
      child: Container(
        width: 20.w,
        height: 20.w,
        decoration: BoxDecoration(
          color: ThemeService.isDark.value
              ? AppColors.customGreyColor4
              : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: .25), width: 1.w),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 3.r,
              offset: Offset(0, 1.h),
            ),
          ],
        ),
        child: Icon(Icons.wifi_rounded, color: color, size: 12.sp),
      ),
    );
  }
}

class _ShiftTimerBox extends StatelessWidget {
  const _ShiftTimerBox({
    required this.boxColor,
    required this.timerColor,
    required this.statusLabel,
    required this.showTimer,
    required this.timerText,
    required this.timerLabel,
    required this.status,
  });

  final Color boxColor;
  final Color timerColor;
  final String statusLabel;
  final bool showTimer;
  final String timerText;
  final String timerLabel;
  final _ShiftStatus status;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodyMedium!;
    return Container(
      width: 74.w,
      height: 74.h,
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: boxColor,
        borderRadius: BorderRadiusDirectional.only(
          topEnd: Radius.circular(12.r),
          bottomEnd: Radius.circular(12.r),
        ),
      ),
      alignment: Alignment.center,
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  status == _ShiftStatus.leftWork
                      ? Icons.logout
                      : status == _ShiftStatus.beforeShift
                          ? Icons.access_time
                          : status == _ShiftStatus.overtime
                              ? Icons.alarm_add
                              : status == _ShiftStatus.absentDuringShift
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle,
                  color: timerColor,
                  size: 15.sp,
                ),
                SizedBox(height: 1.h),
                Text(
                  statusLabel,
                  textAlign: TextAlign.center,
                  style: textStyle.copyWith(
                    fontSize: 9.sp,
                    fontWeight: FontWeight.bold,
                    color: timerColor,
                  ),
                ),
                SizedBox(height: 1.h),
                if (showTimer)
                  Text(
                    timerText,
                    textAlign: TextAlign.center,
                    style: textStyle.copyWith(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                      color: timerColor,
                    ),
                  ),
                if (timerLabel.isNotEmpty && showTimer)
                  Text(
                    timerLabel,
                    textAlign: TextAlign.center,
                    style: textStyle.copyWith(
                      fontSize: 8.sp,
                      color: timerColor.withValues(alpha: 0.85),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmployeeActionsSheet extends StatelessWidget {
  const _EmployeeActionsSheet({
    required this.employee,
    required this.onView,
    required this.onWhatsApp,
    required this.onDelete,
    required this.onSuspend,
    required this.onRestore,
    required this.onChangePassword,
    this.onFinancialDetails,
    this.onAdvances,
    this.onPoints,
  });

  final EmployeeEntity employee;
  final VoidCallback onView;
  final VoidCallback onWhatsApp;
  final VoidCallback onDelete;
  final VoidCallback onSuspend;
  final VoidCallback onRestore;
  final VoidCallback onChangePassword;
  final VoidCallback? onFinancialDetails;
  final VoidCallback? onAdvances;
  final VoidCallback? onPoints;

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.isDark.value;
    final sheetColor = isDark ? AppColors.customGreyColor : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final subColor = isDark ? Colors.white70 : const Color(0xFF6B7280);

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
        ),
        padding: EdgeInsets.symmetric(vertical: 14.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(2.r),
              ),
            ),
            SizedBox(height: 14.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 18.w),
              child: Row(
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 46.w,
                      height: 46.w,
                      child: CachedNetworkImage(
                        imageUrl: employee.employeeImg,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.person),
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          employee.employeeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w800,
                            color: titleColor,
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          'employeeActionsHint'.tr,
                          style: TextStyle(fontSize: 11.sp, color: subColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12.h),
            Divider(
              height: 1.h,
              color: isDark ? Colors.white12 : const Color(0xFFE5E7EB),
            ),
            _ActionTile(
              icon: Icons.person_outline_rounded,
              label: 'viewEmployee'.tr,
              color: isDark ? AppColors.primaryColor : AppColors.secondaryColor,
              onTap: onView,
            ),
            _ActionTile(
              icon: Icons.chat_rounded,
              label: 'تواصل واتساب',
              color: const Color(0xFF25D366),
              onTap: onWhatsApp,
            ),
            if (onFinancialDetails != null)
              _ActionTile(
                icon: Icons.receipt_long_outlined,
                label: 'financialDetails'.tr,
                color: AppColors.operationalPurple,
                onTap: onFinancialDetails!,
              ),
            if (onAdvances != null)
              _ActionTile(
                icon: Icons.account_balance_wallet_outlined,
                label: 'advances'.tr,
                color: AppColors.primaryColor,
                onTap: onAdvances!,
              ),
            if (onPoints != null)
              _ActionTile(
                icon: Icons.stars_rounded,
                label: 'manageEmployeePointsAction'.tr,
                color: const Color(0xFF7C3AED),
                onTap: onPoints!,
              ),
            if (canManageEmployeesPasswords)
              _ActionTile(
                icon: Icons.lock_reset_rounded,
                label: 'changeEmployeePassword'.tr,
                color: AppColors.operationalPurple,
                onTap: onChangePassword,
              ),
            if (canDeleteEmployees && !employee.isSuspended)
              _ActionTile(
                icon: Icons.pause_circle_outline_rounded,
                label: 'suspendEmployeeAction'.tr,
                color: const Color(0xFFF97316),
                onTap: onSuspend,
              ),
            if (canDeleteEmployees && employee.isSuspended)
              _ActionTile(
                icon: Icons.play_circle_outline_rounded,
                label: 'restoreEmployeeAction'.tr,
                color: const Color(0xFF16A34A),
                onTap: onRestore,
              ),
            if (canDeleteEmployees)
              _ActionTile(
                icon: Icons.delete_outline_rounded,
                label: 'deleteEmployeeAction'.tr,
                color: const Color(0xFFDC2626),
                onTap: onDelete,
              ),
            SizedBox(height: 4.h),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: EdgeInsets.all(8.w),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(9.r),
        ),
        child: Icon(icon, color: color, size: 20.sp),
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 13.sp,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: color.withValues(alpha: 0.6),
      ),
    );
  }
}

Color? _parseHex(String? input) {
  if (input == null) return null;
  var s = input.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return null;
  final value = int.tryParse(s, radix: 16);
  if (value == null) return null;
  return Color(value);
}
