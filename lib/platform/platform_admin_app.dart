import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../core/services/app_update_service.dart';
import '../core/services/app_dependency_registry.dart';
import '../core/services/languague_service.dart';
import '../core/services/translations_service.dart';
import '../core/theme/themes.dart';
import '../core/helpers/helpers.dart';
import '../core/services/final_classes.dart';
import '../core/services/theme_service.dart';
import '../core/utils/desktop_layout.dart';
import '../core/utils/screen_util_new.dart';
import '../features/App_entr/splash/view/splash_screen.dart';
import '../features/auth/presentation/login/binding/login_binding.dart';
import '../features/auth/presentation/login/views/login_screen.dart';
import '../features/bottom_nav_bar/binding/binding.dart';
import '../features/bottom_nav_bar/views/bottom_nav_bar_screen.dart';
import '../features/admin/sales/presentation/widgets/new_instant_sale/lammah_button.dart';
import '../routes/app_pages.dart';
import '../routes/app_routes.dart';
import 'platform_session.dart';
import 'platform_account_recovery_screen.dart';
import 'organization_stores_screen.dart';
import 'organization_registration_screen.dart';
import 'business_activity.dart';
import 'restaurant_workspace.dart';
import 'activity_profile.dart';
import 'supermarket_workspace.dart';
import 'tenant_scope.dart';
import '../branding/store_branding.dart';
import '../branding/branding_editor.dart';
import 'sales_policy_screen.dart';

/// Adds platform identity around the existing Doctor Bike UI; the original
/// login, theme, dashboard, bottom navigation and business pages are reused.
class PlatformAdminApp extends StatefulWidget {
  const PlatformAdminApp(
      {super.key,
      required this.session,
      this.workspaceBuilder,
      this.loginBuilder});
  final PlatformSession session;
  final WidgetBuilder? workspaceBuilder, loginBuilder;

  @override
  State<PlatformAdminApp> createState() => _PlatformAdminAppState();
}

class _PlatformAdminAppState extends State<PlatformAdminApp> {
  PlatformSession get session => widget.session;
  WidgetBuilder? get workspaceBuilder => widget.workspaceBuilder;
  WidgetBuilder? get loginBuilder => widget.loginBuilder;
  String? _navigatorScope;
  PlatformSession? _navigatorSession;
  GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  BusinessActivity? get _activityWorkspace =>
      switch (session.selected?.data['workspace']) {
        'supermarket' => BusinessActivity.supermarket,
        'restaurant' => BusinessActivity.restaurant,
        _ => null,
      };

