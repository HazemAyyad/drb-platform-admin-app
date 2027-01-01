import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'central_session_store.dart';
import 'platform_environment.dart';
import 'tenant_scope.dart';
import 'platform_pool_stub.dart' if (dart.library.io) 'platform_pool_io.dart';
import '../branding/store_branding.dart';
import 'push_binding.dart';

enum PlatformStage {
  restoring,
  signedOut,
  stores,
  changing,
  active,
  unavailable
}

class StoreChoice {
  StoreChoice(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'].toString();
  String? get organizationId => data['organization_id'] as String?;
  String? get organizationName => data['organization_name'] as String?;
  String get name =>
      (data['display_name'] ?? data['name'])?.toString() ?? 'محل';
  late final StoreBranding? branding =
      StoreBranding.parse(data['branding'], storeId: id);
  DateTime? get lastEnteredAt =>
      DateTime.tryParse(data['last_entered_at']?.toString() ?? '')?.toLocal();
  String get role => data['role']?.toString() ?? '';
  String get roleLabel =>
      const {
        'owner': 'مالك',
        'manager': 'مدير',
        'employee': 'موظف',
        'support': 'دعم'
      }[role] ??
      'عضو';
  String get status => data['status']?.toString() ?? 'draft';
  bool get available => data['available'] == true;
  String get stateLabel => available
      ? 'جاهز'
      : switch (status) {
          'draft' => 'بانتظار التجهيز',
          'provisioning' => 'جارٍ تجهيز المحل',
          'maintenance' => 'المحل قيد الصيانة',
          'suspended' => 'المحل موقوف',
          'active' => 'الاشتراك أو الصلاحية غير متاحين',
          _ => 'المحل غير متاح',
        };
}

class PlatformSession extends ChangeNotifier {
  PushBinding? get pushBinding {
    final lease = PlatformRuntime.lease;
    if (stage != PlatformStage.active ||
        !PlatformRuntime.valid(lease) ||
        lease!.support != null) {
      return null;
    }
    final token =
        RegExp(r'^rtp_([0-9a-f-]{36})\.[0-9a-f]{64}$').firstMatch(lease.token);
    if (token == null) return null;
    return PushBinding(
        storeId: lease.storeId,
        actorId: lease.accountId,
        actorKind: 'admin',
        authBinding: token.group(1)!,
        expiresAt: lease.expiresAt);
  }

  Future<void> registerPushDevice(
      String installation, String token, String applicationId) async {
    final captured = PlatformRuntime.lease;
    if (pushBinding == null || tenant == null) {
      throw StateError('push_session_required');
    }
    final response = await tenant!.post('platform-devices', data: {
      'installation_id': installation,
      'token': token,
      'application_id': applicationId,
      'platform':
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    });
    final body = response.data;
    if (!PlatformRuntime.valid(captured) ||
        body is! Map ||
        body['store_id'] != captured!.storeId ||
        body['device_id'] is! String) {
      throw StateError('push_session_changed');
    }
  }

  PlatformSession(
      {required this.environment,
      required this.storage,
      required this.resetLocalState,
      this.installedVersion,
      this.prepareLocalSession,
      this.brandingCache,
      Dio? identityClient,
      Dio Function()? tenantFactory})
      : identity = identityClient ?? Dio(),
        _tenantFactory = tenantFactory ?? PlatformRuntime.createTenantClient {
    PlatformRuntime.environment = environment;
    if (identityClient == null) configurePool(identity);
    PlatformRuntime.changeEmployeeView = _changeEmployeeView;
    identity.options = BaseOptions(
        baseUrl: environment.identity,
        headers: {'Accept': 'application/json'},
        followRedirects: false,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30));
    identity.interceptors
        .add(InterceptorsWrapper(onRequest: (request, handler) {
      if (!environment.owns(request.uri) ||
          !request.uri.path.startsWith(Uri.parse(environment.identity).path)) {
        return handler.reject(DioException(
            requestOptions: request, type: DioExceptionType.cancel));
      }
      handler.next(request);
    }));
    PlatformRuntime.onTenantFailure = _tenantFailed;
    PlatformRuntime.onLogout = logout;
    PlatformRuntime.onChooseStore = chooseAnother;
    PlatformRuntime.canChooseAnotherStore = () =>
        ready &&
        !isSupport &&
        (ownedOrganizations.isNotEmpty ||
            stores.map((store) => store.id).toSet().length > 1);
    PlatformRuntime.onLogin = (email, password, remember) =>
        login(email, password, remember: remember);
  }

