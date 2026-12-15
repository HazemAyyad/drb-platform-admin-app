import 'dart:convert';
import '../../platform/tenant_scope.dart';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

import '../helpers/app_success_notice.dart';
import '../../features/admin/admin_dashbord/presentation/controllers/admin_dashboard_controller.dart';
import '../../features/admin/boxes/presentation/controllers/boxes_controller.dart';
import '../../features/admin/boxes/presentation/controllers/boxes_serves.dart';
import '../../features/admin/notifications/presentation/controllers/admin_notification_badge_controller.dart';
import '../../features/auth/data/models/login_response_parser.dart';
import '../../features/auth/data/models/user_model.dart';
import '../../features/bottom_nav_bar/binding/binding.dart';
import '../../features/bottom_nav_bar/controllers/bottom_nav_bar_controller.dart';
import '../../features/bottom_nav_bar/views/bottom_nav_bar_screen.dart';
import '../../features/employee/employee_dashbord/presentation/controllers/employee_dashbord_controller.dart';
import '../../features/employee/employee_dashbord/presentation/controllers/employee_salary_receipt_controller.dart';
import '../../features/employee/notifications/presentation/controllers/employee_notification_badge_controller.dart';
import '../../routes/app_routes.dart';
import 'final_classes.dart';
import 'employee_attendance_persistent_notification_service.dart';
import 'employee_wifi_presence_service.dart';
import 'impersonation_state.dart';
import 'initial_bindings.dart';
import 'notification_firebase_service.dart';
import 'session_service.dart';
import 'user_data.dart';

/// Admin or privileged employee enters another employee account; session can be restored.
class ImpersonationService {
  static const _originalTokenKey = ImpersonationState.originalTokenKey;
  static const _originalUserKey = ImpersonationState.originalUserKey;
  static const _originalNameKey = ImpersonationState.originalNameKey;
  static const _originalTypeKey = ImpersonationState.originalTypeKey;

  static const impersonationPermissionId = 43;

  static String impersonatorDisplayName = '';
  static String impersonatorType = '';

  static bool get canImpersonateEmployees =>
      userType == 'admin' ||
      employeePermissions.contains(impersonationPermissionId);

  static Future<bool> get isActive async {
    return ImpersonationState.isActive;
  }

  static Future<void> startFromLoginResponse(Map<String, dynamic> raw) async {
    debugPrint('[Impersonation] startFromLoginResponse begin');
    if (await isActive) {
      throw Exception('impersonationAlreadyActive'.tr);
    }

    final data = Map<String, dynamic>.from(raw);
    if (!isLoginSuccessStatus(data['status'])) {
      throw Exception(data['message']?.toString() ?? 'impersonationFailed'.tr);
    }

    if (PlatformRuntime.installed) {
      final selector = data['employee_view'];
      final change = PlatformRuntime.changeEmployeeView;
      if (selector is! String || change == null)
        throw Exception('impersonationFailed'.tr);
      await _stopEmployeeRuntimeServicesForImpersonation();
      await change(selector);
      return;
    }
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw Exception('impersonationFailed'.tr);
    }
    debugPrint('[Impersonation] received impersonation token');

    final originalToken = UserData.userToken.isNotEmpty
        ? UserData.userToken
        : await UserData.getUserToken();
    final originalUser = await UserData.getSavedUser();
    if (originalToken.isEmpty || originalUser == null) {
      throw Exception('impersonationFailed'.tr);
    }
    debugPrint(
      '[Impersonation] original user id=${originalUser.user.id} '
      'type=${originalUser.user.type} name=${originalUser.user.name}',
    );

    await FinalClasses.getStorage.write(_originalTokenKey, originalToken);
    await FinalClasses.getStorage.write(
      _originalUserKey,
      jsonEncode(originalUser.toJson()),
    );

    final imp = data['impersonation'];
    if (imp is Map) {
      impersonatorDisplayName = imp['impersonator_name']?.toString() ??
          imp['admin_name']?.toString() ??
          '';
      impersonatorType = imp['impersonator_type']?.toString() ??
          (imp['admin_name'] != null ? 'admin' : userType);
      await FinalClasses.getStorage
          .write(_originalNameKey, impersonatorDisplayName);
      await FinalClasses.getStorage.write(_originalTypeKey, impersonatorType);
    } else {
      impersonatorType = userType;
      await FinalClasses.getStorage.write(_originalTypeKey, impersonatorType);
    }

