import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/features/technical_support/data/support_service.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_network_guard.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

Map<String, dynamic> contract() =>
    jsonDecode(File('test/fixtures/phase9_staff_support_contract.json')
        .readAsStringSync()) as Map<String, dynamic>;

class ContractAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int busyReads = 0;
  bool alwaysBusy = false;
  String busyCode = 'tenant_operation_busy';
  void Function()? onBusy;
  @override
  Future<ResponseBody> fetch(RequestOptions request, Stream<Uint8List>? stream,
      Future<void>? cancel) async {
    requests.add(request);
    if (alwaysBusy || busyReads-- > 0) {
      onBusy?.call();
      return ResponseBody.fromString(jsonEncode({'code': busyCode}), 409,
          headers: {
            Headers.contentTypeHeader: ['application/json']
          });
    }
    return ResponseBody.fromString(jsonEncode(contract()), 200, headers: {
      Headers.contentTypeHeader: ['application/json']
    });
  }

  @override
  void close({bool force = false}) {}
}

void scope(String root, {bool local = false}) {
  PlatformRuntime.environment =
      PlatformEnvironment(root, allowLocalHttp: local);
  PlatformRuntime.lease = TenantLease(
      storeId: contract()['store_id'] as String,
      accountId: 'synthetic-owner',
      token: 'synthetic-scoped-token',
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      epoch: PlatformRuntime.epoch);
}

void main() {
  tearDown(() async {
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  test(
      'actual staging detail contract parses and posts only the visible read cursor',
      () async {
    scope('https://platform.example/');
    final adapter = ContractAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    Get.put<DioConsumer>(DioConsumer(dio: dio));
    final service = SupportService();
    final result = await service.getConversation(8);
    expect(result.conversation.id, 8);
    expect(result.messages.map((row) => row.id), [13, 14]);
    await service.markRead(8);
    expect(adapter.requests.first.uri.path,
        '/api/platform-support/conversations/8');
    expect(adapter.requests.last.uri.path,
        '/api/platform-support/conversations/8/read');
    expect(adapter.requests.last.data, {'last_seen_message_id': 14});
  });

  test(
      'real HttpClient guard permits successive audited detail and realtime requests',
      () async {
    final original = HttpOverrides.current;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    scope('http://127.0.0.1:${server.port}/', local: true);
    HttpOverrides.global = PlatformNetworkGuard();
    final paths = <String>[];
    final subscription = server.listen((request) async {
      paths.add(request.uri.path);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(contract()));
      await request.response.close();
    });
    final client = PlatformRuntime.createTenantClient();
    try {
      await client.get('platform-support/conversations');
      await client.get('platform-support/conversations/8');
      await client.post('platform-support/conversations/8/read',
          data: {'last_seen_message_id': 14});
      await client.get('platform-realtime');
      expect(paths, [
        '/api/platform-support/conversations',
        '/api/platform-support/conversations/8',
        '/api/platform-support/conversations/8/read',
        '/api/platform-realtime'
      ]);
    } finally {
      client.close(force: true);
      HttpOverrides.global = original;
      await subscription.cancel();
      await server.close(force: true);
    }
  });

  test('transient tenant lock retries retain the same selected shop', () async {
    scope('https://platform.example/');
    final adapter = ContractAdapter()..busyReads = 1;
    final client = PlatformRuntime.createTenantClient()
      ..httpClientAdapter = adapter;
    final response = await client.get('platform-support/conversations/8');
    expect(response.statusCode, 200);
    expect(adapter.requests.length, 2);
    expect(adapter.requests.map((row) => row.headers['X-Store-ID']).toSet(),
        {contract()['store_id']});
    client.close(force: true);
  });

  test('busy retries are bounded and other 409 conflicts are never repeated',
      () async {
    scope('https://platform.example/');
    final adapter = ContractAdapter()..alwaysBusy = true;
    final client = PlatformRuntime.createTenantClient()
      ..httpClientAdapter = adapter;
    await expectLater(
        client.get('platform-realtime'), throwsA(isA<DioException>()));
    expect(adapter.requests.length, 4);
    adapter.requests.clear();
    adapter.busyCode = 'another_conflict';
    await expectLater(
        client.get('platform-realtime'), throwsA(isA<DioException>()));
    expect(adapter.requests.length, 1);
    client.close(force: true);
  });

  test('switching shops while waiting cancels the old retry', () async {
    scope('https://platform.example/');
    final adapter = ContractAdapter()..busyReads = 1;
    adapter.onBusy = () {
      Timer(const Duration(milliseconds: 20), () {
        PlatformRuntime.invalidate();
        PlatformRuntime.lease = TenantLease(
            storeId: '33333333-3333-4333-8333-333333333333',
            accountId: 'synthetic-owner',
            token: 'different-token',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
            epoch: PlatformRuntime.epoch);
      });
    };
    final client = PlatformRuntime.createTenantClient()
      ..httpClientAdapter = adapter;
    await expectLater(
        client.get('platform-realtime'),
        throwsA(isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.cancel)));
    expect(adapter.requests.length, 1);
    client.close(force: true);
  });
}
