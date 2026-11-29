import 'dart:io';
import 'tenant_scope.dart';

/// Covers raw image/download clients as well as the scoped Dio consumers.
/// Only audited API URLs and session-bound private media pass.
class PlatformNetworkGuard extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = connectionProxyFor(PlatformRuntime.lease);
    return client;
  }

  // Flutter reuses its image HttpClient across workspaces. Signed media carries
  // its store and session in the URL; only that active URL can use the new lease.
  static String Function(Uri) connectionProxyFor(TenantLease? captured) =>
      (uri) {
        final env = PlatformRuntime.environment;
        final api = env == null ? '' : Uri.parse(env.api).path;
        if (api.isNotEmpty &&
            uri.path.startsWith(api) &&
            PlatformRuntime.ownsPrivateMediaPath(
                uri.path.substring(api.length))) {
          return proxyFor(PlatformRuntime.lease)(uri);
        }
        return proxyFor(captured)(uri);
      };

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
            !const ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'].any((method) =>
                PlatformRuntime.allowedRequest(
                    method, uri.path.substring(api.length)))) {
          throw const SocketException('tenant_network_path_not_available');
        }
        return 'DIRECT';
      };
}
