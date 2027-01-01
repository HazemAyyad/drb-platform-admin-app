import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/central_session_store.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/branding/store_branding.dart';

class MemorySessionStore implements CentralSessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async {
    value = data;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.fixture);
  final PlatformFixture fixture;
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    fixture.requests.add(options);
    final map = await fixture.handle(options);
    return ResponseBody.fromString(jsonEncode(map), fixture.status, headers: {
      Headers.contentTypeHeader: ['application/json']
    });
  }

  @override
  void close({bool force = false}) {}
}

class PlatformFixture {
  final requests = <RequestOptions>[];
  final brands = <String, Map<String, dynamic>>{};
  final lastEntries = <String, String>{};
  final organizationStoreDetails = <String, Map<String, dynamic>>{};
  int status = 200;
  bool failSwitch = false,
      failLogin = false,
      offline = false,
      supportWrite = false;
  bool oneStore = false, suspended = false, supervisor = false;
  bool employeeOnly = false, denyRenewal = false, expireCentral = false;
  bool remembered = false;
  Completer<void>? holdRenewal;
  bool bundled = false;
  int storeSeconds = 3600;
  DateTime? supportExpires;
  DateTime? storeInvitationExpires;
  Completer<void>? hold;
  String current = 'a';
  final storage = MemorySessionStore();
  late PlatformSession session;
  int resets = 0;
  Future<void> Function()? extraReset;
  Future<void> Function()? extraPrepare;
  PlatformFixture({BrandingCache? brandingCache}) {
    session = PlatformSession(
        environment: PlatformEnvironment('https://platform.example/'),
        storage: storage,
        brandingCache: brandingCache,
        resetLocalState: () async {
          resets++;
          await extraReset?.call();
        },
        prepareLocalSession: () async => await extraPrepare?.call(),
        identityClient: Dio()..httpClientAdapter = FixtureAdapter(this),
        tenantFactory: () => PlatformRuntime.createTenantClient()
          ..httpClientAdapter = FixtureAdapter(this));
  }
  Future<Map<String, dynamic>> handle(RequestOptions r) async {
    status = 200;
    if (offline)
      throw DioException(
          requestOptions: r, type: DioExceptionType.connectionError);
    final path = r.uri.path;
    if (path.endsWith('/auth/login') && failLogin) {
      status = 401;
      return {'code': 'invalid_credentials'};
    }
    if (path.endsWith('/auth/login')) {
      remembered = (r.data as Map)['remember'] == true;
      return {
        'platform_token': 'rps_fixture.secret',
        'user': {
          'id': 'central-owner',
          'is_super_admin': supervisor,
          'can_write_support': true
        }
      };
    }
    if (path == '/api/platform/me')
      return {
        'remember': remembered,
        'user': {'id': 'central-owner'}
      };
    if (path == '/api/platform/stores')
      return {
        'owned_organizations': [
          if (organizationStoreDetails.isNotEmpty) ...[
            {'id': 'parent', 'name': 'Doctor Bike'},
            {'id': 'former', 'name': 'التميّز القديمة'},
          ],
        ],
        'store_invitation_expires_at':
            storeInvitationExpires?.toIso8601String(),
        'stores': [
          {
            'id': 'a',
            if (organizationStoreDetails.isNotEmpty)
              'organization_id': 'parent',
            'name': 'Store A',
            'branding': brands['a'],
            'last_entered_at': lastEntries['a'],
            'role': employeeOnly ? 'employee' : 'owner',
            'status': suspended ? 'provisioning' : 'active',
            'available': !suspended
          },
          if (!oneStore)
            {
              'id': 'b',
              if (organizationStoreDetails.isNotEmpty)
                'organization_id': 'parent',
              'name': 'Store B',
              'branding': brands['b'],
              'last_entered_at': lastEntries['b'],
              'role': 'employee',
              'status': 'active',
              'available': true
            }
        ]
      };
    if (r.method == 'GET' &&
        path.startsWith('/api/platform/organizations/') &&
        path.endsWith('/stores')) {
      return organizationStoreDetails[path.split('/')[4]]!;
    }
    if (path.endsWith('/switch')) {
      if (failSwitch) {
        status = 403;
        return {'code': 'subscription_unavailable'};
      }
      current = path.split('/')[4];
      return {
        'store_id': current,
        'store_token': 'rtp_$current.secret',
        if (bundled && r.headers['X-Store-Bootstrap'] == '1')
          'branding': r.headers.containsKey('X-Store-Logo-SHA256')
              ? {...brands[current]!, 'logo_base64': null, 'reuse_logo': true}
              : brands[current],
        'expires_in': storeSeconds
      };
    }
    if (path.endsWith('/renew')) {
      if (holdRenewal != null) await holdRenewal!.future;
      if (denyRenewal || expireCentral) {
        status = 401;
        return {
          'code':
              expireCentral ? 'platform_session_expired' : 'store_token_revoked'
        };
      }
      return {
        'store_id': current,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String()
      };
    }
    if (path.endsWith('/bootstrap'))
      return {
        'branding': brands[current],
        'store': {'id': current},
        'role': current == 'a' ? 'owner' : 'employee'
      };
    if (path.endsWith('/branding') && r.method == 'PATCH') {
      final id = path.split('/')[4];
      final previous = brands[id]!;
      brands[id] = {
        ...previous,
        ...Map<String, dynamic>.from(r.data),
        'version': (previous['version'] as int) + 1
      };
      return {'branding': brands[id]};
    }
    if (path == '/api/platform/support-access')
      return {
        'store_token': 'rtp_support.secret',
        'support': {
          'id': 'support-one',
          'read_only': true,
          'expires_at': (supportExpires ??
                  DateTime.now().toUtc().add(const Duration(minutes: 15)))
              .toIso8601String()
        }
      };
    if (path == '/api/platform/support-access/support-one' &&
        r.method == 'PATCH') {
      supportWrite = true;
      return {
        'support': {'id': 'support-one', 'read_only': false}
      };
    }
    if (path == '/api/me') {
      final captured = r.headers['X-Store-ID'].toString();
      final viewing = r.headers['Authorization'].toString().contains('.view.');
      if (hold != null) await hold!.future;
      return {
        'status': 'success',
        'user': {
          'id': 1,
          'name': 'Owner $captured',
          'type': captured == 'a' && !employeeOnly && !viewing
              ? 'admin'
              : 'employee',
          if (captured != 'a' || employeeOnly || viewing)
            'employee': {'id': 1, 'user_id': 1},
        },
        if (bundled && r.headers['X-Store-Bootstrap'] == '1') ...{
          'app_settings': {
            'status': 'success',
            'settings': {'store': captured}
          },
          'ui_preferences': {
            'status': 'success',
            'data': {'store': captured}
          },
        },
        'employee_permissions': captured == 'a' ? [1] : [2]
      };
    }
    if (path == '/api/app/settings')
      return {
        'status': 'success',
        'settings': {'same_id_setting': r.headers['X-Store-ID']}
      };
    if (path == '/api/update/profile') return {'status': 'success'};
    return {'status': 'success'};
  }

