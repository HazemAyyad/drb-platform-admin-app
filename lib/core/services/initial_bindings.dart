import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/admin/notifications/presentation/controllers/admin_notification_badge_controller.dart';
import '../../features/employee/notifications/presentation/controllers/employee_notification_badge_controller.dart';
import 'app_bootstrap.dart';
import 'app_dependency_registry.dart';
import 'app_home_widget_service.dart';
import 'app_shortcut_service.dart';
import 'app_startup.dart';
import 'app_version_tracking_service.dart';
import 'desktop_window_service.dart';
import 'employee_attendance_persistent_notification_service.dart';
import 'employee_wifi_presence_service.dart';
import 'impersonation_state.dart';
import 'notification_firebase_service.dart';
import 'session_service.dart';
import 'admin_section_permissions.dart';
import 'user_data.dart';
import '../../platform/tenant_scope.dart';

String userType = '';

/// Reactive role for bottom nav / home — [userType] alone does not rebuild GetX widgets.
final RxString sessionUserType = ''.obs;

/// Bumped on impersonation / role switch so bottom nav rebuilds.
final RxInt sessionEpoch = 0.obs;

bool supabase = true;
List<int> employeePermissions = [];
bool employeeCanDelegatePermissions = false;

bool get isDesktopRuntime {
  if (kIsWeb) return false;
  return defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;
}

/// أسماء صلاحيات الموظف بالإنجليزي (name_en) — تُستخدم للفحص بالاسم بدل الـ ID.
List<String> employeePermissionNames = [];

const String onlineStoreViewPermissionName = 'Online Store View';
const String onlineStoreProductsManagePermissionName =
    'Online Store Products Manage';
const String onlineStoreCategoriesManagePermissionName =
    'Online Store Categories Manage';
const String onlineStoreContentManagePermissionName =
    'Online Store Content Manage';
const String onlineStorePromotionsManagePermissionName =
    'Online Store Promotions Manage';
const String onlineStoreReviewsManagePermissionName =
    'Online Store Reviews Manage';
const String onlineStoreSettingsManagePermissionName =
    'Online Store Settings Manage';
const String onlineStoreSupportPermissionName = 'Online Store Support';

bool get canViewOnlineStore =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreViewPermissionName);
bool get canManageOnlineStoreProducts =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreProductsManagePermissionName);
bool get canManageOnlineStoreCategories =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreCategoriesManagePermissionName);
bool get canManageOnlineStoreContent =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreContentManagePermissionName);
bool get canManageOnlineStorePromotions =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStorePromotionsManagePermissionName);
bool get canManageOnlineStoreReviews =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreReviewsManagePermissionName);
bool get canManageOnlineStoreSettings =>
    userType == 'admin' ||
    employeePermissionNames.contains(onlineStoreSettingsManagePermissionName);
String userName = '';

/// اسم صلاحية رؤية/تعديل سعر التكلفة (يطابق name_en في الباك إند).
const String costPricePermissionName = 'Cost Price';
const String viewInventoryCostPermissionName = 'View Inventory Cost';
const String adjustStockPermissionName = 'Adjust Stock';
const String adjustInventoryCostPermissionName = 'Adjust Inventory Cost';
const String managePurchasesPermissionName = 'Manage Purchases';
const String deletePurchaseInvoicesPermissionName = 'Delete Purchase Invoices';

/// اسم صلاحية إدارة خدمات الصيانة (يطابق name_en في الباك إند).
const String maintenanceServicesSettingsPermissionName =
    'Maintenance Services Settings';
const String salesSettingsPermissionName = 'Sales Settings';
const String deliveryCompanyAccountsPermissionName =
    'Delivery Company Accounts';

/// هل يحق للمستخدم الحالي رؤية/تعديل سعر التكلفة؟
/// الأدمن دائماً، والموظف فقط إذا منحه الأدمن صلاحية "Cost Price".
bool get canViewCostPrice =>
    userType == 'admin' ||
    employeePermissionNames.contains(costPricePermissionName) ||
    employeePermissionNames.contains(viewInventoryCostPermissionName);

