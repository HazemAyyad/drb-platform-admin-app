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
        'merchant edits isolated localized information and maintenance only with settings permission $manageable',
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
          'enabled_languages': ['ar', 'en', 'he'],
          'public_information': {
            'about': {'ar': 'عن المحل', 'en': 'About this shop'},
            'help': {'ar': 'نص مساعدة محفوظ'},
            'maintenance': {'he': 'תחזוקה'}
          },
          'terms_translations': {'ar': 'شروط محفوظة'}
        }
      };
      final controller = Get.put(OnlineStoreSettingsController(repository));
      await tester
          .pumpWidget(const GetMaterialApp(home: OnlineStoreSettingsScreen()));
      await tester.pumpAndSettle();
      final about = find.byKey(const ValueKey('public-information-about-ar'));
      await tester.ensureVisible(about);
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(about).enabled, manageable);
      final maintenance =
          find.byKey(const ValueKey('public-information-maintenance-ar'));
      if (manageable) {
        await tester.enterText(about, 'معلومات المحل الجديدة');
        await tester.ensureVisible(maintenance);
        await tester.enterText(maintenance, 'صيانة مؤقتة لهذا المحل');
        expect(controller.values['public_information']['about']['en'],
            'About this shop');
        expect(controller.values['public_information']['help']['ar'],
            'نص مساعدة محفوظ');
        final service =
            find.byKey(const ValueKey('public-information-service-ar'));
        await tester.ensureVisible(service);
        await tester.enterText(service, 'خدمات هذا المحل');
        await controller.save();
        expect(repository.lastData?['public_information']['service']['ar'],
            'خدمات هذا المحل');
        expect(repository.lastData?['public_information']['maintenance']['ar'],
            'صيانة مؤقتة لهذا المحل');
        expect(repository.lastData?['public_information']['maintenance']['he'],
            'תחזוקה');
        expect(repository.lastData?['terms_translations']['ar'], 'شروط محفوظة');
      } else {
        expect(tester.widget<TextFormField>(maintenance).enabled, isFalse);
        expect(repository.lastData, isNull);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