  Future<void> login({bool remember = false}) => session
      .login('owner@example.test', 'fixture-password', remember: remember);
  Future<void> enter(String id) =>
      session.enter(session.stores.firstWhere((s) => s.id == id));
  void dispose() {
    hold?.complete();
    session.dispose();
    PlatformRuntime.environment = null;
    PlatformRuntime.onTenantFailure = null;
    PlatformRuntime.onLogout = null;
  }
}

void main() {
  late PlatformFixture f;
  setUp(() {
    f = PlatformFixture();
  });
  tearDown(() {
    if (f.hold?.isCompleted == true) f.hold = null;
    f.dispose();
  });

  test('employee view isolates identity, renews the parent grant and exits',
      () async {
    f.oneStore = true;
    f.bundled = true;
    await f.login();
    final original = PlatformRuntime.lease!;
    final scope = PlatformRuntime.scopeKey;
    expect(
        PlatformRuntime.allowedRequest('POST', 'admin/impersonate-employee/1'),
        isTrue);
    expect(
        PlatformRuntime.allowedRequest('POST', 'admin/impersonate-employee/0'),
        isFalse);
    await PlatformRuntime.changeEmployeeView!('1.${'c' * 64}');
    expect(PlatformRuntime.valid(original), isFalse);
    expect(PlatformRuntime.scopeKey, isNot(scope));
    expect(f.session.localUser?['user']['type'], 'employee');
    expect(PlatformRuntime.canEditBranding, isFalse);
    await f.session.refreshAccess();
    expect(f.requests.last.data['store_token'], original.token);
    await PlatformRuntime.changeEmployeeView!(null);
    expect(PlatformRuntime.scopeKey, scope);
    expect(f.session.localUser?['user']['type'], 'admin');
  });

  test('missing, insecure or credential-bearing environment fails closed', () {
    for (final value in [
      '',
      'https://user:secret@platform.example/',
      'http://dr-bike.shop/',
      'https://platform.example/?token=x'
    ]) {
      expect(() => PlatformEnvironment(value), throwsFormatException);
    }
    expect(() => PlatformEnvironment('http://127.0.0.1:8757/'),
        throwsFormatException);
    expect(
        PlatformEnvironment('http://127.0.0.1:8757/', allowLocalHttp: true).api,
        'http://127.0.0.1:8757/api/');
    expect(PlatformEnvironment('https://platform.example/subdir').identity,
        'https://platform.example/subdir/api/platform/');
  });

  test('central login stores only the central token when remember is selected',
      () async {
    await f.login(remember: true);
    expect(f.session.stage, PlatformStage.stores);
    expect(f.storage.value, 'rps_fixture.secret');
    await f.enter('a');
    expect(f.storage.value, 'rps_fixture.secret');
    expect(
        f.requests
            .where((r) =>
                r.uri.path.startsWith('/api/platform/') &&
                !r.uri.path.endsWith('/auth/login'))
            .every((r) =>
                r.headers['Authorization'] == 'Bearer rps_fixture.secret'),
        isTrue);
    expect(
        f.requests
            .where((r) => r.uri.path == '/api/me')
            .single
            .headers['Authorization'],
        'Bearer rtp_a.secret');
  });

  test(
      'one available store opens automatically, a provisioning store stays closed',
      () async {
    f.oneStore = true;
    f.suspended = true;
    await f.login();
    expect(f.session.stage, PlatformStage.stores);
    expect(f.session.stores.single.stateLabel, 'جارٍ تجهيز المحل');
    expect(PlatformRuntime.lease, isNull);
    f.suspended = false;
    await f.login();
    expect(f.session.ready, isTrue);
    expect(PlatformRuntime.canSwitchStore, isFalse);
    final lease = PlatformRuntime.lease;
    await f.session.chooseAnother();
    expect(f.session.ready, isTrue);
    expect(PlatformRuntime.lease, same(lease));
  });

  test('switch choice follows memberships and clears after logout', () async {
    await f.login();
    await f.enter('b'); // Employee membership, with another linked shop.
    expect(PlatformRuntime.canSwitchStore, isTrue);
    await f.session.logout();
    expect(PlatformRuntime.canSwitchStore, isFalse);
    f.oneStore = true;
    await f.login();
    expect(PlatformRuntime.canSwitchStore, isFalse);
  });

  test('restore opens the most recent shop even for organization owners',
      () async {
    f.organizationStoreDetails['parent'] = {};
    f.lastEntries['a'] = '2026-12-01T10:00:00Z';
    f.lastEntries['b'] = '2026-12-02T10:00:00Z';
    await f.login();
    expect(f.session.stage, PlatformStage.stores);
    await f.session.restore();
    expect(f.session.ready, isTrue);
    expect(f.session.selected?.id, 'b');
    await f.session.chooseAnother();
    expect(f.session.stage, PlatformStage.stores);
  });

  test('restore never substitutes an older shop for a blocked one', () async {
    f.suspended = true;
    f.lastEntries['a'] = '2026-12-02T10:00:00Z';
    f.lastEntries['b'] = '2026-12-01T10:00:00Z';
    await f.login();
    await f.session.restore();
    expect(f.session.stage, PlatformStage.stores);
    expect(f.requests.any((r) => r.uri.path.endsWith('/switch')), isFalse);
  });

  test('remembered single-store account restores directly into its shop',
      () async {
    f.oneStore = true;
    await f.login(remember: true);
    await f.session.restore();
    expect(f.session.ready, isTrue);
    expect(f.session.selected?.id, 'a');
    expect(PlatformRuntime.canSwitchStore, isFalse);
  });

  test(
      'employee with one shop enters without a picker and requests remembered lifetime',
      () async {
    f.oneStore = true;
    f.employeeOnly = true;
    await f.login(remember: true);
    expect(f.session.ready, isTrue);
    expect(f.session.localUser!['user']['type'], 'employee');
    expect(PlatformRuntime.canSwitchStore, isFalse);
    expect(
        (f.requests.firstWhere((r) => r.uri.path.endsWith('/auth/login')).data
            as Map)['remember'],
        isTrue);
  });

  test('normal login also persists across restart without turning remember on',
      () async {
    f.oneStore = true;
    await f.login();
    expect(f.storage.value, isNotNull);
    await f.session.restore();
    expect(f.session.ready, isTrue);
    expect(PlatformRuntime.rememberLogin, isFalse);
  });

  test('dashboard reads yield their slot on success and on failure', () async {
    f.oneStore = true;
    await f.login();
    final lease = PlatformRuntime.lease!;
    final gate = Completer<int>();
    final calls = <int>[];
    final first = lease.dashboardRead(() {
      calls.add(1);
      return gate.future;
    });
    final second = lease.dashboardRead(() async {
      calls.add(2);
      throw StateError('offline');
    });
    final failed = expectLater(second, throwsStateError);
    final third = lease.dashboardRead(() async => calls.add(3));
    await Future<void>.delayed(Duration.zero);
    expect(calls, [1]);
    gate.complete(42);
    expect(await first, 42);
    await failed;
    await third;
    expect(calls, [1, 2, 3]);
  });

  test('matching picker logo is reused only on the selected store', () async {
    f.oneStore = true;
    f.bundled = true;
    final logo = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=');
    f.brands['a'] = {
      'store_id': 'a',
      'store_slug': 'shop-a',
      'schema_version': 1,
      'version': 1,
      'display_name': 'A',
      'primary_color': '#223344',
      'secondary_color': '#112233',
      'customized': true,
      'logo_base64': base64Encode(logo),
    };
    await f.login();
    expect(
        f.requests
            .singleWhere((r) => r.path.endsWith('/switch'))
            .headers['X-Store-Logo-SHA256'],
        hasLength(64));
    expect(f.session.branding?.logo, orderedEquals(logo));
  });

  test('combined entry skips two network reads and seeds this lease once',
      () async {
    f.oneStore = true;
    f.bundled = true;
    await f.login();
    expect(f.session.ready, isTrue);
    expect(
        f.requests.where((r) =>
            r.uri.path.endsWith('/bootstrap') ||
            r.uri.path.endsWith('/app/settings')),
        isEmpty);
    final lease = PlatformRuntime.lease!;
    expect(lease.takeRead('app/settings')?['settings']['store'], 'a');
    expect(lease.takeRead('app/settings'), isNull);
    expect(PlatformRuntime.userPayload!.containsKey('ui_preferences'), isFalse);
    await f.session.logout();
    expect(lease.takeRead('admin/ui-preferences'), isNull);
  });

  test('foreground activity still extends the server inactivity window',
      () async {
    f.oneStore = true;
    await f.login();
    PlatformRuntime.lease!.lastRenewal =
        DateTime.now().toUtc().subtract(const Duration(minutes: 6));
    await f.session.resume();
    await f.session.resume();
    expect(f.requests.where((r) => r.uri.path.endsWith('/renew')).length, 1);
  });

  test('quick resume only renews when the shop lease is near expiry', () async {
    f.oneStore = true;
    await f.login();
    await f.session.foregroundChanged(false);
    expect(await f.session.refreshAccess(), isFalse);
    expect(f.requests.where((r) => r.uri.path.endsWith('/renew')), isEmpty);
    await f.session.foregroundChanged(true);
    expect(f.requests.where((r) => r.uri.path.endsWith('/renew')), isEmpty);
    PlatformRuntime.lease!.expiresAt =
        DateTime.now().toUtc().add(const Duration(seconds: 35));
    await f.session.foregroundChanged(true);
    expect(f.requests.where((r) => r.uri.path.endsWith('/renew')).length, 1);
  });

  test('resuming an expired shop grant renews in place for admin and employee',
      () async {
    for (final employee in [false, true]) {
      f.oneStore = true;
      f.employeeOnly = employee;
      await f.login(remember: true);
      final lease = PlatformRuntime.lease!;
      final client = f.session.tenant;
      final resets = f.resets;
      final epoch = PlatformRuntime.epoch;
      PlatformRuntime.scoped('draft', () => 'unfinished form');
      lease.expiresAt =
          DateTime.now().toUtc().subtract(const Duration(seconds: 2));
      await f.session.resume();
      expect(f.session.ready, isTrue);
      expect(PlatformRuntime.lease, same(lease));
      expect(f.session.tenant, same(client));
      expect(f.resets, resets);
      expect(PlatformRuntime.epoch, epoch);
      expect(PlatformRuntime.scoped('draft', () => 'lost'), 'unfinished form');
      expect(f.session.localUser!['user']['type'],
          employee ? 'employee' : 'admin');
    }
  });

  test(
      'concurrent renewals issue one request and do not replay business writes',
      () async {
    f.oneStore = true;
    await f.login();
    f.holdRenewal = Completer<void>();
    final first = f.session.refreshAccess();
    final second = f.session.refreshAccess();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    f.holdRenewal!.complete();
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(f.requests.where((r) => r.uri.path.endsWith('/renew')).length, 1);
    expect(f.requests.any((r) => r.uri.path.contains('sales/')), isFalse);
  });

  test('renewal cannot reopen a revoked shop grant or expired central session',
      () async {
    f.oneStore = true;
    await f.login(remember: true);
    f.denyRenewal = true;
    expect(await f.session.refreshAccess(), isFalse);
    expect(f.session.stage, PlatformStage.unavailable);
    expect(PlatformRuntime.lease, isNull);
    expect(f.storage.value, isNotNull);
    f.denyRenewal = false;
    await f.login(remember: true);
    f.expireCentral = true;
    expect(await f.session.refreshAccess(), isFalse);
    expect(f.session.stage, PlatformStage.signedOut);
    expect(f.storage.value, isNull);
  });

  test(
      'offline renewal retains valid access but does not expose expired access',
      () async {
    f.oneStore = true;
    await f.login(remember: true);
    f.offline = true;
    expect(await f.session.refreshAccess(), isFalse);
    expect(f.session.ready, isTrue);
    PlatformRuntime.lease!.expiresAt =
        DateTime.now().toUtc().subtract(const Duration(seconds: 1));
    await f.session.resume();
    expect(f.session.ready, isFalse);
    expect(f.session.stage, PlatformStage.unavailable);
    expect(f.storage.value, isNotNull);
    f.offline = false;
    await f.session.renew();
    expect(f.session.ready, isTrue);
  });

  test('retry restores a shop after an offline cold start', () async {
    f.oneStore = true;
    await f.storage.write('rps_fixture.secret');
    f.offline = true;
    await f.session.restore();
    expect(f.session.stage, PlatformStage.unavailable);
    expect(f.session.selected, isNull);

    f.offline = false;
    await f.session.renew();
    expect(f.session.ready, isTrue);
  });

  test('late renewal after logout never restores the previous account',
      () async {
    f.oneStore = true;
    await f.login(remember: true);
    f.holdRenewal = Completer<void>();
    final pending = f.session.refreshAccess();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await f.session.logout();
    f.holdRenewal!.complete();
    expect(await pending, isFalse);
    expect(f.session.stage, PlatformStage.signedOut);
    expect(PlatformRuntime.lease, isNull);
  });

  test(
      'identical local user IDs never preserve user permissions or settings after a switch',
      () async {
    await f.login();
    await f.enter('a');
    final old = f.session.tenant!;
    final oldScope = PlatformRuntime.scopeKey;
    PlatformRuntime.scoped('cached-list', () => <int>[1]);
    await f.enter('b');
    expect(f.session.localUser!['user']['id'], 1);
    expect(f.session.localUser!['user']['name'], 'Owner b');
    expect(f.session.localUser!['employee_permissions'], [2]);
    expect(f.session.settings!['settings']['same_id_setting'], 'b');
    expect(PlatformRuntime.scopeKey, isNot(oldScope));
    expect(PlatformRuntime.scoped('cached-list', () => <int>[]), isEmpty);
    await expectLater(old.post('me'), throwsA(isA<DioException>()));
    expect(f.resets, greaterThanOrEqualTo(3));
  });

  test('a late response from A is canceled and cannot paint into B', () async {
    await f.login();
    await f.enter('a');
    final old = f.session.tenant!;
    f.hold = Completer<void>();
    final request = old.post('me');
    final assertion = expectLater(request, throwsA(isA<DioException>()));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final hold = f.hold!;
    f.hold = null;
    await f.enter('b');
    hold.complete();
    await assertion;
    expect(f.session.localUser!['user']['name'], 'Owner b');
    expect(f.session.ready, isTrue);
  });

  test(
      'a scoped consumer rejects foreign hosts, identity paths and caller token substitution',
      () async {
    await f.login();
    await f.enter('a');
    final dio = f.session.tenant!;
    await expectLater(
        dio.get('https://dr-bike.shop/api/me'), throwsA(isA<DioException>()));
    await expectLater(dio.get('platform/stores'), throwsA(isA<DioException>()));
    await dio.post('me',
        options: Options(headers: {
          'Authorization': 'Bearer rtp_b.secret',
          'X-Store-ID': 'b'
        }));
    expect(f.requests.last.headers['Authorization'], 'Bearer rtp_a.secret');
    expect(f.requests.last.headers['X-Store-ID'], 'a');
    expect(f.requests.any((r) => r.uri.host == 'dr-bike.shop'), isFalse);
  });

  test('failed switch and offline restore never reopen cached tenant data',
      () async {
    await f.login(remember: true);
    await f.enter('a');
    f.failSwitch = true;
    await f.enter('b');
    expect(f.session.stage, PlatformStage.unavailable);
    expect(f.session.localUser, isNull);
    expect(PlatformRuntime.lease, isNull);
    f.offline = true;
    await f.session.restore();
    expect(f.session.ready, isFalse);
    expect(f.session.localUser, isNull);
    expect(f.storage.value, 'rps_fixture.secret');
  });

  test('support is read only, explicit elevation does not extend its expiry',
      () async {
    await f.login();
    await f.session.startSupport('a', 'Investigate a settings issue');
    expect(f.session.readOnly, isTrue);
    final expires = PlatformRuntime.lease!.expiresAt;
    await expectLater(
        f.session.tenant!.post('update/profile', data: {'name': 'x'}),
        throwsA(isA<DioException>()));
    expect(f.session.ready, isTrue);
    await f.session.enableSupportWrite('Explicit repair approved');
    expect(f.session.readOnly, isFalse);
    expect(PlatformRuntime.lease!.expiresAt, expires);
    await f.session.tenant!.post('update/profile', data: {'name': 'x'});
    expect(f.supportWrite, isTrue);
  });

  test('support expiry closes the workspace without renewing support',
      () async {
    await f.login();
    f.supportExpires =
        DateTime.now().toUtc().add(const Duration(milliseconds: 50));
    await f.session.startSupport('a', 'Investigate a settings issue');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(f.session.stage, PlatformStage.unavailable);
    expect(f.session.localUser, isNull);
    expect(PlatformRuntime.lease, isNull);
    final count = f.requests.length;
    await f.session.renew();
    expect(f.requests.length, count);
  });

  test(
      'logout clears remembered credentials and scope even when the server is offline',
      () async {
    await f.login(remember: true);
    await f.enter('a');
    f.offline = true;
    await f.session.logout();
    expect(f.storage.value, isNull);
    expect(f.session.stage, PlatformStage.signedOut);
    expect(f.session.localUser, isNull);
    expect(PlatformRuntime.lease, isNull);
    expect(f.session.message, contains('محليًا'));
  });

  test(
      'failed local cleanup prevents opening B and cannot prevent local logout',
      () async {
    await f.login(remember: true);
    await f.enter('a');
    f.extraReset = () async {
      throw StateError('fixture-cache-unavailable');
    };
    final before = f.requests.length;
    await f.enter('b');
    expect(f.session.ready, isFalse);
    expect(f.session.localUser, isNull);
    expect(f.requests.length, before);
    await f.session.logout();
    expect(f.storage.value, isNull);
    expect(f.session.stage, PlatformStage.signedOut);
  });
}
