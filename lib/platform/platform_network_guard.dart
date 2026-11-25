import 'dart:io';
import 'tenant_scope.dart';

/// Covers raw image/download clients as well as the scoped Dio consumers.
/// There is no public tenant media contract yet: only audited API URLs pass.
class PlatformNetworkGuard extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    final captured = PlatformRuntime.lease;
    client.findProxy = (uri) {
      final env = PlatformRuntime.environment;
      if (env == null || !env.owns(uri)) {
        throw const SocketException('platform_origin_required');
      }
      if (uri.path.startsWith(Uri.parse(env.identity).path)) return 'DIRECT';
      final api = Uri.parse(env.api).path;
      if (!PlatformRuntime.valid(captured) ||
          !const [
            'me',
            'app/settings',
            'update/profile',
            'platform-devices',
            'online-store/sales-policy'
          ].any((path) => uri.path == '$api$path')) {
        throw const SocketException('tenant_network_path_not_available');
      }
      return 'DIRECT';
    };
    return client;
  }
}
