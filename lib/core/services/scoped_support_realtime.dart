import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

enum ScopedRealtimeState { disconnected, connecting, connected }

/// Session-private invalidations. Message content always comes from the API.
class ScopedSupportRealtime with WidgetsBindingObserver {
  ScopedSupportRealtime({
    required this.storeId,
    required this.kind,
    required this.current,
    required this.describe,
    required this.authorize,
    required this.onChanged,
    required this.onState,
    this.approveSocket,
    WebSocketChannel Function(Uri)? connect,
  }) : _connectSocket = connect;

  final String storeId, kind;
  final bool Function() current;
  final Future<Map<String, dynamic>> Function() describe;
  final Future<String> Function(String channel, String socketId) authorize;
  final void Function() onChanged;
  final void Function(ScopedRealtimeState) onState;
  final void Function(Uri)? approveSocket;
  final WebSocketChannel Function(Uri)? _connectSocket;
  HttpClient? _transportClient;
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry, _timeout, _ping, _renew;
  int _generation = 0, _attempt = 0;
  bool _active = false, _foreground = true;

  bool _valid(int generation) =>
      _active && _foreground && generation == _generation && current();

  void start() {
    if (_active) return;
    _active = true;
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    if (_foreground) unawaited(_connect());
  }

  static Uri socketUri(Map<String, dynamic> data, String storeId, String kind) {
    final key = data['key'],
        cluster = data['cluster'],
        channel = data['channel'];
    if (key is! String ||
        !RegExp(r'^[a-zA-Z0-9]{3,120}$').hasMatch(key) ||
        cluster is! String ||
        !RegExp(r'^[a-z]{2}[0-9]{0,2}$').hasMatch(cluster) ||
        channel is! String ||
        !RegExp(
          '^private-rp-v1-(?:staging|production)-${RegExp.escape(storeId)}-$kind-[a-f0-9]{32}\$',
        ).hasMatch(channel)) {
      throw const FormatException('scoped_realtime_descriptor');
    }
    return Uri(
      scheme: 'wss',
      host: 'ws-$cluster.pusher.com',
      port: 443,
      path: '/app/$key',
      queryParameters: const {
        'protocol': '7',
        'client': 'retail-platform',
        'version': '1.0.0',
      },
    );
  }

  Future<void> _connect() async {
    _close();
    final generation = _generation;
    if (!_valid(generation)) return;
    onState(ScopedRealtimeState.connecting);
    _timeout = Timer(const Duration(seconds: 20), () => _failed(generation));
    try {
      final descriptor = await describe();
      if (!_valid(generation)) return;
      final uri = socketUri(descriptor, storeId, kind);
      final channel = descriptor['channel'] as String;
      approveSocket?.call(uri);
      final socket = _connectSocket?.call(uri) ?? _openSocket(uri);
      _socket = socket;
      await socket.ready;
      if (!_valid(generation)) return;
      _subscription = socket.stream.listen(
        (frame) async {
          try {
            if (!_valid(generation)) return;
            final decoded = jsonDecode(frame.toString());
            if (decoded is! Map) return;
            final event = decoded['event'];
            dynamic data = decoded['data'];
            if (data is String && data.isNotEmpty) data = jsonDecode(data);
            if (event == 'pusher:connection_established' && data is Map) {
              final socketId = data['socket_id'];
              if (socketId is! String ||
                  !RegExp(r'^[0-9]{1,20}\.[0-9]{1,20}$').hasMatch(socketId)) {
                throw const FormatException('scoped_realtime_socket');
              }
              final auth = await authorize(channel, socketId);
              if (_valid(generation)) {
                socket.sink.add(
                  jsonEncode({
                    'event': 'pusher:subscribe',
                    'data': {'auth': auth, 'channel': channel},
                  }),
                );
              }
            } else if (event == 'pusher:ping') {
              socket.sink.add(jsonEncode({'event': 'pusher:pong', 'data': {}}));
            } else if (event == 'pusher:error') {
              _failed(generation);
            } else if (decoded['channel'] == channel &&
                event == 'pusher_internal:subscription_succeeded') {
              _timeout?.cancel();
              _attempt = 0;
              onState(ScopedRealtimeState.connected);
              _ping?.cancel();
              _ping = Timer.periodic(const Duration(seconds: 45), (_) {
                if (_valid(generation)) {
                  socket.sink.add(
                    jsonEncode({'event': 'pusher:ping', 'data': {}}),
                  );
                }
              });
              // Reauthorize periodically; expired/revoked sessions stop receiving.
              _renew?.cancel();
              _renew = Timer(const Duration(minutes: 2), _connect);
              onChanged();
            } else if (decoded['channel'] == channel &&
                event == 'rp-support-changed' &&
                data is Map &&
                data['schema'] == 1 &&
                data['store_id'] == storeId &&
                data['type'] == 'support.changed' &&
                data['event_id'] is String &&
                RegExp(
                  r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$',
                ).hasMatch(data['event_id'])) {
              onChanged();
            }
          } catch (_) {
            _failed(generation);
          }
        },
        onError: (_) => _failed(generation),
        onDone: () => _failed(generation),
        cancelOnError: true,
      );
    } catch (_) {
      _failed(generation);
    }
  }

  WebSocketChannel _openSocket(Uri uri) {
    if (kIsWeb) return WebSocketChannel.connect(uri);
    // Dart's default WebSocket transport shares a static HttpClient. Its proxy
    // guard could retain a previous tenant lease, so each connection owns one.
    final client = HttpClient();
    _transportClient = client;
    return IOWebSocketChannel.connect(uri,
        customClient: client,
        connectTimeout: const Duration(seconds: 15),
        pingInterval: const Duration(seconds: 45));
  }

  void _failed(int generation) {
    if (!_valid(generation)) return;
    _close();
    onState(ScopedRealtimeState.disconnected);
    _attempt++;
    _retry = Timer(Duration(seconds: (_attempt * 5).clamp(5, 60)), _connect);
  }

  void _close() {
    _generation++;
    _retry?.cancel();
    _timeout?.cancel();
    _ping?.cancel();
    _renew?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_socket?.sink.close());
    _transportClient?.close(force: true);
    _transportClient = null;
    _subscription = null;
    _socket = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(_connect());
      if (current()) onChanged();
    } else {
      _close();
      onState(ScopedRealtimeState.disconnected);
    }
  }

  void dispose() {
    _active = false;
    _close();
    WidgetsBinding.instance.removeObserver(this);
  }
}
