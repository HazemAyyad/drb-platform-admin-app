import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class PushPresentation {
  static AndroidNotificationDetails android(Map<String, dynamic> data) {
    final candidate = data['notification_channel_id']?.toString() ?? '';
    final safe = RegExp(r'^dr_bike_[a-z0-9_]{1,120}$').hasMatch(candidate);
    final channel = safe ? candidate : 'retail_platform_updates';
    final resource = data['notification_android_sound']?.toString() ?? '';
    final custom = candidate.startsWith('dr_bike_custom_');
    return AndroidNotificationDetails(
      channel,
      'إشعارات المتجر',
      importance: Importance.high,
      priority:
          data['notification_priority'] == 'low' ? Priority.low : Priority.high,
      icon: '@drawable/ic_notification',
      enableVibration: data['notification_vibration'] != '0',
      visibility: data['notification_lock_screen'] == '0'
          ? NotificationVisibility.secret
          : NotificationVisibility.private,
      sound: safe &&
              !custom &&
              resource != 'default' &&
              RegExp(r'^[a-z][a-z0-9_]{0,99}$').hasMatch(resource)
          ? RawResourceAndroidNotificationSound(resource)
          : null,
    );
  }
}
