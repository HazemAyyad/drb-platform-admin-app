import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'platform_environment.dart';
import 'platform_transport.dart';
import 'platform_pool_stub.dart' if (dart.library.io) 'platform_pool_io.dart';
import '../branding/store_branding.dart';
import 'employee_operation_requests.dart';
import 'employee_support_routes.dart';
import 'sales_read_routes.dart';
import 'financial_operation_journal.dart';

class TenantLease {
  TenantLease(
      {required this.storeId,
      required this.accountId,
      required this.token,
      required this.expiresAt,
      required this.epoch,
      this.employeeView,
      this.originalType,
      this.originalName,
      this.support});
  final String? employeeView, originalType, originalName;
  String get grant => token.split('.view.').first;
  final String storeId, accountId, token;
  DateTime expiresAt;
  DateTime lastRenewal = DateTime.now().toUtc();
  Future<void> _dashboardTail = Future<void>.value();

  // These reads compete for a single store lock. Let the previous one finish
  // first, with a bounded wait so a stalled endpoint cannot block the others.
  Future<T> dashboardRead<T>(Future<T> Function() send) async {
    final previous = _dashboardTail;
    final slot = Completer<void>();
    _dashboardTail = slot.future;
    try {
      await previous.timeout(const Duration(milliseconds: 600),
          onTimeout: () {});
      // Dio revalidates this captured grant immediately before sending.
      return await send();
    } finally {
      slot.complete();
    }
  }

  final int epoch;
  Map<String, dynamic>? support;
  final CancelToken cancellation = CancelToken();
  // A single consumer may use the fresh bootstrap result on this lease only.
  final _initialReads = <String, Map<String, dynamic>>{};
  final _age = Stopwatch()..start();

  void seedRead(String path, Map<String, dynamic> response) {
    if (response['status'] == 'success') _initialReads[path] = response;
  }

  Map<String, dynamic>? takeRead(String path) {
    final value = _initialReads.remove(path);
    return PlatformRuntime.valid(this) &&
            _age.elapsed < const Duration(seconds: 30)
        ? value
        : null;
  }

  bool get expired => !expiresAt.isAfter(DateTime.now().toUtc());
}

/// Existing consumers bind to a lease ON CREATION, never a future store token.
class PlatformRuntime {
  static PlatformEnvironment? environment;
  static TenantLease? lease;
  static Dio? _tenantTransport;
  static final _defaultAdapterType = Dio().httpClientAdapter.runtimeType;
  static Future<void> Function(String?)? changeEmployeeView;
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
  static bool Function()? canChooseAnotherStore;
  static bool get canSwitchStore =>
      valid(lease) && (canChooseAnotherStore?.call() ?? false);
  static bool rememberLogin = false;
  static Uri? _realtimeSocket;
  static TenantLease? _realtimeLease;
  static void approveRealtimeSocket(TenantLease captured, Uri uri) {
    if (!valid(captured)) throw StateError('store_context_changed');
    _realtimeSocket = uri;
    _realtimeLease = captured;
  }

  static bool ownsRealtimeSocket(Uri uri) =>
      valid(_realtimeLease) &&
      _realtimeSocket != null &&
      uri.host == _realtimeSocket!.host &&
      (uri.port == 443 || uri.scheme == 'wss' && uri.port == 0) &&
      uri.path == _realtimeSocket!.path &&
      const ['wss', 'https'].contains(uri.scheme);

  static bool allowedRequest(String method, String path) =>
      const [
        'POST me',
        'GET app/settings',
        'PUT app/settings',
        'GET employee/home/data',
        'POST qr-scan',
        'POST employee/wifi-presence',
        'GET qr-generation',
        'GET qr-history',
        'GET employee/my/attendance/history',
        'GET admin/ui-preferences',
        'PUT admin/ui-preferences',
        'POST update/profile',
        'POST platform-devices',
        'DELETE platform-devices',
        'GET online-store/sales-policy',
        'PUT online-store/sales-policy',
        'GET platform-realtime',
        'POST platform-realtime/auth',
        'GET platform-support/conversations',
      ].contains('$method $path') ||
      method == 'POST' &&
          RegExp(r'^(?:admin/impersonate-employee|employee/impersonate)/[1-9][0-9]{0,17}$')
              .hasMatch(path) ||
      SalesReadRoutes.allows(method, path) ||
      EmployeeOperationRequests.allows(method, path) ||
      method == 'GET' && ownsPrivateMediaPath(path) ||
      method == 'GET' &&
          RegExp(r'^platform-support/conversations/[1-9][0-9]*$')
              .hasMatch(path) ||
      method == 'POST' &&
          RegExp(r'^platform-support/conversations/[1-9][0-9]*/(?:messages|read|typing|presence|messages/[1-9][0-9]*/reaction)$')
              .hasMatch(path) ||
      method == 'PUT' &&
          RegExp(r'^platform-support/conversations/[1-9][0-9]*/status$')
              .hasMatch(path);
  static bool get installed => environment != null;
  static String get scopeKey => lease == null
      ? 'inactive_$epoch'
      : '${environment!.storageKey}_${lease!.accountId}_${lease!.storeId}${lease!.employeeView == null ? '' : '_view_${lease!.employeeView!.split('.').first}'}';

