// ignore_for_file: depend_on_referenced_packages

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../../../../core/databases/api/api_consumer.dart';
import '../../../../../core/databases/api/end_points.dart';
import '../../../../../core/errors/error_model.dart';
import '../../../../../core/errors/expentions.dart';
import '../../../../../platform/employee_attendance_scope.dart';
import '../models/qr_scan_result.dart';

class ScanQrCodeDatasource {
  final ApiConsumer api;

  ScanQrCodeDatasource({required this.api});

  EmployeeAttendanceScope? _pendingScope;
  String? _pendingCode;
  String? _pendingId;

  // scan QR code
  Future<QrScanResult> qrScan({required String qrData}) async {
    final scope = EmployeeAttendanceScope.capture();
    if (scope.platform &&
        (_pendingId == null ||
            _pendingScope?.lease != scope.lease ||
            _pendingCode != qrData)) {
      _pendingScope = scope;
      _pendingCode = qrData;
      _pendingId = const Uuid().v4();
    }
    final requestId = scope.platform ? _pendingId! : '';
    try {
      final response = await api.post(EndPoints.qrScan, data: {
        'qr_data': qrData,
        if (scope.platform) 'request_id': requestId
      });
      final data = response.data;
      scope.validateScan(data, requestId);
      _pendingId = null;
      // print('Response data: $response');
      return QrScanResult.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data is Map
              ? data['message']?.toString() ?? 'تعذر تسجيل الدوام.'
              : 'تعذر تسجيل الدوام.',
          status: e.response?.statusCode ?? 500,
          data: data is Map ? data : {},
        ),
      );
    }
  }
}