bool get canAdjustInventoryStock =>
    userType == 'admin' ||
    employeePermissionNames.contains(adjustStockPermissionName) ||
    employeePermissionNames.contains('Stock');

bool get canAdjustInventoryCost =>
    userType == 'admin' ||
    employeePermissionNames.contains(adjustInventoryCostPermissionName);

bool get canManagePurchases =>
    userType == 'admin' ||
    employeePermissionNames.contains(managePurchasesPermissionName) ||
    employeePermissionNames.contains('Purchasing Section');

bool get canDeletePurchaseInvoices =>
    userType == 'admin' ||
    employeePermissionNames.contains(deletePurchaseInvoicesPermissionName);

/// الأدمن دائماً، والموظف فقط إذا منحه الأدمن صلاحية إعدادات خدمات الصيانة.
bool get canManageMaintenanceServicesSettings =>
    hasEmployeePermissionName(maintenanceServicesSettingsPermissionName);

bool get canManageSalesSettings =>
    hasEmployeePermissionName(salesSettingsPermissionName);

bool get canManageDeliveryCompanyAccounts =>
    hasEmployeePermissionName(deliveryCompanyAccountsPermissionName);

/// رقم صلاحية الوصول لمهام الموظفين (Employee Tasks).
const int employeeTasksPermissionId = 7;
const int employeesSectionPermissionId = 5;
const int employeesViewPermissionId = 50;
const int employeesCreatePermissionId = 51;
const int employeesEditBasicPermissionId = 52;
const int employeesDeletePermissionId = 53;
const int employeesPermissionsViewPermissionId = 54;
const int employeesPermissionsManagePermissionId = 55;
const int employeesFinancialViewPermissionId = 56;
const int employeesSalaryPayPermissionId = 57;
const int employeesPointsViewPermissionId = 58;
const int employeesPointsManagePermissionId = 59;
const int employeesAttendanceViewPermissionId = 60;
const int employeesAttendanceManagePermissionId = 61;
const int employeesLogsViewPermissionId = 62;
const int employeesOrdersManagePermissionId = 63;
const int employeesFingerprintManagePermissionId = 64;
const int employeesRewardsRulesManagePermissionId = 65;
const int employeesPasswordManagePermissionId = 66;
const String employeesSectionPermissionName = 'Employees Section';
const String employeesViewPermissionName = 'Employees View';
const String employeesCreatePermissionName = 'Employees Create';
const String employeesEditBasicPermissionName = 'Employees Edit Basic';
const String employeesDeletePermissionName = 'Employees Delete';
const String employeesPasswordManagePermissionName =
    'Employees Password Manage';
const String employeesPermissionsViewPermissionName =
    'Employees Permissions View';
const String employeesPermissionsManagePermissionName =
    'Employees Permissions Manage';
const String employeesFinancialViewPermissionName = 'Employees Financial View';
const String employeesSalaryPayPermissionName = 'Employees Salary Pay';
const String employeesPointsViewPermissionName = 'Employees Points View';
const String employeesPointsManagePermissionName = 'Employees Points Manage';
const String employeesAttendanceViewPermissionName =
    'Employees Attendance View';
const String employeesAttendanceManagePermissionName =
    'Employees Attendance Manage';
const String employeesLogsViewPermissionName = 'Employees Logs View';
const String employeesOrdersManagePermissionName = 'Employees Orders Manage';
const String employeesFingerprintManagePermissionName =
    'Employees Fingerprint Manage';
const String employeesRewardsRulesManagePermissionName =
    'Employees Rewards Rules Manage';
const String checksPermissionName = 'Checks';
const String checksIncomingViewPermissionName = 'Checks Incoming View';
const String checksOutgoingViewPermissionName = 'Checks Outgoing View';
const String checksIncomingCreatePermissionName = 'Checks Incoming Create';
const String checksOutgoingCreatePermissionName = 'Checks Outgoing Create';