  static void invalidate() {
    _realtimeSocket = null;
    _realtimeLease = null;
    lease?.cancellation.cancel('store_context_changed');
    lease = null;
    _tenantTransport?.close(force: true);
    _tenantTransport = null;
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
    if (valid(captured) &&
        dio.httpClientAdapter.runtimeType == _defaultAdapterType) {
      if (_tenantTransport == null) {
        final pool = Dio();
        configurePool(pool);
        _tenantTransport = pool;
      }
      dio.httpClientAdapter =
          PlatformTransport(_tenantTransport!.httpClientAdapter);
    }
    dio.options.baseUrl = environment!.api;
    dio.options.followRedirects = false;
    dio.options.headers = {'Accept': 'application/json', 'lang': 'ar'};
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (!valid(captured) ||
          !environment!.owns(options.uri) ||
          !options.uri.path.startsWith(Uri.parse(environment!.api).path) ||
          options.uri.path.startsWith(Uri.parse(environment!.identity).path)) {
        return handler.reject(_stale(options));
      }
      final relative =
          options.uri.path.substring(Uri.parse(environment!.api).path.length);
      if (!allowedRequest(options.method, relative)) {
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
            'x-tenant-id',
            'x-operation-id'
          ].contains(entry.key.toLowerCase()))
            entry.key: entry.value,
        'Authorization': 'Bearer ${captured.token}',
        'X-Store-ID': captured.storeId,
      };
      try {
        final id = await FinancialOperationJournal.current
            .prepare(options, relative, captured);
        if (id != null) options.headers['X-Operation-ID'] = id;
      } catch (_) {
        if (!valid(captured)) return handler.reject(_stale(options));
        return handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options, statusCode: 409, data: {
              'code': 'financial_identity_unavailable',
              'message': 'تعذر حفظ تأكيد العملية على الجهاز. أعد المحاولة.'
            })));
      }
      if (!valid(captured)) return handler.reject(_stale(options));
      options.cancelToken = captured.cancellation;
      handler.next(options);
    }, onResponse: (response, handler) async {
      if (!valid(captured)) {
        return handler.reject(_stale(response.requestOptions));
      }
      try {
        await FinancialOperationJournal.current
            .complete(response.requestOptions);
      } catch (_) {
        return handler.reject(DioException(
            requestOptions: response.requestOptions,
            type: DioExceptionType.badResponse,
            response: Response(
                requestOptions: response.requestOptions,
                statusCode: 409,
                data: {
                  'code': 'financial_confirmation_pending',
                  'message':
                      'تعذر تأكيد العملية على الجهاز. أعد المحاولة بنفس البيانات.'
                })));
      }
      if (!valid(captured)) {
        return handler.reject(_stale(response.requestOptions));
      }
      EmployeeOperationRequests.current.complete(response.requestOptions);
      handler.next(response);
    }, onError: (error, handler) async {
      if (!valid(captured)) return handler.reject(_stale(error.requestOptions));
      final status = error.response?.statusCode;
      final payload = error.response?.data;
      final request = error.requestOptions;
      final apiPath = Uri.parse(environment!.api).path;
      final relative = request.uri.path.startsWith(apiPath)
          ? request.uri.path.substring(apiPath.length)
          : '';
      final retryable = request.method == 'GET' ||
          request.method == 'POST' &&
              const ['me', 'platform-realtime/auth'].contains(relative) ||
          const ['POST', 'PUT'].contains(request.method) &&
              (request.data is Map || request.data is FormData) &&
              relative.startsWith('platform-support/conversations/') ||
          EmployeeSupportRoutes.allows(request.method, relative) &&
              const ['POST', 'PUT'].contains(request.method) &&
              (request.data == null ||
                  request.data is Map ||
                  request.data is FormData) ||
          EmployeeOperationRequests.allows(request.method, relative) &&
              const ['POST', 'PUT', 'PATCH', 'DELETE']
                  .contains(request.method) &&
              (request.data == null ||
                  request.data is Map ||
                  request.data is FormData);
      final attempt = request.extra['platform_busy_attempt'] as int? ?? 0;
      if (status == 409 &&
          payload is Map &&
          payload['code'] == 'tenant_operation_busy' &&
          retryable &&
          attempt < 3) {
        // This exact rejection happens before the tenant lock/operation starts.
        // Keep the same lease and operation key; clone finalized multipart data.
        // Outages are never retried automatically.
        await Future<void>.delayed(Duration(
            milliseconds: (250 + Random().nextInt(151)) * (1 << attempt)));
        if (!valid(captured)) return handler.reject(_stale(request));
        try {
          final response = await dio.fetch<dynamic>(request.copyWith(
              data: request.data is FormData
                  ? (request.data as FormData).clone()
                  : request.data,
              extra: {
                ...request.extra,
                'platform_busy_attempt': attempt + 1,
              }));
          return handler.resolve(response);
        } on DioException catch (retryError) {
          return handler.next(retryError);
        }
      }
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

  /// Private media URLs contain their store and session; the server rechecks both.
  static bool ownsPrivateMediaPath(String path) {
    final captured = lease;
    if (!valid(captured) || !captured!.token.startsWith('rtp_')) return false;
    late final String decoded;
    try {
      decoded = path.contains('%') ? Uri.decodeComponent(path) : path;
    } on FormatException {
      return false;
    } on ArgumentError {
      return false;
    }
    final segments = decoded.split('/');
    final pathCapability = segments.length >= 7 &&
        RegExp(r'^\d+$').hasMatch(segments[3]) &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(segments[4]);
    return segments.length >= 5 &&
        utf8.encode(segments.last).length <= 255 &&
        segments[0] == 'platform-media' &&
        segments[1] == captured.storeId &&
        segments[2] == captured.token.substring(4).split('.').first &&
        RegExp(r'^(?:EmployeeImages|EmployeeDocumetImages|EmployeeTasksImages|AdminEmployeeTasksImages|EmployeeSubTasks/(?:EmployeeImages|AdminImages)|employeeTasksAudio|EmployeeSignatures/(?:Originals|Processed)|SalaryReceipts/(?:SignatureOriginals|Signatures)|SupportAttachments|SocialMessages|MetaRemote|DepositReceipts|EmployeePointsEvidence|SpecialTasksAdminImages|SpecialTasksAudio|SupSpecialTasksAdminImages|NoteAttachments|customerImages/(?:ID|License)|sellerImages/(?:ID|License)|ImportedAssets|profit-sale-media|SalesOrderMedia|SalesOrderNotes|CustomerSupportImages|PublicProductImages|PublicProductVideos|Projects/(?:Images|PartnershipPapers)|AssetsMedia/(?:images|videos)|Expenses/(?:ExpensesMedia/(?:images|videos)|InvoiceImages)|DestructionsMedia/(?:images|videos)|Pictures|Papers|MaintenanceFiles|MaintenanceServiceMedia|PurchaseEvidence|DebtsReceipts|IncomingCheckImages/(?:front|back)|OutgoingChecksImages(?:/back)?)/[A-Za-z0-9_\u0660-\u0669\u06f0-\u06f9-](?:[A-Za-z0-9_. \u0660-\u0669\u06f0-\u06f9-]{0,253}[A-Za-z0-9_.\u0660-\u0669\u06f0-\u06f9-])?$')
            .hasMatch(segments.skip(pathCapability ? 5 : 3).join('/'));
  }

  static Dio unavailableMediaClient() {
    final dio = Dio();
    if (installed) bind(dio, lease);
    return dio;
  }

  static DioException _stale(RequestOptions request) => DioException(
      requestOptions: request,
      type: DioExceptionType.cancel,
      error: 'store_context_changed');
}
