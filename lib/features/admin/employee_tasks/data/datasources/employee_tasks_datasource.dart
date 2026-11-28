import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide MultipartFile;
// ignore: depend_on_referenced_packages
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../../core/databases/api/api_consumer.dart';
import '../../../../../core/databases/api/end_points.dart';
import '../../../../../core/helpers/json_safe_parser.dart';
import '../../../../../core/helpers/task_details_debug.dart';
import '../../../../../core/helpers/proof_form_data.dart';
import '../../../../../core/errors/error_model.dart';
import '../../../../../core/errors/expentions.dart';
import '../../../../../core/media/media_upload_preparer.dart';
import '../../../employee_section/data/models/employee_points_log_model.dart';
import '../../../employee_section/data/models/employee_reward_rule_model.dart';
import '../models/employee_task_model.dart';

class EmployeeTasksDatasource {
  final ApiConsumer api;

  EmployeeTasksDatasource({required this.api});

  // create employee task
  Future<Map<String, dynamic>> creatEmployeeTasks({
    required String name,
    required String description,
    required String notes,
    required String employeeId,
    required String points,
    required DateTime startTime,
    required DateTime endTime,
    required String taskRecurrence,
    required List<String> taskRecurrenceTime,
    required RxList subEmployeeTasks,
    required String notShownForEmployee,
    required String isForcedToUploadImg,
    required XFile? adminImg,
    required File audio,
  }) async {
    try {
      final subEmployeeTasksMap = <String, dynamic>{};

      for (int i = 0; i < subEmployeeTasks.length; i++) {
        subEmployeeTasksMap['sub_employee_tasks[$i][name]'] =
            subEmployeeTasks[i]['subTaskName'];
        final prepared = await MediaUploadPreparer.prepareImageForUpload(
          XFile(subEmployeeTasks[i]['subTaskImage']),
          profile: ImageUploadProfile.general,
        );
        subEmployeeTasksMap['sub_employee_tasks[$i][admin_subtask__img]'] =
            await prepared.toMultipartFile();
        subEmployeeTasksMap['sub_employee_tasks[$i][description]'] =
            subEmployeeTasks[i]['subTaskdescription'];
        subEmployeeTasksMap['sub_employee_tasks[$i][is_forced_to_upload_img]'] =
            subEmployeeTasks[i]['imageIsRequired'] == true ? 1 : 0;
      }
      MultipartFile? preparedAdminImage;
      if (adminImg != null) {
        final prepared = await MediaUploadPreparer.prepareImageForUpload(
          adminImg,
          profile: ImageUploadProfile.general,
        );
        preparedAdminImage = await prepared.toMultipartFile();
      }
      final response = await api.post(
        EndPoints.createEmployeeTask,
        data: {
          'name': name,
          'description': description,
          'notes': notes,
          'employee_id': employeeId,
          'points': points,
          'start_time': startTime.toIso8601String(),
          'end_time': endTime.toIso8601String(),
          'task_recurrence': taskRecurrence,
          'task_recurrence_time[]': taskRecurrenceTime,
          ...subEmployeeTasksMap,
          if (preparedAdminImage != null) 'admin_img': preparedAdminImage,
          // if (employeeImg == null) 'employee_img': '',
          // if (documentImg != null && documentImg.path.contains('http://'))
          //   'document_img': documentImg.path,

          'audio': audio.path.isEmpty
              ? ''
              : await MultipartFile.fromFile(
                  audio.path,
                  filename: audio.path.split('/').last,
                  contentType: MediaType("audio", "x-m4a"),
                ),
        },
        isFormData: true,
        options: Options(
          headers: {
            "Content-Type": "multipart/form-data",
          },
        ),
      );
      final data = response.data;
      return data;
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

  Future<Map<String, dynamic>> setTaskPaused({
    required int taskId,
    int? occurrenceId,
    required bool paused,
  }) async {
    final response = await api.post('employee/task/pause', data: {
      if (occurrenceId != null)
        'occurrence_id': occurrenceId
      else
        'employee_task_id': taskId,
      'is_paused': paused,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  // get employee tasks
  Future<List<EmployeeTaskModel>> getEmployeeTasks({required int page}) async {
    try {
      final response = await api.get(
        page == 0
            ? EndPoints.getEmployeeTasks
            : page == 1
                ? EndPoints.getCompletedTasks
                : page == 2
                    ? EndPoints.getCanceledTasks
                    : 'employee/paused/tasks',
      );
      final raw = response.data;
      if (raw is! Map) {
        debugParseLog(
          'EmployeeTasksDS',
          'getEmployeeTasks: expected Map, got ${raw.runtimeType}',
        );
        return [];
      }
      final map = Map<String, dynamic>.from(raw);
      final key = page == 0
          ? 'ongoing employee tasks'
          : page == 1
              ? 'completed employee tasks'
              : page == 2
                  ? 'canceled employee tasks'
                  : 'paused employee tasks';
      final listRaw = map[key];
      if (listRaw == null) {
        debugParseLog(
          'EmployeeTasksDS',
          'getEmployeeTasks: missing "$key", keys=${map.keys.toList()}',
        );
        return [];
      }
      return mapList(
        listRaw,
        (Map<String, dynamic> m) => EmployeeTaskModel.fromJson(m),
      );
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

  Future<Uint8List> exportFutureEmployeeTasks() async {
    try {
      final response = await api.get(
        EndPoints.exportFutureEmployeeTasks,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      if (data is Uint8List) return data;
      if (data is List<int>) return Uint8List.fromList(data);
      return Uint8List(0);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  Future<Map<String, dynamic>> clearEmployeeTasksPreview() async {
    try {
      final response = await api.get(EndPoints.clearEmployeeTasksPreview);
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  Future<Map<String, dynamic>> clearEmployeeTasks({
    required String password,
  }) async {
    try {
      final response = await api.post(
        EndPoints.clearEmployeeTasks,
        data: {
          'password': password,
          'confirmation': 'DELETE',
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  Future<Map<String, dynamic>> sendEmployeeTaskReminder({
    required String employeeTaskId,
    int? occurrenceId,
    String? note,
  }) async {
    try {
      final response = await api.post(
        EndPoints.sendEmployeeTaskReminder,
        data: {
          if (occurrenceId != null && occurrenceId > 0)
            'occurrence_id': occurrenceId
          else
            'employee_task_id': employeeTaskId,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  // create employee task
  Future<Map<String, dynamic>> cancelEmployeeTask({
    required String employeeTaskId,
    int? occurrenceId,
    required bool cancelWithRepetition,
    required bool isCompleted,
  }) async {
    final endpoint = cancelWithRepetition
        ? EndPoints.cancelEmployeeTaskWithRepetition
        : isCompleted
            ? EndPoints.changeEmployeeTaskToCompleted
            : EndPoints.cancelEmployeeTask;
    final requestData = <String, dynamic>{
      if (occurrenceId != null && occurrenceId > 0)
        'occurrence_id': occurrenceId,
      if ((occurrenceId == null || occurrenceId <= 0) &&
          employeeTaskId.isNotEmpty)
        'employee_task_id': employeeTaskId,
    };
    try {
      debugPrint(
        '[EmployeeTaskDelete] REQUEST | POST $endpoint | '
        'cancelWithRepetition=$cancelWithRepetition | isCompleted=$isCompleted | '
        'payload=$requestData',
      );
      final response = await api.post(
        endpoint,
        data: requestData,
      );
      final data = response.data;
      debugPrint(
        '[EmployeeTaskDelete] RESPONSE | statusCode=${response.statusCode ?? '-'} | '
        'payload=$data',
      );
      return data;
    } on DioException catch (e) {
      final data = e.response?.data;
      debugPrint(
        '[EmployeeTaskDelete] DIO_ERROR | endpoint=$endpoint | '
        'statusCode=${e.response?.statusCode ?? '-'} | type=${e.type} | '
        'message=${e.message ?? '-'} | payload=$data',
      );
      final responseMap =
          data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
      throw ServerException(
        ErrorModel(
          errorMessage: responseMap['message']?.toString() ??
              e.message ??
              'Unknown error',
          status: responseMap['status'] ?? e.response?.statusCode ?? 500,
          data: responseMap['data'] is Map
              ? Map<String, dynamic>.from(responseMap['data'])
              : responseMap,
        ),
      );
    }
  }

  Future<Map<String, dynamic>> convertEmployeeTaskToSpecial({
    required String employeeTaskId,
    int? occurrenceId,
  }) async {
    try {
      final response = await api.post(
        EndPoints.convertEmployeeTaskToSpecial,
        data: {
          if (occurrenceId != null && occurrenceId > 0)
            'occurrence_id': occurrenceId,
          if (employeeTaskId.isNotEmpty) 'employee_task_id': employeeTaskId,
        },
      );
      return response.data;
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

  // get task details
  Future<dynamic> getTaskDetails({
    required String taskId,
    String? occurrenceId,
    String? taskDate,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (occurrenceId != null && occurrenceId.isNotEmpty) {
        body['occurrence_id'] = occurrenceId;
      } else if (taskId.isNotEmpty) {
        body['employee_task_id'] = taskId;
      }
      if (taskDate != null && taskDate.isNotEmpty) {
        body['task_date'] = taskDate;
      }
      final response = await api.post(
        EndPoints.showEmployeeTask,
        data: body,
      );
      final data = response.data;
      TaskDetailsDebug.httpResponse(
        statusCode: response.statusCode,
        data: data,
        taskId: taskId,
        occurrenceId: occurrenceId,
      );
      return data;
    } on DioException catch (e) {
      final data = e.response?.data;
      TaskDetailsDebug.fail(
        'dio_exception',
        detail: {
          'statusCode': e.response?.statusCode,
          'message': data is Map ? data['message'] : e.message,
          'errors': data is Map ? data['errors'] : null,
          'type': e.type.toString(),
        },
      );
      throw ServerException(
        ErrorModel(
          errorMessage: data['message'] ?? 'Unknown error',
          status: data['status'] ?? 500,
          data: data['data'] ?? {},
        ),
      );
    }
  }

  // uplode task image
  Future<dynamic> uplodeTaskImage({
    required bool isSubTask,
    required String taskId,
    required List<File> image,
    bool isOccurrenceSubtask = false,
    bool isOccurrenceMain = false,
    bool replaceEmployeeImg = false,
  }) async {
    try {
      final String endpoint;
      final Map<String, dynamic> fields;
      if (isSubTask && isOccurrenceSubtask) {
        endpoint = EndPoints.editEmployeeOccurrenceSubTaskImages;
        fields = {'sub_task_id': taskId};
      } else if (isSubTask) {
        endpoint = EndPoints.editEmployeeSubTaskImages;
        fields = {'sub_employee_task_id': taskId};
      } else if (isOccurrenceMain) {
        endpoint = EndPoints.editEmployeeOccurrenceTaskImages;
        fields = {'occurrence_id': taskId};
      } else {
        endpoint = EndPoints.editEmployeeTaskImages;
        fields = {'employee_task_id': taskId};
      }

      final formData = await buildEmployeeProofFormData(
        fields: {
          ...fields,
          if (replaceEmployeeImg) 'replace_employee_img': '1',
        },
        files: image,
      );

      final response = await api.post(
        endpoint,
        data: formData,
        isFormData: false,
      );

      final data = response.data;
      // print('Response data: $response');
      return data;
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

  Future<Map<String, dynamic>> taskWorkflowPost(
    String endpoint, {
    String? taskId,
    String? occurrenceId,
    String? rejectionNotes,
    String? employeeNotes,
    String? adminNotes,
  }) async {
    try {
      final response = await api.post(
        endpoint,
        data: {
          if (occurrenceId != null && occurrenceId.isNotEmpty)
            'occurrence_id': occurrenceId
          else if (taskId != null && taskId.isNotEmpty)
            'employee_task_id': taskId,
          if (rejectionNotes != null) 'rejection_notes': rejectionNotes,
          if (employeeNotes != null) 'employee_notes': employeeNotes,
          if (adminNotes != null) 'admin_notes': adminNotes,
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  /// Employee declines to execute a subtask (with a reason).
  /// Does not affect the ability to submit the parent task.
  Future<Map<String, dynamic>> rejectSubtask({
    required int subTaskId,
    required String reason,
    bool isOccurrence = false,
    bool asReviewer = false,
  }) async {
    try {
      final endpoint = asReviewer
          ? (isOccurrence
              ? EndPoints.adminChangeSubEmployeeOccurrenceTaskToRejected
              : EndPoints.adminChangeSubEmployeeTaskToRejected)
          : (isOccurrence
              ? EndPoints.changeSubEmployeeOccurrenceTaskToRejected
              : EndPoints.changeSubEmployeeTaskToRejected);
      final response = await api.post(
        endpoint,
        data: {
          'sub_task_id': subTaskId,
          'rejection_reason': reason,
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  Future<Map<String, dynamic>> undoSubtaskCompletion({
    required int subTaskId,
    bool isOccurrence = false,
  }) async {
    try {
      final endpoint = isOccurrence
          ? EndPoints.changeSubEmployeeOccurrenceTaskToPending
          : EndPoints.changeSubEmployeeTaskToPending;
      final response = await api.post(
        endpoint,
        data: {'sub_task_id': subTaskId},
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data?['message'] ?? 'Unknown error',
          status: data?['status'] ?? 500,
          data: data?['data'] ?? {},
        ),
      );
    }
  }

  Future<Map<String, dynamic>> mutateEmployeePoints({
    required int employeeId,
    required bool isAdd,
    required int points,
    required String reason,
    int? categoryId,
    String category = 'subtask_review',
    String? notes,
  }) async {
    try {
      final response = await api.post(
        isAdd
            ? EndPoints.employeePointsAdd(employeeId)
            : EndPoints.employeePointsDeduct(employeeId),
        data: {
          'points': points,
          'category': category,
          if (categoryId != null) 'category_id': categoryId,
          'reason': reason,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data is Map
              ? (data['message'] ?? 'Unknown error')
              : 'Unknown error',
          status: data is Map ? (data['status'] ?? 500) : 500,
          data: data is Map ? (data['data'] ?? {}) : {},
        ),
      );
    }
  }

  Future<List<EmployeePointCategoryModel>> getPointCategoriesForReview() async {
    try {
      final response = await api.get(EndPoints.employeePointCategories);
      final data = response.data;
      final raw = data is Map ? data['categories'] : null;
      final list = raw is List ? raw : const [];
      return list
          .whereType<Map>()
          .map((e) => EmployeePointCategoryModel.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .where((e) => e.isActive)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data is Map
              ? (data['message'] ?? 'Unknown error')
              : 'Unknown error',
          status: data is Map ? (data['status'] ?? 500) : 500,
          data: data is Map ? (data['data'] ?? {}) : {},
        ),
      );
    }
  }

  Future<List<EmployeeRewardRuleModel>> getRewardRulesForReview() async {
    try {
      final response = await api.get(EndPoints.employeeRewardRules);
      final data = response.data;
      final raw = data is Map ? data['rules'] : null;
      final list = raw is List ? raw : const [];
      return list
          .whereType<Map>()
          .map((e) => EmployeeRewardRuleModel.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .where((e) => e.isActive)
          .toList()
        ..sort((a, b) => a.minPoints.compareTo(b.minPoints));
    } on DioException catch (e) {
      final data = e.response?.data;
      throw ServerException(
        ErrorModel(
          errorMessage: data is Map
              ? (data['message'] ?? 'Unknown error')
              : 'Unknown error',
          status: data is Map ? (data['status'] ?? 500) : 500,
          data: data is Map ? (data['data'] ?? {}) : {},
        ),
      );
    }
  }
}