  Widget _activeWorkspace() {
    final activity = _activityWorkspace;
    if (activity == null) {
      return const BottomNavBarScreen();
    }
    final cashier = session.selected!.role == 'employee' ||
        PlatformRuntime.lease?.employeeView != null;
    final role = cashier ? 'كاشير' : session.selected!.roleLabel;
    if (activity == BusinessActivity.supermarket) {
      return SupermarketWorkspace(
        key: ValueKey(session.selected!.id),
        storeName: session.selected!.name,
        role: role,
        userName: (session.localUser?["user"]?["name"] ??
                session.account?["name"] ??
                "")
            .toString(),
        avatarUrl: PlatformRuntime.lease?.employeeView != null
            ? null
            : session.account?['photo_base64'] as String?,
        onProfile: PlatformRuntime.lease?.employeeView != null
            ? null
            : () => Get.to(() => ActivityProfile(session: session, role: role)),
        client: session.tenant!,
        onChooseStore: session.chooseAnother,
        onLogout: session.logout,
      );
    }
    return RestaurantWorkspace(
      key: ValueKey(session.selected!.id),
      client: session.tenant!,
      storeName: session.selected!.name,
      role: role,
      userName: (session.localUser?["user"]?["name"] ??
              session.account?["name"] ??
              "")
          .toString(),
      avatarUrl: PlatformRuntime.lease?.employeeView != null
          ? null
          : session.account?['photo_base64'] as String?,
      onProfile: PlatformRuntime.lease?.employeeView != null
          ? null
          : () => Get.to(() => ActivityProfile(session: session, role: role)),
      onChooseStore: session.chooseAnother,
      onLogout: session.logout,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: session,
      builder: (_, __) {
        final key = '${PlatformRuntime.epoch}-${session.stage.name}';
        // Preserve navigation during renewal and keyboard/metrics rebuilds.
        // A new shop or access stage still receives an isolated route stack.
        if (_navigatorScope != key || !identical(_navigatorSession, session)) {
          _navigatorScope = key;
          _navigatorSession = session;
          _navigatorKey = GlobalKey<NavigatorState>();
        }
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
        final localAccount = session.localUser?['user'];
        final employeeName =
            (localAccount is Map ? localAccount['name'] : null)?.toString() ??
                session.account?['name']?.toString() ??
                '';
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
                  navigatorKey: _navigatorKey,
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
                    if (session.ready && _activityWorkspace == null) {
                      BottomNavBarBinding().dependencies();
                    } else if (session.stage == PlatformStage.signedOut) {
                      AppDependencyRegistry.ensureAuth();
                      LoginBinding().dependencies();
                    }
                  }),
                  home: session.ready
                      ? (workspaceBuilder?.call(context) ?? _activeWorkspace())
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
                              ? const SplashScreen(
                                  backgroundColor: Colors.white,
                                  logo: Padding(
                                    padding: EdgeInsets.all(12),
                                    child: _PlatformSplashLogo(),
                                  ),
                                )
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
                    return AppUpdateGate(
                        child: MediaQuery(
                            data: MediaQuery.of(context).copyWith(
                                accessibleNavigation: true,
                                disableAnimations: true),
                            child: Theme(
                                data: BrandingTheme.apply(
                                    Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? AppThemes.darkTheme
                                        : AppThemes.lightTheme,
                                    visualBranding),
                                child: BrandingScope(
                                    branding: visualBranding,
                                    child: _PlatformNotice(
                                        session: session,
                                        child: Column(children: [
                                          if (session.ready &&
                                              session.isSupport)
                                            Material(
                                                color: session.isSupport
                                                    ? const Color(0xfffff3cd)
                                                    : AppThemes.lightTheme
                                                        .scaffoldBackgroundColor,
                                                child: SafeArea(
                                                    bottom: false,
                                                    child: Padding(
                                                        padding:
                                                            const EdgeInsets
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
                                                          if (session
                                                                  .readOnly &&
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
                                                                  : session
                                                                      .logout,
                                                              icon: const Icon(
                                                                  Icons.logout))
                                                        ])))),
                                          Expanded(
                                            child: session.ready &&
                                                    !session.readOnly &&
                                                    _activityWorkspace == null
                                                ? LammahWakeHost(
                                                    employeeName: employeeName,
                                                    child: child ??
                                                        const SizedBox(),
                                                  )
                                                : child ?? const SizedBox(),
                                          ),
                                          if (session.ready &&
                                              !session.isSupport &&
                                              session.hasInvitationLink)
                                            Material(
                                              child: SafeArea(
                                                top: false,
                                                child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(8),
                                                    child: FilledButton.icon(
                                                      onPressed: session.busy
                                                          ? null
                                                          : () => showStoreInvitation(
                                                              Get
                                                                  .overlayContext!,
                                                              session,
                                                              existingAccount:
                                                                  true),
                                                      icon: const Icon(Icons
                                                          .mark_email_read_outlined),
                                                      label: const Text(
                                                          'قبول الدعوة'),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ]))))));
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
    if (widget.session.stage == PlatformStage.unavailable) {
      _shown = null;
      return;
    }
    final message = widget.session.message;
    if (message.isEmpty) {
      _shown = null;
      return;
    }
    if (widget.session.busy || message == _shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          widget.session.busy ||
          widget.session.stage == PlatformStage.unavailable ||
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
class _PlatformSplashLogo extends StatelessWidget {
  const _PlatformSplashLogo();

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/drb_splash.png',
        width: 520,
        height: 520,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: 'Doctor Bike — Boost | Repair | Sell',
      );
}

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
  Future<Map<String, Map<String, dynamic>>>? _organizationDetails;
  Timer? _organizationPoll;
  bool _loadingOrganizations = false;

  @override
  void initState() {
    super.initState();
    _organizationDetails = _loadOrganizationDetails();
  }

  @override
  void dispose() {
    _organizationPoll?.cancel();
    storeId.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<Map<String, Map<String, dynamic>>> _loadOrganizationDetails() async {
    _loadingOrganizations = true;
    final session = widget.session;
    final details = <String, Map<String, dynamic>>{};
    try {
      await Future.wait(session.ownedOrganizations.map((organization) async {
        final id = organization['id'].toString();
        try {
          details[id] = await session.organizationRequest(
              'GET', 'organizations/$id/stores');
        } catch (_) {
          // A summary failure leaves the normal store picker available.
        }
      }));
      if (!mounted) return details;
      _organizationPoll?.cancel();
      final preparing = details.values
          .expand((organization) => organization['stores'] as List? ?? [])
          .any((store) =>
              store['provision_status'] == 'queued' ||
              store['provision_status'] == 'running');
      final readyStoreMissing = details.values
          .expand((organization) => organization['stores'] as List? ?? [])
          .any((store) =>
              store['can_manage'] == true &&
              !session.stores.any((item) => item.id == store['id']));
      if (preparing || readyStoreMissing) {
        _organizationPoll = Timer(const Duration(seconds: 6), _refresh);
      }
      return details;
    } finally {
      _loadingOrganizations = false;
    }
  }

  Future<void> _refresh() async {
    if (_loadingOrganizations || widget.session.busy) return;
    await widget.session.reloadStores();
    if (mounted)
      setState(() {
        _organizationDetails = _loadOrganizationDetails();
      });
  }

  Future<void> _openOrganization(Map<String, dynamic> organization) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => OrganizationStoresScreen(
        session: widget.session,
        organization: organization,
      ),
    ));
    if (mounted) await _refresh();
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

  Widget _storeCard(StoreChoice store) {
    final session = widget.session;
    final activity = BusinessActivity.parse(store.data['workspace']);
    return PlatformStoreCard(
      storeId: store.id,
      name: store.name,
      branding: store.branding,
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (activity != null) Text(activity.label),
                Text(store.roleLabel),
                PlatformStoreStatusBadge(
                    status: store.status, available: store.available)
              ]),
          Text(_lastEntryLabel(context, store.lastEnteredAt)),
        ],
      ),
      onTap:
          store.available && !session.busy ? () => session.enter(store) : null,
    );
  }

  Widget _shopList(Map<String, Map<String, dynamic>> details,
      List<Map<String, dynamic>> visibleOrganizations) {
    final s = widget.session;
    final listedIds = <Object?, Object?>{
      for (final org in details.entries)
        for (final store in org.value['stores'] as List? ?? [])
          store['id']: org.key,
    };
    Object? organizationFor(StoreChoice store) =>
        store.organizationId ?? listedIds[store.id];
    final ownedIds = s.ownedOrganizations.map((org) => org['id']).toSet();
    final otherStores = s.stores
        .where((store) => !ownedIds.contains(organizationFor(store)))
        .toList();
    final managedNames = otherStores
        .where((store) => store.role == 'manager')
        .map((store) => store.organizationName)
        .nonNulls
        .toSet();
    final themed = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final org in visibleOrganizations) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 8),
            child: Text(
              'أهلًا بمؤسسة ${org['name']}',
              style: themed.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (visibleOrganizations.length > 1 &&
              details[org['id']]?['organization'] is Map)
            Text(organizationPlanLabel(
                (details[org['id']]!['organization'] as Map)['plan'] as Map?)),
          for (final store
              in s.stores.where((store) => organizationFor(store) == org['id']))
            _storeCard(store),
          for (final store in details[org['id']]?['stores'] as List? ?? [])
            if (!s.stores.any((item) => item.id == store['id']))
              PlatformStoreCard(
                storeId: store['id'].toString(),
                name: store['name'].toString(),
                branding: StoreBranding.parse(store['branding'],
                    storeId: store['id'].toString()),
                subtitle: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: PlatformStoreStatusBadge(
                        provisionStatus: store['provision_status'],
                        status: store['status'],
                        available: false)),
                onTap: () => _openOrganization(org),
              ),
          const SizedBox(height: 8),
        ],
        if (s.stores.isEmpty &&
            details.values.every(
                (organization) => (organization['stores'] as List).isEmpty))
          const Text('لا توجد محلات مرتبطة بهذا الحساب حاليًا.'),
        if (s.ownedOrganizations.isEmpty && managedNames.length == 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 8),
            child: Text('أهلًا بمؤسسة ${managedNames.single}',
                style: themed.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ),
        for (final store in otherStores) _storeCard(store),
      ],
    );
  }

  Future<Map<String, dynamic>?> _selectOrganization(
      List<Map<String, dynamic>> choices) async {
    if (choices.length < 2) return choices.firstOrNull;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          SimpleDialog(title: const Text('اختيار المؤسسة'), children: [
        for (final organization in choices)
          SimpleDialogOption(
              onPressed: () => Navigator.pop(context, organization),
              child: Text(organization['name'].toString())),
      ]),
    );
  }

  Future<void> _addStore(List<Map<String, dynamic>> choices) async {
    final org = await _selectOrganization(choices);
    if (org == null || !mounted) return;
    final created =
        await showCreateOrganizationStore(context, widget.session, org);
    if (created && mounted) await _refresh();
  }

  Future<void> _organizationAction(
      String action,
      List<Map<String, dynamic>> choices,
      Map<String, Map<String, dynamic>> details) async {
    final org = await _selectOrganization(choices);
    if (org == null || !mounted) return;
    if (action == 'stores') {
      await _openOrganization(org);
      return;
    }
    final data = details[org['id']]?['organization'] as Map? ?? org;
    final saved = await showOrganizationSettings(context, widget.session, data);
    if (saved && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.stage != PlatformStage.stores)
      return _buildGate(const {});
    return FutureBuilder<Map<String, Map<String, dynamic>>>(
      future: _organizationDetails ??= _loadOrganizationDetails(),
      builder: (context, snapshot) => _buildGate(snapshot.data ?? const {}),
    );
  }

  Widget _buildGate(Map<String, Map<String, dynamic>> details) {
    final s = widget.session;
    final visibleOrganizations = s.stage == PlatformStage.stores
        ? s.ownedOrganizations.where((org) {
            final row = details[org['id']];
            return row == null ||
                row['can_create'] == true ||
                (row['stores'] as List? ?? []).isNotEmpty ||
                s.stores.any((store) => store.organizationId == org['id']);
          }).toList()
        : <Map<String, dynamic>>[];
    final primaryOrg =
        visibleOrganizations.length == 1 ? visibleOrganizations.single : null;
    final plan =
        (details[primaryOrg?['id']]?['organization'] as Map?)?['plan'] as Map?;
    final creatable = visibleOrganizations
        .where((org) => details[org['id']]?['can_create'] == true)
        .toList();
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
            title: primaryOrg != null
                ? OrganizationToolbarTitle(
                    name: primaryOrg['name'].toString(), plan: plan)
                : Text('اختيار المحل',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium!
                        .copyWith(fontSize: 22, fontWeight: FontWeight.w700)),
            actions: [
              if (creatable.isNotEmpty)
                IconButton(
                    tooltip: 'إضافة محل',
                    onPressed: s.busy ? null : () => _addStore(creatable),
                    icon: const Icon(Icons.add_business_outlined)),
              if (visibleOrganizations.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'إعدادات المؤسسة',
                  icon: const Icon(Icons.settings_outlined),
                  enabled: !s.busy,
                  onSelected: (action) => _organizationAction(
                      action, visibleOrganizations, details),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'settings', child: Text('إعدادات المؤسسة')),
                    PopupMenuItem(
                        value: 'stores', child: Text('إدارة المحلات')),
                  ],
                ),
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
                    onRefresh: _refresh,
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
                            _shopList(details, visibleOrganizations),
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
                            Text(s.message.isEmpty
                                ? 'المحل أو الجلسة غير متاحين حاليًا.'
                                : s.message),
                            if (s.selected?.role != 'support')
                              TextButton(
                                  onPressed: s.busy ? null : s.renew,
                                  child: Text(s.selected == null
                                      ? 'حاول مرة أخرى'
                                      : 'تجديد جلسة المحل')),
                            TextButton(
                                onPressed: s.busy ? null : s.chooseAnother,
                                child: const Text('العودة إلى المحلات')),
                          ],
                        ])))));
  }
}
