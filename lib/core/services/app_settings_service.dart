import 'package:get/get.dart';
import 'package:dio/dio.dart' as dio;

import '../databases/api/api_consumer.dart';
import '../databases/api/dio_consumer.dart';
import '../databases/api/end_points.dart';
import 'final_classes.dart';
import '../../platform/tenant_scope.dart';

/// Cached app-wide settings from the API (e.g. default subtask bonus points).
class AppSettingsService {
  AppSettingsService._();
  final _storage = FinalClasses.getStorage;
  final _lease = PlatformRuntime.lease;

  static final AppSettingsService _legacy = AppSettingsService._();
  static AppSettingsService get instance => PlatformRuntime.installed
      ? PlatformRuntime.scoped('app-settings', AppSettingsService._) : _legacy;

  static const _cacheKey = 'app_settings_subtask_bonus_default';
  static const _fabCacheKey = 'app_settings_admin_fab_options';
  static const _employeeAllowedWifiSsidsCacheKey =
      'app_settings_employee_allowed_wifi_ssids';
  static const _passwordResetOtpDeliveryMethodCacheKey =
      'app_settings_password_reset_otp_delivery_method';
  static const _salesVarianceCacheKey =
      'app_settings_sales_daily_variance_alert_threshold';
  static const _salesMaxFloatCacheKey = 'app_settings_sales_daily_max_float';
  static const _inventoryCostingMethodCacheKey =
      'app_settings_inventory_costing_method';
  static const _pendingClosingPromptCacheKey =
      'app_settings_admin_pending_closing_prompt_enabled';
  static const defaultAdminFabOptions = <String>{
    'newInvoice',
    'newEmployee',
    'newExpense',
    'newCustomer',
  };
  static const allAdminFabOptions = <String>{
    ...defaultAdminFabOptions,
    'createNewEmployeeTask',
    'addNewPrivateTask',
    'newSalesInvoice',
    'newCashProfit',
    'newMaintenance',
    'newFollowUp',
    'newProduct',
  };

  final RxInt subtaskBonusDefault = 5.obs;
  final RxSet<String> adminFabOptions = <String>{...defaultAdminFabOptions}.obs;
  final RxString employeeAllowedWifiSsids = ''.obs;
  final RxString passwordResetOtpDeliveryMethod = 'email'.obs;
  final RxDouble salesDailyVarianceAlertThreshold = 50.0.obs;
  final RxMap<String, double> salesDailyMaxFloat = <String, double>{
    'شيكل': 500,
    'دولار': 200,
    'دينار': 200,
  }.obs;
  final RxBool shiplyEnabled = true.obs;
  final RxBool shiplyIsTestMode = true.obs;
  final RxString inventoryCostingMethod = 'fifo'.obs;
  final RxString inventoryCostingMethodEffectiveFrom = ''.obs;
  final RxBool adminPendingClosingPromptEnabled = true.obs;
  bool _loaded = false;

  ApiConsumer? get _api =>
      (!PlatformRuntime.installed || PlatformRuntime.valid(_lease)) && Get.isRegistered<DioConsumer>() ? Get.find<DioConsumer>() : null;

  Future<void>? _loading;
  Future<void>? _forced;

  Future<void> ensureLoaded({bool force = false}) {
    if (_forced != null) return _forced!;
    final pending = _loading;
    if (force) {
      // A manual refresh must not be satisfied by the bootstrap snapshot.
      return _forced = (pending ?? Future<void>.value())
          .then((_) => _load(true))
          .whenComplete(() => _forced = null);
    }
    if (pending != null) return pending;
    if (_loaded) return Future<void>.value();
    return _loading = _load(false).whenComplete(() => _loading = null);
  }

