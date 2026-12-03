import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/employee_operation_requests.dart';
import 'package:doctorbike/platform/financial_operation_journal.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/social_media_scope.dart';
import 'package:doctorbike/platform/social_operation_routes.dart';
import 'package:doctorbike/platform/tenant_scope.dart';

void main() {
  TenantLease activate(String store, String session) {
    PlatformRuntime.invalidate();
    return PlatformRuntime.lease = TenantLease(
        storeId: store,
        accountId: 'owner',
        token: 'rtp_$session.secret',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        epoch: PlatformRuntime.epoch);
  }

  setUp(() => PlatformRuntime.environment =
      PlatformEnvironment('https://platform.example/'));
  tearDown(() {
    PlatformRuntime.invalidate();
    PlatformRuntime.environment = null;
  });
  test(
      'same conversation ID cannot share a cached attachment across shops or logins',
      () {
    final first = activate('a', 'first');
    final key = SocialMediaScope.cacheKey(first, 'facebook', 7);
    expect(SocialMediaScope.cacheKey(first, 'facebook', 7), key);
    expect(key, isNot(contains('secret')));
    final second = activate('b', 'second');
    expect(SocialMediaScope.cacheKey(second, 'facebook', 7), isNot(key));
    expect(() => SocialMediaScope.cacheKey(first, 'facebook', 7),
        throwsStateError);
    final nextLogin = activate('a', 'new-login');
    expect(SocialMediaScope.cacheKey(nextLogin, 'facebook', 7), isNot(key));
    SocialMediaScope.blockCurrent();
    expect(() => SocialMediaScope.cacheKey(nextLogin, 'facebook', 7),
        throwsStateError);
  });
  test(
      'Meta replies are journaled while history and the product picker stay reads',
      () {
    final operations = EmployeeOperationRequests();
    expect(operations.prepare(RequestOptions(method: 'GET'), 'social/products'),
        isNull);
    final first =
        RequestOptions(method: 'POST', data: {'message': 'Synthetic reply'});
    final retry =
        RequestOptions(method: 'POST', data: {'message': 'Synthetic reply'});
    final id =
        operations.prepare(first, 'social/conversations/facebook/7/send');
    expect(id, isNotNull);
    expect(
        operations.prepare(retry, 'social/conversations/facebook/7/send'), id);
    expect(
        SocialOperationRoutes.allows(
            'POST', 'social/conversations/whatsapp/7/send'),
        isFalse);
    for (final id in ['0', '-1', '../7', '7/extra', '999999999999999999999']) {
      expect(
          SocialOperationRoutes.allows(
              'POST', 'social/conversations/facebook/$id/send'),
          isFalse);
    }
  });
  test('an unresolved reply keeps its identity after signing in again',
      () async {
    final vault = MemoryFinancialOperationStorage();
    RequestOptions reply() => RequestOptions(method: 'POST', data: {
          'message': 'Synthetic private reply',
          'client_message_id': 'same-logical-message'
        });
    final first = activate('a', 'old-login');
    final id = await FinancialOperationJournal(vault)
        .prepare(reply(), 'social/conversations/facebook/7/send', first);
    final refreshed = activate('a', 'new-login');
    final replay = await FinancialOperationJournal(vault)
        .prepare(reply(), 'social/conversations/facebook/7/send', refreshed);
    expect(replay, id);
    final other = activate('b', 'other-shop');
    expect(
        await FinancialOperationJournal(vault)
            .prepare(reply(), 'social/conversations/facebook/7/send', other),
        isNot(id));
    expect(
        vault.values.keys.join(), isNot(contains('Synthetic private reply')));
    expect(
        vault.values.values.join(), isNot(contains('Synthetic private reply')));
  });
}