    await UserData.saveToken(token);
    UserData.userToken = token;

    UserModel userModel;
    try {
      userModel = UserModel.fromJson(data);
    } catch (e) {
      await UserData.saveToken(originalToken);
      UserData.userToken = originalToken;
      await UserData.saveUser(originalUser);
      throw Exception('impersonationFailed: $e');
    }

    final role = userModel.user.type.toLowerCase();
    debugPrint(
      '[Impersonation] target user id=${userModel.user.id} '
      'type=${userModel.user.type} employeeId=${userModel.user.employee.id} '
      'permissions=${userModel.employeePermissions.map((p) => '${p.permissionId}:${p.permissionNameEn}').join(',')}',
    );
    if (role != 'employee') {
      await UserData.saveToken(originalToken);
      UserData.userToken = originalToken;
      throw Exception('impersonationFailed'.tr);
    }

    await UserData.saveUser(userModel);

    syncSessionIdentity(
      type: 'employee',
      adminSections: userModel.user.adminSections,
      name: userModel.user.name,
      permissionIds:
          userModel.employeePermissions.map((p) => p.permissionId).toList(),
      permissionNamesEn:
          userModel.employeePermissions.map((p) => p.permissionNameEn).toList(),
      canDelegatePermissions: userModel.user.employee.canDelegatePermissions,
    );
    await _stopEmployeeRuntimeServicesForImpersonation();
    debugPrint(
      '[Impersonation] session synced userType=$userType '
      'permissionIds=$employeePermissions permissionNames=$employeePermissionNames',
    );

