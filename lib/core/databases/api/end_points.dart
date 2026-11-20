// ignore_for_file: constant_identifier_names
import '../../../platform/tenant_scope.dart';

class EndPoints {
  /// يطابق مسار Laravel على الاستضافة: /api/...
  static String get baserUrl => PlatformRuntime.environment?.api ?? 'https://retail-platform.invalid/api/';
  static String get baserUrlForImage => PlatformRuntime.environment?.root.toString() ?? 'https://retail-platform.invalid/';

  /// صور المتجر القديم (.NET): المسارات النسبية `Images/Items/...` لا تُخزَّن على Laravel.
  static const String legacyStoreImageBaseUrl =
      'https://mjsall-001-site1.jtempurl.com/';

  static const String register = 'register';
  static const String sendCode = 'send/code';
  static const String forgotPassword = 'forgot-password';
  static const String resetPassword = 'reset-password';

  static const String verifyCode = 'verify/code';
  static const String login = 'login';
  static const String logout = 'logout';
  static const String changePassword = 'change/password';
  static const String updateProfile = 'update/profile';
  static const String me = 'me';
  static const String updateFcmToken = 'update/fcm-token';

  // employee Dashboard
  static const String employeeHomeData = 'employee/home/data';
  static const String payrollEmployees = 'payroll/employees';
  static const String payrollBoxes = 'payroll/boxes';
  static const String payrollPreview = 'payroll/preview';
  static const String payrollPay = 'payroll/pay';
  static const String payrollPeriods = 'payroll/periods';
  static String payrollPeriod(int id) => 'payroll/periods/$id';
  static const String payrollReport = 'payroll/report';
  static String payrollReceipt(int id) => 'payroll/receipts/$id';
  static const String employeePendingSalaryReceipts =
      'employee/payroll/receipts/pending';
  static const String employeeSalaryReceipts = 'employee/payroll/receipts';
  static String employeeSalaryReceipt(int id) =>
      'employee/payroll/receipts/$id';
  static String acknowledgeSalaryReceipt(int id) =>
      'employee/payroll/receipts/$id/acknowledge';
  static String disputeSalaryReceipt(int id) =>
      'employee/payroll/receipts/$id/dispute';
  static const String employeeSignatures = 'employee/signatures';
  static String employeeSignature(int id) => 'employee/signatures/$id';
  static const String employeeWifiPresence = 'employee/wifi-presence';
  static const String employeeMyAttendanceHistory =
      'employee/my/attendance/history';
  static const String changeEmployeeTaskToCompleted =
      'change/employee/task/to/completed';
  static const String changeSubEmployeeTaskToCompleted =
      'change/sub/employee/task/to/completed';
  static const String changeSubEmployeeOccurrenceTaskToCompleted =
      'change/sub/employee/occurrence/task/to/completed';
  static const String changeSubEmployeeTaskToPending =
      'change/sub/employee/task/to/pending';
  static const String changeSubEmployeeOccurrenceTaskToPending =
      'change/sub/employee/occurrence/task/to/pending';
  static const String changeSubEmployeeTaskToRejected =
      'change/sub/employee/task/to/rejected';
  static const String changeSubEmployeeOccurrenceTaskToRejected =
      'change/sub/employee/occurrence/task/to/rejected';
  static const String adminChangeSubEmployeeTaskToRejected =
      'admin/change/sub/employee/task/to/rejected';
  static const String adminChangeSubEmployeeOccurrenceTaskToRejected =
      'admin/change/sub/employee/occurrence/task/to/rejected';

  static const String addOvertimeOrder = 'employee/add/overtime/order';
  static const String addLoanOrder = 'employee/add/loan/order';

  static const String getMyOrders = 'employee/orders';
  static const String getAttendanceDetails = 'get/attendance/details';

  // admin dashboard
  static const String adminLogs = 'all/logs';
  static const String activitySummary = 'activity/summary';
  static const String adminHomeData = 'admin/home/page/data';
  static const String adminUiPreferences = 'admin/ui-preferences';

  static const String adminNotifications = 'admin/notifications';
  static const String adminNotificationCatalog = 'admin/notification-catalog';
  static const String adminNotificationPolicies = 'admin/notification-policies';
  static String adminNotificationPolicy(String type) =>
      'admin/notification-policies/$type';
  static String adminNotificationPolicyReset(String type) =>
      'admin/notification-policies/$type/reset';
  static const String adminNotificationSounds = 'admin/notification-sounds';
  static const String adminNotificationTemplates =
      'admin/notification-templates';
  static String adminNotificationTemplate(String type) =>
      'admin/notification-templates/$type';
  static const String adminNotificationSoundsManifest =
      'admin/notification-sounds-manifest';
  static const String adminNotificationDeviceSoundsSync =
      'admin/notification-device-sounds/sync';
  static const String adminNotificationDevices = 'admin/notification-devices';
  static const String adminNotificationDeliveries =
      'admin/notification-deliveries';
  static const String adminNotificationAudienceOptions =
      'admin/notification-audience-options';
  static const String adminNotificationEmployeeOptions =
      'admin/notification-employee-options';
  static const String adminManualEmployeeNotification =
      'admin/notifications/manual-employees';
  static const String adminNotificationAudits = 'admin/notification-audits';
  static String adminNotificationDeliveryRetry(int id) =>
      'admin/notification-deliveries/$id/retry';
  static String adminNotificationDeliveryEvent(int id) =>
      'admin/notifications/$id/delivery-event';
  static const String adminNotificationsUnreadCount =
      'admin/notifications/unread-count';
  static String adminNotificationMarkRead(int id) =>
      'admin/notifications/$id/read';
  static const String adminNotificationsMarkAllRead =
      'admin/notifications/mark-all-read';
  static String adminNotificationDelete(int id) => 'admin/notifications/$id';
  static const String adminDeviceToken = 'admin/device-token';
  static const String adminPasswordResetCodes = 'admin/password-reset-codes';

  static const String employeeNotifications = 'employee/notifications';
  static const String employeeNotificationsUnreadCount =
      'employee/notifications/unread-count';
  static String employeeNotificationMarkRead(int id) =>
      'employee/notifications/$id/read';
  static const String employeeNotificationsMarkAllRead =
      'employee/notifications/mark-all-read';
  static String employeeNotificationDelete(int id) =>
      'employee/notifications/$id';