  final PlatformEnvironment environment;
  final Future<Map<String, dynamic>?> Function()? installedVersion;

  Future<void> _recordVersion(TenantLease lease) async {
    try {
      final info = await installedVersion?.call();
      if (info == null || !PlatformRuntime.valid(lease) || _disposed) return;
      await _central('POST', 'app-version',
          data: {...info, 'store_id': lease.storeId});
    } catch (_) {
      // Version reporting must never interrupt entry into a shop.
    }
  }

  final CentralSessionStore storage;
  final Future<void> Function() resetLocalState;
  final Future<void> Function()? prepareLocalSession;
  final BrandingCache? brandingCache;
  StoreBranding? branding;
  final Dio identity;
  final Dio Function() _tenantFactory;
  Dio? tenant;
  PlatformStage stage = PlatformStage.restoring;
  String message = '';
  String? _centralToken;
  Map<String, dynamic>? account, localUser, settings;
  List<StoreChoice> stores = [];
  List<Map<String, dynamic>> ownedOrganizations = [];
  DateTime? _storeInvitationExpiresAt;
  Timer? _storeInvitationExpiry;
  bool get hasStoreInvitation =>
      _storeInvitationExpiresAt?.isAfter(DateTime.now()) ?? false;
  String? invitationCode;
  DateTime? _invitationExpiresAt;
  Timer? _invitationExpiry;
  Uri? _pendingInvitation;
  StoreChoice? selected;
  Timer? _expiry;
  Future<bool>? _renewal;
  bool _disposed = false;
  bool _foreground = true;
  int _revision = 0;
  bool _busy = false;
  bool get busy => _busy;
  bool get openingOnlyStore =>
      stores.length == 1 && stage == PlatformStage.changing;
  bool get restoringAccess =>
      stage == PlatformStage.active &&
      PlatformRuntime.lease != null &&
      PlatformRuntime.lease!.expired;
  bool get isSupport => PlatformRuntime.lease?.support != null;
  bool get readOnly => PlatformRuntime.lease?.support?['read_only'] == true;
  bool get ready =>
      stage == PlatformStage.active &&
      PlatformRuntime.valid(PlatformRuntime.lease);

  Future<Map<String, dynamic>> _central(String method, String path,
      {Object? data, String? token, String? logoHash}) async {
    final response = await identity.request(path,
        data: data,
        options: Options(method: method, headers: {
          if (logoHash != null) 'X-Store-Logo-SHA256': logoHash,
          if (path.endsWith('/switch')) 'X-Store-Bootstrap': '1',
          'Authorization': (token ?? _centralToken) == null
              ? null
              : 'Bearer ${token ?? _centralToken}'
        }));
    if (response.data is! Map) {
      throw const FormatException('تعذر قراءة رد المنصة');
    }
    return Map<String, dynamic>.from(response.data);
  }

  Future<Map<String, dynamic>> activityProfile(
      {String? photo, bool save = false}) async {
    if (!ready || isSupport || PlatformRuntime.lease?.employeeView != null) {
      throw StateError('تعديل الملف متاح للحساب الشخصي فقط.');
    }
    final lease = PlatformRuntime.lease;
    final actor = account?['id'];
    final result = await _central(save ? 'PATCH' : 'GET', 'me/profile',
        data: save ? {'photo_base64': photo} : null);
    if (!identical(lease, PlatformRuntime.lease) ||
        account?['id'] != actor ||
        !ready) {
      throw StateError('تغيّرت الجلسة. افتح الملف الشخصي من جديد.');
    }
    account = {
      ...?account,
      ...Map<String, dynamic>.from(result['user'] as Map)
    };
    notifyListeners();
    return account!;
  }

  Future<void> restore() => _action(() async {
        branding = brandingCache?.last;
        _centralToken = await storage.read();
        PlatformRuntime.rememberLogin = false;
        if (_centralToken == null) {
          stage = PlatformStage.signedOut;
          await _checkPendingInvitation();
          return;
        }
        final me = await _central('GET', 'me');
        PlatformRuntime.rememberLogin = me['remember'] == true;
        account = Map<String, dynamic>.from(me['user'] as Map);
        await _loadStores(autoSelect: true, restoreLast: true);
        await _checkPendingInvitation();
      });