const List<String> employeeSectionDetailedPermissionNames = [
  employeesViewPermissionName,
  employeesCreatePermissionName,
  employeesEditBasicPermissionName,
  employeesDeletePermissionName,
  employeesPasswordManagePermissionName,
  employeesPermissionsViewPermissionName,
  employeesPermissionsManagePermissionName,
  employeesFinancialViewPermissionName,
  employeesSalaryPayPermissionName,
  employeesPointsViewPermissionName,
  employeesPointsManagePermissionName,
  employeesAttendanceViewPermissionName,
  employeesAttendanceManagePermissionName,
  employeesLogsViewPermissionName,
  employeesOrdersManagePermissionName,
  employeesFingerprintManagePermissionName,
  employeesRewardsRulesManagePermissionName,
];

const List<int> employeeSectionDetailedPermissionIds = [
  employeesViewPermissionId,
  employeesCreatePermissionId,
  employeesEditBasicPermissionId,
  employeesDeletePermissionId,
  employeesPasswordManagePermissionId,
  employeesPermissionsViewPermissionId,
  employeesPermissionsManagePermissionId,
  employeesFinancialViewPermissionId,
  employeesSalaryPayPermissionId,
  employeesPointsViewPermissionId,
  employeesPointsManagePermissionId,
  employeesAttendanceViewPermissionId,
  employeesAttendanceManagePermissionId,
  employeesLogsViewPermissionId,
  employeesOrdersManagePermissionId,
  employeesFingerprintManagePermissionId,
  employeesRewardsRulesManagePermissionId,
];

bool hasEmployeePermissionName(String name) =>
    userType == 'admin' || employeePermissionNames.contains(name);

bool get canDelegateEmployeePermissions =>
    AdminSectionPermissions.isManager ||
    (userType == 'employee' && employeeCanDelegatePermissions);

bool get hasAnyEmployeeSectionDetailedPermission =>
    employeePermissionNames
        .any(employeeSectionDetailedPermissionNames.contains) ||
    employeePermissions.any(employeeSectionDetailedPermissionIds.contains);

bool get canAccessEmployeesSection =>
    userType == 'admin' ||
    employeePermissions.contains(employeesSectionPermissionId) ||
    employeePermissionNames.contains(employeesSectionPermissionName) ||
    hasAnyEmployeeSectionDetailedPermission ||
    canManageEmployeeTasks;

bool get canViewEmployees =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesViewPermissionName) ||
    employeePermissionNames.contains(employeesEditBasicPermissionName) ||
    employeePermissionNames.contains(employeesDeletePermissionName) ||
    employeePermissionNames.contains(employeesPasswordManagePermissionName) ||
    employeePermissions.contains(employeesViewPermissionId) ||
    employeePermissions.contains(employeesEditBasicPermissionId) ||
    employeePermissions.contains(employeesDeletePermissionId) ||
    employeePermissions.contains(employeesPasswordManagePermissionId) ||
    employeePermissions.contains(employeesSectionPermissionId);

bool get canCreateEmployees =>
    AdminSectionPermissions.isManager ||
    employeePermissionNames.contains(employeesCreatePermissionName) ||
    employeePermissions.contains(employeesCreatePermissionId);

bool get canEditEmployeesBasic =>
    AdminSectionPermissions.isManager ||
    employeePermissionNames.contains(employeesEditBasicPermissionName) ||
    employeePermissions.contains(employeesEditBasicPermissionId);

bool get canDeleteEmployees =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesDeletePermissionName) ||
    employeePermissions.contains(employeesDeletePermissionId);

bool get canManageEmployeesPasswords =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesPasswordManagePermissionName) ||
    employeePermissions.contains(employeesPasswordManagePermissionId);

