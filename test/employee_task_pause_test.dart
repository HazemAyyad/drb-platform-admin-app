import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/core/databases/api/api_consumer.dart';
import 'package:doctorbike/features/admin/employee_tasks/data/datasources/employee_tasks_datasource.dart';
import 'package:doctorbike/features/admin/employee_tasks/data/models/task_details_model.dart';

void main() {
  test('paused tab loads its own endpoint and list', () async {
    final api = _PauseApi();
    final datasource = EmployeeTasksDatasource(api: api);
    final tasks = await datasource.getEmployeeTasks(page: 3);
    expect(api.path, 'employee/paused/tasks');
    expect(tasks.single.taskName, 'مهمة موقوفة');
  });

  test('pause and resume send explicit state and the correct task identity',
      () async {
    final api = _PauseApi();
    final datasource = EmployeeTasksDatasource(api: api);
    await datasource.setTaskPaused(taskId: 12, paused: true);
    expect(api.path, 'employee/task/pause');
    expect(api.payload, {'employee_task_id': 12, 'is_paused': true});
    await datasource.setTaskPaused(taskId: 12, occurrenceId: 34, paused: false);
    expect(api.payload, {'occurrence_id': 34, 'is_paused': false});
  });

  test('details preserve paused state and support older active payloads', () {
    expect(TaskDetailsModel.fromJson({'is_paused': true}).isPaused, isTrue);
    expect(TaskDetailsModel.fromJson({}).isPaused, isFalse);
  });
}

class _PauseApi extends Fake implements ApiConsumer {
  String? path;
  Object? payload;

  @override
  Future<dynamic> get(
    String path, {
    Object? data,
    Options? options,
    Map<String, dynamic>? queryParameters,
  }) async {
    this.path = path;
    return Response(requestOptions: RequestOptions(path: path), data: {
      'status': 'success',
      'paused employee tasks': [
        {'task_id': 12, 'task_name': 'مهمة موقوفة'},
      ],
    });
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Options? options,
    Map<String, dynamic>? queryParameters,
    bool isFormData = false,
    Function(int, int)? onSendProgress,
  }) async {
    this.path = path;
    payload = data;
    return Response(
        requestOptions: RequestOptions(path: path),
        data: {'status': 'success'});
  }
}
