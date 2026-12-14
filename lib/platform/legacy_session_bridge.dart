import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'tenant_scope.dart';
import '../core/services/shared_image_cache.dart';
import '../core/services/admin_section_permissions.dart';
import '../core/services/app_dependency_registry.dart';
import '../core/services/initial_bindings.dart';
import '../core/services/languague_service.dart';
import '../core/services/user_data.dart';
import '../core/services/employee_wifi_presence_service.dart';

class LegacySessionBridge {
  static Future<void> reset({Future<void> Function()? clearDiskCache}) async {
    await EmployeeWifiPresenceService.instance.stopNative();
    await Get.deleteAll(force: true);
    // Also remove fenix factories, which may close over an old Dio lease.
    GetInstance().resetInstance(clearRouteBindings: true);
    userType = '';
    userName = '';
    sessionUserType.value = '';
    employeePermissions = [];
    employeePermissionNames = [];
    employeeCanDelegatePermissions = false;
    AdminSectionPermissions.sync('', null);
    UserData.userToken = '';
    sessionEpoch.value++;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (clearDiskCache != null) {
      await clearDiskCache();
    } else {
      await Future.wait(
          [DefaultCacheManager().emptyCache(), sharedImageCache.emptyCache()]);
    }
  }

  static Future<void> prepare() async {
    await GetStorage.init('retail_${PlatformRuntime.scopeKey}');
    if (!Get.isRegistered<LanguageController>()) Get.put(LanguageController());
    AppDependencyRegistry.registerAll();
    final model = await UserData.getSavedUser();
    if (model == null) return;
    syncSessionIdentity(
        type: model.user.type,
        name: model.user.name,
        adminSections: model.user.adminSections,
        permissionIds:
            model.employeePermissions.map((p) => p.permissionId).toList(),
        permissionNamesEn:
            model.employeePermissions.map((p) => p.permissionNameEn).toList(),
        canDelegatePermissions: model.user.employee.canDelegatePermissions);
  }
}
