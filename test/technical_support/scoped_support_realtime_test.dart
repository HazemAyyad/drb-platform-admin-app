import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:doctorbike/core/services/scoped_support_realtime.dart';

class MemorySocket implements WebSocketChannel {
  final incoming = StreamController<dynamic>.broadcast(sync: true);
  @override
  final MemorySink sink = MemorySink();
  @override
  Stream<dynamic> get stream => incoming.stream;
  @override
  Future<void> get ready async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  void frame(String event, Object data, [String? channel]) =>
      incoming.add(jsonEncode(
          {'event': event, 'data': jsonEncode(data), 'channel': channel}));
}

class MemorySink implements WebSocketSink {
  final sent = <Map>[];
  bool closed = false;
  @override
  void add(dynamic value) {
    sent.add(jsonDecode(value as String) as Map);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const store = '11111111-1111-4111-8111-111111111111';
const channel =
    'private-rp-v1-staging-$store-customer-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
Map<String, dynamic> descriptor() =>
    {'key': 'publickey', 'cluster': 'ap2', 'channel': channel};

void main() {
  testWidgets(
      'accepts only own private invalidations and stops late events after logout',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expectSync(
        ScopedSupportRealtime.socketUri(descriptor(), store, 'customer').host,
        'ws-ap2.pusher.com');
    final socket = MemorySocket();
    var current = true, changes = 0;
    final states = <ScopedRealtimeState>[];
    final client = ScopedSupportRealtime(
        storeId: store,
        kind: 'customer',
        current: () => current,
        describe: () async => descriptor(),
        authorize: (name, id) async {
          expectSync(name, channel);
          expectSync(id, '123.456');
          return 'publickey:signature';
        },
        connect: (uri) {
          expectSync(uri.host, 'ws-ap2.pusher.com');
          expectSync(uri.queryParameters['version'], '1.0.0');
          expectSync(uri.toString(), isNot(contains('Bearer')));
          return socket;
        },
        onChanged: () => changes++,
        onState: states.add)
      ..start();
    await tester.pump();
    expectSync(states.last, ScopedRealtimeState.connecting);
    expectSync(socket.incoming.hasListener, isTrue);
    socket.frame('pusher:connection_established', {'socket_id': '123.456'});
    await tester.pump();
    await tester.pump();
    expectSync(socket.sink.sent.single['data']['channel'], channel);
    socket.frame('pusher_internal:subscription_succeeded', {}, channel);
    await tester.pump();
    expectSync(states.last, ScopedRealtimeState.connected);
    expectSync(changes, 1);
    final payload = {
      'schema': 1,
      'store_id': store,
      'type': 'support.changed',
      'event_id': '99999999-9999-4999-8999-999999999999'
    };
    socket.frame('rp-support-changed', payload, '$channel-foreign');
    socket.frame(
        'rp-support-changed', {...payload, 'store_id': 'foreign'}, channel);
    socket.frame('support.message.created', {'body': 'legacy'}, channel);
    await tester.pump();
    expectSync(changes, 1);
    socket.frame('rp-support-changed', payload, channel);
    await tester.pump();
    expectSync(changes, 2);
    current = false;
    socket.frame('rp-support-changed', payload, channel);
    await tester.pump();
    expectSync(changes, 2);
    client.dispose();
    expectSync(socket.sink.closed, isTrue);
    await socket.incoming.close();
  });

  testWidgets(
      'late authorization cannot subscribe a disposed or switched session',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final socket = MemorySocket(), authorization = Completer<String>();
    var active = true;
    final client = ScopedSupportRealtime(
        storeId: store,
        kind: 'customer',
        current: () => active,
        describe: () async => descriptor(),
        authorize: (channelName, socketId) => authorization.future,
        connect: (_) => socket,
        onChanged: () {},
        onState: (_) {})
      ..start();
    await tester.pump();
    socket.frame('pusher:connection_established', {'socket_id': '123.456'});
    await tester.pump();
    active = false;
    client.dispose();
    authorization.complete('signature');
    await tester.pump();
    expectSync(socket.sink.sent, isEmpty);
    await socket.incoming.close();
  });

  testWidgets(
      'unconfigured provider stays disconnected without a legacy fallback',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final states = <ScopedRealtimeState>[];
    var sockets = 0;
    final client = ScopedSupportRealtime(
        storeId: store,
        kind: 'customer',
        current: () => true,
        describe: () async => throw StateError('realtime_unavailable'),
        authorize: (channelName, socketId) async => 'never',
        connect: (_) {
          sockets++;
          return MemorySocket();
        },
        onChanged: () {},
        onState: states.add)
      ..start();
    await tester.pump();
    expectSync(states.last, ScopedRealtimeState.disconnected);
    expectSync(sockets, 0);
    client.dispose();
  });

  test('foreign channel and non-provider host syntax are rejected', () {
    expectSync(
        () => ScopedSupportRealtime.socketUri(
            {...descriptor(), 'channel': '$channel-foreign'},
            store,
            'customer'),
        throwsFormatException);
    expectSync(
        () => ScopedSupportRealtime.socketUri(
            {...descriptor(), 'cluster': 'ap2.evil.test'}, store, 'customer'),
        throwsFormatException);
  });
}
