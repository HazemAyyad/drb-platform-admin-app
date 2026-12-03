class NotificationOperationRoutes {
  static bool allows(String method, String path) {
    if (method == 'GET' &&
        RegExp(r'^admin/(?:notification-(?:catalog|policies|templates|sounds|sounds-manifest|devices|deliveries|audience-options|employee-options|audits)|notification-sounds/[1-9][0-9]{0,17}/file)$')
            .hasMatch(path)) {
      return true;
    }
    return isWrite(method, path);
  }

  static bool isWrite(String method, String path) => RegExp(
          r'^(?:PUT admin/notification-(?:policies|templates)/[a-z][a-z0-9_]{0,99}|POST admin/notification-policies/[a-z][a-z0-9_]{0,99}/reset|POST admin/notification-sounds|(?:PUT|DELETE) admin/notification-sounds/[1-9][0-9]{0,17}|POST admin/notification-device-sounds/sync|POST admin/notifications/manual-employees|POST admin/notification-deliveries/[1-9][0-9]{0,17}/retry|POST admin/notifications/[1-9][0-9]{0,17}/(?:delivery-event|retry))$')
      .hasMatch('$method $path');
}
