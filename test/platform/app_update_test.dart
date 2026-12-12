import 'package:doctorbike/core/services/app_update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final state = AppUpdateService.instance.release;
  final data = {
    'status': 'success',
    'has_update': true,
    'title': 'DRB',
    'message': 'Release',
    'url': 'https://example.org/app',
    'force_update': false,
  };

  tearDown(() => state.value = null);

  test('no update and invalid response are distinct', () {
    expect(DrbRelease.parse({...data, 'has_update': false}), isNull);
    expect(() => DrbRelease.parse({...data, 'url': 'file:///test'}),
        throwsFormatException);
    expect(() => DrbRelease.parse({'status': 'error'}), throwsFormatException);
  });

  Widget app(int shop) => MaterialApp(
        key: ValueKey(shop),
        builder: (_, child) => AppUpdateGate(child: child!),
        home: Scaffold(body: Text('shop $shop')),
      );

  testWidgets('optional release can be postponed', (tester) async {
    await tester.pumpWidget(app(1));
    state.value = DrbRelease.parse(data);
    await tester.pumpAndSettle();
    await tester.tap(find.text('لاحقاً'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('shop 1'), findsOneWidget);
  });

  testWidgets(
      'mandatory release survives navigator replacement and outside taps',
      (tester) async {
    state.value = DrbRelease.parse({...data, 'force_update': true});
    await tester.pumpWidget(app(1));
    await tester.pumpWidget(app(2));
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('لاحقاً'), findsNothing);
    expect(find.text('تحديث الآن'), findsOneWidget);
    expect(find.text('إعادة التحقق'), findsOneWidget);
  });
}