  static const String employeeReminders = 'employee-reminders';
  static String employeeReminder(int id) => 'employee-reminders/$id';
  static String employeeReminderHistory(int id) =>
      'employee-reminders/$id/history';
  static const String employeeMyReminders = 'employee/reminders';
  static String employeeReminderDone(int id) => 'employee/reminders/$id/done';
  static String employeeReminderSnooze(int id) =>
      'employee/reminders/$id/snooze';
  static const String employeeSuggestions = 'employee/suggestions';
  static String employeeSuggestion(int id) => 'employee/suggestions/$id';
  static const String adminEmployeeSuggestions = 'admin/employee-suggestions';
  static String adminEmployeeSuggestion(int id) =>
      'admin/employee-suggestions/$id';
  static const String supportConversations = 'support/conversations';
  static const String supportConversationsUnreadCount =
      'support/conversations/unread-count';
  static String supportConversation(int id) => 'support/conversations/$id';
  static String supportConversationMessages(int id) =>
      'support/conversations/$id/messages';
  static String supportMessageReaction(int conversationId, int messageId) =>
      'support/conversations/$conversationId/messages/$messageId/reaction';
  static String supportConversationRead(int id) =>
      'support/conversations/$id/read';
  static String supportConversationTyping(int id) =>
      'support/conversations/$id/typing';
  static String supportConversationPresence(int id) =>
      'support/conversations/$id/presence';
  static String supportConversationStatus(int id) =>
      'support/conversations/$id/status';

  static const String notesUsers = 'notes/users';
  static const String notes = 'notes';
  static String note(int id) => 'notes/$id';
  static String noteAttachments(int id) => 'notes/$id/attachments';

  static const String smartTuyaUser = 'smart-home/tuya-user';
  static const String smartHomeBootstrap = 'smart-home/bootstrap';
  static const String smartHomeOwners = 'smart-home/owners';
  static const String smartHomes = 'smart-home/homes';
  static String smartHome(int id) => 'smart-home/homes/$id';
  static String smartHomeRooms(int homeId) => 'smart-home/homes/$homeId/rooms';
  static String smartRoom(int id) => 'smart-home/rooms/$id';
  static const String smartDevices = 'smart-home/devices';
  static const String smartDevicesRegister = 'smart-home/devices/register';
  static const String smartDevicesReorder = 'smart-home/devices/reorder';
  static String smartDevice(int id) => 'smart-home/devices/$id';
  static String smartDeviceLocation(int id) =>
      'smart-home/devices/$id/location';
  static String smartDeviceFunctions(int id) =>
      'smart-home/devices/$id/functions';
  static String smartDeviceFunction(int deviceId, int functionId) =>
      'smart-home/devices/$deviceId/functions/$functionId';
  static String smartDeviceSchedules(int deviceId) =>
      'smart-home/devices/$deviceId/schedules';
  static String smartDeviceSchedule(int deviceId, int scheduleId) =>
      'smart-home/devices/$deviceId/schedules/$scheduleId';
  static String smartDeviceStatus(int id) => 'smart-home/devices/$id/status';
  static String smartDevicePermissions(int id) =>
      'smart-home/devices/$id/permissions';
  static String smartEmployeeDevices(int employeeId) =>
      'smart-home/employees/$employeeId/devices';
  static String smartDeviceControlLog(int id) =>
      'smart-home/devices/$id/control-log';
  static const String smartHomeEventLogs = 'smart-home/event-logs';
  static const String smartScenes = 'smart-home/scenes';
  static String smartScene(int id) => 'smart-home/scenes/$id';
  static String smartSceneExecutions(int id) =>
      'smart-home/scenes/$id/executions';

  // banks (checks)
  static const String banks = 'banks';
  static const String banksFindOrCreate = 'banks/find-or-create';

  // debts section
  static const String totalDebtsWeOwe = 'total/debts/we/owe';
  static const String totalDebtsOwedToUs = 'total/debts/owed/to/us';
  static const String getDebtsOwedToUs = 'get/debts/owed/to/us';
  static const String getDebtsWeOwe = 'get/debts/we/owe';
  static const String personDebts = 'person/debts';
  static const String addDebt = 'add/debt';
  static const String getDebtsReports = 'get/debts/reports';

  // debt ledger
  static const String debtLedgerSummary = 'debt-ledger/summary';
  static const String debtLedgerPeople = 'debt-ledger/people';
  static const String debtLedgerPeoplePicker = 'debt-ledger/people-picker';
  static const String contactCategories = 'debt-ledger/categories';
  static String contactCategoryUpdate(int id) =>
      'debt-ledger/categories/$id/update';
  static String contactCategoryDelete(int id) =>
      'debt-ledger/categories/$id/delete';
  static const String debtLedgerPerson = 'debt-ledger/person';
  static const String debtLedgerPersonMeta = 'debt-ledger/person/meta';
  static const String debtLedgerPersonShareLink =
      'debt-ledger/person/share-link';
  static const String debtLedgerPersonArchive = 'debt-ledger/person/archive';
  static const String debtLedgerPersonDeleted = 'debt-ledger/person/deleted';
  static const String debtLedgerArchiveBulk =
      'debt-ledger/transactions/archive';
  static const String debtLedgerRestoreBulk =
      'debt-ledger/transactions/restore';
  static const String debtLedgerTransaction = 'debt-ledger/transaction';
  static String debtLedgerTransactionDetail(int id) =>
      'debt-ledger/transaction/$id';
  static String debtLedgerUpdateTransaction(int id) =>
      'debt-ledger/transaction/$id/update';
  static String debtLedgerArchiveTransaction(int id) =>
      'debt-ledger/transaction/$id/archive';
  static String debtLedgerDeleteTransaction(int id) =>
      'debt-ledger/transaction/$id/delete';
  static String debtLedgerTransactionActivity(int id) =>
      'debt-ledger/transaction/$id/activity';
  static const String debtLedgerPersonActivity = 'debt-ledger/person/activity';
  static const String debtLedgerPersonReport = 'debt-ledger/person/report';

  // employees section
  static const String createEmployee = 'create/employee';
  static const String paySalaryToEmployee = 'pay/employee/salary';
  static const String employees = 'employees';
  static const String suspendedEmployees = 'employees/suspended';
  static const String employeeWifiPresenceHistory =
      'admin/employees/wifi-presence/history';
  static String employeeWifiPresenceHistoryForEmployee(int employeeId) =>
      'admin/employees/wifi-presence/history?employee_id=$employeeId';
  static String adminImpersonateEmployee(int employeeId) =>
      'admin/impersonate-employee/$employeeId';
  static String employeeImpersonateEmployee(int employeeId) =>
      'employee/impersonate/$employeeId';

