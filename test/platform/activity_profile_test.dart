import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/platform/activity_profile.dart';
import 'platform_session_test.dart' show PlatformFixture;

class ProfileFixture extends PlatformFixture {
  bool failProfile = false;
  Completer<void>? holdProfile;
  @override
  Future<Map<String, dynamic>> handle(RequestOptions r) async {
    if (r.uri.path.endsWith('/me/profile')) {
      await holdProfile?.future;
      if (failProfile)
        throw DioException(
            requestOptions: r, type: DioExceptionType.connectionError);
      return {
        'user': {
          'id': 'central-owner',
          'name': 'حازم',
          'email': 'owner@example.test',
          'phone': '0590000000',
          'photo_base64': null
        }
      };
    }
    return super.handle(r);
  }
}

void main() {
  testWidgets(
      'profile retries a failed load and shows authenticated account and membership role',
      (tester) async {
    final f = ProfileFixture();
    await tester.runAsync(() async { await f.login(); await f.enter('a'); });
    addTearDown(f.session.dispose);
    f.failProfile = true;
    await tester.pumpWidget(
        MaterialApp(home: ActivityProfile(session: f.session, role: 'مالك')));
    await tester.pumpAndSettle();
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    f.failProfile = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('حازم'), findsOneWidget);
    expect(find.text('owner@example.test'), findsOneWidget);
    expect(find.text('حفظ التغييرات'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('late profile response cannot restore identity after logout', () async {
    final f = ProfileFixture();
    await f.login();
    await f.enter('a');
    addTearDown(f.session.dispose);
    f.holdProfile = Completer<void>();
    final pending = f.session.activityProfile();
    final rejected = expectLater(pending, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    await f.session.logout();
    f.holdProfile!.complete();
    await rejected;
    expect(f.session.account, isNull);
  });
}