bool get canViewEmployeesPermissions =>
    userType == 'admin' ||
    employeeCanDelegatePermissions ||
    employeePermissionNames.contains(employeesPermissionsViewPermissionName) ||
    employeePermissionNames
        .contains(employeesPermissionsManagePermissionName) ||
    employeePermissions.contains(employeesPermissionsViewPermissionId) ||
    employeePermissions.contains(employeesPermissionsManagePermissionId);

bool get canManageEmployeesPermissions =>
    userType == 'admin' || employeeCanDelegatePermissions;

const String financialExpensesViewPermissionName = 'Financial Expenses View';
const String financialExpensesCreatePermissionName =
    'Financial Expenses Create';
const String financialExpensesEditPermissionName = 'Financial Expenses Edit';
const String financialExpensesReportsPermissionName =
    'Financial Expenses Reports';
const String financialDestructionsViewPermissionName =
    'Financial Destructions View';
const String financialDestructionsManagePermissionName =
    'Financial Destructions Manage';
const String financialAssetsViewPermissionName = 'Financial Assets View';
const String financialAssetsManagePermissionName = 'Financial Assets Manage';
const String financialAssetsDeletePermissionName = 'Financial Assets Delete';
const String financialAssetsDepreciatePermissionName =
    'Financial Assets Depreciate';
const String financialAssetsReportsPermissionName = 'Financial Assets Reports';
const String financialOfficialPapersViewPermissionName =
    'Financial Official Papers View';
const String financialOfficialPapersManagePermissionName =
    'Financial Official Papers Manage';
const String financialOfficialPapersDeletePermissionName =
    'Financial Official Papers Delete';

bool get canViewFinancialExpenses =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialExpensesViewPermissionName);
bool get canCreateFinancialExpenses =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialExpensesCreatePermissionName);
bool get canEditFinancialExpenses =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialExpensesEditPermissionName);
bool get canExportFinancialExpenses =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialExpensesReportsPermissionName);
bool get canViewFinancialDestructions =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialDestructionsViewPermissionName);
bool get canManageFinancialDestructions =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialDestructionsManagePermissionName);
bool get canViewFinancialAssets =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialAssetsViewPermissionName);
bool get canManageFinancialAssets =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialAssetsManagePermissionName);
bool get canDeleteFinancialAssets =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialAssetsDeletePermissionName);
bool get canDepreciateFinancialAssets =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialAssetsDepreciatePermissionName);
bool get canExportFinancialAssets =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialAssetsReportsPermissionName);
bool get canViewFinancialOfficialPapers =>
    userType == 'admin' ||
    employeePermissionNames.contains(financialOfficialPapersViewPermissionName);
bool get canManageFinancialOfficialPapers =>
    userType == 'admin' ||
    employeePermissionNames
        .contains(financialOfficialPapersManagePermissionName);
bool get canDeleteFinancialOfficialPapers =>
    userType == 'admin' ||
    employeePermissionNames
        .contains(financialOfficialPapersDeletePermissionName);

bool get canAccessFinancialExpensesTab =>
    canViewFinancialExpenses ||
    canCreateFinancialExpenses ||
    canEditFinancialExpenses ||
    canExportFinancialExpenses ||
    canViewFinancialDestructions ||
    canManageFinancialDestructions ||
    canViewEmployeesFinancial ||
    canPayEmployeesSalary;

bool get canAccessFinancialAffairs =>
    canAccessFinancialExpensesTab ||
    canViewFinancialAssets ||
    canManageFinancialAssets ||
    canDeleteFinancialAssets ||
    canDepreciateFinancialAssets ||
    canExportFinancialAssets ||
    canViewFinancialOfficialPapers ||
    canManageFinancialOfficialPapers ||
    canDeleteFinancialOfficialPapers;

bool get canViewEmployeesFinancial =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesFinancialViewPermissionName) ||
    employeePermissions.contains(employeesFinancialViewPermissionId);

bool get canPayEmployeesSalary =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesSalaryPayPermissionName) ||
    employeePermissions.contains(employeesSalaryPayPermissionId);

