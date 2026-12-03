import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:doctorbike/platform/push_presentation.dart';

void main() {
  test(
      'store notification settings select sound and privacy without accepting URLs',
      () {
    final details = PushPresentation.android({
      'notification_channel_id': 'dr_bike_admin_notifications_no_vibration',
      'notification_android_sound': 'admin_login',
      'notification_vibration': '0',
      'notification_lock_screen': '0',
      'notification_priority': 'low',
    });
    expect(details.enableVibration, isFalse);
    expect(details.visibility, NotificationVisibility.secret);
    expect(details.priority, Priority.low);
    expect(details.sound, isA<RawResourceAndroidNotificationSound>());
    final unsafe = PushPresentation.android({
      'notification_channel_id': 'https://other.example/sound',
      'notification_android_sound': '/private/file.mp3'
    });
    expect(unsafe.channelId, 'retail_platform_updates');
    expect(unsafe.sound, isNull);
  });
}