  Future<void> login(String email, String password, {bool remember = false}) =>
      _action(() async {
        // A rejected central login must keep the original login form intact.
        if (stage != PlatformStage.signedOut || PlatformRuntime.lease != null) {
          await _clearTenant();
        }
        await storage.clear();
        _centralToken = null;
        final data = await _central('POST', 'auth/login', data: {
          'email': email.trim(),
          'password': password,
          'remember': remember
        });
        final token = data['platform_token']?.toString() ?? '';
        if (!token.startsWith('rps_')) {
          throw const FormatException('تعذر التحقق من جلسة المنصة');
        }
        _centralToken = token;
        PlatformRuntime.rememberLogin = remember;
        account = Map<String, dynamic>.from(data['user'] as Map);
        // Both policies survive closing the app; remember controls the server's
        // inactivity window (one week or one month), never password storage.
        await storage.write(token);
        await _loadStores(autoSelect: true);
      });

  Future<void> reloadStores() => _action(() => _loadStores());
  Future<void> _loadStores(
      {bool autoSelect = false, bool restoreLast = false}) async {
    // A cold offline restore may retain only the central token. Recover the
    // central identity before allowing a store selection once connectivity returns.
    if (account == null) {
      final me = await _central('GET', 'me');
      account = Map<String, dynamic>.from(me['user'] as Map);
    }
    final data = await _central('GET', 'stores');
    stores = (data['stores'] as List)
        .map((s) => StoreChoice(Map<String, dynamic>.from(s as Map)))
        .toList();
    ownedOrganizations = (data['owned_organizations'] as List? ?? [])
        .map((organization) => Map<String, dynamic>.from(organization as Map))
        .toList();
    _storeInvitationExpiry?.cancel();
    _storeInvitationExpiresAt =
        DateTime.tryParse(data['store_invitation_expires_at'].toString());
    if (hasStoreInvitation) {
      _storeInvitationExpiry =
          Timer(_storeInvitationExpiresAt!.difference(DateTime.now()), () {
        if (!_disposed) notifyListeners();
      });
    }
    stage = PlatformStage.stores;
    branding = null; // The central picker has no selected store identity.
    if (restoreLast && !hasStoreInvitation && _pendingInvitation == null) {
      final history = stores.where((s) => s.lastEnteredAt != null).toList()
        ..sort((a, b) => b.lastEnteredAt!.compareTo(a.lastEnteredAt!));
      if (history.isNotEmpty) {
        final last = history.first;
        // Leave the choice to the user if the latest entry is ambiguous or blocked.
        if (last.available &&
            last.role != 'support' &&
            (history.length == 1 ||
                last.lastEnteredAt != history[1].lastEnteredAt)) {
          await _enter(last, restoring: true);
        }
        return;
      }
    }
    if (autoSelect &&
        ownedOrganizations.isEmpty &&
        !hasStoreInvitation &&
        stores.length == 1 &&
        stores.single.available) {
      await _enter(stores.single, restoring: restoreLast);
    }
  }

  Future<Map<String, dynamic>> organizationRequest(String method, String path,
          {Object? data}) =>
      _central(method, path, data: data);

  void receiveInvitationLink(Uri uri) {
    if (uri.scheme != 'drbikeplatform' || uri.host != 'store-invitation')
      return;
    _pendingInvitation = uri;
    if (stage != PlatformStage.restoring) unawaited(_checkPendingInvitation());
  }

