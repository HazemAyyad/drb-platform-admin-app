import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../core/services/app_dependency_registry.dart';
import '../core/services/languague_service.dart';
import '../core/services/translations_service.dart';
import '../core/theme/themes.dart';
import '../core/helpers/helpers.dart';
import '../core/services/final_classes.dart';
import '../core/services/theme_service.dart';
import '../core/utils/app_colors.dart';
import '../core/utils/desktop_layout.dart';
import '../core/utils/screen_util_new.dart';
import '../features/App_entr/splash/view/splash_screen.dart';
import '../features/auth/presentation/login/binding/login_binding.dart';
import '../features/auth/presentation/login/views/login_screen.dart';
import '../features/bottom_nav_bar/binding/binding.dart';
import '../features/bottom_nav_bar/views/bottom_nav_bar_screen.dart';
import '../routes/app_pages.dart';
import '../routes/app_routes.dart';
import 'platform_session.dart';
import 'platform_account_recovery_screen.dart';
import 'organization_stores_screen.dart';
import 'organization_registration_screen.dart';
import 'tenant_scope.dart';
import '../branding/store_branding.dart';
import '../branding/branding_editor.dart';
import 'sales_policy_screen.dart';

/// Adds platform identity around the existing Doctor Bike UI; the original
/// login, theme, dashboard, bottom navigation and business pages are reused.
class PlatformAdminApp extends StatelessWidget {
  const PlatformAdminApp(
      {super.key,
      required this.session,
      this.workspaceBuilder,
      this.loginBuilder});
  final PlatformSession session;
  final WidgetBuilder? workspaceBuilder, loginBuilder;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: session,
      builder: (_, __) {
        final key = '${PlatformRuntime.epoch}-${session.stage.name}';
        PlatformRuntime.onEditBranding = () async {
          if (session.ready && PlatformRuntime.canEditBranding) {
            await Get.to(() => BrandingEditor(session: session));
          }
        };
        PlatformRuntime.onEditSalesPolicy = () async {
          if (session.ready && PlatformRuntime.canEditBranding) {
            await Get.to(() => const SalesPolicyScreen());
          }
        };
        final visualBranding =
            session.ready || session.stage == PlatformStage.unavailable
                ? session.branding
                : null;
        final view = View.of(context);
        final logical = view.physicalSize / view.devicePixelRatio;
        return ScreenUtilInit(
            designSize: Size(logical.width > 0 ? logical.width : 390,
                logical.height > 0 ? logical.height : 844),
            minTextAdapt: true,
            splitScreenMode: true,
            fontSizeResolver: DesktopLayout.isDesktopPlatform
                ? (size, _) => size.toDouble()
                : FontSizeResolvers.width,
            builder: (_, __) => GetMaterialApp(
                  key: ValueKey(key),
                  navigatorKey: GlobalObjectKey<NavigatorState>('retail-$key'),
                  title: 'DRB',
                  debugShowCheckedModeBanner: false,
                  locale: Locale(
                      FinalClasses.preferences.read<String>('lang') ?? 'ar'),
                  fallbackLocale: const Locale('en'),
                  translations: Translation(),
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  supportedLocales: const [Locale('ar'), Locale('en')],
                  theme:
                      BrandingTheme.apply(AppThemes.lightTheme, visualBranding),
                  darkTheme:
                      BrandingTheme.apply(AppThemes.darkTheme, visualBranding),
                  themeMode: ThemeService.instance.themeMode,
                  defaultTransition: Transition.noTransition,
                  transitionDuration: Duration.zero,
                  initialBinding: BindingsBuilder(() {
                    if (workspaceBuilder != null || loginBuilder != null)
                      return;
                    if (!Get.isRegistered<LanguageController>())
                      Get.put(LanguageController());
                    if (session.ready) {
                      BottomNavBarBinding().dependencies();
                    } else if (session.stage == PlatformStage.signedOut) {
                      AppDependencyRegistry.ensureAuth();
                      LoginBinding().dependencies();
                    }
                  }),
                  home: session.ready
                      ? (workspaceBuilder?.call(context) ??
                          const BottomNavBarScreen())
                      : session.stage == PlatformStage.signedOut
                          ? (loginBuilder?.call(context) ??
                              Builder(
                                builder: (context) => LoginScreen(
                                  onRegisterOrganization: session.busy
                                      ? null
                                      : () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  OrganizationRegistrationScreen(
                                                      session: session),
                                            ),
                                          ),
                                  onRecoverAccount: () =>
                                      Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          PlatformAccountRecoveryScreen(
                                              session: session),
                                    ),
                                  ),
                                  onAcceptStoreInvitation:
                                      session.busy || !session.hasInvitationLink
                                          ? null
                                          : () => chooseInvitationAccount(
                                              context, session),
                                ),
                              ))
                          : session.stage == PlatformStage.restoring ||
                                  session.openingOnlyStore ||
                                  session.restoringAccess
                              ? const SplashScreen(logo: _PlatformGoldLogo())
                              : _StoreGate(session: session),
                  getPages: AppPages.pages
                      .where((page) => !const [
                            AppRoutes.SPLASHSCREEN,
                            AppRoutes.LOGINSCREEN,
                            AppRoutes.LOGINORSIGNUPSCREEN,
                            AppRoutes.SIGNUPSCREEN,
                            AppRoutes.ONBOARDINGSCREEN
                          ].contains(page.name))
                      .map((page) => page.copy(middlewares: [
                            _StoreGuard(session),
                            ...?page.middlewares
                          ]))
                      .toList(),
                  builder: (context, child) {
                    ScreenUtilNew.init(context);
                    return MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                            accessibleNavigation: true,
                            disableAnimations: true),
                        child: Theme(
                            data: BrandingTheme.apply(
                                Theme.of(context).brightness == Brightness.dark
                                    ? AppThemes.darkTheme
                                    : AppThemes.lightTheme,
                                visualBranding),
                            child: BrandingScope(
                                branding: visualBranding,
                                child: _PlatformNotice(
                                    session: session,
                                    child: Column(children: [
                                      if (session.ready && session.isSupport)
                                        Material(
                                            color: session.isSupport
                                                ? const Color(0xfffff3cd)
                                                : AppThemes.lightTheme
                                                    .scaffoldBackgroundColor,
                                            child: SafeArea(
                                                bottom: false,
                                                child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 12,
                                                        vertical: 6),
                                                    child: Row(children: [
                                                      Expanded(
                                                          child: Text(session
                                                                  .isSupport
                                                              ? '${session.readOnly ? 'جلسة دعم — للقراءة فقط' : 'جلسة دعم — التعديل مفعل'}\n${session.selected?.name ?? ''}'
                                                              : '${session.selected?.name ?? ''} · ${session.selected?.roleLabel ?? ''}')),
                                                      TextButton(
                                                          onPressed: session
                                                                  .busy
                                                              ? null
                                                              : session
                                                                  .chooseAnother,
                                                          child: Text(session
                                                                  .isSupport
                                                              ? 'إنهاء الدعم'
                                                              : 'تبديل المحل')),
                                                      if (session.readOnly &&
                                                          session.account?[
                                                                  'can_write_support'] ==
                                                              true)
                                                        TextButton(
                                                            onPressed: session
                                                                    .busy
                                                                ? null
                                                                : () => _confirmSupportWrite(
                                                                    Get
                                                                        .overlayContext!,
                                                                    session),
                                                            child: const Text(
                                                                'تفعيل التعديل')),
                                                      IconButton(
                                                          onPressed: session
                                                                  .busy
                                                              ? null
                                                              : session.logout,
                                                          icon: const Icon(
                                                              Icons.logout))
                                                    ])))),
                                      Expanded(
                                          child: child ?? const SizedBox()),
                                      if (session.ready &&
                                          !session.isSupport &&
                                          session.hasInvitationLink)
                                        Material(
                                          child: SafeArea(
                                            top: false,
                                            child: Align(
                                              alignment: AlignmentDirectional
                                                  .centerEnd,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(8),
                                                child: FilledButton.icon(
                                                  onPressed: session.busy
                                                      ? null
                                                      : () => showStoreInvitation(
                                                          Get.overlayContext!,
                                                          session,
                                                          existingAccount:
                                                              true),
                                                  icon: const Icon(Icons
                                                      .mark_email_read_outlined),
                                                  label:
                                                      const Text('قبول الدعوة'),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ])))));
                  },
                ));
      });

  Future<void> _confirmSupportWrite(
      BuildContext context, PlatformSession session) async {
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('تفعيل التعديل أثناء الدعم'),
              content: TextField(
                  controller: reason,
                  decoration: const InputDecoration(labelText: 'سبب التعديل')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('إلغاء')),
                TextButton(
                    onPressed: () {
                      if (reason.text.trim().isNotEmpty)
                        Navigator.pop(context, true);
                    },
                    child: const Text('تأكيد تفعيل التعديل')),
              ],
            ));
    final value = reason.text;
    // The dialog may still be animating out while its field is mounted.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    reason.dispose();
    if (confirmed == true) await session.enableSupportWrite(value);
  }
}