  Future<void> _load(bool force) async {
    final initial = _lease?.takeRead(EndPoints.appSettings);

    final cached = _storage.read(_cacheKey);
    if (cached != null) {
      final n = int.tryParse(cached.toString());
      if (n != null && n >= 0) subtaskBonusDefault.value = n;
    }
    final cachedFab = _storage.read(_fabCacheKey);
    if (cachedFab != null) {
      adminFabOptions.assignAll(_decodeFabOptions(cachedFab.toString()));
    }
    final cachedWifi =
        _storage.read(_employeeAllowedWifiSsidsCacheKey);
    if (cachedWifi != null) {
      employeeAllowedWifiSsids.value = cachedWifi.toString();
    }
    final cachedPasswordResetOtpDeliveryMethod =
        _storage.read(_passwordResetOtpDeliveryMethodCacheKey);
    if (cachedPasswordResetOtpDeliveryMethod != null) {
      passwordResetOtpDeliveryMethod.value =
          _normalizePasswordResetOtpDeliveryMethod(
        cachedPasswordResetOtpDeliveryMethod.toString(),
      );
    }
    final cachedVariance = _storage.read(_salesVarianceCacheKey);
    if (cachedVariance != null) {
      final v = double.tryParse(cachedVariance.toString());
      if (v != null && v >= 0) salesDailyVarianceAlertThreshold.value = v;
    }
    final cachedMaxFloat = _storage.read(_salesMaxFloatCacheKey);
    if (cachedMaxFloat is Map) {
      _applyMaxFloatMap(cachedMaxFloat);
    }
    final cachedCosting = _storage.read(
      _inventoryCostingMethodCacheKey,
    );
    if (cachedCosting != null) {
      inventoryCostingMethod.value =
          _normalizeInventoryCostingMethod(cachedCosting.toString());
    }
    final cachedClosingPrompt =
        _storage.read(_pendingClosingPromptCacheKey);
    if (cachedClosingPrompt != null) {
      adminPendingClosingPromptEnabled.value =
          cachedClosingPrompt == true || cachedClosingPrompt.toString() == '1';
    }

    final api = _api;
    if (api == null) {
      _loaded = true;
      return;
    }

    try {
      final response = !force && initial != null
          ? initial : await api.get(EndPoints.appSettings);
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        final settings = data['settings'];
        if (settings is Map) {
          final v = int.tryParse(
            settings['employee_task_subtask_bonus_default']?.toString() ?? '',
          );
          if (v != null && v >= 0) {
            subtaskBonusDefault.value = v;
            await _storage.write(_cacheKey, v);
          }
          final fabRaw = settings['admin_fab_options']?.toString();
          if (fabRaw != null) {
            final options = _decodeFabOptions(fabRaw);
            adminFabOptions.assignAll(options);
            await _storage.write(_fabCacheKey, fabRaw);
          }
          final wifiRaw = settings['employee_allowed_wifi_ssids']?.toString();
          if (wifiRaw != null) {
            employeeAllowedWifiSsids.value = wifiRaw;
            await _storage.write(
              _employeeAllowedWifiSsidsCacheKey,
              wifiRaw,
            );
          }
          final resetOtpMethod =
              settings['password_reset_otp_delivery_method']?.toString();
          if (resetOtpMethod != null) {
            final method =
                _normalizePasswordResetOtpDeliveryMethod(resetOtpMethod);
            passwordResetOtpDeliveryMethod.value = method;
            await _storage.write(
              _passwordResetOtpDeliveryMethodCacheKey,
              method,
            );
          }
          final variance = double.tryParse(
            settings['sales_daily_variance_alert_threshold']?.toString() ?? '',
          );
          if (variance != null && variance >= 0) {
            salesDailyVarianceAlertThreshold.value = variance;
            await _storage.write(
              _salesVarianceCacheKey,
              variance,
            );
          }
          final maxFloat = settings['sales_daily_max_float'];
          if (maxFloat is Map) {
            _applyMaxFloatMap(maxFloat);
            await _storage
                .write(_salesMaxFloatCacheKey, maxFloat);
          }
          final shiply = settings['shiply'];
          if (shiply is Map) {
            shiplyEnabled.value = shiply['shiply_enabled'] == true;
            shiplyIsTestMode.value = shiply['shiply_is_test'] != false &&
                (shiply['shiply_mode']?.toString() != 'live');
          }
          final costing = settings['inventory_costing_method']?.toString();
          if (costing != null) {
            final method = _normalizeInventoryCostingMethod(costing);
            inventoryCostingMethod.value = method;
            await _storage.write(
              _inventoryCostingMethodCacheKey,
              method,
            );
          }
          inventoryCostingMethodEffectiveFrom.value =
              settings['inventory_costing_method_effective_from']?.toString() ??
                  '';
          final closingPrompt =
              settings['admin_pending_closing_prompt_enabled'];
          if (closingPrompt != null) {
            final enabled = closingPrompt == true ||
                closingPrompt.toString() == '1' ||
                closingPrompt.toString().toLowerCase() == 'true';
            adminPendingClosingPromptEnabled.value = enabled;
            await _storage.write(
              _pendingClosingPromptCacheKey,
              enabled,
            );
          }
        }
      }
      _loaded = true;
    } catch (_) {
      _loaded = true;
    }
  }

  Future<bool> updateSubtaskBonusDefault(int value) async {
    final api = _api;
    if (api == null) return false;

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {'employee_task_subtask_bonus_default': value},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        subtaskBonusDefault.value = value;
        await _storage.write(_cacheKey, value);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updateAdminPendingClosingPrompt(bool enabled) async {
    final api = _api;
    if (api == null) return false;

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {'admin_pending_closing_prompt_enabled': enabled},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        adminPendingClosingPromptEnabled.value = enabled;
        await _storage.write(
          _pendingClosingPromptCacheKey,
          enabled,
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updateSalesDailySettings({
    required double varianceAlertThreshold,
    required Map<String, double> maxFloat,
  }) async {
    final api = _api;
    if (api == null) return false;

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {
          'employee_task_subtask_bonus_default': subtaskBonusDefault.value,
          'sales_daily_variance_alert_threshold': varianceAlertThreshold,
          'sales_daily_max_float': maxFloat,
        },
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        salesDailyVarianceAlertThreshold.value = varianceAlertThreshold;
        salesDailyMaxFloat.assignAll(maxFloat);
        await _storage.write(
          _salesVarianceCacheKey,
          varianceAlertThreshold,
        );
        await _storage.write(_salesMaxFloatCacheKey, maxFloat);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updateShiplySettings({
    required bool enabled,
    required bool testMode,
  }) async {
    final api = _api;
    if (api == null) return false;

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {
          'shiply': {
            'shiply_enabled': enabled,
            'shiply_mode': testMode ? 'test' : 'live',
          },
        },
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        shiplyEnabled.value = enabled;
        shiplyIsTestMode.value = testMode;
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updateInventoryCostingMethod(String method) async {
    final api = _api;
    if (api == null) return false;

    final normalized = _normalizeInventoryCostingMethod(method);

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {'inventory_costing_method': normalized},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        final settings = data['settings'];
        inventoryCostingMethod.value = normalized;
        if (settings is Map) {
          inventoryCostingMethodEffectiveFrom.value =
              settings['inventory_costing_method_effective_from']?.toString() ??
                  '';
        }
        await _storage.write(
          _inventoryCostingMethodCacheKey,
          normalized,
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updatePasswordResetOtpDeliveryMethod(String method) async {
    final api = _api;
    if (api == null) return false;

    final normalized = _normalizePasswordResetOtpDeliveryMethod(method);

    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {'password_reset_otp_delivery_method': normalized},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        passwordResetOtpDeliveryMethod.value = normalized;
        await _storage.write(
          _passwordResetOtpDeliveryMethodCacheKey,
          normalized,
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<List<PasswordResetCodeReportRow>> fetchPasswordResetCodeReport({
    String status = 'all',
  }) async {
    final api = _api;
    if (api == null) return const [];

    try {
      final response = await api.get(
        EndPoints.adminPasswordResetCodes,
        queryParameters: {'status': status, 'limit': 100},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        final rows = data['codes'];
        if (rows is List) {
          return rows
              .whereType<Map>()
              .map((row) => PasswordResetCodeReportRow.fromJson(row))
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  void _applyMaxFloatMap(Map<dynamic, dynamic> raw) {
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      final value = double.tryParse(entry.value.toString());
      if (value != null && value >= 0) {
        salesDailyMaxFloat[key] = value;
      }
    }
  }

  Future<bool> updateAdminFabOptions(Set<String> options) async {
    final api = _api;
    if (api == null) return false;

    try {
      final encoded = options.join(',');
      final response = await api.put(
        EndPoints.appSettings,
        data: {
          'employee_task_subtask_bonus_default': subtaskBonusDefault.value,
          'admin_fab_options': encoded,
        },
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        adminFabOptions.assignAll(options);
        await _storage.write(_fabCacheKey, encoded);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> updateEmployeeAllowedWifiSsids(String value) async {
    final api = _api;
    if (api == null) return false;

    final normalized = _normalizeWifiSsids(value);
    try {
      final response = await api.put(
        EndPoints.appSettings,
        data: {'employee_allowed_wifi_ssids': normalized},
      );
      final data = _responseData(response);
      if (data is Map && data['status']?.toString() == 'success') {
        final settings = data['settings'];
        final next = settings is Map
            ? settings['employee_allowed_wifi_ssids']?.toString() ?? normalized
            : normalized;
        employeeAllowedWifiSsids.value = next;
        await _storage.write(
          _employeeAllowedWifiSsidsCacheKey,
          next,
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Set<String> _decodeFabOptions(String raw) {
    final values = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => allAdminFabOptions.contains(e))
        .toSet();
    return values;
  }

  String _normalizeWifiSsids(String raw) {
    final parts = raw
        .split(RegExp(r'[\r\n,]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    return parts.join(',');
  }

  String _normalizePasswordResetOtpDeliveryMethod(String raw) {
    final method = raw.trim().toLowerCase();
    return const {'email', 'admin', 'sms'}.contains(method) ? method : 'email';
  }

  String _normalizeInventoryCostingMethod(String raw) {
    return raw.trim() == 'moving_average' ? 'moving_average' : 'fifo';
  }

  dynamic _responseData(dynamic response) {
    if (response is dio.Response) return response.data;
    return response;
  }
}

class PasswordResetCodeReportRow {
  PasswordResetCodeReportRow({
    required this.id,
    required this.userName,
    required this.userType,
    required this.email,
    required this.token,
    required this.deliveryMethod,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    required this.usedAt,
  });

  final int id;
  final String userName;
  final String userType;
  final String email;
  final String token;
  final String deliveryMethod;
  final String status;
  final String createdAt;
  final String expiresAt;
  final String usedAt;

  factory PasswordResetCodeReportRow.fromJson(Map<dynamic, dynamic> json) {
    return PasswordResetCodeReportRow(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userName: json['user_name']?.toString() ?? '',
      userType: json['user_type']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      token: json['token']?.toString() ?? '',
      deliveryMethod: json['delivery_method']?.toString() ?? 'email',
      status: json['status']?.toString() ?? 'active',
      createdAt: json['created_at']?.toString() ?? '',
      expiresAt: json['expires_at']?.toString() ?? '',
      usedAt: json['used_at']?.toString() ?? '',
    );
  }
}
