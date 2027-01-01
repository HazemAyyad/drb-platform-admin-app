import 'dart:io';
import 'package:dio/dio.dart' show Dio;
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/core/services/app_settings_service.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:get_storage/get_storage.dart';
import 'package:doctorbike/features/App_entr/splash/view/splash_screen.dart';
import 'package:doctorbike/features/auth/presentation/login/views/login_screen.dart';
import 'package:doctorbike/features/auth/presentation/login/controllers/login_controller.dart';
import 'package:doctorbike/core/utils/app_colors.dart';
import 'package:doctorbike/features/bottom_nav_bar/views/bottom_nav_bar_screen.dart';
import 'package:doctorbike/features/admin/admin_dashbord/presentation/views/admin_dashboard_screen.dart';
import 'package:doctorbike/features/bottom_nav_bar/controllers/bottom_nav_bar_controller.dart';
import 'package:doctorbike/features/common_feature/presentation/user_profile/views/profile_screen.dart';
import 'package:doctorbike/features/common_feature/presentation/user_profile/controllers/profile_controller.dart';
import 'package:doctorbike/platform/legacy_session_bridge.dart';
import 'package:doctorbike/platform/platform_admin_app.dart';
import 'package:doctorbike/platform/organization_registration_screen.dart';
import 'package:doctorbike/platform/platform_environment.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import 'platform_session_test.dart'
    show MemorySessionStore, PlatformFixture, FixtureAdapter;
import '../branding/store_branding_test.dart' show brandingFixture;
import 'package:doctorbike/branding/branding_editor.dart';
import 'package:doctorbike/branding/store_branding.dart';
import 'package:doctorbike/branding/invoice_branding.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

class CachedController extends GetxController {
  bool closed = false;
  @override
  void onClose() {
    closed = true;
    super.onClose();
  }
}

class RegistrationFixtureSession extends PlatformSession {
  RegistrationFixtureSession()
      : super(
          environment: PlatformEnvironment('https://platform.example/'),
          storage: MemorySessionStore(),
          resetLocalState: () async {},
        );

  String? resentRegistration;
  String? preferredActivity;

  @override
  Future<String> startOrganizationRegistration(
          Map<String, String> details) async {
    preferredActivity = details['preferred_business_type'];
    return 'registration-test';
  }