  static const String appSettings = 'app/settings';
  static const String appUpdateCheck = 'app/update-check';
  static const String appVersionSeen = 'app/version-seen';
  static const String appVersionReport = 'app/version-report';
  static const String databaseBackups = 'admin/database-backups';
  static String databaseBackupDownload(String filename) =>
      'admin/database-backups/${Uri.encodeComponent(filename)}/download';
  static const String attendanceSettings = 'admin/settings/attendance';
  static const String attendanceDevices = 'admin/attendance-devices';
  static String attendanceDeviceTestConnection(int id) =>
      'admin/attendance-devices/$id/test-connection';
  static String attendanceDeviceSyncUsers(int id) =>
      'admin/attendance-devices/$id/sync-users';
  static String attendanceDeviceSyncLogs(int id) =>
      'admin/attendance-devices/$id/sync-logs';
  static String attendanceDeviceUsers(int id) =>
      'admin/attendance-devices/$id/users';
  static String attendanceDeviceLogs(int id) =>
      'admin/attendance-devices/$id/logs';
  static const String fingerprintActivityLog = 'admin/fingerprint/activity-log';
  static const String workingTimes = 'working/times';
  static const String financialDues = 'financial/dues';
  static const String employeeFinancialDetails =
      'show/employee/financial/details';
  static String employeeAdvances(int employeeId) =>
      'employees/$employeeId/advances';
  static String createEmployeeAdvance(int employeeId) =>
      'employees/$employeeId/advances';
  static const String allPermissions = 'all/permissions';
  static const String updatePermissionGrantPolicy = 'permissions/grant-policy';
  static const String employeePermissions = 'employee/permissions';
  static String employeePermissionContext(int employeeId) =>
      'employees/$employeeId/permission-context';
  static String syncEmployeePermissions(int employeeId) =>
      'employees/$employeeId/permissions';
  static String employeePermissionDelegation(int employeeId) =>
      'admin/employees/$employeeId/permission-delegation';
  static const String qrGeneration = 'qr-generation';
  static const String qrHistory = 'qr-history';
  static const String employeeAttendanceHistory = 'employee/attendance/history';
  static const String weeklyOffAttendanceImportCandidates =
      'employee/attendance/weekly-off-import-candidates';
  static const String importWeeklyOffAttendanceDay =
      'employee/attendance/import-weekly-off-day';
  static String adminEmployeeManualCheckout(String employeeId) =>
      'admin/employees/$employeeId/attendance/manual-checkout';
  static String adminEmployeeUpdateAttendanceDay(String employeeId) =>
      'admin/employees/$employeeId/attendance/day';
  static const String attendanceOvertimeRequests =
      'employee/attendance/overtime-requests';
  static String approveAttendanceOvertimeRequest(int requestId) =>
      'employee/attendance/overtime-requests/$requestId/approve';
  static String rejectAttendanceOvertimeRequest(int requestId) =>
      'employee/attendance/overtime-requests/$requestId/reject';
  static const String employeeAttendanceReports = 'employee-attendance/reports';
  static const String editEmployee = 'edit/employee';
  static const String changeEmployeePassword = 'employee/change-password';
  static const String deleteEmployee = 'delete/employee';
  static const String suspendEmployee = 'suspend/employee';
  static const String restoreSuspendedEmployee = 'restore/suspended/employee';

  // admin users
  static const String adminUsers = 'admin/users';
  static String editAdminUser(int id) => 'admin/users/$id/edit';
  static String adminUserDevelopmentRole(int id) =>
      'admin/users/$id/development-role';
  static String deleteAdminUser(int id) => 'admin/users/$id/delete';
  static String toggleBlockAdminUser(int id) => 'admin/users/$id/toggle-block';
  static const String appDevelopmentMetadata = 'admin/app-development/metadata';
  static const String appDevelopmentTasks = 'admin/app-development/tasks';
  static String appDevelopmentTask(int id) => 'admin/app-development/tasks/$id';
  static String appDevelopmentTaskStatus(int id) =>
      'admin/app-development/tasks/$id/status';
  static String appDevelopmentTaskMessages(int id) =>
      'admin/app-development/tasks/$id/messages';
  static String appDevelopmentMessageReaction(int taskId, int messageId) =>
      'admin/app-development/tasks/$taskId/messages/$messageId/reaction';
  static const String qrScan = 'qr-scan';
  static const String overtimeOrders = 'employee/overtime/orders';
  static const String loanOrders = 'employee/loan/orders';
  static const String rejectEmployeeOrder = 'reject/employee/order';
  static const String approveEmployeeLoanOrder = 'approve/employee/loan/order';
  static const String cancelEmployeeLoanOrder = 'cancel/employee/loan/order';
  static const String editEmployeeLoanOrder = 'edit/employee/loan/order';
  static const String approveEmployeeOvertimeOrder =
      'approve/employee/overtime/order';
  static const String employeeLogs = 'employee/logs';
  static String employeeActivityLogs(int employeeId) =>
      'employees/$employeeId/activity-logs';
  static const String cancelLog = 'cancel/log';
  static const String employeeFinancialDataReport =
      'get/employee/financial/data/report';

  // employee points & rewards
  static const String employeePointsCategories = 'employees/points/categories';
  static String employeePointsAdd(int employeeId) =>
      'employees/$employeeId/points/add';
  static String employeePointsDeduct(int employeeId) =>
      'employees/$employeeId/points/deduct';
  static String employeePointsLogs(int employeeId) =>
      'employees/$employeeId/points/logs';
  static String employeePointsMonthlySummary(int employeeId) =>
      'employees/$employeeId/points/monthly-summary';

  static const String employeeRewardRules = 'employee-reward-rules';
  static String employeeRewardRule(int id) => 'employee-reward-rules/$id';

  // automatic point rules CRUD
  static const String employeePointRules = 'employee-point-rules';
  static String employeePointRule(int id) => 'employee-point-rules/$id';
  static const String employeePointRulesRun = 'employee-point-rules/run';
  static String employeePointRuleRun(int id) => 'employee-point-rules/$id/run';
  static String employeePointRuleOverrides(int employeeId) =>
      'employees/$employeeId/point-rule-overrides';
  static String employeePointRuleOverride(int employeeId, int overrideId) =>
      'employees/$employeeId/point-rule-overrides/$overrideId';

  // point categories CRUD
  static const String employeePointCategories = 'employee-point-categories';
  static String employeePointCategory(int id) =>
      'employee-point-categories/$id';

  // global points (admin)
  static const String globalEmployeePoints = 'employee-points/employees';
  static const String globalPointsReport = 'employee-points/reports';

  // tasks section
  static const String createEmployeeTask = 'create/employee/task';
  static const String editEmployeeTask = 'edit/employee/task';

  static const String getEmployeeTasks = 'employee/ongoing/tasks';
  static const String getCompletedTasks = 'employee/completed/tasks';
  static const String getCanceledTasks = 'employee/canceled/tasks';
  static const String exportFutureEmployeeTasks =
      'employee/tasks/export/future';
  static const String clearEmployeeTasksPreview =
      'employee/tasks/clear/preview';
  static const String clearEmployeeTasks = 'employee/tasks/clear';
  static const String sendEmployeeTaskReminder = 'employee/task/send-reminder';
  static const String cancelEmployeeTask = 'cancel/employee/task';
  static const String cancelEmployeeTaskWithRepetition =
      'cancel/employee/task/with/repetition';
  static const String showEmployeeTask = 'show/employee/task';
  static const String editEmployeeTaskImages =
      'employee/edit/employee/task/images';
  static const String editEmployeeOccurrenceSubTaskImages =
      'employee/edit/occurrence/sub/task/images';
  static const String editEmployeeOccurrenceTaskImages =
      'employee/edit/occurrence/task/images';
  static const String editEmployeeSubTaskImages =
      'employee/edit/employee/sub/task/images';

