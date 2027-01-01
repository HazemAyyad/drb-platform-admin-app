import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/platform/business_activity.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('organization journey fits a ${width.toInt()} px viewport',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(
        home: ActivityJourney(
          title: 'شو نوع نشاط أول محل؟',
          description: 'اختيارك بيساعدنا نجهّز الأقسام المناسبة لمحلك.',
          step: 0,
          child: Text('متابعة لتسجيل المؤسسة'),
        ),
      ));
      expect(find.text('النشاط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