bool get canViewEmployeesPoints =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesPointsViewPermissionName) ||
    employeePermissionNames.contains(employeesPointsManagePermissionName) ||
    employeePermissions.contains(employeesPointsViewPermissionId) ||
    employeePermissions.contains(employeesPointsManagePermissionId);

bool get canManageEmployeesPoints =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesPointsManagePermissionName) ||
    employeePermissions.contains(employeesPointsManagePermissionId);

bool get canViewEmployeesAttendance =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesAttendanceViewPermissionName) ||
    employeePermissionNames.contains(employeesAttendanceManagePermissionName) ||
    employeePermissions.contains(employeesAttendanceViewPermissionId) ||
    employeePermissions.contains(employeesAttendanceManagePermissionId);

bool get canManageEmployeesAttendance =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesAttendanceManagePermissionName) ||
    employeePermissions.contains(employeesAttendanceManagePermissionId);

bool get canViewEmployeesLogs =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesLogsViewPermissionName) ||
    employeePermissions.contains(employeesLogsViewPermissionId);

bool get canManageEmployeesOrders =>
    userType == 'admin' ||
    employeePermissionNames.contains(employeesOrdersManagePermissionName) ||
    employeePermissions.contains(employeesOrdersManagePermissionId);

bool get canManageEmployeesFingerprint =>
    userType == 'admin' ||
    employeePermissionNames
        .contains(employeesFingerprintManagePermissionName) ||
    employeePermissions.contains(employeesFingerprintManagePermissionId);

bool get canManageEmployeesRewardsRules =>
    userType == 'admin' ||
    employeePermissionNames
        .contains(employeesRewardsRulesManagePermissionName) ||
    employeePermissions.contains(employeesRewardsRulesManagePermissionId);

/// إعدادات النقاط جزء من إدارة نقاط الموظفين، بينما تُصفّى الخيارات داخل
/// الشاشة حسب الصلاحيات الأكثر تحديدًا مثل إدارة قواعد المكافآت.
bool get canAccessEmployeePointsSettings => canManageEmployeesPoints;

bool get canAccessChecks =>
    userType == 'admin' ||
    employeePermissionNames.contains(checksPermissionName) ||
    canViewIncomingChecks ||
    canViewOutgoingChecks ||
    canCreateIncomingChecks ||
    canCreateOutgoingChecks;

bool get canViewIncomingChecks =>
    userType == 'admin' ||
    employeePermissionNames.contains(checksIncomingViewPermissionName);

bool get canViewOutgoingChecks =>
    userType == 'admin' ||
    employeePermissionNames.contains(checksOutgoingViewPermissionName);

bool get canCreateIncomingChecks =>
    userType == 'admin' ||
    employeePermissionNames.contains(checksIncomingCreatePermissionName);

bool get canCreateOutgoingChecks =>
    userType == 'admin' ||
    employeePermissionNames.contains(checksOutgoingCreatePermissionName);

/// هل يقدر المستخدم الحالي الوصول لشاشة إدارة مهام الموظفين (عرض/إنشاء)؟
/// الأدمن دائماً، والموظف فقط إذا منحه الأدمن صلاحية "Employee Tasks".
bool get canManageEmployeeTasks =>
    userType == 'admin' ||
    employeePermissions.contains(employeeTasksPermissionId);

/// اسم صلاحية تعديل مهمة موظف (يطابق name_en في الباك إند).
const String editEmployeeTaskPermissionName = 'Edit Employee Task';

/// هل يحق للمستخدم الحالي تعديل مهمة موظف؟
/// الأدمن دائماً، والموظف فقط إذا منحه الأدمن صلاحية "Edit Employee Task".
bool get canEditEmployeeTasks =>
    userType == 'admin' ||
    employeePermissionNames.contains(editEmployeeTaskPermissionName);

/// اسم صلاحية نسخ مهمة موظف (يطابق name_en في الباك إند).
const String cloneEmployeeTaskPermissionName = 'Clone Employee Task';