  static const String createEmployeeTaskV2 = 'create/employee/task/v2';
  static const String employeeTaskStart = 'employee/task/start';
  static const String employeeTaskSubmit = 'employee/task/submit';
  static const String employeeTaskApprove = 'employee/task/approve';
  static const String employeeTaskReject = 'employee/task/reject';
  static const String employeeTaskReopen = 'employee/task/reopen';
  static const String employeeTaskTimeline = 'employee/task/timeline';
  static const String employeeTaskPerformance = 'employee/task/performance';
  static const String convertEmployeeTaskToSpecial =
      'convert/employee/task/to/special';
  // special tasks
  static const String createSpecialTask = 'create/special/task';
  static const String getOngoingSpecialTasks = 'ongoing/special/tasks';
  static const String getNoDateSpecialTasks = 'no-date/special/tasks';
  static const String getCompletedSpecialTasks = 'completed/special/tasks';
  static const String changeSpecialTaskToCompleted =
      'change/special/task/to/completed';
  static const String showSpecialTask = 'show/special/task';
  static const String cancelSpecialTask = 'cancel/special/task';
  static const String cancelSpecialTaskWithRepetition =
      'cancel/special/task/with/repitition';
  static const String transferSpecialTask = 'transfer/special/task';
  static const String changeSubSpecialTaskToCompleted =
      'change/sub/special/task/to/completed';
  static const String changeSubSpecialTaskToPending =
      'change/sub/special/task/to/pending';
  static const String cancelSubSpecialTask = 'cancel/sub/special/task';
  static const String updateSpecialTask = 'update/special/task';
  static const String convertSpecialTaskToEmployee =
      'convert/special/task/to/employee';

  // Boxes
  static const String addBox = 'add/box';
  static const String getShownBoxes = 'get/shown/boxes';
  static const String getExpenseAvailableBoxes = 'expenses/available-boxes';
  static String expenseReportExport(String format) =>
      'expenses/report/export/$format';
  static const String getHiddenBoxes = 'get/hidden/boxes';
  static const String getBoxLogs = 'all/box/logs';
  static const String transferBoxBalance = 'transfer/box/balance';
  static const String showBox = 'show/box';
  static const String addBoxBalance = 'add/box/balance';
  static const String editBox = 'edit/box';
  static const String boxLogsReport = 'box/logs/report';
  static const String boxLogsData = 'box/logs/data';
  static const String deleteBox = 'delete/box';

  // check section
  static const String notCashedIncomingChecks =
      'general/checks/data/first/page';
  static const String addOutgoingCheck = 'add/outgoing/check';
  static const String addIncomingCheck = 'add/incoming/check';
  static const String addIncomingChecksBatch = 'add/incoming/checks/batch';
  static const String addOutgoingChecksBatch = 'add/outgoing/checks/batch';
  static const String checkNotificationRules = 'check-notification-rules';
  static String checkNotificationRule(int id) => 'check-notification-rules/$id';
  static const String checkNotificationOwner =
      'check-notification-rules/check-owner';
  static const String checkNotificationOwnerPhone =
      'check-notification-rules/check-owner-phone';

  static const String editOutgoingCheck = 'edit/outgoing/check';
  static const String editIncomingCheck = 'edit/incoming/check';

  static const String notCashedOutgoingChecks = 'not-cashed/outgoing/checks';
  static const String partiallyPaidOutgoingChecks =
      'partially-paid/outgoing/checks';
  static const String inComingChecks = 'not-cashed/incoming/checks';

  static const String cashedOutgoingChecks = 'cashed/to/person/outgoing/checks';
  static const String cashedIncomingChecks = 'cashed/to/person/incoming/checks';

  static const String archivedOutgoingChecks = 'archived/outgoing/checks';
  static const String archivedIncomingChecks = 'archived/incoming/checks';

  static const String cancelOutgoingCheck = 'cancel/an/outgoing/check';
  static const String cancelIncomingCheck = 'cancel/an/incoming/check';

  static const String cashOutgoingCheckToPerson =
      'cash/an/outgoing/check/to/person';
  static const String cashIncomingCheckToPerson =
      'cash/incoming/check/to/person';

  static const String cashOutgoingCheck = 'cash/an/outgoing/check';
  static const String cashIncomingCheck = 'cash/an/incoming/check';

  static const String returnOutgoingCheck = 'return/an/outgoing/check';
  static const String returnIncomingCheck = 'return/an/incoming/check';

  static const String all_customers = 'all/customers';
  static const String all_sellers = 'all/sellers';

  static const String chashIncomingCheckToBox = 'cash/incoming/check/to/box';
  static const String chashOutgoingCheckToBox = 'cash/outgoing/check/from/box';
  static const String partialSettleOutgoingCheck =
      'outgoing/checks/partial-settlement';
  static const String updateOutgoingCheckSchedule =
      'outgoing/checks/update-schedule';

  static const String deleteIncomingCheck = 'delete/incoming/check';
  static const String deleteOutgoingCheck = 'delete/outgoing/check';

