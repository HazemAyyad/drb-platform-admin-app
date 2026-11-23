import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:doctorbike/core/services/initial_bindings.dart';
import 'package:doctorbike/core/databases/api/end_points.dart';
import 'package:doctorbike/features/admin/online_store/presentation/controllers/online_store_settings_controller.dart';
import 'package:doctorbike/features/admin/online_store/presentation/views/online_store_settings_screen.dart';
import 'helpers/fake_online_store_repository.dart';

void main() {
  for (final manageable in [true, false]) {
    testWidgets(
        'merchant sale channel obeys settings permission manageable=$manageable',
        (tester) async {
      tester.view.physicalSize = const Size(430, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(Get.reset);
      final priorType = userType,
          priorPermissions = List<String>.of(employeePermissionNames);
      addTearDown(() {
        userType = priorType;
        employeePermissionNames = priorPermissions;
      });
      userType = manageable ? 'admin' : 'employee';
      employeePermissionNames = [];
      final repository = FakeOnlineStoreRepository();
      repository.responses['GET ${EndPoints.onlineStoreSettings}'] = {
        'data': {
          'sales_mode': 'both',
          'enabled_languages': ['ar']
        }
      };
      final controller = Get.put(OnlineStoreSettingsController(repository));
      await tester
          .pumpWidget(const GetMaterialApp(home: OnlineStoreSettingsScreen()));
      await tester.pumpAndSettle();
      final finder = find.byKey(const ValueKey('store-sales-mode-both'));
      expect(finder, findsOneWidget);
      final field = tester.widget<DropdownButtonFormField<String>>(finder);
      expect(field.onChanged != null, manageable);
      if (manageable) {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('الجملة فقط').last);
        await tester.pumpAndSettle();
        expect(controller.values['sales_mode'], 'wholesale');
        await controller.save();
        expect(repository.lastData?['sales_mode'], 'wholesale');
        controller.values['sales_mode'] = 'retail';
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('store-sales-mode-retail')),
            findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
