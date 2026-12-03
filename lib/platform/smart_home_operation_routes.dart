/// Explicit shop-local contracts; original server device/room permissions apply.
class SmartHomeOperationRoutes {
  static const id = r'[1-9][0-9]{0,17}';
  static final _reads = RegExp(
      '^GET smart-home/(?:bootstrap|tuya-user|owners|homes(?:/$id(?:/rooms)?)?|devices(?:/$id(?:/(?:functions|schedules|activity|permissions))?)?|employees/$id/devices|event-logs|scenes(?:/$id)?)\$');
  static final _writes = RegExp(
      '^(?:PUT smart-home/tuya-user|POST smart-home/(?:homes|homes/$id/rooms|devices/(?:sync|register)|scenes(?:/$id/executions)?)|(?:PUT|DELETE) smart-home/(?:homes/$id|rooms/$id|scenes/$id)|PUT smart-home/(?:devices/reorder|devices/$id/permissions|employees/$id/devices)|PATCH smart-home/(?:devices/$id(?:/location)?|devices/$id/functions/$id)|DELETE smart-home/devices/$id|POST smart-home/(?:devices/$id/(?:schedules|status|activity-log|control-log)|event-logs)|(?:PUT|DELETE) smart-home/devices/$id/schedules/$id)\$');
  static bool isRead(String method, String path) =>
      _reads.hasMatch('$method $path');
  static bool allows(String method, String path) =>
      isRead(method, path) || _writes.hasMatch('$method $path');
}