  // stock
  static const String getProductsList = 'get/products/list';
  static const String getDeletedProducts = 'get/deleted/products';
  static const String productCostPrice = 'product/inventory/revalue';
  static const String productInventoryInitializeCost =
      'product/inventory/initialize-cost';
  static const String productMissingSalesCost =
      'product/inventory/missing-sales-cost';
  static const String productInitializeSalesCost =
      'product/inventory/initialize-sales-cost';
  static const String exportProductsCsv = 'products/export-csv';
  static const String quickEditProducts = 'products/quick-edit';
  static const String quickEditProductsUpdate = 'products/quick-edit/update';
  static const String quickEditProductsPrice = 'products/quick-edit/price';
  static const String quickEditProductsMark = 'products/quick-edit/mark';
  static const String productsImagesZipExports = 'products/images-zip-exports';
  static const String listProductsImagesZipExports =
      'products/images-zip-exports';
  static const String latestProductsImagesZipExport =
      'products/images-zip-exports/latest';
  static String productsImagesZipExport(String id) =>
      'products/images-zip-exports/$id';
  static String productsImagesZipExportDownload(String id) =>
      'products/images-zip-exports/$id/download';
  static String productsImagesZipExportDelete(String id) =>
      'products/images-zip-exports/$id';
  static const String previewImportProductsCsv = 'products/import-csv/preview';
  static const String importProductsCsv = 'products/import-csv';
  static const String productSizeOptions = 'get/product/size-options';
  static const String stockSizeOptionPresets = 'stock/size-option-presets';
  static const String getUnarchivedCloseouts = 'get/unarchived/closeouts';
  static const String getAllCombinations = 'get/all/combinations';
  static const String getProductDetails = 'get/product/details';
  static const String archiveCloseout = 'archive/closeout';
  static const String addProductToCloseouts = 'add/product/to/closeouts';
  static const String getArchivedCloseouts = 'get/archived/closeouts';
  static const String getCategories = 'get/all/subcategories';
  static const String getProjects = 'get/all/projects';
  static const String searchProducts = 'search/products/by/name';
  static const String productTagsList = 'product/tags';
  static const String productTagsCreate = 'product/tags';
  static const String productTagsUpdate = 'product/tags/update';
  static const String productTagsDeactivate = 'product/tags/deactivate';
  static const String productTagsAttach = 'product/tags/attach';
  static const String productTagsDetach = 'product/tags/detach';
  static const String productsByTag = 'products/by/tag';
  static const String storeSectionsList = 'store/sections';
  static const String storeSectionsCreate = 'store/sections';
  static const String storeSectionsUpdate = 'store/sections/update';
  static const String storeSectionsDeactivate = 'store/sections/deactivate';
  static const String storeSectionsDelete = 'store/sections/delete';
  static const String productsByLocation = 'products/by/location';
  static const String productsLocationMove = 'products/location/move';
  static const String productsLocationSwap = 'products/location/swap';
  static const String addCombination = 'add/combination';

  static const String offerPackages = 'offer/packages';
  static const String offerPackagesShow = 'offer/packages/show';
  static const String offerPackagesUpdate = 'offer/packages/update';
  static const String offerPackagesDelete = 'offer/packages/delete';
  static const String offerPackagesForSale = 'offer/packages/for-sale';

  /// نفس حقول صفحة اختبار Laravel: multipart + save_scope
  static const String createProductFull = 'create/product';
  static const String updateProductFull = 'update/product/full';
  static const String deleteProducts = 'delete/products';
  static const String productStockAdjust = 'product/stock/adjust';
  static const String productStockMovements = 'product/stock/movements';
  static const String negativeProductStock = 'product/stock/negative';
  static const String productAssemblyRecipes = 'product/assembly/recipes';
  static const String productAssemblyOperations = 'product/assembly/operations';
  static const String productAssemblyProducts = 'product/assembly/products';
  static const String productAssemblyExecute = 'product/assembly/execute';
  static const String productAssemblyDisassemble =
      'product/assembly/disassemble';

  // sales
  static const String allProducts = 'all/products';
  static const String productPasteSuggestions = 'products/paste-suggestions';
  static const String productPasteAlias = 'products/paste-alias';
  static const String productOcrText = 'products/ocr-text';
  static const String personProductSettings = 'person-product-settings';
  static const String deletePersonProductSetting =
      'person-product-settings/delete';
  static const String personProfile = 'person/profile';
  static const String personProfileProductHistory =
      'person/profile/product-history';
  static const String updateProductRetailPrice = 'product/retail-price';
  static const String categories = 'get/all/categories';
  static const String sub_categories = 'get/all/subcategories';

  static const String getInstantSaleInvoice = 'get/instant/sale/invoice';

  static const String createProfitSale = 'create/profit/sale';
  static const String allProfitSales = 'all/profit/sales';
  static const String showProfitSale = 'show/profit/sale';
  static const String editProfitSale = 'edit/profit/sale';
  static const String cancelProfitSale = 'cancel/profit/sale';

  static const String createInstantSale = 'create/instant/sale';
  // offer_package_id supported on createInstantSale
  static const String editInstantSale = 'edit/instant/sale';
  static const String cancelInstantSale = 'cancel/instant/sale';
  static const String allInstantSales = 'all/instant/sales';
  static const String instantSaleCustomerProductPrices =
      'instant/sale/customer-product-prices';
  static const String salesReturnPeople = 'sales/returns/people';
  static const String salesReturnAvailableItems =
      'sales/returns/available-items';
  static const String salesReturns = 'sales/returns';
  static const String salesReturn = 'sales/return';
  static const String salesReturnCancel = 'sales/return/cancel';

  static const String suspendedInstantSales = 'suspended/instant/sales';
  static const String suspendedInstantSalesCount =
      'suspended/instant/sales/count';
  static const String suspendedInstantSale = 'suspended/instant/sale';
  static const String suspendedInstantSaleNote = 'suspended/instant/sale/note';
  static const String suspendedInstantSaleComplete =
      'suspended/instant/sale/complete';
  static const String suspendedInstantSaleCancel =
      'suspended/instant/sale/cancel';

