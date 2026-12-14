// ignore_for_file: depend_on_referenced_packages

import 'package:dio/dio.dart';
import '../../../../../platform/tenant_scope.dart';

import '../../../../../core/databases/api/api_consumer.dart';
import '../../../../../core/databases/api/end_points.dart';
import '../../../../../core/errors/error_model.dart';
import '../../../../../core/errors/expentions.dart';
import '../../../employee_section/data/models/logs_model.dart';
import '../models/activity_summary_model.dart';
import '../models/main_dashboard_mata_model.dart';
import '../../domain/repositories/admin_dashboard_repository.dart';

class AdminDashboardDatasource {
  final ApiConsumer api;
  final _lease = PlatformRuntime.lease;

  AdminDashboardDatasource({required this.api});

  Future<List<LogsModel>> getAdminLogs() async {
    try {
      final response = await api.get(EndPoints.adminLogs);
      final data = response.data['logs'] as List;
      return data.map((e) => LogsModel.fromJson(e)).toList();
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }

  Future<ActivitySummaryModel> getActivitySummary({
    String? dateFrom,
    String? dateTo,
  }) async {
    try {
      final response = await api.get(
        EndPoints.activitySummary,
        queryParameters: {
          if (dateFrom != null) 'date_from': dateFrom,
          if (dateTo != null) 'date_to': dateTo,
        },
      );
      final data = response.data['data'];
      return ActivitySummaryModel.fromJson(
          (data as Map).cast<String, dynamic>());
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }

  // getAdminDashboardData
  Future<MainDashboardDataModel> getAdminDashboardData() async {
    try {
      final response = await api.get(EndPoints.adminHomeData);
      final data = response.data['data'];
      return MainDashboardDataModel.fromJson(data);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }

  Future<DashboardUiPreferences> getDashboardUiPreferences() async {
    try {
      final payload = _lease?.takeRead(EndPoints.adminUiPreferences) ??
          (await api.get(EndPoints.adminUiPreferences)).data;
      final data = payload['data'] as Map? ?? {};
      final adminDashboard = data['admin_dashboard'] as Map? ?? {};
      final keys = adminDashboard['hidden_button_keys'] as List? ?? const [];
      final order = adminDashboard['button_order_keys'] as List? ?? const [];
      final quickAccessCount = int.tryParse(
              adminDashboard['quick_access_count']?.toString() ?? '') ??
          7;
      return DashboardUiPreferences(
        hiddenButtonKeys:
            keys.map((item) => item.toString()).toList(growable: false),
        buttonOrderKeys:
            order.map((item) => item.toString()).toList(growable: false),
        quickAccessCount: quickAccessCount.clamp(3, 7),
        showAttentionSection: adminDashboard['show_attention_section'] == true,
        hiddenSectionKeys: (adminDashboard['hidden_section_keys'] as List? ??
                const ['overview'])
            .map((e) => e.toString())
            .toList(),
      );
    } on DioException catch (e) {
      final data = e.response?.data ?? {};
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }

  Future<DashboardUiPreferences> saveDashboardUiPreferences({
    required List<String> hiddenButtonKeys,
    required List<String> buttonOrderKeys,
    int? quickAccessCount,
    bool? showAttentionSection,
    List<String>? hiddenSectionKeys,
  }) async {
    try {
      final response = await api.put(
        EndPoints.adminUiPreferences,
        data: {
          'admin_dashboard': {
            'hidden_button_keys': hiddenButtonKeys,
            'button_order_keys': buttonOrderKeys,
            if (quickAccessCount != null)
              'quick_access_count': quickAccessCount,
            if (showAttentionSection != null)
              'show_attention_section': showAttentionSection,
            if (hiddenSectionKeys != null)
              'hidden_section_keys': hiddenSectionKeys,
          },
        },
      );
      final data = response.data['data'] as Map? ?? {};
      final adminDashboard = data['admin_dashboard'] as Map? ?? {};
      final keys = adminDashboard['hidden_button_keys'] as List? ?? const [];
      final order = adminDashboard['button_order_keys'] as List? ?? const [];
      final savedQuickAccessCount = int.tryParse(
              adminDashboard['quick_access_count']?.toString() ?? '') ??
          quickAccessCount ??
          7;
      return DashboardUiPreferences(
        hiddenButtonKeys:
            keys.map((item) => item.toString()).toList(growable: false),
        buttonOrderKeys:
            order.map((item) => item.toString()).toList(growable: false),
        quickAccessCount: savedQuickAccessCount.clamp(3, 7),
        showAttentionSection: adminDashboard['show_attention_section'] ??
            showAttentionSection ??
            false,
        hiddenSectionKeys: (adminDashboard['hidden_section_keys'] as List? ??
                hiddenSectionKeys ??
                const ['overview'])
            .map((e) => e.toString())
            .toList(),
      );
    } on DioException catch (e) {
      final data = e.response?.data ?? {};
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }
}
