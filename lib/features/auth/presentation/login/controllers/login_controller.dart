import 'package:doctorbike/core/services/user_data.dart';
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../../core/helpers/api_error_message.dart';
import '../../../../../core/helpers/helpers.dart';
import '../../../../../core/services/app_shortcut_service.dart';
import '../../../../../core/services/app_version_tracking_service.dart';
import '../../../../../core/services/biometric_auth_service.dart';
import '../../../../../core/services/native_biometric_service.dart';
import '../../../../../core/services/initial_bindings.dart';
import '../../../../../core/services/employee_attendance_persistent_notification_service.dart';
import '../../../../../core/services/employee_wifi_presence_service.dart';
import '../../../../../core/services/impersonation_state.dart';
import '../../../../../core/services/notification_firebase_service.dart';
import '../../../../../core/services/session_service.dart';
import '../../../../../platform/tenant_scope.dart';
import '../../../../../routes/app_routes.dart';
import '../../../../admin/notifications/presentation/controllers/admin_notification_badge_controller.dart';
import '../../../../employee/notifications/presentation/controllers/employee_notification_badge_controller.dart';
import '../../../domain/usecases/login_usecase.dart';

import '../../../../../core/helpers/app_failure_notice.dart';
import '../../../../../core/helpers/app_success_notice.dart';

class LoginController extends GetxController {
  Login login;
  LoginController({required this.login});

  final formKey = GlobalKey<FormState>();

  final emailController = TextEditingController();

  final passwordController = TextEditingController();

  final isRemember = ValueNotifier(false);

  RxBool isLoading = false.obs;

  RxBool isBiometricLoading = false.obs;

  RxBool canShowBiometricLogin = false.obs;

  RxBool isPasswordVisible = true.obs;

  void togglePasswordVisibility() {
    isPasswordVisible.value = !isPasswordVisible.value;
  }

  @override
  void onInit() {
    super.onInit();
    _loadRememberMePreference();
    refreshBiometricLoginState();
  }

  Future<void> _loadRememberMePreference() async {
    isRemember.value = await UserData.getIsRememberUser();
  }

  @override
  void onClose() {
    emailController.dispose();
    passwordController.dispose();
    super.onClose();
  }

  Future<void> refreshBiometricLoginState() async {
    if (PlatformRuntime.installed) {
      canShowBiometricLogin.value = false;
      return;
    }
    if (kIsWeb) {
      canShowBiometricLogin.value = false;
      return;
    }

    final service = BiometricAuthService.instance;
    final enabled = await service.isBiometricLoginEnabled();
    final hasSavedData = await service.hasSavedLoginData();
    if (!enabled || !hasSavedData) {
      canShowBiometricLogin.value = false;
      return;
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final native = await NativeBiometricService.instance.isAvailable();
        canShowBiometricLogin.value = native.available;
        return;
      } catch (_) {
        // fall through to local_auth checks
      }
    }

