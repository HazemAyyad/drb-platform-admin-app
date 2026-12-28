import 'package:doctorbike/features/admin/employee_section/data/models/employee_attendance_history_model.dart';
import 'package:doctorbike/features/employee/employee_dashbord/data/models/dashbord_employee_details_model.dart';
import 'package:doctorbike/features/employee/employee_dashbord/presentation/controllers/employee_dashbord_controller.dart';
import 'package:doctorbike/features/employee/employee_dashbord/presentation/widgets/employee_home_statistics_card.dart';
import 'package:doctorbike/translation/en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Dashboard extends GetxController implements EmployeeDashbordController {
  @override
  final employeeData = Rxn<DashbordEmployeeDetailsModel>();
  @override
  final todayAttendance = Rxn<EmployeeAttendanceDay>();
  @override
  final todayAttendanceLoading = false.obs;
  @override
  bool get isAttendanceInside => todayAttendance.value?.currentlyIn ?? false;
  @override
  DateTime? startTime;
  @override
  void openTasksTab() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Translations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {'en_US': en};
}

void main() {
  testWidgets('today uses attendance and monthly pay uses the payroll summary',
      (tester) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    final dashboard = Get.put<EmployeeDashbordController>(_Dashboard());
    dashboard.employeeData.value = DashbordEmployeeDetailsModel.fromJson({
      'salary': 9999,
      'total_work_hours': 555,
      'monthly_payroll': {
        'month': '2026-12',
        'worked_minutes': 480,
        'gross_entitlement': 125.5,
        'advances': 25,
        'paid': 0,
        'remaining': 100.5,
        'issued': false,
      },
    });
    dashboard.todayAttendance.value = EmployeeAttendanceDay.fromJson({
      'date': '2026-12-28',
      'actual_worked_minutes': 180,
      'worked_minutes': 120,
      'currently_in': false,
    });

    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(400, 800),
      builder: (_, __) => GetMaterialApp(
        locale: const Locale('en', 'US'),
        translations: _Translations(),
        home: const Scaffold(body: EmployeeHomeStatisticsCard()),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Monthly payroll'), findsOneWidget);
    expect(find.text('125.50'), findsOneWidget);
    expect(find.text('100.50'), findsOneWidget);
    expect(find.textContaining('9,999'), findsNothing);
    expect(find.textContaining('555'), findsNothing);
    expect(find.text('Hours worked this month'), findsOneWidget);
    expect(find.textContaining("3 ${en['hoursShort']} 0 ${en['minutesShort']}"),
        findsOneWidget);
    expect(find.text("8 ${en['hoursShort']} 0 ${en['minutesShort']}"),
        findsOneWidget);
    expect(find.text('2026-12'), findsOneWidget);

    dashboard.employeeData.value =
        DashbordEmployeeDetailsModel.fromJson({'salary': 9999});
    await tester.pump();
    expect(
        find.text('Monthly payroll is currently unavailable'), findsOneWidget);
    expect(find.text('100.50'), findsNothing);
  });
}