  static const String salesOrders = 'sales/orders';
  static const String onlineStoreBase = 'online-store';
  static const String onlineStoreDashboard = '$onlineStoreBase/dashboard';
  static const String onlineStoreReports = '$onlineStoreBase/reports';
  static const String onlineStoreListings = '$onlineStoreBase/listings';
  static const String onlineStoreCategories = '$onlineStoreBase/categories';
  static const String onlineStoreHomeSections =
      '$onlineStoreBase/home-sections';
  static const String onlineStoreBanners = '$onlineStoreBase/banners';
  static const String onlineStorePopupCampaigns =
      '$onlineStoreBase/popup-campaigns';
  static const String onlineStoreNotificationBroadcasts =
      '$onlineStoreBase/notification-broadcasts';
  static const String onlineStoreContentImages =
      '$onlineStoreBase/content-images';
  static const String onlineStorePromotions = '$onlineStoreBase/promotions';
  static const String onlineStoreCoupons = '$onlineStoreBase/coupons';
  static const String onlineStorePricingPreview =
      '$onlineStoreBase/pricing/preview';
  static const String onlineStoreAccounts = '$onlineStoreBase/accounts';
  static const String onlineStoreAccountLinks =
      '$onlineStoreBase/account-links';
  static const String onlineStoreReviews = '$onlineStoreBase/reviews';
  static const String onlineStoreSettings = '$onlineStoreBase/settings';
  static const String onlineStoreAuditEvents = '$onlineStoreBase/audit-events';
  static const String salesSettings = 'sales/settings';
  static const String manageDeliveryCompanies = 'sales/delivery-companies';
  static const String deliveryCompanyAccounts =
      'sales/delivery-company-accounts';
  static const String deliveryCompanyAccount = 'sales/delivery-company-account';
  static const String settleDeliveryCompanyAccount =
      'sales/delivery-company-account/settle';
  static const String salesOrder = 'sales/order';
  static const String salesOrderCheckStock = 'sales/order/check-stock';
  static const String salesOrderStockAvailability =
      'sales/order/stock-availability';
  static const String salesOrderUpdate = 'sales/order/update';
  static const String salesOrderConfirm = 'sales/order/confirm';
  static const String salesOrderReady = 'sales/order/ready';
  static const String salesOrderCancel = 'sales/order/cancel';
  static const String salesOrderDelete = 'sales/order/delete';
  static const String salesOrderDeletePreview = 'sales/order/delete-preview';
  static const String salesOrderNote = 'sales/order/note';
  static const String salesOrderRevert = 'sales/order/revert';
  static const String salesOrderPostpone = 'sales/order/postpone';
  static const String salesOrderHandover = 'sales/order/handover';
  static const String salesOrderDeliver = 'sales/order/deliver';
  static const String salesOrderSettle = 'sales/order/settle';
  static const String salesOrderArchive = 'sales/order/archive';
  static const String salesOrderMedia = 'sales/order/media';
  static const String salesOrderPartialDeliver = 'sales/order/partial-deliver';
  static const String salesOrderFollowUp = 'sales/order/follow-up';
  static const String salesOrderPartialReturn = 'sales/order/partial-return';
  static const String salesOrderAlternativeReturn =
      'sales/order/alternative-return';
  static const String salesOrderMarkStuck = 'sales/order/mark-stuck';
  static const String salesOrderResolveStuck = 'sales/order/resolve-stuck';
  static const String salesOrdersBulkStatus = 'sales/orders/bulk-status';
  static const String salesOrdersPurgePreview = 'sales/orders/purge/preview';
  static const String salesOrdersPurge = 'sales/orders/purge';
  static const String salesOrdersPurgeBackups = 'sales/orders/purge/backups';
  static const String salesOrderStatement = 'sales/order/statement';
  static const String partnerAddresses = 'partner/addresses';
  static const String partnerAddress = 'partner/address';
  static const String partnerAddressUpdate = 'partner/address/update';
  static const String partnerAddressDelete = 'partner/address/delete';
  static const String cities = 'cities';
  static const String deliveryCompanies = 'delivery/companies';
  static const String shiplyAddressOptions = 'shiply/address-options';
  static const String shiplyCalculateDeliveryFee =
      'shiply/calculate-delivery-fee';
  static const String shiplyPrintParcel = 'shiply/print-parcel';

  static const String salesDailySessionCurrent = 'sales/daily-session/current';
  static const String salesDailySessionOpen = 'sales/daily-session/open';
  static const String salesDailySessions = 'sales/daily-sessions';
  static const String salesDailySessionsOpen = 'sales/daily-sessions/open';
  static const String salesDailySessionsTodayOverview =
      'sales/daily-sessions/today-overview';
  static String salesDailySessionDetail(int sessionId) =>
      'sales/daily-sessions/$sessionId';
  static String salesDailySessionClosePayload(int sessionId) =>
      'sales/daily-sessions/$sessionId/close-payload';
  static const String salesDailyClosingRequest = 'sales/daily-closing/request';
  static const String salesDailyClosingPending = 'sales/daily-closing/pending';
  static const String salesDailyClosingDirect = 'sales/daily-closing/direct';
  static const String salesDailyClosingApprove = 'sales/daily-closing/approve';
  static const String salesDailyClosingReject = 'sales/daily-closing/reject';
  static const String salesDailyClosingCorrectTransfer =
      'sales/daily-closing/correct-transfer';
  static const String salesDailyReopenRequest = 'sales/daily-reopen/request';
  static const String salesDailyReopenPending = 'sales/daily-reopen/pending';
  static const String salesDailyReopenApprove = 'sales/daily-reopen/approve';
  static const String salesDailyReopenReject = 'sales/daily-reopen/reject';
  static const String salesCancellationRequest = 'sales/cancellation/request';
  static const String salesCancellationPending = 'sales/cancellation/pending';
  static const String salesCancellationApprove = 'sales/cancellation/approve';
  static const String salesCancellationReject = 'sales/cancellation/reject';

  // general data list
  static const String createPerson = 'create/person';
  static const String editPerson = 'edit/person';
  static const String showPerson = 'show/person';

  static const String deletePerson = 'delete/person';

  static const String mainPageCustomers = 'main/page/customers';
  static const String mainPageSellers = 'main/page/sellers';
  static const String mainPageInComplete = 'main/page/incomplete/persons';

  // financial affairs
  // assets
  static const String addNewAsset = 'add/asset';
  static const String editAsset = 'edit/asset';
  static const String depreciateAssets = 'depreciate/all/assets';
  static const String depreciationPreview = 'assets/depreciation/preview';
  static const String assetsDetails = 'show/asset';
  static const String getAllAssets = 'get/all/assets';
  static const String getAssetsLogs = 'get/all/asset/logs';
  static const String getAllTreasuries = 'get/all/treasuries';
  static const String getFilePapers = 'file/papers';
  static const String deleteAsset = 'delete/asset';
  static const String getAssetsLogsReport = 'get/all/asset/logs/report';
  static const String depreciateOneAsset = 'depreciate/one/asset';

  // expenses
  static const String getAllExpenses = 'get/all/expenses';
  static const String getAllDestructions = 'get/all/destructions';
  static const String addDestruction = 'store/destruction';
  static const String addDestructionsBatch = 'store/destructions/batch';
  static const String editDestruction = 'edit/destruction';
  static const String destructionCostLayers = 'destructions/cost-layers';
  static const String addExpense = 'store/expense';
  static const String editExpense = 'edit/expense';
  static const String showExpense = 'show/expense';

  // papers
  static const String getAllPapers = 'get/all/papers';
  static const String getAllPictures = 'get/all/pictures';
  static const String cancelPaper = 'cancel/paper';
  static const String deletePicture = 'delete/picture';
  static const String addPicture = 'store/picture';
  static const String editPicture = 'edit/picture';
  static const String addPaper = 'store/paper';
  static const String editPaper = 'edit/paper';
  static const String storeTreasury = 'store/treasury';
  static const String storeFileBox = 'store/file-box';
  static const String storeFile = 'store/file';
  static const String getAllFiles = 'get/all/files';
  static const String deleteFile = 'delete/file';
  static const String deleteFileBox = 'cancel/file-box';
  static const String deleteTreasury = 'cancel/treasury';

  // projects
  static const String ongoingProjects = 'ongoing/project';
  static const String completedProjects = 'completed/project';
  static const String createProject = 'create/project';
  static const String editProject = 'edit/project';
  static const String showProject = 'show/project';
  static const String addProductToProject = 'add/product/to/project';
  static const String completeProject = 'complete/a/project';
  static const String projectSales = 'project/sales';
  static const String getProjectExpenses = 'get/project/expenses';
  static const String addProjectExpense = 'add/project/expense';

