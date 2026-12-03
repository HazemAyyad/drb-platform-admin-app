import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart' hide Response;
import 'package:path_provider/path_provider.dart';

import '../databases/api/dio_consumer.dart';
import 'admin_notification_settings_api_service.dart';
import '../../platform/tenant_scope.dart';
import '../../platform/social_media_scope.dart';

class NotificationUploadedSoundService {
  NotificationUploadedSoundService._();

  static final instance = NotificationUploadedSoundService._();
  final AudioPlayer _player = AudioPlayer();

  /// Downloads uploaded sounds to the device and reports the exact background
  /// channel/file readiness to Laravel. Bundled sounds need no download.
  Future<void> syncForAdminDevice({
    required String fcmToken,
    required FlutterLocalNotificationsPlugin notifications,
  }) async {
    if (fcmToken.isEmpty || !Get.isRegistered<DioConsumer>()) return;
    final lease = PlatformRuntime.lease;
    final api = AdminNotificationSettingsApiService();
    final manifest = await api.fetchSoundManifest();
    SocialMediaScope.assertCurrent(lease);
    final rows = <Map<String, dynamic>>[];

    for (final sound in manifest.where((row) => row['source'] == 'uploaded')) {
      final id = int.tryParse('${sound['id']}');
      final version = int.tryParse('${sound['version']}') ?? 1;
      if (id == null) continue;

      String? channelId;
      try {
        final filename = sound['ios_filename']?.toString() ?? '';
        final extension = filename.split('.').last.toLowerCase();
        if (!{'wav', 'mp3', 'caf', 'aiff'}.contains(extension)) {
          throw const FormatException('صيغة الصوت غير مدعومة على الجهاز');
        }
        if (Platform.isIOS && !{'wav', 'caf', 'aiff'}.contains(extension)) {
          throw const FormatException(
            'iOS يدعم WAV وCAF وAIFF كصوت إشعار بالخلفية',
          );
        }

        final file = await _download(
          id: id,
          version: version,
          extension: extension,
          url: sound['download_url']?.toString() ?? '',
          iosFilename: filename,
          lease: lease,
        );
        SocialMediaScope.assertCurrent(lease);
        await _validateNotificationDuration(file);
        SocialMediaScope.assertCurrent(lease);

        if (Platform.isAndroid) {
          final scope = _scope(lease);
          channelId = 'dr_bike_custom_$scope${id}_v$version';
          final package = (await PackageInfo.fromPlatform()).packageName;
          SocialMediaScope.assertCurrent(lease);
          final soundUri =
              'content://$package.notification-sounds/${file.uri.pathSegments.last}';
          final android = notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
          await android?.createNotificationChannel(
            AndroidNotificationChannel(
              channelId,
              'صوت مرفوع · ${sound['name'] ?? id}',
              description: 'صوت إشعار مرفوع من مركز تحكم Doctor Bike',
              importance: Importance.max,
              playSound: true,
              sound: UriAndroidNotificationSound(soundUri),
              enableVibration: true,
              showBadge: true,
            ),
          );
          await android?.createNotificationChannel(
            AndroidNotificationChannel(
              '${channelId}_no_vibration',
              'صوت مرفوع · ${sound['name'] ?? id} · بدون اهتزاز',
              description: 'صوت إشعار مرفوع بدون اهتزاز',
              importance: Importance.max,
              playSound: true,
              sound: UriAndroidNotificationSound(soundUri),
              enableVibration: false,
              showBadge: true,
            ),
          );
        }

        rows.add({
          'sound_id': id,
          'version': version,
          'status': 'ready',
          'channel_id': channelId,
        });
      } catch (error) {
        rows.add({
          'sound_id': id,
          'version': version,
          'status': 'failed',
          'channel_id': channelId,
          'error': error.toString(),
        });
      }
    }

    if (rows.isNotEmpty) {
      SocialMediaScope.assertCurrent(lease);
      await api.syncDeviceSounds(fcmToken: fcmToken, sounds: rows);
    }
  }

  Future<bool> playForegroundIfAvailable(Map<String, dynamic> payload) async {
    final lease = PlatformRuntime.lease;
    final url = payload['notification_requested_sound_url']?.toString() ?? '';
    final id = payload['notification_requested_sound_id']?.toString() ?? '';
    final version =
        payload['notification_requested_sound_version']?.toString() ?? '1';
    if (url.isEmpty || id.isEmpty || !Get.isRegistered<DioConsumer>()) {
      return false;
    }

    try {
      final filename =
          payload['notification_requested_sound_filename']?.toString() ?? '';
      final extension = filename.split('.').last.toLowerCase();
      final safeExtension =
          {'wav', 'mp3', 'caf'}.contains(extension) ? extension : 'audio';
      final file = await _download(
        id: int.parse(id),
        version: int.tryParse(version) ?? 1,
        extension: safeExtension,
        url: url,
        iosFilename: filename,
        lease: lease,
      );
      SocialMediaScope.assertCurrent(lease);
      await _player.stop();
      SocialMediaScope.assertCurrent(lease);
      await _player.play(DeviceFileSource(file.path));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<File> _download({
    required int id,
    required int version,
    required String extension,
    required String url,
    required String iosFilename,
    required TenantLease? lease,
  }) async {
    SocialMediaScope.assertCurrent(lease);
    final api = Get.find<DioConsumer>();
    if (url.isEmpty) throw StateError('رابط تحميل الصوت غير متوفر');
    final support = await getApplicationSupportDirectory();
    final directory = Platform.isIOS
        ? Directory('${support.parent.path}/Sounds')
        : Directory('${support.path}/notification_sounds');
    if (!await directory.exists()) await directory.create(recursive: true);
    final safeIosName = iosFilename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final name = Platform.isIOS && safeIosName.isNotEmpty
        ? '${_scope(lease)}$safeIosName'
        : 'sound_${_scope(lease)}${id}_v$version.$extension';
    final file = File('${directory.path}/$name');
    if (!await file.exists() || await file.length() == 0) {
      final response = await api.get(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      SocialMediaScope.assertCurrent(lease);
      await file.writeAsBytes(
        List<int>.from(response.data as List),
        flush: true,
      );
    }
    SocialMediaScope.assertCurrent(lease);
    return file;
  }

  String _scope(TenantLease? lease) {
    if (!PlatformRuntime.installed) return '';
    SocialMediaScope.assertCurrent(lease);
    return '${sha256.convert(utf8.encode('${PlatformRuntime.environment!.storageKey}|${lease!.storeId}|${lease.accountId}')).toString().substring(0, 20)}_';
  }

  Future<void> stop() => _player.stop();

  Future<void> _validateNotificationDuration(File file) async {
    final probe = AudioPlayer();
    try {
      await probe.setSource(DeviceFileSource(file.path));
      final duration = await probe.getDuration();
      if (duration != null && duration > const Duration(seconds: 30)) {
        throw const FormatException('صوت الإشعار يجب ألا يتجاوز 30 ثانية');
      }
    } finally {
      await probe.dispose();
    }
  }
}
