import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response, FormData;
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/features/technical_support/data/support_service.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'platform_support_transport_test.dart' show contract;

class EmployeeSupportAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool loseOnce = false;
  bool busyOnce = false;
  final bodies = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions request, Stream<Uint8List>? stream,
      Future<void>? cancelFuture) async {
    requests.add(request);
    if (stream != null) {
      final bytes =
          await stream.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      bodies.add(utf8.decode(bytes));
    }
    if (busyOnce) {
      busyOnce = false;
      return ResponseBody.fromString(
          jsonEncode({'code': 'tenant_operation_busy'}), 409,
          headers: {
            Headers.contentTypeHeader: ['application/json']
          });
    }
    if (loseOnce) {
      loseOnce = false;
      throw DioException(
          requestOptions: request, type: DioExceptionType.receiveTimeout);
    }
    final response = contract();
    response['conversation']['source'] = 'employee';
    response['support_message'] = response['messages']['data'].last;
    response['typing'] = {
      'is_typing': true,
      'actor_type': 'support',
      'actor_name': 'Help desk'
    };
    return ResponseBody.fromString(jsonEncode(response), 201, headers: {
      Headers.contentTypeHeader: ['application/json']
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Dio dio;
  late EmployeeSupportAdapter adapter;
  setUp(() {
    PlatformRuntime.environment =
        PlatformEnvironment('https://platform.example/');
    PlatformRuntime.lease = TenantLease(
        storeId: 'shop-a',
        accountId: 'employee',
        token: 'rtp_session.secret',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
    adapter = EmployeeSupportAdapter();
    dio = Dio()..httpClientAdapter = adapter;
    Get.put<DioConsumer>(DioConsumer(dio: dio));
  });
  tearDown(() {
    dio.close(force: true);
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  test(
      'employee detail, cursor, typing and reactions remain in their audited tenant family',
      () async {
    final service = SupportService(source: 'employee');
    final result = await service.getConversation(8);
    expect(result.typing['is_typing'], isTrue);
    await service.markRead(8);
    await service.setTyping(8, true);
    await service.reactToMessage(
        conversationId: 8, messageId: 14, reaction: '👍');
    for (final request in adapter.requests) {
      expect(request.uri.path,
          startsWith('/api/platform-employee-support/conversations/'));
      expect(request.headers['X-Store-ID'], 'shop-a');
      expect(request.headers['Authorization'], 'Bearer rtp_session.secret');
      expect(request.headers['X-Operation-ID'],
          request.method == 'GET' ? isNull : isA<String>());
    }
    expect(adapter.requests[1].data, {'last_seen_message_id': 14});
    expect(adapter.requests[2].uri.path, endsWith('/8/typing'));
    expect(adapter.requests[3].uri.path, endsWith('/8/messages/14/reaction'));
  });

  test(
      'a lost thread creation reuses its key and expires with its bound session',
      () async {
    final service = SupportService(source: 'employee');
    adapter.loseOnce = true;
    await expectLater(
        service.createConversation(subject: 'Help', message: 'Same intent'),
        throwsA(anything));
    final nonce = adapter.requests.last.headers['X-Operation-ID'];
    await service.createConversation(subject: 'Help', message: 'Same intent');
    expect(adapter.requests.last.headers['X-Operation-ID'], nonce);
    expect(adapter.requests.last.uri.path,
        '/api/platform-employee-support/conversations');
    PlatformRuntime.invalidate();
    await expectLater(service.getConversation(8), throwsA(anything));
    expect(adapter.requests.length, 2);
  });

  test(
      'only explicit positive bounded employee help desk contracts are admitted',
      () {
    for (final route in [
      'GET platform-employee-support/conversations',
      'GET platform-employee-support/conversations/unread-count',
      'POST platform-employee-support/conversations',
      'POST platform-employee-support/conversations/3/messages',
      'POST platform-employee-support/conversations/3/presence',
      'PUT platform-employee-support/conversations/3/status',
      'POST platform-employee-support/conversations/3/messages/7/reaction'
    ]) {
      final split = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, split), route.substring(split + 1)),
          isTrue);
    }
    for (final route in [
      'GET support/conversations',
      'DELETE platform-employee-support/conversations/3',
      'POST platform-employee-support/conversations/0/messages',
      'POST platform-employee-support/conversations/3/images',
      'POST platform-employee-support/conversations/3/messages/7/reaction/extra'
    ]) {
      final split = route.indexOf(' ');
      expect(
          EmployeeOperationRequests.allows(
              route.substring(0, split), route.substring(split + 1)),
          isFalse);
    }
    expect(() => SupportService(source: 'another'), throwsArgumentError);
  });

  test(
      'employee attachments use the audited multipart endpoint and a scoped operation key',
      () async {
    final directory = Directory('F:/retail-platform-build-cache/test-temp')
        .createTempSync('employee-support-');
    final file = File('${directory.path}/synthetic.txt')
      ..writeAsStringSync('Synthetic support document');
    try {
      adapter.busyOnce = true;
      await SupportService(source: 'employee').sendMessage(
          conversationId: 8,
          message: 'Attachment',
          clientMessageId: '11111111-2222-4333-8444-555555555555',
          files: [file.path]);
      final request = adapter.requests.last;
      expect(adapter.requests.length, 2);
      expect(adapter.requests.first.headers['X-Operation-ID'],
          request.headers['X-Operation-ID']);
      expect(adapter.bodies.length, 2);
      for (final body in adapter.bodies) {
        expect(body, contains('Synthetic support document'));
      }
      expect(request.uri.path,
          '/api/platform-employee-support/conversations/8/messages');
      expect(request.headers['X-Operation-ID'], isA<String>());
      expect(request.data, isA<FormData>());
      final form = request.data as FormData;
      expect(request.headers[Headers.contentTypeHeader], contains(form.boundary));
      expect(form.files.single.key, 'attachments[0]');
      expect(form.files.single.value.filename, endsWith('.txt'));
      expect(Map.fromEntries(form.fields)['client_message_id'],
          '11111111-2222-4333-8444-555555555555');
    } finally {
      file.deleteSync();
      directory.deleteSync();
    }
  });
}