  // report information
  static const String adminSalesReport = 'admin/reports/sales';
  static const String salesAccountingReport = 'admin/accounting-reports/sales';
  static const String financialAccountingReports = 'admin/accounting-reports';
  static const String adminReportsData = 'admin/reports/data';
  static const String adminReportsAnalytics = 'admin/reports/analytics';
  static const String adminReportsPeople = 'admin/reports/people';
  static const String getAllReportInformation = 'get/all/report/information';
  static const String getReportByType = 'get/reprot/by/type';

  // payment
  static const String addTransaction = 'add/transaction';

  // maintenance
  static const String addMaintenance = 'add/maintenance';
  static const String changeMaintenanceStatus = 'change/maintenance/status';
  static const String getNewMaintenances = 'get/new/maintenances';
  static const String getOngoingMaintenances = 'get/ongoing/maintenances';
  static const String getReadyMaintenances = 'get/ready/maintenances';
  static const String getDeliveredMaintenances = 'get/delivered/maintenances';
  static const String getArchivedMaintenances = 'get/archived/maintenances';
  static const String showMaintenance = 'show/maintenance';
  static const String deleteMaintenance = 'delete/maintenance';
  static const String maintenanceSyncProducts = 'maintenance/sync/products';
  static const String maintenanceDeliver = 'maintenance/deliver';
  static const String maintenancePayment = 'maintenance/payment';
  static const String maintenanceActivityLog = 'maintenance/activity-log';
  static const String maintenanceInvoice = 'maintenance/invoice';
  static const String maintenanceServices = 'maintenance/services';
  static const String maintenanceServicesSearch = 'maintenance/services/search';
  static String maintenanceService(int id) => 'maintenance/services/$id';
  static const String maintenanceDailySessionCurrent =
      'maintenance/daily-session/current';
  static const String maintenanceDailySessionOpen =
      'maintenance/daily-session/open';
  static const String maintenanceDailySessionsOpen =
      'maintenance/daily-sessions/open';
  static const String maintenanceDailySessions = 'maintenance/daily-sessions';
  static String maintenanceDailySessionDetail(int sessionId) =>
      'maintenance/daily-sessions/$sessionId';
  static const String maintenanceDailySessionRequestClosing =
      'maintenance/daily-session/request-closing';
  static const String maintenanceDailyClosingPending =
      'maintenance/daily-closing/pending';
  static const String maintenanceDailyClosingDirect =
      'maintenance/daily-closing/direct';
  static const String maintenanceDailyClosingApprove =
      'maintenance/daily-closing/approve';
  static const String maintenanceDailyClosingReject =
      'maintenance/daily-closing/reject';

  // goals
  static const String getAllGoals = 'get/all/goals';
  static const String addGoal = 'add/goal';
  static const String editGoal = 'edit/goal';
  static const String shareGoal = 'share/goal';
  static const String showGoal = 'show/goal';
  static const String deleteGoal = 'delete/goal';
  static const String transferGoal = 'transfer/goal';
  static const String cancelGoal = 'cancel/goal';

  // followups
  static const String addFollowup = 'add/followup';
  static const String updateFollowup = 'update/followup';
  static const String showFollowup = 'show/followup';
  static const String storeCustomer = 'followup/store/customer';
  static const String cancelFollowup = 'cancel/followup';
  static const String deleteFollowup = 'delete/followup';
  static const String getInitialFollowups = 'get/initial/followups';
  static const String getInformPersonFollowups = 'get/inform/person/followups';
  static const String getFinishAndAgreementFollowups =
      'get/finish/and/agreement/followups';
  static const String getArchivedFollowups = 'get/archived/followups';
  static const String getDeliveredFollowups = 'get/delivered/followups';
  static const String getCanceledFollowups = 'canceled/followup';
  static const String getDeletedFollowups = 'get/deleted/followups';

  // bills
  static const String addBill = 'add/bill';
  static const String purchaseUpdateDraft = 'purchase/update-draft';
  static const String purchaseDeleteDraft = 'purchase/delete-draft';
  static const String purchasePurge = 'purchase/purge';
  static const String purchaseReceive = 'purchase/receive';
  static const String purchaseQuickCreateOptions =
      'purchase/products/quick-create-options';
  static const String purchaseQuickCreateProduct =
      'purchase/products/quick-create';
  static const String purchaseCreateProductFull =
      'purchase/products/create-full';
  static const String purchaseFinalize = 'purchase/finalize';
  static const String purchasePayment = 'purchase/payment';
  static const String purchaseAccountPayment = 'purchase/account/payment';
  static const String purchaseAccountOpenBills = 'purchase/account/open-bills';
  static const String purchaseAmanatPurchase = 'purchase/amanat/purchase';
  static const String purchaseAmanatReturn = 'purchase/amanat/return';
  static const String purchaseIssueResolve = 'purchase/issue/resolve';
  static const String purchaseTimeline = 'purchase/timeline';
  static const String purchaseAttachments = 'purchase/attachments';
  static const String purchasePriceIntelligence = 'purchase/price-intelligence';
  static const String purchaseAmanatIndex = 'purchase/amanat';
  static const String purchaseDiscrepancies = 'purchase/discrepancies';
  static const String addBillQuantity = 'add/quantity/bill';
  static const String addReturnPurchase = 'add/return/purchase';
  static const String getBillDetails = 'get/bill/details';
  static const String billReport = 'bill/report';
  static const String unfinishedBills = 'unfinished/bills';
  static const String archivedBills = 'archived/bills';
  static const String finishedBills = 'finished/bills';
  static const String unmatchedBills = 'unmatched/bills';
  static const String securitiesBills = 'securities/bills';
  static const String getPendingReturnPurchases =
      'get/pending/return/purchases';
  static const String getDeliveredReturnPurchases =
      'get/delivered/return/purchases';
  static const String cancelBill = 'cancel/bill';
  static const String changeProductStatus = 'change/product/status';
  static const String purchaseNewPrice = 'purchase/new/price';
  static const String deliverOneProduct = 'deliver/one/product';
  static const String purchaseExtraProducts = 'purchase/extra/products';
  static const String changeReturnPurchaseToDelivered =
      'change/return/purchase/to/delivered';

  // product developments
  static const String getAllProductDevelopments =
      'get/all/product/developments';
  static const String createProductDevelopment = 'create/product/development';
  static const String updateProductDevelopment =
      'update/product/development/step';
  static const String deleteProductDevelopment = 'delete/product/development';

