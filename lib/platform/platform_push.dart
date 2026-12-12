import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';
import 'push_binding.dart';
import 'push_presentation.dart';

const _storage = FlutterSecureStorage();
const _activeKey = 'retail.push.active.v1';
const _installationKey = 'retail.push.installation.v1';
const _channel = AndroidNotificationChannel(
  'retail_platform_updates',
  'إشعارات المتجر',
  importance: Importance.high,
);

class PlatformPushConfig {
  PlatformPushConfig(this.data);
  final Map<String, dynamic> data;
  String get applicationId => data['application_id'] as String;
  String get environment => data['environment'] as String;
  static Future<PlatformPushConfig?> load() async {
    String raw;
    try {
      raw = await rootBundle.loadString(Platform.isIOS
          ? 'assets/store_build/push_ios.json'
          : 'assets/store_build/push.json');
    } on FlutterError {
      return null;
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final package = await PackageInfo.fromPlatform();
    if (data['schema'] != 1 ||
        data['application_id'] != package.packageName ||
        !{'staging', 'production'}.contains(data['environment']) ||
        !RegExp(
          r'^[a-z][a-z0-9-]{4,61}[a-z0-9]$',
        ).hasMatch(data['project_id']?.toString() ?? '')) {
      throw const FormatException('push_client_identity_mismatch');
    }
    final app = await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: data['api_key'],
        appId: data['app_id'],
        messagingSenderId: data['sender_id'],
        projectId: data['project_id'],
      ),
    );
    if (app.options.projectId != data['project_id'] ||
        app.options.appId != data['app_id']) {
      throw const FormatException('push_project_mismatch');
    }
    return PlatformPushConfig(data);
  }
}

Future<FlutterLocalNotificationsPlugin> _localNotifications() async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );
  await plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(_channel);
  return plugin;
}

Future<void> _show(
  RemoteMessage message,
  PlatformPushConfig config, {
  PushBinding? current,
}) async {
  // Notification payloads could be displayed by Android before our checks.
  // Our sender uses data-only messages; refuse any mixed/console notification.
  if (message.notification != null) return;
  final saved = await _storage.read(key: _activeKey);
  if (saved == null) return;
  final binding = PushBinding.parse(jsonDecode(saved) as Map);
  if (current != null && jsonEncode(current.toJson()) != saved) return;
  if (!binding.accepts(
    message.data,
    applicationId: config.applicationId,
    environment: config.environment,
  )) {
    return;
  }
  final plugin = await _localNotifications();
  // Recheck after asynchronous plugin initialization and any concurrent logout.
  if (await _storage.read(key: _activeKey) != saved ||
      !binding.expiresAt.isAfter(DateTime.now().toUtc())) {
    return;
  }
  final id = message.data['event_id'].toString();
  if (current != null &&
      message.data['notification_foreground_banner'] == '0') {
    return;
  }
  await plugin.show(
    id.hashCode & 0x7fffffff,
    message.data['title'],
    message.data['body'],
    NotificationDetails(
      android: PushPresentation.android(message.data),
      iOS: const DarwinNotificationDetails(),
    ),
  );
}

@pragma('vm:entry-point')
Future<void> platformPushBackground(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = await PlatformPushConfig.load();
    if (config != null) await _show(message, config);
  } catch (_) {
    /* Fail closed without exposing message content or tokens. */
  }
}

/// Session changes invalidate local delivery immediately. Network registration
/// is serialized and late responses cannot restore an earlier account binding.
class PlatformPush {
  PlatformPush(this.config,
      {required this.current, required this.register, this.onRegistered});
  final PlatformPushConfig config;
  final PushBinding? Function() current;
  final Future<void> Function(String, FlutterLocalNotificationsPlugin)?
      onRegistered;
  final Future<void> Function(
    String installation,
    String token,
    String applicationId,
  ) register;
  final List<StreamSubscription<dynamic>> _listeners = [];
  Future<void> _tail = Future<void>.value();
  String? _registered;
  String? _desired;
  bool _pending = false;
  int _revision = 0;
  bool _disposed = false;

  Future<void> start() async {
    await _storage.delete(
      key: _activeKey,
    ); // Revalidate server session on each launch.
    await _localNotifications();
    FirebaseMessaging.onBackgroundMessage(platformPushBackground);
    _listeners.add(
      FirebaseMessaging.instance.onTokenRefresh.listen(
        (_) => refresh(force: true),
      ),
    );
    _listeners.add(
      FirebaseMessaging.onMessage.listen((message) async {
        final binding = current();
        if (binding == null) return;
        try {
          await _show(message, config, current: binding);
        } catch (_) {}
      }),
    );
    refresh();
  }

  void refresh({bool force = false}) {
    final binding = current();
    final serialized = binding == null ? null : jsonEncode(binding.toJson());
    if (!force &&
        _desired == serialized &&
        (_pending || _registered == serialized)) {
      return;
    }
    _desired = serialized;
    final revision = ++_revision;
    _pending = true;
    // Do not wait for an earlier network request before removing display access.
    unawaited(_storage.delete(key: _activeKey).catchError((Object _) {}));
    if (serialized == null) {
      unawaited(
        _localNotifications()
            .then((p) => p.cancelAll())
            .catchError((Object _) {}),
      );
    }
    _tail = _tail.then((_) async {
      if (_disposed || revision != _revision) return;
      if (serialized == null) {
        _registered = null;
        await _storage.delete(key: _activeKey);
        await (await _localNotifications()).cancelAll();
        return;
      }
      if (!force && _registered == serialized) return;
      await _storage.delete(key: _activeKey);
      final permission = await FirebaseMessaging.instance.requestPermission();
      if (permission.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }
      if (Platform.isIOS) {
        for (var attempt = 0; attempt < 10; attempt++) {
          if (revision != _revision || _disposed) return;
          if (await FirebaseMessaging.instance.getAPNSToken() != null) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (await FirebaseMessaging.instance.getAPNSToken() == null) return;
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || revision != _revision || _disposed) return;
      var installation = await _storage.read(key: _installationKey);
      if (installation == null) {
        installation = const Uuid().v4();
        await _storage.write(key: _installationKey, value: installation);
      }
      await register(installation, token, config.applicationId);
      if (revision != _revision ||
          _disposed ||
          jsonEncode(current()?.toJson()) != serialized) {
        return;
      }
      await _storage.write(key: _activeKey, value: serialized);
      if (revision != _revision || _disposed) {
        await _storage.delete(key: _activeKey);
        return;
      }
      _registered = serialized;
      if (onRegistered != null) {
        final notifications = await _localNotifications();
        if (revision != _revision ||
            _disposed ||
            jsonEncode(current()?.toJson()) != serialized) {
          return;
        }
        unawaited(
            onRegistered!(token, notifications).catchError((Object _) {}));
      }
    }).catchError((Object _) {
      _registered = null;
    }).whenComplete(() {
      if (revision == _revision) _pending = false;
    });
  }

  Future<void> clear() async {
    _revision++;
    _registered = null;
    _desired = null;
    await _storage.delete(key: _activeKey);
    await (await _localNotifications()).cancelAll();
  }

  Future<void> dispose() async {
    _disposed = true;
    await clear();
    for (final listener in _listeners) {
      await listener.cancel();
    }
  }
}