/// Reuse Doctor Bike's existing blocking error dialog without moving the page.
/// The callback runs after the new store navigator has mounted.
class _PlatformNotice extends StatefulWidget {
  const _PlatformNotice({required this.session, required this.child});
  final PlatformSession session;
  final Widget child;
  @override
  State<_PlatformNotice> createState() => _PlatformNoticeState();
}

class _PlatformNoticeState extends State<_PlatformNotice>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(
        widget.session.foregroundChanged(state == AppLifecycleState.resumed));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String? _shown;
  void _scheduleNotice() {
    final message = widget.session.message;
    if (message.isEmpty) {
      _shown = null;
      return;
    }
    if (widget.session.busy || message == _shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          widget.session.busy ||
          widget.session.message != message ||
          _shown == message) return;
      final context = Get.overlayContext;
      if (context == null) return;
      _shown = message;
      Helpers.showCustomDialogError(
          context: context, title: 'error'.tr, message: message);
    });
  }

  @override
  Widget build(BuildContext context) {
    _scheduleNotice();
    return widget.child;
  }
}

class _StoreGuard extends GetMiddleware {
  _StoreGuard(this.session) : super(priority: -1000);
  final PlatformSession session;
  @override
  RouteSettings? redirect(String? route) =>
      session.ready ? null : const RouteSettings(name: '/');
}