  // category management (admin CRUD)
  static const String getAllCategoriesManagement = 'admin/categories';
  static const String storeCategoryAdmin = 'admin/category/store';
  static const String updateCategoryAdmin = 'admin/category/update';
  static const String toggleCategoryStatusAdmin =
      'admin/category/toggle-status';
  static const String getSubCategoriesByCategory =
      'admin/subcategories/by-category';
  static const String storeSubCategoryAdmin = 'admin/subcategory/store';
  static const String updateSubCategoryAdmin = 'admin/subcategory/update';
  static const String toggleSubCategoryStatusAdmin =
      'admin/subcategory/toggle-status';
}

class ApiKey {
  static const String ar = 'ar';
  static const String en = 'en';
  static const String status = 'status';
  static const String data = 'data';
  static const String id = 'id';
  static const String name = 'name';
  static const String email = 'email';
  static const String email_verified_at = 'email_verified_at';
  static const String phone = 'phone';
  static const String sub_phone = 'sub_phone';
  static const String city = 'city';
  static const String address = 'address';
  static const String created_at = 'created_at';
  static const String updated_at = 'updated_at';
  static const String type = 'type';
  static const String debts = 'debts';
  static const String total_debts_we_owe = 'total_debts_we_owe';
  static const String total_debts_owed_to_us = 'total_debts_owed_to_us';
  static const String customer_id = 'customer_id';
  static const String customer_name = 'customer_name';
  static const String customer_is_canceled = 'customer_is_canceled';
  static const String due_date = 'due_date';
  static const String total = 'total';
  static const String receipt_image = 'receipt_image';
  static const String notes = 'notes';
  static const String recipet_images_path = 'recipet_images_path';
  static const String debt_type = 'debt_type';
  static const String debt_created_at = 'debt_created_at';
  static const String customer_balance = 'customer_balance';
  static const String is_canceled_customer = 'is_canceled_customer';
  static const String customer_debts = 'customer_debts';
  static const String items = 'items';
  static const String employee_name = 'employee_name';
  static const String hour_work_price = 'hour_work_price';
  static const String points = 'points';
  static const String employee_img = 'employee_img';
  static const String employee_photo = 'employee_photo';
  static const String user_name = 'user_name';
  static const String start_work_time = 'start_work_time';
  static const String end_work_time = 'end_work_time';
  static const String number_of_work_hours = 'number_of_work_hours';
  static const String working_times = 'working_times';
  static const String salary = 'salary';
  static const String financial_dues = 'financial_dues';
  static const String employee_id = 'employee_id';
  static const String total_work_hours = 'total_work_hours';
  static const String financial_details = 'financial_details';
  static const String employee_details = 'employee_details';
  static const String overtime_work_price = 'overtime_work_price';
  static const String weekly_days_off = 'weekly_days_off';
  static const String document_img = 'document_img';
  static const String permissions = 'permissions';
  static const String permission_id = 'permission_id';
  static const String permission_name = 'permission_name';
  static const String permission_name_en = 'permission_name_en';
  static const String qr_image_url = 'qr_image_url';
  static const String code_text = 'code_text';
  static const String employee_permissions = 'employee_permissions';
  static const String employee = 'employee';
  static const String fcm_token = 'fcm_token';
  static const String task_name = 'task_name';
  static const String start_time = 'start_time';
  static const String end_time = 'end_time';
  static const String is_canceled = 'is_canceled';
  static const String admin_img = 'admin_img';
  static const String audio = 'audio';
  static const String task_id = 'task_id';
  static const String description = 'description';
  static const String not_shown_for_employee = 'not_shown_for_employee';
  static const String is_forced_to_upload_img = 'is_forced_to_upload_img';
  static const String proof_media_type = 'proof_media_type';
  static const String task_recurrence = 'task_recurrence';
  static const String task_recurrence_time = 'task_recurrence_time';
  static const String sub_tasks = 'sub_tasks';
  static const String sub_id = 'sub_id';
  static const String sub_name = 'sub_name';
  static const String sub_description = 'sub_description';
  static const String sub_status = 'sub_status';
  static const String sub_admin_img = 'sub_admin_img';
  static const String subtask_admin_img_path = 'subtask_admin_img_path';
  static const String employee_images_path = 'employee_images_path';
  static const String employees = 'employees';
  static const String admins = 'admins';
  static const String is_blocked = 'is_blocked';
  static const String is_online = 'is_online';
  static const String active_sessions_count = 'active_sessions_count';
  static const String start_date = 'start_date';
  static const String end_date = 'end_date';
  static const String ongoing_tasks = 'ongoing_tasks';
  static const String completed_tasks = 'completed_tasks';
  static const String canceled_tasks = 'canceled_tasks';
  static const String no_date_tasks = 'no_date_tasks';

  static const String stores = 'stores';
  static const String sellers = 'sellers';
  static const String package_id = 'package_id';
  static const String seller_type_id = 'seller_type_id';
  static const String seller_status = 'seller_status';
  static const String last_session = 'last_session';
  static const String subscription_details = 'subscription_details';
  static const String push_notifications_enabled = 'push_notifications_enabled';
  static const String is_seller = 'is_seller';
  static const String fullname = 'fullname';
  static const String seller_type_ar_description = 'seller_type_ar_description';
  static const String seller_type_en_description = 'seller_type_en_description';
  static const String products = 'products';
  static const String excluded_products = 'excluded_products';
  static const String price_before_discount = 'price_before_discount';
  static const String price_after_discount = 'price_after_discount';
  static const String discount_amount = 'discount_amount';
  static const String branches = 'branches';
  static const String notifications = 'notifications';
  static const String is_viewed = 'is_viewed';
  static const String viewed_at = 'viewed_at';
  static const String previous_state = 'previous_state';
  static const String current_state = 'current_state';
  static const String favorite_offers = 'favorite offers';
  static const String favorite_stores = 'favorite stores';
  static const String offer_id = 'offer_id';
  static const String price = 'price';
  static const String is_excluded_from_discount = 'is_excluded_from_discount';
  static const String discount = 'discount';
  static const String pending_requests = 'pending_requests';
  static const String paid_requests = 'paid_requests';
  static const String amount = 'amount';
  static const String subscription_id = 'subscription_id';
  static const String quantity = 'quantity';
  static const String product_id = 'product_id';
  static const String product = 'product';
  static const String offer = 'offer';
  static const String total_before_discount = 'total_before_discount';
  static const String total_after_discount = 'total_after_discount';
  static const String total_discount_amount = 'total_discount_amount';
  static const String amount_after_discount = 'amount_after_discount';
  static const String period_in_months = 'period_in_months';
  static const String expiry_date = 'expiry_date';
  static const String expires_at = 'expires_at';
  static const String package = 'package';
  static const String user = 'user';
  static const String body = 'body';
  static const String parent_id = 'parent_id';
  static const String responses = 'responses';
  static const String pivot = 'pivot';
  static const String name_ar = 'name_ar';
  static const String city_id = 'city_id';
  static const String requests = 'requests';
  static const String image = 'image';
}