    await SessionService.hydrateToken();
    debugPrint('[Impersonation] token hydrated, navigating to shell');
    await _navigateToShell(registerEmployeeShell: true);
  }

  static Future<void> _registerEmployeeShell() async {
    if (ImpersonationState.isAdminImpersonatingEmployee) {
      await _stopEmployeeRuntimeServicesForImpersonation();
      return;
    }
    try {
      if (Get.isRegistered<AdminNotificationBadgeController>()) {
        await Get.delete<AdminNotificationBadgeController>(force: true);
      }
      if (!Get.isRegistered<EmployeeNotificationBadgeController>()) {
        Get.put(EmployeeNotificationBadgeController(), permanent: true);
      }
      await Get.find<EmployeeNotificationBadgeController>().refresh();
    } catch (_) {
      // Do not block impersonation if notifications fail.
    }
  }

  static Future<void> _resetShellControllers() async {
    await _stopEmployeeRuntimeServicesForImpersonation();
    debugPrint(
      '[Impersonation] reset shell: clearing boxes cache, '
      'boxesControllerRegistered=${Get.isRegistered<BoxesController>()}',
    );
    BoxesServes().clear();
    if (Get.isRegistered<BoxesController>()) {
      await Get.delete<BoxesController>(force: true);
    }
    if (Get.isRegistered<BottomNavBarController>()) {
      await Get.delete<BottomNavBarController>(force: true);
    }
    if (Get.isRegistered<AdminDashboardController>()) {
      await Get.delete<AdminDashboardController>(force: true);
    }
    if (Get.isRegistered<EmployeeDashbordController>()) {
      await Get.delete<EmployeeDashbordController>(force: true);
    }
    if (Get.isRegistered<EmployeeSalaryReceiptController>() ||
        Get.isPrepared<EmployeeSalaryReceiptController>()) {
      await Get.delete<EmployeeSalaryReceiptController>(force: true);
    }
  }

  static Future<void> exitToOriginal() async {
    if (PlatformRuntime.installed) {
      await PlatformRuntime.changeEmployeeView?.call(null);
      return;
    }
    final originalToken =
        FinalClasses.getStorage.read(_originalTokenKey)?.toString();
    final originalJson =
        FinalClasses.getStorage.read(_originalUserKey)?.toString();
    final savedType =
        FinalClasses.getStorage.read(_originalTypeKey)?.toString() ?? 'admin';
    if (originalToken == null ||
        originalToken.isEmpty ||
        originalJson == null ||
        originalJson.isEmpty) {
      return;
    }

    await UserData.saveToken(originalToken);
    await UserData.saveUserJson(originalJson);

    final userdata = await UserData.getSavedUser();
    if (userdata != null) {
      syncSessionIdentity(
        type: userdata.user.type,
        adminSections: userdata.user.adminSections,
        name: userdata.user.name,
        permissionIds:
            userdata.employeePermissions.map((p) => p.permissionId).toList(),
        permissionNamesEn: userdata.employeePermissions
            .map((p) => p.permissionNameEn)
            .toList(),
        canDelegatePermissions: userdata.user.employee.canDelegatePermissions,
      );
    }
    UserData.userToken = originalToken;

    final returningToAdmin = savedType == 'admin';
    await _clearBackup();
    impersonatorDisplayName = '';
    impersonatorType = '';

    await SessionService.hydrateToken();
    await _navigateToShell(registerEmployeeShell: !returningToAdmin);
    if (returningToAdmin) {
      await _registerAdminShell();
    } else {
      await _registerEmployeeShell();
    }

    if (returningToAdmin) {
      try {
        await NotificationFirebaseService.instance
            .registerAdminDeviceTokenIfReady(source: 'exit_impersonation');
      } catch (_) {}
    }

    if (Get.isSnackbarOpen) Get.closeAllSnackbars();
    AppSuccessNotice.show(
      title: 'success'.tr,
      message: returningToAdmin
          ? 'impersonationExitSuccess'.tr
          : 'impersonationExitSuccessEmployee'.tr,
    );
  }

  /// Backward-compatible alias.
  static Future<void> exitToAdmin() => exitToOriginal();

  static String get exitButtonLabel => impersonatorType == 'employee'
      ? 'exitImpersonationEmployee'.tr
      : 'exitImpersonation'.tr;

  /// Rebuilds bottom nav without racing [sessionEpoch] against a deleted controller.
  static Future<void> _navigateToShell({
    required bool registerEmployeeShell,
  }) async {
    await _resetShellControllers();
    BottomNavBarBinding().dependencies();

    await Get.offAll(
      () => const BottomNavBarScreen(),
      binding: BottomNavBarBinding(),
      routeName: AppRoutes.BOTTOMNAVBARSCREEN,
    );

    SchedulerBinding.instance.addPostFrameCallback((_) {
      sessionEpoch.value++;
    });

    if (registerEmployeeShell) {
      await _registerEmployeeShell();
    }
  }

  static Future<void> _registerAdminShell() async {
    try {
      if (Get.isRegistered<EmployeeNotificationBadgeController>()) {
        await Get.delete<EmployeeNotificationBadgeController>(force: true);
      }
      if (!Get.isRegistered<AdminNotificationBadgeController>()) {
        Get.put(AdminNotificationBadgeController(), permanent: true);
      }
      await Get.find<AdminNotificationBadgeController>().refresh();
    } catch (_) {}
  }

  static Future<void> loadImpersonatorInfoIfActive() async {
    if (!await isActive) return;
    if (PlatformRuntime.installed) {
      impersonatorDisplayName = PlatformRuntime.lease?.originalName ?? '';
      impersonatorType = PlatformRuntime.lease?.originalType ?? 'admin';
      return;
    }
    impersonatorDisplayName =
        FinalClasses.getStorage.read(_originalNameKey)?.toString() ?? '';
    impersonatorType =
        FinalClasses.getStorage.read(_originalTypeKey)?.toString() ?? 'admin';
  }

  static Future<void> loadAdminNameIfImpersonating() =>
      loadImpersonatorInfoIfActive();

  static Future<void> _clearBackup() async {
    await FinalClasses.getStorage.remove(_originalTokenKey);
    await FinalClasses.getStorage.remove(_originalUserKey);
    await FinalClasses.getStorage.remove(_originalNameKey);
    await FinalClasses.getStorage.remove(_originalTypeKey);
  }

  static Future<void> _stopEmployeeRuntimeServicesForImpersonation() async {
    await EmployeeWifiPresenceService.instance.stopNative();
    await EmployeeAttendancePersistentNotificationService.instance.stop(
      reason: 'admin_impersonation',
    );
    if (Get.isRegistered<EmployeeNotificationBadgeController>()) {
      await Get.delete<EmployeeNotificationBadgeController>(force: true);
    }
  }
}