/// هل يحق للمستخدم الحالي نسخ مهمة موظف؟
/// الأدمن دائماً، والموظف فقط إذا منحه الأدمن صلاحية "Clone Employee Task".
bool get canCloneEmployeeTasks =>
    userType == 'admin' ||
    employeePermissionNames.contains(cloneEmployeeTaskPermissionName);

/// اسم صلاحية إعدادات المخزون (يطابق name_en في الباك إند).
const String stockInventorySettingsPermissionName = 'Stock Inventory Settings';

/// اسم صلاحية تعديل المنتجات السريع داخل المخزون.
const String productQuickEditPermissionName = 'Product Quick Edit';

/// اسم صلاحية إدارة محادثات الدعم الفني.
const String technicalSupportPermissionName = 'Technical Support';

/// رقم صلاحية إعدادات المخزون في قائمة إنشاء/تعديل الموظف.
const int stockInventorySettingsPermissionId = 47;

/// رقم صلاحية تعديل المنتجات السريع.
const int productQuickEditPermissionId = 67;

/// رقم صلاحية إدارة محادثات الدعم الفني.
const int technicalSupportPermissionId = 49;

/// رقم صلاحية المخزون.
const int stockPermissionId = 16;

/// هل يحق للمستخدم الحالي فتح إعدادات المخزون؟
/// الأدمن دائماً، والموظف إذا معه صلاحية إعدادات المخزون أو صلاحية المخزون.
bool get canManageStockInventorySettings =>
    userType == 'admin' ||
    employeePermissions.contains(stockInventorySettingsPermissionId) ||
    employeePermissions.contains(stockPermissionId) ||
    employeePermissionNames.contains(stockInventorySettingsPermissionName);

bool get canQuickEditProducts =>
    userType == 'admin' ||
    employeePermissions.contains(productQuickEditPermissionId) ||
    employeePermissionNames.contains(productQuickEditPermissionName);

bool get canAccessStockScreen =>
    userType == 'admin' ||
    employeePermissions.contains(stockPermissionId) ||
    employeePermissionNames.contains('Stock') ||
    canQuickEditProducts;

bool get canManageTechnicalSupport =>
    userType == 'admin' ||
    employeePermissions.contains(technicalSupportPermissionId) ||
    employeePermissionNames.contains(technicalSupportPermissionName);

void syncSessionIdentity({
  String? type,
  String? name,
  List<int>? permissionIds,
  List<String>? permissionNamesEn,
  bool? canDelegatePermissions,
  List<String>? adminSections,
}) {
  final previousType = userType;
  final previousAdminSectionsRevision = AdminSectionPermissions.revision.value;
  final previousPermissionIds = List<int>.from(employeePermissions);
  final previousPermissionNames = List<String>.from(employeePermissionNames);
  final previousCanDelegate = employeeCanDelegatePermissions;

  if (type != null) {
    AdminSectionPermissions.sync(type, adminSections);
    userType = type;
    sessionUserType.value = type;
  }
  if (name != null) {
    userName = name;
  }
  if (permissionIds != null) {
    employeePermissions
      ..clear()
      ..addAll(permissionIds);
  }
  if (permissionNamesEn != null) {
    employeePermissionNames
      ..clear()
      ..addAll(permissionNamesEn);
  }
  if (canDelegatePermissions != null) {
    employeeCanDelegatePermissions = canDelegatePermissions;
  }

  final permissionsChanged =
      previousPermissionIds.length != employeePermissions.length ||
          !previousPermissionIds.every(employeePermissions.contains) ||
          previousPermissionNames.length != employeePermissionNames.length ||
          !previousPermissionNames.every(employeePermissionNames.contains);
  if (previousType != userType ||
      previousAdminSectionsRevision != AdminSectionPermissions.revision.value ||
      permissionsChanged ||
      previousCanDelegate != employeeCanDelegatePermissions) {
    sessionEpoch.value++;
  }
}

