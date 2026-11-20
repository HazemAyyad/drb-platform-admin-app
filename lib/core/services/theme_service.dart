import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'final_classes.dart';

class ThemeService {
  static final String _storageKey = 'ThemeMode';

  static RxBool isDark =
      RxBool(FinalClasses.preferences.read(_storageKey) ?? false);

  static ThemeService instance = ThemeService._();
  // ignore: empty_constructor_bodies
  ThemeService._() {}
  set themeMode(ThemeMode themeMode) {
    if (themeMode == ThemeMode.system) {
      FinalClasses.preferences.remove(_storageKey);
    } else {
      FinalClasses.preferences.write(_storageKey, themeMode == ThemeMode.dark);
    }
    Get.changeThemeMode(themeMode);
  }

  ThemeMode get themeMode {
    switch (FinalClasses.preferences.read(_storageKey)) {
      case true:
        return ThemeMode.dark;
      case false:
        return ThemeMode.light;
      default:
        return ThemeMode.light;
    }
  }
}
