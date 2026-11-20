import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_storage/get_storage.dart';
import '../../platform/tenant_scope.dart';

class FinalClasses {
  static GetStorage get preferences => PlatformRuntime.installed
      ? GetStorage('retail_preferences') : GetStorage();
  static GetStorage get getStorage => PlatformRuntime.installed
      ? GetStorage('retail_${PlatformRuntime.scopeKey}') : GetStorage();

  static const FlutterSecureStorage secureStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
}
