import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/services/app_update_service.dart';
import 'core/services/app_version_tracking_service.dart';
import 'platform/central_session_store.dart';
import 'platform/legacy_session_bridge.dart';
import 'platform/platform_admin_app.dart';
import 'platform/platform_environment.dart';
import 'platform/platform_network_guard.dart';
import 'platform/platform_session.dart';
import 'platform/tenant_scope.dart';
import 'branding/store_branding.dart';
import 'platform/platform_push.dart';
import 'platform/financial_operation_journal.dart';
import 'core/services/employee_wifi_presence_service.dart';
import 'features/smart_home/data/smart_home_native_service.dart';
import 'platform/social_media_scope.dart';
import 'core/services/notification_uploaded_sound_service.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  try {
    final environment = PlatformEnvironment.fromBuild();
    PlatformRuntime.environment = environment;
    PlatformRuntime.onBeforeTenantClear = () async {
      SocialMediaScope.blockCurrent();
      try {
        await EmployeeWifiPresenceService.instance.stopNative();
      } finally {
        try {
          await SmartHomeNativeService.clearSelectedStore();
        } finally {
          await NotificationUploadedSoundService.instance.stop();
        }
      }
    };
    FinancialOperationJournal.storage = SecureFinancialOperationStorage();
    if (!kIsWeb) HttpOverrides.global = PlatformNetworkGuard();
    await GetStorage.init('retail_preferences');
    await GetStorage.init('retail_branding');
    final brandingBox = GetStorage('retail_branding');
    final session = PlatformSession(
        installedVersion: installedDrbVersion,
        environment: environment,
        storage: SecureCentralSessionStore(environment.storageKey),
        brandingCache: BrandingCache(
            environment: environment.root.toString(),
            read: brandingBox.read<String>,
            write: (key, value) => brandingBox.write(key, value)),
        resetLocalState: LegacySessionBridge.reset,
        prepareLocalSession: LegacySessionBridge.prepare);
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      AppLinks().uriLinkStream.listen(session.receiveInvitationLink);
    }
    runApp(PlatformAdminApp(session: session));
    AppUpdateService.instance.checkForUpdate();
    Future<void>(() async {
      if (kIsWeb || !Platform.isAndroid) return;
      try {
        final config = await PlatformPushConfig.load();
        if (config == null) return;
        final push = PlatformPush(config,
            current: () => session.pushBinding,
            register: session.registerPushDevice,
            onRegistered: (token, notifications) =>
                NotificationUploadedSoundService.instance.syncForAdminDevice(
                    fcmToken: token, notifications: notifications));
        final clearServices = PlatformRuntime.onBeforeTenantClear;
        PlatformRuntime.onBeforeTenantClear = () async {
          try {
            await clearServices?.call();
          } finally {
            await push.clear();
          }
        };
        session.addListener(push.refresh);
        await push.start();
      } catch (_) {
        /* Firebase cannot block login; no legacy project fallback. */
      }
    });
    // Keep the platform splash visible while resolving identity.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await session.restore();
  } on FormatException catch (error) {
    runApp(MaterialApp(
        home: Scaffold(
            body: Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(error.message.toString(),
                        textDirection: TextDirection.rtl))))));
  }
}