class InitialBindings implements Bindings {
  @override
  void dependencies() {
    AppDependencyRegistry.registerAll();
    if (PlatformRuntime.installed) return;
    _runAsyncSetup();
  }

  /// يكتمل إعداد بدء التشغيل قبل انتقال شاشة البداية.
  static Future<void> _runAsyncSetup() async {
    try {
      if (!kIsWeb &&
          !(isDesktopRuntime && DesktopWindowService.startedAsSecondaryWindow)) {
        await AppBootstrap.initializeMobile();
        if (!isDesktopRuntime) {
          await AppShortcutService.instance.initialize();
          await AppHomeWidgetService.instance.initialize();
        }
      }

      await initializeDateFormatting();
      debugPrint('[Startup] date formatting ready');

      try {
        debugPrint('[Startup] Supabase.initialize start');
        await Supabase.initialize(
          url: 'https://tigmezfjgepmzuefrogq.supabase.co',
          anonKey:
              'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRpZ21lemZqZ2VwbXp1ZWZyb2dxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTk1MzMxNzMsImV4cCI6MjA3NTEwOTE3M30.xaocus3WHvIjcgJdocAdJYippiBFGwzr4zFymlsIDbE',
        );
        debugPrint('[Startup] Supabase.initialize done');
      } catch (e) {
        debugPrint('[Startup] Supabase.initialize: $e');
      }

      try {
        debugPrint('[Startup] Supabase status check start');
        final response = await Supabase.instance.client
            .from('doctor_bike')
            .select('status')
            .limit(1)
            .maybeSingle()
            .timeout(const Duration(seconds: 6));
        supabase = response?['status'] == true;
        debugPrint('[Startup] Supabase status check done supabase=$supabase');
      } catch (e) {
        debugPrint('[Startup] Supabase status check failed: $e');
        supabase = true;
      }
    } catch (e, st) {
      debugPrint('[Startup] critical setup error: $e\n$st');
    } finally {
      AppStartup.markRemoteConfigReady();
      debugPrint('[Startup] remote config ready — splash may continue');
    }

    _runDeferredSetup();
  }

  static Future<void> _runDeferredSetup() async {
    try {
      await SessionService.hydrateToken();

      final userdata = await UserData.getSavedUser();
      if (userdata == null) {
        return;
      }

      employeePermissions
        ..clear()
        ..addAll(userdata.employeePermissions.map((p) => p.permissionId));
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

      if (userdata.user.type == 'admin') {
        if (!Get.isRegistered<AdminNotificationBadgeController>()) {
          Get.put(AdminNotificationBadgeController(), permanent: true);
        }
        Get.find<AdminNotificationBadgeController>().refresh();
      } else if (userdata.user.type == 'employee' &&
          !ImpersonationState.isAdminImpersonatingEmployee) {
        if (!Get.isRegistered<EmployeeNotificationBadgeController>()) {
          Get.put(EmployeeNotificationBadgeController(), permanent: true);
        }
        await Get.find<EmployeeNotificationBadgeController>().refresh();
        EmployeeWifiPresenceService.instance.start();
      }
      await NotificationFirebaseService.instance
          .syncFcmTokenToServer(source: 'app_resume');
      AppVersionTrackingService.instance.start();
      await AppVersionTrackingService.instance.sync(source: 'app_resume');

      if (userdata.user.type == 'employee' &&
          !ImpersonationState.isAdminImpersonatingEmployee) {
        EmployeeAttendancePersistentNotificationService.instance
            .initializeForEmployee()
            .catchError((Object e, StackTrace st) {
          debugPrint('[Startup] attendance notification error: $e\n$st');
        });
      } else if (ImpersonationState.isAdminImpersonatingEmployee) {
        await EmployeeWifiPresenceService.instance.stopNative();
        await EmployeeAttendancePersistentNotificationService.instance.stop(
          reason: 'admin_impersonation_startup',
        );
      }
    } catch (e, st) {
      debugPrint('[Startup] deferred setup error: $e\n$st');
    }
  }
}
