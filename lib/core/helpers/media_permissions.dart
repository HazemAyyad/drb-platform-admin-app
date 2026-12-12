import 'dart:io';

import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_failure_notice.dart';
/// Returns true when the user granted camera access (or it was already granted).
Future<bool> ensureCameraPermission() async {
  var status = await Permission.camera.status;
  if (status.isGranted) return true;
  status = await Permission.camera.request();
  return status.isGranted;
}

/// Android pickers grant access to the selected items only.
Future<bool> ensurePhotosPermission() async {
  if (Platform.isAndroid) return true;

  var status = await Permission.photos.status;
  if (status.isGranted || status.isLimited) return true;
  status = await Permission.photos.request();
  return status.isGranted || status.isLimited;
}

void showMediaPermissionDeniedSnackbar() {
  AppFailureNotice.show(
    title: 'error'.tr,
    message: 'cameraPermissionDenied'.tr,
  );
}
