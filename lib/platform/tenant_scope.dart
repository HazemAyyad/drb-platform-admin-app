import 'package:dio/dio.dart';
import 'platform_environment.dart';
import '../branding/store_branding.dart';

class TenantLease {
  TenantLease(
      {required this.storeId,
      required this.accountId,
      required this.token,
      required this.expiresAt,
      required this.epoch,
      this.support});
  final String storeId, accountId, token;
  final DateTime expiresAt;
  final int epoch;
  Map<String, dynamic>? support;
  final CancelToken cancellation = CancelToken();
  bool get expired => !expiresAt.isAfter(DateTime.now().toUtc());
}

/// Existing consumers bind to a lease ON CREATION, never a future store token.
class PlatformRuntime {
  static PlatformEnvironment? environment;
  static TenantLease? lease;
  static int epoch = 0;
  static Map<String, dynamic>? userPayload;
  static StoreBranding? branding;
  static bool canEditBranding = false;
  static Future<void> Function()? onEditBranding;
  static Future<void> Function()? onEditSalesPolicy;
  static final Map<String, Object> _scopedValues = {};
  static T scoped<T extends Object>(String key, T Function() create) =>
      _scopedValues.putIfAbsent(key, create) as T;
  static Future<void> Function(int, Map<String, dynamic>)? onTenantFailure;
  static Future<void> Function()? onLogout;
  static Future<void> Function()? onBeforeTenantClear;
  static Future<void> Function(String, String, bool)? onLogin;
  static Future<void> Function()? onChooseStore;
  static bool rememberLogin = false;
  static bool get installed => environment != null;
  static String get scopeKey => lease == null
      ? 'inactive_$epoch'
      : '${environment!.storageKey}_${lease!.accountId}_${lease!.storeId}';

  static void invalidate() {
    lease?.cancellation.cancel('store_context_changed');
    lease = null;
    userPayload = null;
    branding = null;
    canEditBranding = false;
    _scopedValues.clear();
    epoch++;
  }

  static bool valid(TenantLease? captured) =>
      captured != null &&
      identical(captured, lease) &&
      captured.epoch == epoch &&
      !captured.expired &&
      !captured.cancellation.isCancelled;

  static void bind(Dio dio, TenantLease? captured) {
    dio.options.baseUrl = environment!.api;
    dio.options.followRedirects = false;
    dio.options.headers = {'Accept': 'application/json', 'lang': 'ar'};
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (!valid(captured) ||
          !environment!.owns(options.uri) ||
          !options.uri.path.startsWith(Uri.parse(environment!.api).path) ||
          options.uri.path.startsWith(Uri.parse(environment!.identity).path)) {
        return handler.reject(_stale(options));
      }
      final relative =
          options.uri.path.substring(Uri.parse(environment!.api).path.length);
      if (!const [
        'POST me',
        'GET app/settings',
        'POST update/profile',
        'POST platform-devices',
        'DELETE platform-devices',
        'GET online-store/sales-policy',
        'PUT online-store/sales-policy'
      ].contains('${options.method} $relative')) {
        return handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options, statusCode: 503, data: {
              'code': 'tenant_feature_not_available',
              'message': 'هذه الوظيفة غير متاحة للمحل حاليًا.'
            })));
      }
      if (captured!.support?['read_only'] == true &&
          !const ['POST me', 'GET app/settings']
              .contains('${options.method} $relative')) {
        return handler.reject(DioException(
            requestOptions: options,
            response: Response(
                requestOptions: options,
                statusCode: 403,
                data: {'code': 'support_read_only'}),
            type: DioExceptionType.badResponse));
      }
      options.headers = {
        for (final entry in options.headers.entries)
          if (!const [
            'authorization',
            'x-store-id',
            'x-store-uuid',
            'x-tenant-id'
          ].contains(entry.key.toLowerCase()))
            entry.key: entry.value,
        'Authorization': 'Bearer ${captured.token}',
        'X-Store-ID': captured.storeId,
      };
      options.cancelToken = captured.cancellation;
      handler.next(options);
    }, onResponse: (response, handler) {
      if (!valid(captured)) {
        return handler.reject(_stale(response.requestOptions));
      }
      handler.next(response);
    }, onError: (error, handler) async {
      if (!valid(captured)) return handler.reject(_stale(error.requestOptions));
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        final data = error.response?.data;
        await onTenantFailure?.call(
            status!, data is Map ? Map<String, dynamic>.from(data) : {});
      }
      handler.next(error);
    }));
  }

  static Dio createTenantClient() {
    final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30)));
    bind(dio, lease);
    return dio;
  }

  /// Media and integrations stay disabled until the server's tenant audit.
  static Dio unavailableMediaClient() => Dio()
    ..interceptors.add(InterceptorsWrapper(
        onRequest: (request, handler) => handler.reject(DioException(
            requestOptions: request,
            type: DioExceptionType.cancel,
            error: 'tenant_media_not_available'))));

  static DioException _stale(RequestOptions request) => DioException(
      requestOptions: request,
      type: DioExceptionType.cancel,
      error: 'store_context_changed');
}
