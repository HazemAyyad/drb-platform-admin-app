import 'dart:io';
import 'tenant_scope.dart';

/// Covers raw image/download clients as well as the scoped Dio consumers.
/// There is no public tenant media contract yet: only audited API URLs pass.
class PlatformNetworkGuard extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = proxyFor(PlatformRuntime.lease);
    return client;
  }

  static String Function(Uri) proxyFor(TenantLease? captured) => (uri) {
        final env = PlatformRuntime.environment;
        if (PlatformRuntime.valid(captured) &&
            PlatformRuntime.ownsRealtimeSocket(uri)) {
          return 'DIRECT';
        }
        if (env == null ||
            !const ['http', 'https'].contains(uri.scheme) ||
            !env.owns(uri)) {
          throw const SocketException('platform_origin_required');
        }
        if (uri.path.startsWith(Uri.parse(env.identity).path)) return 'DIRECT';
        final api = Uri.parse(env.api).path;
        if (!PlatformRuntime.valid(captured) ||
            !uri.path.startsWith(api) ||
            !const ['GET', 'POST', 'PUT', 'DELETE'].any((method) =>
                PlatformRuntime.allowedRequest(
                    method, uri.path.substring(api.length)))) {
          throw const SocketException('tenant_network_path_not_available');
        }
        return 'DIRECT';
      };
}