    final supported = await service.isDeviceSupported();
    final canCheck = await service.canCheckBiometrics();
    final available = await service.getAvailableBiometrics();
    canShowBiometricLogin.value =
        supported && (canCheck || available.isNotEmpty);
  }

  void sendOtp(BuildContext context) async {
    if (!formKey.currentState!.validate()) return;
    if (PlatformRuntime.installed) {
      final email = emailController.text;
      final password = passwordController.text;
      final remember = isRemember.value;
      isLoading(true);
      try {
        await PlatformRuntime.onLogin?.call(email, password, remember);
      } finally {
        isLoading(false);
      }
      return;
    }
    isLoading(true);
    try {
      final fcmToken =
          await NotificationFirebaseService.instance.resolveTokenForLogin();
      final result = await login.call(
        email: emailController.text,
        password: passwordController.text,
        fcmToken: fcmToken,
      );
      await result.fold<Future<void>>(
        (failure) async {
          Helpers.showCustomDialogError(
            context: context,
            title: 'error'.tr,
            message: userFacingMessageFromFailure(failure),
          );
        },
        (success) async {
          await _handleSuccessfulNormalLogin();
        },
      );
    } catch (e, st) {
      debugPrint('login error: $e\n$st');
      if (!context.mounted) return;
      Helpers.showCustomDialogError(
        context: context,
        title: 'error'.tr,
        message: kIsWeb
            ? 'حدث خطأ أثناء تسجيل الدخول. تحقق من الاتصال والبيانات وحاول مرة أخرى.'
            : e.toString(),
      );
    } finally {
      isLoading(false);
    }
  }

  Future<void> biometricLogin(BuildContext context) async {
    if (kIsWeb || isBiometricLoading.value) return;

    isBiometricLoading(true);
    try {
      final service = BiometricAuthService.instance;
      final savedData = await service.getSavedLoginData();
      if (savedData == null || !savedData.hasLoginData) {
        await service.setBiometricLoginEnabled(false);
        await service.clearLoginData();
        canShowBiometricLogin.value = false;
        _showMessage(
          title: 'تنبيه',
          message:
              'انتهت صلاحية بيانات الدخول بالبصمة، يرجى تسجيل الدخول مرة أخرى',
          isError: true,
        );
        return;
      }

      if (!context.mounted) return;
      final authResult = await service.authenticate(
        context: context,
        source: 'login_biometric_button',
      );
      if (!authResult.success) {
        _showMessage(
          title: 'تنبيه',
          message: authResult.message ?? 'تم إلغاء عملية التحقق',
          isError: true,
        );
        return;
      }

      final token = savedData.token!.trim();
      await UserData.saveToken(token);
      await UserData.saveUserJson(savedData.userDataJson!);
      await SessionService.hydrateToken();
      await _restoreSavedUserGlobals();

      final validation = await SessionService.validateAndRefreshSession();
      if (!validation.isValid) {
        if (validation.isAuthFailure) {
          await BiometricAuthService.instance.setBiometricLoginEnabled(false);
          await BiometricAuthService.instance.clearLoginData();
          canShowBiometricLogin.value = false;
        }
        await UserData.clearAllUserData();
        _showMessage(
          title: 'تنبيه',
          message: validation.isAuthFailure
              ? 'انتهت الجلسة على السيرفر (مثلاً بعد مسح الجلسات). سجّل دخولاً بكلمة المرور.'
              : 'تعذر التحقق من الجلسة. تحقق من الإنترنت وسجّل دخولاً بكلمة المرور.',
          isError: true,
        );
        return;
      }

      await BiometricAuthService.instance.saveCurrentSessionForBiometricLogin();

      try {
        await _registerAdminPushAfterLogin();
        AppVersionTrackingService.instance.start();
        await AppVersionTrackingService.instance.sync(
          source: 'biometric_login',
          force: true,
        );
      } catch (e, st) {
        debugPrint('biometric login push setup error: $e\n$st');
      }
      Get.offAllNamed(AppRoutes.BOTTOMNAVBARSCREEN);
      AppShortcutService.instance.scheduleConsumePending();
      if (userType == 'employee' &&
          !ImpersonationState.isAdminImpersonatingEmployee) {
        unawaited(
          EmployeeAttendancePersistentNotificationService.instance
              .initializeForEmployee(),
        );
      }
    } catch (e, st) {
      debugPrint('biometric login error: $e\n$st');
      _showMessage(
        title: 'خطأ',
        message: 'تعذر إكمال الدخول بالبصمة حالياً',
        isError: true,
      );
    } finally {
      isBiometricLoading(false);
    }
  }

  Future<void> _handleSuccessfulNormalLogin() async {
    await UserData.saveIsRememberUser(isRemember.value);

    final userdata = await UserData.getSavedUser();
    if (userdata != null) {
      userType = userdata.user.type;
    }

    if (!kIsWeb &&
        await BiometricAuthService.instance.isBiometricLoginEnabled()) {
      final savedData = await BiometricAuthService.instance.getSavedLoginData();
      if (savedData != null) {
        await BiometricAuthService.instance
            .saveCurrentSessionForBiometricLogin();
      }
    }

    await _registerAdminPushAfterLogin();
    AppVersionTrackingService.instance.start();
    await AppVersionTrackingService.instance.sync(
      source: 'login',
      force: true,
    );

    Get.offAllNamed(AppRoutes.BOTTOMNAVBARSCREEN);
    AppShortcutService.instance.scheduleConsumePending();
    if (userType == 'employee' &&
        !ImpersonationState.isAdminImpersonatingEmployee) {
      unawaited(
        EmployeeAttendancePersistentNotificationService.instance
            .initializeForEmployee(),
      );
      EmployeeWifiPresenceService.instance.start();
    }
  }

  Future<void> _registerAdminPushAfterLogin() async {
    if (!kIsWeb) {
      await NotificationFirebaseService.instance.ensureInitialized();
      await NotificationFirebaseService.instance
          .syncFcmTokenToServer(source: 'login');
    }
    if (userType == 'admin') {
      if (!Get.isRegistered<AdminNotificationBadgeController>()) {
        Get.put(AdminNotificationBadgeController(), permanent: true);
      }
      await Get.find<AdminNotificationBadgeController>().refresh();
    } else if (userType == 'employee' &&
        !ImpersonationState.isAdminImpersonatingEmployee) {
      if (!Get.isRegistered<EmployeeNotificationBadgeController>()) {
        Get.put(EmployeeNotificationBadgeController(), permanent: true);
      }
      await Get.find<EmployeeNotificationBadgeController>().refresh();
    }
  }

  Future<void> _restoreSavedUserGlobals() async {
    final userdata = await UserData.getSavedUser();
    if (userdata == null) return;

    syncSessionIdentity(
      type: userdata.user.type,
      adminSections: userdata.user.adminSections,
      name: userdata.user.name,
      permissionIds:
          userdata.employeePermissions.map((p) => p.permissionId).toList(),
      permissionNamesEn:
          userdata.employeePermissions.map((p) => p.permissionNameEn).toList(),
      canDelegatePermissions: userdata.user.employee.canDelegatePermissions,
    );
  }

  void _showMessage({
    required String title,
    required String message,
    bool isError = false,
  }) {
    if (isError) {
      AppFailureNotice.show(title: title, message: message);
      return;
    }
    AppSuccessNotice.show(title: title, message: message);
  }
}