  Future<void> _checkPendingInvitation() async {
    final uri = _pendingInvitation;
    _pendingInvitation = null;
    final code = uri?.pathSegments.singleOrNull;
    if (code == null ||
        !RegExp(r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\.[0-9a-f]{64}$')
            .hasMatch(code)) return;
    final revision = _revision;
    final parts = code.split('.');
    try {
      final result = await _central('POST', 'invitations/${parts[0]}/check',
          data: {'invitation_token': parts[1]});
      final expires = DateTime.tryParse(result['expires_at'].toString());
      if (_disposed ||
          revision != _revision ||
          result['available'] != true ||
          expires == null ||
          !expires.isAfter(DateTime.now())) return;
      _invitationExpiry?.cancel();
      invitationCode = code;
      _invitationExpiresAt = expires;
      _invitationExpiry =
          Timer(expires.difference(DateTime.now()), clearInvitationCode);
      notifyListeners();
    } on DioException {
      if (!_disposed && revision == _revision) {
        message =
            'تعذر فتح الدعوة. تأكد من الرابط والحساب المدعو أو حاول مجددًا.';
        notifyListeners();
      }
    }
  }

  bool get hasInvitationLink =>
      invitationCode != null &&
      (_invitationExpiresAt?.isAfter(DateTime.now()) ?? false);

  void clearInvitationCode() {
    _invitationExpiry?.cancel();
    invitationCode = null;
    _invitationExpiresAt = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> reloadAfterInvitation() => _action(() async {
        if (ready) await _clearTenant();
        await _loadStores();
      });

  Future<void> acceptStoreInvitation(String id, String secret,
      {required bool existingAccount,
      String? email,
      String? name,
      String? password}) async {
    String? temporaryToken;
    if (existingAccount && account == null) {
      final login = await _central('POST', 'auth/login',
          data: {'email': email, 'password': password});
      temporaryToken = login['platform_token'] as String;
    }
    try {
      await _central('POST', 'invitations/$id/accept',
          token: temporaryToken,
          data: {
            'invitation_token': secret,
            if (!existingAccount) 'name': name,
            if (!existingAccount) 'password': password,
            if (!existingAccount) 'password_confirmation': password,
          });
    } finally {
      if (temporaryToken != null) {
        try {
          await _central('POST', 'auth/logout', token: temporaryToken);
        } on DioException {
          // The server expires temporary sessions even if logout loses connectivity.
        }
      }
    }
  }

  Future<void> requestAccountRecovery(String email) async {
    await _central('POST', 'auth/recovery/request', data: {'email': email});
  }

  Future<String> startOrganizationRegistration(
      Map<String, String> details) async {
    final result = await _central(
      'POST',
      'auth/organization-registration/start',
      data: details,
    );
    return result['registration_id'] as String;
  }

  Future<void> verifyOrganizationRegistration(String id, String code) async {
    await _central('POST', 'auth/organization-registration/verify', data: {
      'registration_id': id,
      'code': code,
    });
  }

  Future<int> resendOrganizationRegistration(String id) async {
    final result = await _central(
        'POST', 'auth/organization-registration/resend',
        data: {'registration_id': id});
    return result['resend_after'] as int? ?? 60;
  }

  Future<void> resetAccountPassword({
    required String email,
    required String code,
    required String password,
    required String confirmation,
  }) async {
    await _central('POST', 'auth/recovery/reset', data: {
      'email': email,
      'code': code,
      'password': password,
      'password_confirmation': confirmation,
    });
  }

  Future<void> enter(StoreChoice store) => _action(() => _enter(store));
  Future<void> _enter(StoreChoice store, {bool restoring = false}) async {
    if (!store.available) {
      message = store.stateLabel;
      stage = PlatformStage.stores;
      return;
    }
    stage = restoring ? PlatformStage.restoring : PlatformStage.changing;
    await _clearTenant();
    selected = store;
    branding = brandingCache?.forStore(store.id);
    notifyListeners();
    final logo = store.branding?.logo ?? branding?.logo;
    final encoded = logo == null ? null : base64Encode(logo);
    final data = await _central('POST', 'stores/${store.id}/switch',
        logoHash: encoded == null
            ? null
            : sha256.convert(utf8.encode(encoded)).toString());
    final bootstrap = data.containsKey('branding')
        ? data
        : await _central('GET', 'stores/${store.id}/bootstrap');
    selected =
        StoreChoice({...store.data, 'workspace': bootstrap['workspace']});
    final visual = bootstrap['branding'];
    branding = StoreBranding.parse(
        visual is Map && visual['reuse_logo'] == true && encoded != null
            ? {...visual, 'logo_base64': encoded}
            : visual,
        storeId: store.id);
    if (branding != null) await brandingCache?.save(branding!);
    await _attach(
        store.id,
        data['store_token'].toString(),
        DateTime.now().toUtc().add(
            Duration(seconds: (data['expires_in'] as num?)?.toInt() ?? 3600)));
  }

  Future<void> chooseAnother() => _action(() async {
        if (stage != PlatformStage.unavailable &&
            !isSupport &&
            !PlatformRuntime.canSwitchStore) return;
        if (isSupport) await _endSupportRemote();
        await _clearTenant();
        await _loadStores();
      });

  Future<void> renew() async {
    final store = selected;
    if (store?.role == 'support') return;
    if (store != null) {
      await enter(store);
    } else if (stage == PlatformStage.unavailable) {
      await _action(() => _loadStores(autoSelect: true, restoreLast: true));
    }
  }

  Future<void> startSupport(String storeId, String reason) => _action(() async {
        stage = PlatformStage.changing;
        await _clearTenant();
        notifyListeners();
        final data = await _central('POST', 'support-access',
            data: {'store_id': storeId.trim(), 'reason': reason.trim()});
        final support = Map<String, dynamic>.from(data['support'] as Map);
        branding =
            StoreBranding.parse(data['branding'], storeId: storeId.trim());
        if (branding != null) await brandingCache?.save(branding!);
        selected = StoreChoice({
          'id': storeId.trim(),
          'name': 'دعم المحل ${storeId.trim()}',
          'role': 'support',
          'status': 'active',
          'available': true
        });
        await _attach(storeId.trim(), data['store_token'].toString(),
            DateTime.parse(support['expires_at'].toString()),
            support: support);
      });

  Future<void> enableSupportWrite(String reason) => _action(() async {
        final support = PlatformRuntime.lease?.support;
        if (support == null) return;
        final data = await _central('PATCH', 'support-access/${support['id']}',
            data: {'confirm_write': true, 'write_reason': reason.trim()});
        PlatformRuntime.lease!.support =
            Map<String, dynamic>.from(data['support'] as Map);
      });

  Future<void> _changeEmployeeView(String? selector) => _action(() async {
        final previous = PlatformRuntime.lease;
        if (!ready ||
            previous == null ||
            previous.support != null ||
            (selector == null) == (previous.employeeView == null)) return;
        if (selector != null &&
            !RegExp(r'^[1-9][0-9]{0,17}\.[a-f0-9]{64}$').hasMatch(selector)) {
          throw const FormatException('invalid_employee_view');
        }
        final original = localUser?['user'] as Map?;
        final visual = branding;
        stage = PlatformStage.changing;
        await _clearTenant();
        branding = visual;
        await _attach(previous.storeId, previous.grant, previous.expiresAt,
            employeeView: selector,
            originalType:
                selector == null ? null : original?['type'] as String?,
            originalName:
                selector == null ? null : original?['name'] as String?);
      });

  Future<void> _attach(String storeId, String token, DateTime expires,
      {Map<String, dynamic>? support,
      String? employeeView,
      String? originalType,
      String? originalName}) async {
    if (!token.startsWith('rtp_') || !expires.isAfter(DateTime.now().toUtc())) {
      throw const FormatException('انتهت جلسة المحل');
    }
    final lease = TenantLease(
        storeId: storeId,
        accountId: account!['id'].toString(),
        token: employeeView == null ? token : '$token.view.$employeeView',
        employeeView: employeeView,
        originalType: originalType,
        originalName: originalName,
        expiresAt: expires,
        epoch: PlatformRuntime.epoch,
        support: support);
    PlatformRuntime.lease = lease;
    final client = _tenantFactory();
    tenant = client;
    final profile = await client.post('me',
        options:
            Options(headers: {if (support == null) 'X-Store-Bootstrap': '1'}));
    if (!PlatformRuntime.valid(lease) ||
        (profile.data as Map)['status'] != 'success') {
      throw const FormatException('تعذر تحميل صلاحيات المستخدم');
    }
    final profileData = Map<String, dynamic>.from(profile.data as Map);
    final initial = profileData.remove('app_settings');
    final preferences = profileData.remove('ui_preferences');
    final result = initial is Map &&
            initial['status'] == 'success' &&
            initial['settings'] is Map
        ? initial
        : (await client.get('app/settings')).data as Map;
    if (!PlatformRuntime.valid(lease)) return;
    final user = profileData['user'];
    final expectedType = employeeView != null || selected?.role == 'employee'
        ? 'employee'
        : 'admin';
    if (user is! Map || user['type'] != expectedType) {
      throw const FormatException('تعذر مطابقة صلاحيات المستخدم مع المحل.');
    }
    if (expectedType == 'employee' &&
        (user['employee'] is! Map ||
            (int.tryParse('${user['employee']['id']}') ?? 0) < 1)) {
      throw const FormatException('تعذر مطابقة ملف الموظف مع الحساب.');
    }
    localUser = profileData;
    PlatformRuntime.branding = branding;
    PlatformRuntime.canEditBranding =
        selected?.role == 'owner' && support == null && employeeView == null;
    PlatformRuntime.userPayload = localUser;
    settings = Map<String, dynamic>.from(result);
    lease.seedRead('app/settings', settings!);
    if (expectedType == 'admin' &&
        preferences is Map &&
        preferences['data'] is Map) {
      lease.seedRead(
          'admin/ui-preferences', Map<String, dynamic>.from(preferences));
    }
    await prepareLocalSession?.call();
    if (!PlatformRuntime.valid(lease)) return;
    stage = PlatformStage.active;
    if (support == null &&
        employeeView == null &&
        ['restaurant', 'supermarket'].contains(selected?.data['workspace'])) {
      try {
        final profile = await _central('GET', 'me/profile');
        if (PlatformRuntime.valid(lease)) {
          account = {
            ...?account,
            ...Map<String, dynamic>.from(profile['user'] as Map)
          };
        }
      } catch (_) {/* A missing photo never blocks entering a store. */}
    }
    _scheduleExpiry(lease);
    if (lease.support == null &&
        employeeView == null &&
        installedVersion != null) {
      unawaited(_recordVersion(lease));
    }
  }

  void _scheduleExpiry(TenantLease lease) {
    _expiry?.cancel();
    final remaining = lease.expiresAt.difference(DateTime.now().toUtc());
    final delay =
        lease.support == null && remaining > const Duration(minutes: 1)
            ? remaining - const Duration(minutes: 1)
            : remaining.isNegative
                ? Duration.zero
                : remaining;
    _expiry = Timer(delay, () {
      if (lease.support != null) {
        unawaited(_expireStore());
      } else {
        unawaited(refreshAccess());
      }
    });
  }

  /// The backend extends this exact grant, preserving navigation, controllers,
  /// pending financial operation IDs and the selected shop. Never replay writes.
  Future<bool> refreshAccess() {
    if (_renewal != null) return _renewal!;
    final lease = PlatformRuntime.lease;
    if (_disposed ||
        !_foreground ||
        _busy ||
        stage != PlatformStage.active ||
        lease == null ||
        lease.support != null ||
        _centralToken == null) {
      return Future.value(false);
    }
    final pending = _refreshAccess(lease);
    _renewal = pending;
    if (lease.expired) notifyListeners();
    return pending.whenComplete(() {
      if (identical(_renewal, pending)) _renewal = null;
    });
  }

  bool _sameLease(TenantLease lease) =>
      !_disposed &&
      identical(PlatformRuntime.lease, lease) &&
      lease.epoch == PlatformRuntime.epoch;

  Future<bool> _refreshAccess(TenantLease lease) async {
    try {
      final response = await _central('POST', 'stores/${lease.storeId}/renew',
          data: {'store_token': lease.grant});
      if (!_sameLease(lease)) return false;
      final expiry = DateTime.tryParse('${response['expires_at']}')?.toUtc();
      if (response['store_id'] != lease.storeId ||
          expiry == null ||
          !expiry.isAfter(DateTime.now().toUtc())) {
        throw const FormatException('invalid_renewed_store_session');
      }
      lease.expiresAt = expiry;
      lease.lastRenewal = DateTime.now().toUtc();
      message = '';
      _scheduleExpiry(lease);
      notifyListeners();
      return true;
    } catch (error) {
      if (!_sameLease(lease)) return false;
      final status = error is DioException ? error.response?.statusCode : null;
      final payload = error is DioException ? error.response?.data : null;
      final centralExpired = status == 401 &&
          payload is Map &&
          const [
            'platform_session_expired',
            'platform_token_invalid',
            'platform_token_required'
          ].contains(payload['code']);
      if (centralExpired) {
        _centralToken = null;
        account = null;
        PlatformRuntime.rememberLogin = false;
        await storage.clear();
      }
      if (status != 401 && status != 403 && !lease.expired) {
        // A temporary network failure must not discard a still-valid grant.
        _expiry?.cancel();
        final remaining = lease.expiresAt.difference(DateTime.now().toUtc());
        _expiry = Timer(
            remaining < const Duration(seconds: 30)
                ? remaining
                : const Duration(seconds: 30),
            () => unawaited(refreshAccess()));
        return false;
      }
      await _clearTenant(requirePurge: false);
      if (_disposed) return false;
      stage =
          centralExpired ? PlatformStage.signedOut : PlatformStage.unavailable;
      message = centralExpired
          ? 'انتهت جلسة الحساب. سجل الدخول من جديد.'
          : status == 401 || status == 403
              ? 'المحل أو صلاحيات الحساب غير متاحة حاليًا.'
              : 'تعذر الاتصال بالمنصة. أعد المحاولة عند توفر الاتصال.';
      notifyListeners();
      return false;
    }
  }

  Future<void> resume() async {
    final lease = PlatformRuntime.lease;
    if (stage != PlatformStage.active || lease == null) return;
    if (lease.support != null) {
      if (lease.expired) await _expireStore();
      return;
    }
    // Only explicit foreground activity extends the server's inactivity window.
    // Collapse brief app switches, but still touch long-lived grants regularly.
    final now = DateTime.now().toUtc();
    if (lease.expiresAt.difference(now) <= const Duration(minutes: 1) ||
        now.difference(lease.lastRenewal) >= const Duration(minutes: 5)) {
      await refreshAccess();
    } else {
      _scheduleExpiry(lease);
    }
  }

  Future<void> foregroundChanged(bool foreground) async {
    _foreground = foreground;
    if (foreground) await resume();
  }

  Future<void> _expireStore() async {
    final support = isSupport;
    await _clearTenant(requirePurge: false);
    stage = PlatformStage.unavailable;
    message = support
        ? 'انتهت جلسة الدعم. ابدأ جلسة جديدة عند الحاجة.'
        : 'انتهت جلسة المحل. جددها للمتابعة.';
    notifyListeners();
  }

  Future<void> _tenantFailed(int status, Map<String, dynamic> data) async {
    if (_busy) {
      return; // Bootstrap handles its own error before exposing a view.
    }
    if (status == 401 && data['code'] == 'store_token_expired' && !isSupport) {
      await refreshAccess();
      return;
    }
    if (status == 403 &&
        !const [
          'store_access_denied',
          'subscription_unavailable',
          'tenant_user_unavailable',
          'organization_membership_unavailable'
        ].contains(data['code'])) {
      return;
    }
    await _clearTenant(requirePurge: false);
    stage = PlatformStage.unavailable;
    message = status == 401
        ? 'انتهت جلسة المحل أو ألغيت. أعد اختيار المحل.'
        : 'المحل أو الاشتراك أو الصلاحيات غير متاحة حاليًا.';
    notifyListeners();
  }

  Future<void> _endSupportRemote() async {
    final id = PlatformRuntime.lease?.support?['id'];
    if (id != null) await _central('DELETE', 'support-access/$id');
  }

  Future<void> logout() async {
    if (_busy) return;
    _busy = true;
    final token = _centralToken;
    _revision++;
    await _clearTenant(requirePurge: false);
    _centralToken = null;
    account = null;
    PlatformRuntime.rememberLogin = false;
    stores = [];
    ownedOrganizations = [];
    _storeInvitationExpiresAt = null;
    _storeInvitationExpiry?.cancel();
    _pendingInvitation = null;
    selected = null;
    stage = PlatformStage.signedOut;
    message = '';
    clearInvitationCode();
    await storage.clear();
    notifyListeners();
    try {
      if (token != null) await _central('POST', 'auth/logout', token: token);
    } catch (_) {
      message = 'تم الخروج محليًا. تعذر تأكيد إلغاء الجلسة على الخادم.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _clearTenant({bool requirePurge = true}) async {
    _expiry?.cancel();
    _expiry = null;
    try {
      await PlatformRuntime.onBeforeTenantClear?.call();
    } catch (_) {}
    PlatformRuntime.invalidate();
    tenant?.close(force: true);
    tenant = null;
    localUser = null;
    settings = null;
    branding = null;
    notifyListeners();
    try {
      await resetLocalState();
    } catch (_) {
      if (requirePurge) {
        throw StateError('session_cleanup_failed');
      }
    }
  }

  Future<void> _action(Future<void> Function() work) async {
    if (_busy) return;
    _busy = true;
    message = '';
    final revision = _revision;
    notifyListeners();
    try {
      await work();
    } on DioException catch (error) {
      if (revision != _revision || CancelToken.isCancel(error)) return;
      final code = (error.response?.data is Map)
          ? error.response!.data['code']?.toString()
          : null;
      if (stage == PlatformStage.active &&
          PlatformRuntime.valid(PlatformRuntime.lease)) {
        message = code == 'branding_version_conflict'
            ? 'تغيرت هوية المحل من جلسة أخرى. حدّث الهوية قبل إعادة الحفظ.'
            : error.response?.statusCode == 422
                ? 'تعذر حفظ الإعدادات. تحقق من حجم الشعار والألوان.'
                : 'تعذر تنفيذ الإجراء. تحقق من الصلاحية والاتصال.';
        return;
      }
      if (error.response?.statusCode == 401 &&
          code != 'invalid_credentials' &&
          error.requestOptions.uri.path
              .startsWith(Uri.parse(environment.identity).path)) {
        _centralToken = null;
        account = null;
        await storage.clear();
      }
      if (stage != PlatformStage.signedOut || PlatformRuntime.lease != null) {
        await _clearTenant(requirePurge: false);
      }
      stage = _centralToken == null
          ? PlatformStage.signedOut
          : PlatformStage.unavailable;
      if (stage == PlatformStage.unavailable) {
        branding = selected == null
            ? brandingCache?.last
            : brandingCache?.forStore(selected!.id);
      }
      message = error.response?.statusCode == 401
          ? 'تحقق من بيانات الدخول أو سجل الدخول من جديد.'
          : error.response?.statusCode == 403
              ? 'المحل أو الاشتراك أو الصلاحيات غير متاحة.'
              : error.response?.statusCode == 409
                  ? 'المحل مشغول بعملية أخرى. حاول مجددًا.'
                  : 'تعذر الاتصال بالمنصة. حاول مجددًا.';
    } catch (_) {
      if (stage != PlatformStage.signedOut || PlatformRuntime.lease != null) {
        await _clearTenant(requirePurge: false);
      }
      stage = _centralToken == null
          ? PlatformStage.signedOut
          : PlatformStage.unavailable;
      if (stage == PlatformStage.unavailable) {
        branding = selected == null
            ? brandingCache?.last
            : brandingCache?.forStore(selected!.id);
      }
      message = 'تعذر إكمال العملية بأمان. حاول مجددًا.';
    } finally {
      _busy = false;
      notifyListeners();
      final lease = PlatformRuntime.lease;
      if (stage == PlatformStage.active &&
          lease?.support == null &&
          lease != null &&
          lease.expiresAt.difference(DateTime.now().toUtc()) <=
              const Duration(minutes: 2)) {
        unawaited(refreshAccess());
      }
    }
  }

  Future<bool> saveBranding(Map<String, dynamic> data) async {
    final lease = PlatformRuntime.lease;
    if (!ready || !PlatformRuntime.canEditBranding || lease == null)
      return false;
    var saved = false;
    await _action(() async {
      final result = await _central('PATCH', 'stores/${lease.storeId}/branding',
          data: data);
      if (!PlatformRuntime.valid(lease)) return;
      final next =
          StoreBranding.parse(result['branding'], storeId: lease.storeId);
      if (next == null) throw const FormatException('invalid_branding');
      branding = next;
      PlatformRuntime.branding = next;
      await brandingCache?.save(next);
      saved = PlatformRuntime.valid(lease);
    });
    return saved;
  }

  Future<void> reloadBranding() => _action(() async {
        final lease = PlatformRuntime.lease;
        if (!ready || lease == null) return;
        final response =
            await _central('GET', 'stores/${lease.storeId}/branding');
        if (!PlatformRuntime.valid(lease)) return;
        final next =
            StoreBranding.parse(response['branding'], storeId: lease.storeId);
        if (next == null) throw const FormatException('invalid_branding');
        branding = next;
        PlatformRuntime.branding = next;
        await brandingCache?.save(next);
      });

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    _invitationExpiry?.cancel();
    _storeInvitationExpiry?.cancel();
    PlatformRuntime.invalidate();
    tenant?.close(force: true);
    PlatformRuntime.changeEmployeeView = null;
    identity.close(force: true);
    super.dispose();
  }
}