  @override
  Future<int> resendOrganizationRegistration(String id) async {
    resentRegistration = id;
    return 60;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory preferencesDirectory;
  setUpAll(() async {
    preferencesDirectory = await Directory.systemTemp.createTemp('retail-ui-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => preferencesDirectory.path);
    await GetStorage.init('retail_preferences');
    await (FontLoader('Almarai')
          ..addFont(
              rootBundle.load('assets/fonts/Almarai/Almarai-Regular.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), null);
    // get_storage retains its Windows file handle until this test isolate exits.
  });
  Widget sessionHost(PlatformFixture fixture) => PlatformAdminApp(
      session: fixture.session,
      loginBuilder: (_) => const Scaffold(body: Text('Fixture login')),
      workspaceBuilder: (_) => Scaffold(
          body: Text(
              fixture.session.localUser?['user']?['name']?.toString() ?? '')));
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('RETAIL_CAPTURE_PREVIEWS')) return;
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump();
    final boundary = tester
        .renderObject<RenderRepaintBoundary>(find.byKey(const Key('capture')));
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('.phase6/previews/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  test('settings use bootstrap once and collapse concurrent refreshes',
      () async {
    final fixture = PlatformFixture()
      ..oneStore = true
      ..bundled = true;
    try {
      await fixture.login();
      await GetStorage.init('retail_${PlatformRuntime.scopeKey}');
      Get.put(
          DioConsumer(dio: Dio()..httpClientAdapter = FixtureAdapter(fixture)));
      final service = AppSettingsService.instance;
      final reads =
          fixture.requests.where((r) => r.uri.path.endsWith('/app/settings'));
      await Future.wait([service.ensureLoaded(), service.ensureLoaded()]);
      expect(reads, isEmpty);
      await Future.wait([
        service.ensureLoaded(force: true),
        service.ensureLoaded(force: true)
      ]);
      expect(reads, hasLength(1));
      await service.ensureLoaded();
      expect(reads, hasLength(1));
    } finally {
      fixture.dispose();
      Get.reset();
    }
  });

  testWidgets('session renewal preserves open editor and variant dialog',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final draft = TextEditingController(text: 'unsaved product');
    try {
      await tester.runAsync(() => fixture.login());
      await tester.runAsync(() => fixture.enter('a'));
      await tester.pumpWidget(sessionHost(fixture));
      await tester.pumpAndSettle();
      Get.to(() => Scaffold(body: TextField(controller: draft)));
      await tester.pumpAndSettle();
      final navigator = Get.key.currentState;
      Get.dialog(const AlertDialog(title: Text('Variant selection')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => fixture.session.refreshAccess());
      await tester.pumpAndSettle();
      expect(Get.key.currentState, same(navigator));
      expect(find.text('Variant selection'), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();
      expect(find.text('unsaved product'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(Get.key.currentState, same(navigator));
      expect(find.text('unsaved product'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
      fixture.dispose();
      Get.reset();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    }
  });

  testWidgets('store picker shows each logo and personal entry time',
      (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final fixture = PlatformFixture();
    fixture.brands['a'] = {
      ...brandingFixture('a'),
      'logo_base64':
          'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAACXBIWXMAAA7EAAAOxAGVKw4bAAAAFElEQVQImWOUq45igAEmBiSAmwMAMD4A+y4AWjQAAAAASUVORK5CYII=',
    };
    fixture.lastEntries['a'] = '2026-12-03T10:30:00Z';
    await tester.runAsync(() => fixture.session.restore());
    await tester.pumpWidget(sessionHost(fixture));
    await tester.runAsync(() => fixture.login());
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('store-a'));
    final second = find.byKey(const Key('store-b'));
    expect(
      find.byWidgetPredicate((widget) =>
          widget is Image &&
          widget.image ==
              const AssetImage('assets/images/drb_store_picker.png')),
      findsOneWidget,
    );
    final context = tester.element(first);
    final localizations = MaterialLocalizations.of(context);
    final entry = DateTime.parse(fixture.lastEntries['a']!).toLocal();
    final date = localizations.formatCompactDate(entry);
    final time = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(entry),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    expect(find.descendant(of: first, matching: find.byType(Image)),
        findsOneWidget);
    expect(
        find.descendant(
            of: first, matching: find.text('آخر دخول لك: $date · $time')),
        findsOneWidget);
    expect(
        find.descendant(
            of: second, matching: find.byIcon(Icons.storefront_outlined)),
        findsOneWidget);
    expect(
        find.descendant(
            of: second, matching: find.text('ما في دخول سابق مسجّل')),
        findsOneWidget);
    expect(find.text('تحديث المحلات'), findsNothing);
    final storeRequests =
        fixture.requests.where((request) => request.path == 'stores').length;
    fixture.lastEntries['b'] = fixture.lastEntries['a']!;
    await tester.drag(find.byType(ListView), const Offset(0, 350));
    await tester.runAsync(() async {
      await tester.pumpAndSettle();
    });
    await tester.pumpAndSettle();
    expect(fixture.requests.where((request) => request.path == 'stores'),
        hasLength(storeRequests + 1));
    expect(
        find.descendant(
            of: second, matching: find.text('آخر دخول لك: $date · $time')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    Get.reset();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'phone workspace switch disposes controllers and the old navigation stack',
      (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final fixture = PlatformFixture();
    fixture.extraReset =
        () => LegacySessionBridge.reset(clearDiskCache: () async {});
    await tester.runAsync(() => fixture.session.restore());
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('capture'), child: sessionHost(fixture)));
    await tester.pumpAndSettle();
    expect(find.text('Fixture login'), findsOneWidget);
    await tester.runAsync(() => fixture.login());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('store-a')), findsOneWidget);
    await capture(tester, 'store-selection');
    await tester.runAsync(() => fixture.enter('a'));
    await tester.pumpAndSettle();
    expect(find.text('Owner a'), findsOneWidget);
    final old = Get.put(CachedController());
    Get.to(() => const Scaffold(body: Text('Private screen A')));
    await tester.pumpAndSettle();
    expect(find.text('Private screen A'), findsOneWidget);
    await tester.runAsync(() => fixture.enter('b'));
    await tester.pumpAndSettle();
    expect(old.closed, isTrue);
    expect(Get.isRegistered<CachedController>(), isFalse);
    expect(find.text('Private screen A'), findsNothing);
    expect(find.text('Owner a'), findsNothing);
    expect(find.text('Owner b'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    Get.reset();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('support banner persists on a nested screen', (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    await tester.runAsync(() => fixture.login());
    await tester.runAsync(
        () => fixture.session.startSupport('a', 'Read-only support fixture'));
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('capture'), child: sessionHost(fixture)));
    await tester.pumpAndSettle();
    expect(find.textContaining('جلسة دعم — للقراءة فقط'), findsOneWidget);
    await capture(tester, 'support-read-only');
    Get.to(() => const Scaffold(body: Text('Nested support screen')));
    await tester.pumpAndSettle();
    expect(find.text('Nested support screen'), findsOneWidget);
    expect(find.textContaining('جلسة دعم — للقراءة فقط'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('single-shop profile hides the store switch action',
      (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final fixture = PlatformFixture()..oneStore = true;
    fixture.extraPrepare = LegacySessionBridge.prepare;
    fixture.extraReset =
        () => LegacySessionBridge.reset(clearDiskCache: () async {});
    await tester.runAsync(() => fixture.login());
    expect(fixture.session.ready, isTrue);
    await tester.pumpWidget(PlatformAdminApp(session: fixture.session));
    await tester.pumpAndSettle();
    Get.find<BottomNavBarController>().changePage(3);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('تبديل المحل'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('original dashboard opens inside the platform session',
      (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final fixture = PlatformFixture();
    fixture.extraPrepare = LegacySessionBridge.prepare;
    fixture.extraReset =
        () => LegacySessionBridge.reset(clearDiskCache: () async {});
    await tester.runAsync(() => fixture.login());
    await tester.runAsync(() => fixture.enter('a'));
    expect(fixture.session.ready, isTrue);
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('capture'),
        child: PlatformAdminApp(session: fixture.session)));
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavBarScreen), findsOneWidget);
    expect(find.byType(AdminDashboardScreen), findsOneWidget);
    expect(find.text('تبديل المحل'), findsNothing);
    await capture(tester, 'original-dashboard');
    Get.find<BottomNavBarController>().changePage(3);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('تبديل المحل'), findsOneWidget);
    final profileContext = tester.element(find.byType(ProfileScreen));
    await tester.runAsync(() async {
      Get.find<ProfileController>().logOutController.logOut(profileContext);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester
        .runAsync(() => LegacySessionBridge.reset(clearDiskCache: () async {}));
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'store branding changes the theme, owner editor and invoice snapshot without crossing stores',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    fixture.brands
        .addAll({'a': brandingFixture('a'), 'b': brandingFixture('b')});
    await tester.runAsync(() => fixture.login());
    await tester.runAsync(() => fixture.enter('a'));
    await tester.pumpWidget(PlatformAdminApp(
        session: fixture.session,
        workspaceBuilder: (_) =>
            const Scaffold(body: Text('Branded workspace'))));
    await tester.pumpAndSettle();
    expect(
        Theme.of(tester.element(find.text('Branded workspace'))).primaryColor,
        StoreBranding.color('#00796B'));
    final invoiceA = InvoiceBranding.capture();
    PlatformRuntime.onEditBranding!();
    await tester.pumpAndSettle();
    expect(find.byType(BrandingEditor), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم المحل'), 'New store A name');
    await tester.tap(find
        .ancestor(
            of: find.text('اللون الأساسي'), matching: find.byType(InkWell))
        .first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أزرق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار اللون'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('حفظ'), 300,
        scrollable: find.byWidgetPredicate((widget) =>
            widget is Scrollable &&
            widget.axisDirection == AxisDirection.down));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(fixture.session.branding!.name, 'New store A name');
    expect(find.byType(BrandingEditor), findsNothing);
    expect(
        Theme.of(tester.element(find.text('Branded workspace'))).primaryColor,
        StoreBranding.color('#1565C0'));
    await tester.runAsync(() => fixture.enter('b'));
    await tester.pumpAndSettle();
    expect(
        Theme.of(tester.element(find.text('Branded workspace'))).primaryColor,
        StoreBranding.color('#AD1457'));
    expect(PlatformRuntime.canEditBranding, isFalse);
    expect(invoiceA.title('Doctor Bike'), 'Store a');
    expect(InvoiceBranding.capture().title('Doctor Bike'), 'Store b');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('invalid login uses the original error dialog and keeps the form',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture()..failLogin = true;
    await tester.runAsync(() => fixture.session.restore());
    await tester.pumpWidget(PlatformAdminApp(session: fixture.session));
    await tester.pumpAndSettle();
    final login = Get.find<LoginController>();
    login.emailController.text = 'owner@example.test';
    login.passwordController.text = 'invalid-password';
    final loginPosition = tester.getTopLeft(find.byType(LoginScreen));
    login.sendOtp(tester.element(find.byType(LoginScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text(fixture.session.message), findsOneWidget);
    expect(identical(Get.find<LoginController>(), login), isTrue);
    expect(login.emailController.text, 'owner@example.test');
    expect(login.passwordController.text, 'invalid-password');
    expect(tester.getTopLeft(find.byType(LoginScreen)), loginPosition);
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    fixture.failLogin = false;
    login.passwordController.text = 'disposable-password';
    login.sendOtp(tester.element(find.byType(LoginScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const Key('store-a')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('organization owner can add and open stores from the picker',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    fixture.organizationStoreDetails.addAll({
      'parent': {
        'can_create': true,
        'organization': {
          'id': 'parent',
          'name': 'Doctor Bike',
          'plan': {'price_minor': 0, 'is_active': true},
        },
        'stores': [
          {'id': 'a', 'name': 'Store A', 'can_manage': true},
          {'id': 'b', 'name': 'Store B', 'can_manage': true},
          {
            'id': 'new-shop',
            'name': 'New Store',
            'provision_status': 'running'
          },
        ],
      },
      'former': {'can_create': false, 'stores': []},
    });
    await tester.runAsync(fixture.login);
    await tester.pumpWidget(sessionHost(fixture));
    await tester.runAsync(() async {
      await tester.pumpAndSettle();
    });
    await tester.pumpAndSettle();
    expect(find.text('أهلًا بمؤسسة Doctor Bike'), findsOneWidget);
    expect(find.text('أهلًا بمؤسسة التميّز القديمة'), findsNothing);
    expect(find.byKey(const Key('store-a')), findsOneWidget);
    expect(find.byKey(const Key('store-b')), findsOneWidget);
    expect(find.text('الخطة المجانية'), findsOneWidget);
    expect(find.text('قيد التجهيز'), findsOneWidget);
    await tester.tap(find.byTooltip('إضافة محل'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'اسم المحل'), findsOneWidget);
    expect(
        find.widgetWithText(TextFormField, 'رقم جوال المحل'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'بريد المحل الإلكتروني'),
        findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('store-a')));
    await tester.pumpAndSettle();
    expect(find.text('Owner a'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('organization code can be resent after the countdown',
      (tester) async {
    final session = RegistrationFixtureSession();
    await tester.pumpWidget(
        MaterialApp(home: OrganizationRegistrationScreen(session: session)));
    expect(find.text('شو نوع نشاط أول محل؟'), findsOneWidget);
    await tester.tap(find.text('مطعم أو كافيه'));
    await tester.ensureVisible(find.text('متابعة لتسجيل المؤسسة'));
    await tester.tap(find.text('متابعة لتسجيل المؤسسة'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Doctor Bike');
    await tester.enterText(fields.at(1), 'Owner');
    await tester.enterText(fields.at(2), 'owner@example.test');
    await tester.enterText(fields.at(3), 'long-test-password');
    await tester.enterText(fields.at(4), 'long-test-password');
    await tester.ensureVisible(find.text('إرسال رمز التأكيد'));
    await tester.tap(find.text('إرسال رمز التأكيد'));
    await tester.pump();
    expect(session.preferredActivity, 'restaurant');
    expect(
        tester.widget<PinCodeTextField>(find.byType(PinCodeTextField)).length,
        6);
    final resend = find.widgetWithText(TextButton, 'إعادة إرسال الرمز');
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    await tester.pump(const Duration(seconds: 59));
    expect(find.text('00:01'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pump();
    expect(session.resentRegistration, 'registration-test');
    expect(find.text('01:00'), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    PlatformRuntime.environment = null;
  });

  testWidgets('store invitation button only appears for a pending invitation',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    await tester.runAsync(() => fixture.login());
    await tester.pumpWidget(sessionHost(fixture));
    await tester.pumpAndSettle();
    expect(find.text('قبول الدعوة'), findsNothing);

    fixture.storeInvitationExpires =
        DateTime.now().add(const Duration(hours: 1));
    await tester.runAsync(fixture.session.reloadStores);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FloatingActionButton, 'قبول الدعوة'),
        findsOneWidget);

    fixture.storeInvitationExpires =
        DateTime.now().subtract(const Duration(minutes: 1));
    await tester.runAsync(fixture.session.reloadStores);
    await tester.pumpAndSettle();
    expect(find.text('قبول الدعوة'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('multi-store restore goes from splash directly to workspace',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture();
    fixture.storage.value = 'rps_fixture.secret';
    PackageInfo.setMockInitialValues(
        appName: 'DRB',
        packageName: 'test.drb',
        version: '2.4.6',
        buildNumber: '87',
        buildSignature: '');
    fixture.lastEntries['b'] = '2026-12-02T10:00:00Z';
    await tester.pumpWidget(sessionHost(fixture));
    fixture.hold = Completer<void>();
    late Future<void> restore;
    await tester.runAsync(() async {
      restore = fixture.session.restore();
      for (var attempt = 0;
          attempt < 100 &&
              !fixture.requests.any((r) => r.uri.path == '/api/me');
          attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(fixture.session.stage, PlatformStage.restoring,
        reason: fixture.session.message);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Fixture login'), findsNothing);
    expect(find.text('اختيار المحل'), findsNothing);
    expect(find.text('جارٍ فتح المحل…'), findsNothing);
    fixture.hold!.complete();
    final version = find.text('v2.4.6  •  Build 87');
    expect(version, findsOneWidget);
    final splash = tester.getRect(find.byType(SplashScreen));
    expect(tester.getCenter(version).dx, closeTo(splash.center.dx, 1));
    expect(tester.getCenter(version).dy, greaterThan(splash.bottom - 60));
    await tester.runAsync(() => restore);
    fixture.hold = null;
    await tester.pumpAndSettle();
    expect(fixture.session.ready, isTrue);
    expect(fixture.session.selected?.id, 'b');
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('اختيار المحل'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('single-store employee sees the full gold logo during entry',
      (tester) async {
    Get.testMode = true;
    final fixture = PlatformFixture()
      ..oneStore = true
      ..employeeOnly = true;
    await fixture.session.restore();
    await tester.pumpWidget(sessionHost(fixture));
    fixture.hold = Completer<void>();
    late Future<void> login;
    await tester.runAsync(() async {
      login = fixture.login();
      for (var attempt = 0;
          attempt < 100 &&
              !fixture.requests.any((r) => r.uri.path == '/api/me');
          attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(fixture.session.openingOnlyStore, isTrue,
        reason: fixture.session.message);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(SplashScreen), findsOneWidget);
    final logo = find.image(const AssetImage('assets/images/drb_splash.png'));
    expect(logo, findsOneWidget);
    expect(tester.getSize(logo).width, greaterThan(300));
    expect(find.text('اختيار المحل'), findsNothing);
    expect(find.text('جارٍ فتح المحل…'), findsNothing);
    fixture.hold!.complete();
    await tester.runAsync(() => login);
    fixture.hold = null;
    await tester.pumpAndSettle();
    expect(fixture.session.ready, isTrue);
    expect(find.text('اختيار المحل'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
  });

  testWidgets('original splash and login widgets keep Doctor Bike theme',
      (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final fixture = PlatformFixture();
    await tester.pumpWidget(RepaintBoundary(
        key: const Key('capture'),
        child: PlatformAdminApp(session: fixture.session)));
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsOneWidget);
    await capture(tester, 'original-splash');
    await tester.runAsync(() => fixture.session.restore());
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(Theme.of(tester.element(find.byType(LoginScreen))).primaryColor,
        AppColors.primaryColor);
    await capture(tester, 'original-login');
    // Exercise the ORIGINAL form/controller through the central-login bridge.
    final controller = Get.find<LoginController>();
    controller.emailController.text = 'owner@example.test';
    controller.passwordController.text = 'disposable-password';
    controller.sendOtp(tester.element(find.byType(LoginScreen)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('store-a')), findsOneWidget);
    expect(
        fixture.requests.any((r) => r.uri.path == '/api/platform/auth/login'),
        isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    fixture.dispose();
    PlatformRuntime.environment = null;
    Get.reset();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
