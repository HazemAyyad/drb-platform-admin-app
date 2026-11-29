import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../../../core/errors/failure.dart';
import '../../../../admin/employee_section/data/models/employee_attendance_history_model.dart';
import '../../../../admin/employee_section/presentation/controllers/attendance_history_controller.dart';
import '../../domain/usecases/get_my_attendance_history_usecase.dart';

import '../../../../../core/helpers/app_failure_notice.dart';
import '../../../../../platform/employee_attendance_scope.dart';
class MyAttendanceHistoryController extends GetxController {
  MyAttendanceHistoryController({required this.getMyAttendanceHistoryUsecase});

  final GetMyAttendanceHistoryUsecase getMyAttendanceHistoryUsecase;
  final _scope = EmployeeAttendanceScope.capture();
  int _requestGeneration = 0;

  final RxBool isLoading = false.obs;
  final Rxn<EmployeeAttendanceHistoryResult> result = Rxn();

  DateTime fromDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime toDate = DateTime.now();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    final generation = ++_requestGeneration;
    bool active() => !isClosed && _scope.current &&
        generation == _requestGeneration;
    try {
      if (!active()) return;
      isLoading.value = true;
      final loaded = await getMyAttendanceHistoryUsecase.call(
        fromDate: fromDate,
        toDate: toDate,
      );
      if (active()) result.value = loaded;
    } on Failure catch (e) {
      if (!active()) return;
      result.value = null;
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errMessage,
      );
    } catch (e) {
      if (!active()) return;
      result.value = null;
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      if (active()) isLoading.value = false;
    }
  }

  Future<void> pickDateRange(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: fromDate, end: toDate),
    );
    if (picked != null && !isClosed && _scope.current) {
      fromDate = picked.start;
      toDate = picked.end;
      await load();
    }
  }

  static String formatRange(DateTime a, DateTime b) {
    final f = DateFormat('yyyy-MM-dd');
    return '${f.format(a)} — ${f.format(b)}';
  }

  static String formatMinutes(int m) =>
      AttendanceHistoryController.formatMinutes(m);
}