/// This is the only new flow: store selection and platform access states.
class _PlatformGoldLogo extends StatelessWidget {
  const _PlatformGoldLogo();

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/drb_store_picker.png',
        width: 191,
        height: 137,
        fit: BoxFit.contain,
      );
}

class _StoreGate extends StatefulWidget {
  const _StoreGate({required this.session});
  final PlatformSession session;
  @override
  State<_StoreGate> createState() => _StoreGateState();
}

class _StoreGateState extends State<_StoreGate> {
  final storeId = TextEditingController(), reason = TextEditingController();
  @override
  void dispose() {
    storeId.dispose();
    reason.dispose();
    super.dispose();
  }

  String _lastEntryLabel(BuildContext context, DateTime? lastEntry) {
    if (lastEntry == null) return 'ما في دخول سابق مسجّل';
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(lastEntry);
    final time = localizations.formatTimeOfDay(
        TimeOfDay.fromDateTime(lastEntry),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    return 'آخر دخول لك: $date · $time';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Scaffold(
        floatingActionButton: s.stage == PlatformStage.stores &&
                (s.hasStoreInvitation || s.hasInvitationLink)
            ? FloatingActionButton.extended(
                onPressed: s.busy
                    ? null
                    : () =>
                        showStoreInvitation(context, s, existingAccount: true),
                icon: const Icon(Icons.mark_email_read_outlined),
                label: const Text('قبول الدعوة'),
              )
            : null,
        appBar: AppBar(
            title: Text('اختيار المحل',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(fontSize: 22, fontWeight: FontWeight.w700)),
            actions: [
              if (s.account != null)
                IconButton(
                    onPressed: s.busy ? null : s.logout,
                    tooltip: 'تسجيل الخروج',
                    icon: const Icon(Icons.logout))
            ]),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: RefreshIndicator(
                    onRefresh: s.reloadStores,
                    notificationPredicate: (notification) =>
                        s.stage == PlatformStage.stores &&
                        defaultScrollNotificationPredicate(notification),
                    child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                            24,
                            24,
                            24,
                            s.hasStoreInvitation || s.hasInvitationLink
                                ? 90
                                : 24),
                        children: [
                          Center(
                              child: StoreBrandLogo(
                                  branding: s.stage == PlatformStage.unavailable
                                      ? s.branding
                                      : null,
                                  width: 191,
                                  height: 137,
                                  fallback: const _PlatformGoldLogo())),
                          const SizedBox(height: 24),
                          if (s.stage == PlatformStage.unavailable &&
                              s.branding?.customized == true)
                            Text(s.branding!.name,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium),
                          if (s.busy ||
                              s.stage == PlatformStage.restoring ||
                              s.stage == PlatformStage.changing)
                            const LinearProgressIndicator(),
                          if (s.stage == PlatformStage.changing)
                            const Text('جارٍ فتح المحل…'),
                          if (s.stage == PlatformStage.stores) ...[
                            for (final organization in s.ownedOrganizations)
                              Card(
                                child: ListTile(
                                  leading: const Icon(Icons.business_outlined),
                                  title: Text('محلات ${organization['name']}'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: s.busy
                                      ? null
                                      : () async {
                                          await Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  OrganizationStoresScreen(
                                                session: s,
                                                organization: organization,
                                              ),
                                            ),
                                          );
                                          if (context.mounted) {
                                            await s.reloadStores();
                                          }
                                        },
                                ),
                              ),
                            if (s.stores.isEmpty)
                              const Text(
                                  'لا توجد محلات مرتبطة بهذا الحساب حاليًا.'),
                            for (final store in s.stores)
                              Card(
                                  color:
                                      Theme.of(context).scaffoldBackgroundColor,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(
                                          color: AppColors.whiteColor2)),
                                  child: ListTile(
                                      key: Key('store-${store.id}'),
                                      title: Text(store.name),
                                      subtitle: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                '${store.roleLabel} · ${store.stateLabel}'),
                                            Text(_lastEntryLabel(
                                                context, store.lastEnteredAt)),
                                          ]),
                                      leading: StoreBrandLogo(
                                          branding: store.branding?.logo == null
                                              ? null
                                              : store.branding,
                                          width: 48,
                                          height: 48,
                                          fallback: const SizedBox.square(
                                              dimension: 48,
                                              child: Icon(
                                                  Icons.storefront_outlined,
                                                  color:
                                                      AppColors.primaryColor))),
                                      onTap: store.available && !s.busy
                                          ? () => s.enter(store)
                                          : null)),
                            if (s.account?['is_super_admin'] == true) ...[
                              const Divider(),
                              const Text('دخول دعم مؤقت'),
                              TextField(
                                  controller: storeId,
                                  decoration: const InputDecoration(
                                      labelText: 'معرّف المحل UUID')),
                              TextField(
                                  controller: reason,
                                  decoration: const InputDecoration(
                                      labelText: 'سبب الدخول')),
                              TextButton(
                                  onPressed: s.busy
                                      ? null
                                      : () => s.startSupport(
                                          storeId.text, reason.text),
                                  child: const Text(
                                      'بدء جلسة قراءة لمدة 15 دقيقة')),
                            ],
                          ],
                          if (s.stage == PlatformStage.unavailable) ...[
                            const Text('المحل أو الجلسة غير متاحين حاليًا.'),
                            if (s.selected != null &&
                                s.selected!.role != 'support')
                              TextButton(
                                  onPressed: s.busy ? null : s.renew,
                                  child: const Text('تجديد جلسة المحل')),
                            TextButton(
                                onPressed: s.busy ? null : s.chooseAnother,
                                child: const Text('العودة إلى المحلات')),
                          ],
                        ])))));
  }
}
