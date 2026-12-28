import 'package:doctorbike/platform/tenant_scope.dart';
import 'package:doctorbike/core/utils/localized_number.dart';
import 'package:doctorbike/core/helpers/localized_number_input_formatter.dart';
import 'package:doctorbike/core/databases/api/api_consumer.dart';
import 'package:doctorbike/core/databases/api/dio_consumer.dart';
import 'package:doctorbike/features/admin/sales/data/models/product_model.dart';
import 'package:doctorbike/features/admin/sales/data/models/profit_sale_model.dart';
import 'package:doctorbike/features/admin/sales/domain/usecases/add_instant_sales_usecase.dart';
import 'package:doctorbike/features/admin/sales/domain/usecases/get_instant_sales_usecase.dart';
import 'dart:async';
import 'dart:convert';

import 'package:doctorbike/core/helpers/json_safe_parser.dart' show asBool;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../../core/databases/api/end_points.dart';
import '../../../../../core/errors/expentions.dart';
import '../../../../../core/helpers/helpers.dart';
import '../../../../../core/helpers/phone_format_helper.dart';
import '../../../../../core/utils/app_colors.dart';
import '../../../../../core/utils/assets_manger.dart';
import '../../../../../routes/app_routes.dart';
import '../../../general_data_list/data/datasources/general_data_list_datasource.dart';
import '../../../general_data_list/domain/entity/add_person_entity.dart';
import '../../../widgets/quick_partner_dialog.dart';
import '../../../stock/data/models/offer_package_model.dart';
import '../../../stock/data/datasources/stock_datasource.dart';
import '../../../stock/data/models/store_section_model.dart';
import '../../../stock/domain/product_location_utils.dart';
import '../../../../../core/services/app_dependency_registry.dart';
import '../../../stock/presentation/controllers/offer_packages_controller.dart';
import '../../../sales_orders/data/models/sales_order_model.dart';
import '../../data/datasources/sales_datasources.dart';
import '../../../checks/data/models/check_model.dart';
import '../../../checks/domain/usecases/all_customers_sellers_usecase.dart';
import '../../data/models/customer_product_price_history_model.dart';
import '../../data/models/daily_session_model.dart';
import '../../data/models/instant_sales_model.dart';
import '../../data/models/invoice_model.dart';
import '../../data/models/ongoing_project_model.dart';
import '../../data/models/suspended_instant_sale_model.dart';
import '../../data/repositories/sales_implement.dart';
import '../../domain/usecases/add_profit_sale.dart';
import '../../domain/usecases/get_customer_product_price_history_usecase.dart';
import '../../domain/usecases/get_all_products_usecase.dart';
import '../../domain/usecases/get_profit_sales_usecase.dart';
import '../../domain/usecases/update_product_retail_price_usecase.dart';
import '../../domain/usecases/invoice_model_usecase.dart';
import '../models/instant_sale_cart_line.dart';
import '../utils/box_log_note_format.dart';
import '../utils/instant_sale_display.dart';
import '../utils/sales_amount_format.dart';
import '../utils/sale_drawer_access.dart';
import '../../../boxes/data/models/get_shown_boxes_model.dart';
import '../../../payment_method/presentation/controllers/payment_controller.dart';
import '../widgets/instant_sale_action_dialog.dart';
import '../widgets/instant_sale_actions_sheet.dart';
import '../widgets/new_instant_sale/sales_variant_picker_sheet.dart';
import '../widgets/new_instant_sale/instant_sale_price_dialog.dart';
import '../widgets/new_instant_sale/instant_sale_quantity_dialog.dart';
import '../../../sales_orders/presentation/controllers/sales_orders_controller.dart';
import '../../../sales_orders/presentation/utils/sales_order_stock_context.dart';
import 'sales_service.dart';
import '../../../../../core/helpers/app_success_notice.dart';

import '../../../../../core/helpers/app_failure_notice.dart';
import '../utils/suspended_invoice_guard.dart';

/// GetX tag for payment fields on the new instant sale screen.
const String kInstantSalePaymentTag = 'instant_sale_payment';
const String kSalesOrderPaymentTag = 'sales_order_payment';
const String kProfitSalePaymentTag = 'profit_sale_payment';
const String kInstantSaleLocalDraftKey = 'instant_sale_local_draft_v1';
const String kInstantSaleKindRegular = 'regular';
const String kInstantSaleKindAdjustment = 'adjustment';

class _InstantSaleLeaveOption extends StatelessWidget {
  const _InstantSaleLeaveOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 19, color: color),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.center,
          backgroundColor: Colors.white,
          side: BorderSide(color: color.withValues(alpha: 0.35)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}

class PastedInstantSaleProductRequest {
  const PastedInstantSaleProductRequest({
    required this.rawLine,
    required this.searchText,
    required this.quantity,
    this.suggestions = const [],
  });

  final String rawLine;
  final String searchText;
  final int quantity;
  final List<ProductPasteSuggestion> suggestions;
}

void _instantSaleDebug(String message, [Object? details]) {
  assert(() {
    debugPrint(
      details == null
          ? '[InstantSaleDebug] $message'
          : '[InstantSaleDebug] $message | $details',
    );
    return true;
  }());
}

void _suspendedInstantSaleDebug(String message, [Object? details]) {
  assert(() {
    debugPrint(
      details == null
          ? '[SuspendedInstantSaleDebug][Controller] $message'
          : '[SuspendedInstantSaleDebug][Controller] $message | $details',
    );
    return true;
  }());
}

Map<String, dynamic> _cartLineSuspendedDebugSnapshot(
  InstantSaleCartLine line,
) {
  return {
    'product_id': line.productId,
    'product_name': line.productName,
    'display_name': line.displayName,
    'image_url': line.imageUrl,
    'size_color_id': line.sizeColorId,
    'size_id': line.sizeId,
    'size_label': line.sizeLabel,
    'color_label': line.colorLabel,
    'quantity': line.quantityText,
    'cost': line.priceText,
    'type': line.isProjectSale.value ? 'project' : 'normal',
  };
}

Map<String, dynamic> _payloadLineSuspendedDebugSnapshot(
  Map<String, dynamic> line,
) {
  return {
    'product_id': line['product_id'],
    'product_name': line['product_name'],
    'product_image': line['product_image'],
    'image_url': line['image_url'],
    'size_color_id': line['size_color_id'],
    'size_id': line['size_id'],
    'size_label': line['size_label'],
    'color_label': line['color_label'],
    'quantity': line['quantity'],
    'cost': line['cost'],
    'type': line['type'],
    'project_id': line['project_id'],
  };
}

List<Map<String, dynamic>> _payloadSuspendedLinesDebugSnapshot(
  Map<String, dynamic> payload,
) {
  final rows = <Map<String, dynamic>>[];
  if (payload['product_id'] != null) {
    rows.add(_payloadLineSuspendedDebugSnapshot({
      'product_id': payload['product_id'],
      'product_name': payload['product_name'],
      'product_image': payload['product_image'],
      'image_url': payload['image_url'],
      'size_color_id': payload['size_color_id'],
      'size_id': payload['size_id'],
      'size_label': payload['size_label'],
      'color_label': payload['color_label'],
      'quantity': payload['quantity'],
      'cost': payload['cost'],
      'type': payload['type'],
      'project_id': payload['project_id'],
    }));
  }
  final otherProducts = payload['other_products'];
  if (otherProducts is List) {
    for (final raw in otherProducts) {
      if (raw is Map) {
        rows.add(_payloadLineSuspendedDebugSnapshot(
          Map<String, dynamic>.from(raw),
        ));
      }
    }
  }
  return rows;
}

void _instantSaleEditZeroDebug(String message, [Object? details]) {
  assert(() {
    debugPrint(
      details == null
          ? '[InstantSaleEditZeroDebug] $message'
          : '[InstantSaleEditZeroDebug] $message | $details',
    );
    return true;
  }());
}

class SalesController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final AddProfitSaleUsecase addProfitSaleUsecase;
  final GetProfitSalesUsecase getProfitSalesUsecase;
  final GetInstantSalesUsecase getInstantSalesUsecase;
  final GetAllProductsUsecase getAllProductsUsecase;
  final UpdateProductRetailPriceUsecase updateProductRetailPriceUsecase;
  final AddInstantSalesUsecase addInstantSalesUsecase;
  final InvoiceModelUsecase invoiceModelUsecase;
  final GetCustomerProductPriceHistoryUsecase
      getCustomerProductPriceHistoryUsecase;
  final AllCustomersSellersUsecase allCustomersSellersUsecase;
  final SalesService salesService;

  SalesController({
    required this.salesService,
    required this.addProfitSaleUsecase,
    required this.getProfitSalesUsecase,
    required this.getInstantSalesUsecase,
    required this.getAllProductsUsecase,
    required this.updateProductRetailPriceUsecase,
    required this.addInstantSalesUsecase,
    required this.invoiceModelUsecase,
    required this.getCustomerProductPriceHistoryUsecase,
    required this.allCustomersSellersUsecase,
  });

  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  GlobalKey<FormState> instantSaleFormKey = GlobalKey<FormState>();

  void _renewInstantSaleFormKey() {
    instantSaleFormKey = GlobalKey<FormState>();
  }

  final GlobalKey<AnimatedListState> listKey = GlobalKey<AnimatedListState>();

  final TextEditingController discountController = TextEditingController();
  final TextEditingController totalController = TextEditingController();
  final TextEditingController noteController = TextEditingController();
  final TextEditingController totalCostController = TextEditingController();
  final Rx<XFile?> profitSaleImage = Rx<XFile?>(null);
  final Rx<XFile?> profitSaleVideo = Rx<XFile?>(null);
  final Rxn<ProfitSale> editingProfitSale = Rxn<ProfitSale>();
  bool get isEditingProfitSale => editingProfitSale.value != null;
  final RxList<InstantSaleNoteLine> instantSaleNotes =
      <InstantSaleNoteLine>[].obs;
  bool _instantSaleSubmitInFlight = false;

  // filters
  final TextEditingController fromDateController = TextEditingController();
  final TextEditingController toDateController = TextEditingController();

  final TextEditingController instantSalesSearchController =
      TextEditingController();
  final instantSalesSearchQuery = ''.obs;
  final instantSalesSortDescending = true.obs;
  final selectedInstantSalesDate = _todayDateOnly().obs;
  Timer? _instantSalesSearchDebounce;
  final TextEditingController profitSalesSearchController =
      TextEditingController();
  final profitSalesSearchQuery = ''.obs;
  final profitSalesSortDescending = true.obs;
  final selectedProfitSalesDate = _todayDateOnly().obs;
  Timer? _profitSalesSearchDebounce;

  String get instantSalesSortDirection =>
      instantSalesSortDescending.value ? 'desc' : 'asc';

  static DateTime _todayDateOnly() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _formatDateParam(DateTime value) {
    final date = _dateOnly(value);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  String get selectedInstantSalesDateParam =>
      _formatDateParam(selectedInstantSalesDate.value);

  String get selectedInstantSalesDateLabel {
    final selected = _dateOnly(selectedInstantSalesDate.value);
    final today = _todayDateOnly();
    if (selected == today) return 'today'.tr;
    final label = '${_weekdayLabel(selected)} ${_formatDateParam(selected)}';
    if (selected == today.subtract(const Duration(days: 1))) {
      return '${'yesterday'.tr} - $label';
    }
    return label;
  }

  String _weekdayLabel(DateTime date) {
    final isArabic =
        Get.locale?.languageCode.toLowerCase().startsWith('ar') ?? true;
    const ar = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const en = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return (isArabic ? ar : en)[date.weekday - 1];
  }

  bool get canGoNextInstantSalesDate =>
      selectedInstantSalesDate.value.isBefore(_todayDateOnly());

  String get selectedProfitSalesDateLabel =>
      _salesDateLabel(selectedProfitSalesDate.value);

  String get selectedProfitSalesDateParam =>
      _formatDateParam(selectedProfitSalesDate.value);

  String _salesDateLabel(DateTime value) {
    final selected = _dateOnly(value);
    final today = _todayDateOnly();
    if (selected == today) return 'today'.tr;
    final label = '${_weekdayLabel(selected)} ${_formatDateParam(selected)}';
    if (selected == today.subtract(const Duration(days: 1))) {
      return '${'yesterday'.tr} - $label';
    }
    return label;
  }

  bool get canGoNextProfitSalesDate =>
      selectedProfitSalesDate.value.isBefore(_todayDateOnly());

  void changeInstantSalesDateByDays(int days) {
    final today = _todayDateOnly();
    var next =
        _dateOnly(selectedInstantSalesDate.value).add(Duration(days: days));
    if (next.isAfter(today)) next = today;
    if (next == selectedInstantSalesDate.value) return;
    selectedInstantSalesDate.value = next;
    getInstantSales(loding: true, clearCache: true);
  }

  Future<void> pickInstantSalesDate(BuildContext context) async {
    final today = _todayDateOnly();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedInstantSalesDate.value.isAfter(today)
          ? today
          : selectedInstantSalesDate.value,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked == null) return;
    final next = _dateOnly(picked);
    if (next == selectedInstantSalesDate.value) return;
    selectedInstantSalesDate.value = next;
    getInstantSales(loding: true, clearCache: true);
  }

  void changeProfitSalesDateByDays(int days) {
    final today = _todayDateOnly();
    var next =
        _dateOnly(selectedProfitSalesDate.value).add(Duration(days: days));
    if (next.isAfter(today)) next = today;
    if (next == selectedProfitSalesDate.value) return;
    selectedProfitSalesDate.value = next;
    fetchProfitSales(clearCache: true, showLoading: true);
  }

  Future<void> pickProfitSalesDate(BuildContext context) async {
    final today = _todayDateOnly();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedProfitSalesDate.value.isAfter(today)
          ? today
          : selectedProfitSalesDate.value,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked == null) return;
    final next = _dateOnly(picked);
    if (next == selectedProfitSalesDate.value) return;
    selectedProfitSalesDate.value = next;
    await fetchProfitSales(clearCache: true, showLoading: true);
  }

  void onInstantSalesSearchChanged(String value) {
    instantSalesSearchQuery.value = value;
    _instantSalesSearchDebounce?.cancel();
    _instantSalesSearchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => getInstantSales(loding: true, clearCache: true),
    );
  }

  void onInstantSalesSearchSubmitted(String value) {
    _instantSalesSearchDebounce?.cancel();
    instantSalesSearchQuery.value = value;
    getInstantSales(loding: true, clearCache: true);
  }

  void clearInstantSalesSearch() {
    instantSalesSearchController.clear();
    instantSalesSearchQuery.value = '';
    getInstantSales(loding: true, clearCache: true);
  }

  void toggleInstantSalesSort() {
    instantSalesSortDescending.value = !instantSalesSortDescending.value;
    getInstantSales(loding: true, clearCache: true);
  }

  void onProfitSalesSearchChanged(String value) {
    profitSalesSearchQuery.value = value;
    _profitSalesSearchDebounce?.cancel();
    _profitSalesSearchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => fetchProfitSales(clearCache: true),
    );
  }

  void onProfitSalesSearchSubmitted(String value) {
    _profitSalesSearchDebounce?.cancel();
    profitSalesSearchQuery.value = value;
    fetchProfitSales(clearCache: true);
  }

  void clearProfitSalesSearch() {
    profitSalesSearchController.clear();
    profitSalesSearchQuery.value = '';
    fetchProfitSales(clearCache: true);
  }

  void toggleProfitSalesSort() {
    profitSalesSortDescending.value = !profitSalesSortDescending.value;
    notifySalesListChanged();
  }

  /// Date groups for instant sales tab, newest dates first when sort is desc.
  List<MapEntry<String, List<InstantSalesModel>>>
      get orderedInstantSalesGroups {
    final map = salesService.filterInstantSalesTasks;
    final entries = map.entries.toList();

    int compareDateKeys(String a, String b) {
      final da = _parseDateGroupKey(a);
      final db = _parseDateGroupKey(b);
      if (da == null || db == null) {
        return instantSalesSortDescending.value
            ? b.compareTo(a)
            : a.compareTo(b);
      }
      return instantSalesSortDescending.value
          ? db.compareTo(da)
          : da.compareTo(db);
    }

    entries.sort((a, b) => compareDateKeys(a.key, b.key));

    for (final entry in entries) {
      entry.value.sort((a, b) {
        final aTime = a.createdAt ?? a.date;
        final bTime = b.createdAt ?? b.date;
        final cmp = bTime.compareTo(aTime);
        return instantSalesSortDescending.value ? cmp : -cmp;
      });
    }

    return entries;
  }

  DateTime? _parseDateGroupKey(String key) => parseInstantSaleDateGroupKey(key);

  void _groupInstantSalesIntoMaps(List<InstantSalesModel> sales) {
    salesService.instantSalesTasks.clear();
    for (final instantSale in sales) {
      final dateKey = instantSaleDateGroupKey(instantSale);
      salesService.instantSalesTasks
          .putIfAbsent(dateKey, () => [])
          .add(instantSale);
    }
    _syncFilteredInstantSales();
  }

  void _syncFilteredInstantSales() {
    salesService.filterInstantSalesTasks
        .assignAll(salesService.instantSalesTasks);
  }

  void _syncFilteredProfitSales() {
    final from = DateTime.tryParse(fromDateController.text);
    final to = DateTime.tryParse(toDateController.text);
    final query = profitSalesSearchQuery.value.trim().toLowerCase();

    final entries = salesService.profitSalesTasks.entries
        .map((entry) {
          final list = entry.value.where((task) {
            final start = task.createdAt;
            final end = task.updatedAt;
            if (from != null && to == null) {
              if (!(start.isAtSameMomentAs(from) || start.isAfter(from))) {
                return false;
              }
            }
            if (to != null && from == null) {
              if (!(end.isAtSameMomentAs(to) || end.isBefore(to))) {
                return false;
              }
            }
            if (from != null && to != null) {
              final okStart =
                  start.isAtSameMomentAs(from) || start.isAfter(from);
              final okEnd = end.isAtSameMomentAs(to) || end.isBefore(to);
              if (!(okStart && okEnd)) {
                return false;
              }
            }
            if (query.isNotEmpty) {
              final haystack = [
                task.id.toString(),
                task.notes,
                task.partnerDisplay,
                task.buyerPhone ?? '',
                task.paymentDisplay,
                task.paymentBoxName ?? '',
                task.paymentBoxValue ?? '',
                task.totalCost,
                task.buyerType ?? '',
              ].join(' ').toLowerCase();
              return haystack.contains(query);
            }
            return true;
          }).toList();

          list.sort((a, b) {
            final cmp = b.createdAt.compareTo(a.createdAt);
            return profitSalesSortDescending.value ? cmp : -cmp;
          });

          return MapEntry(entry.key, list);
        })
        .where((e) => e.value.isNotEmpty)
        .toList();

    entries.sort((a, b) {
      final da = _parseDateGroupKey(a.key);
      final db = _parseDateGroupKey(b.key);
      if (da == null || db == null) {
        return profitSalesSortDescending.value
            ? b.key.compareTo(a.key)
            : a.key.compareTo(b.key);
      }
      return profitSalesSortDescending.value
          ? db.compareTo(da)
          : da.compareTo(db);
    });

    final filtered = Map<String, List<ProfitSale>>.fromEntries(entries);
    salesService.filterProfitSalesTasks.assignAll(filtered);
  }

  void notifySalesListChanged() {
    _syncFilteredInstantSales();
    _syncFilteredProfitSales();
    salesListRevision.value++;
  }

  final currentTab = 0.obs;
  final isAdjustmentInstantSaleMode = false.obs;

  bool get isAdjustmentInstantSale => isAdjustmentInstantSaleMode.value;

  String get currentInstantSaleKind => isAdjustmentInstantSale
      ? kInstantSaleKindAdjustment
      : kInstantSaleKindRegular;

  void setInstantSaleAdjustmentMode(bool value) {
    isAdjustmentInstantSaleMode.value = value;
    if (value) {
      _paymentBoxId = null;
      _paymentBoxName = null;
      _paymentBoxValue = '0';
      instantSalePaidAmount.value = 0;
    }
  }

  final Rxn<DailySessionPayload> dailySessionPayload =
      Rxn<DailySessionPayload>();
  final Rxn<DailySessionPayload> salesOrdersDailySessionPayload =
      Rxn<DailySessionPayload>();
  final isDailySessionLoading = false.obs;
  final pendingDailyClosingCount = 0.obs;
  final pendingDailyClosingRequests = <DailyClosingRequestModel>[].obs;
  final pendingSalesCancellationRequests =
      <SalesCancellationRequestModel>[].obs;

  /// Bumped when sales lists change so [Obx] on [SalesScreen] rebuilds.
  final salesListRevision = 0.obs;
  final isSalesSearchVisible = false.obs;

  List<String> tabs = [
    'spotSale',
    'cashProfit',
    'salesOrders',
    'salesReturns',
  ];

  /// 0 = all, 1 = package only, 2 = mixed, 3 = regular products.
  final instantSalesPackageFilter = 0.obs;

  final targets = <Map<String, dynamic>>[].obs;

  final isLoading = false.obs;

  void changeTab(int index) {
    currentTab.value = index;
  }

  void toggleSalesSearch() => isSalesSearchVisible.toggle();

  void closeSalesSearch() {
    isSalesSearchVisible(false);
    if (currentTab.value == 0) {
      clearInstantSalesSearch();
    } else if (currentTab.value == 1) {
      clearProfitSalesSearch();
    } else if (currentTab.value == 2 &&
        Get.isRegistered<SalesOrdersController>()) {
      Get.find<SalesOrdersController>().clearSearch();
    }
  }

  bool get canCreateSales => dailySessionPayload.value?.allowsSales ?? false;

  Future<void> loadDailySession() async {
    isDailySessionLoading(true);
    try {
      final ds = Get.find<SalesDatasource>();
      final payloads = await Future.wait([
        ds.getDailySessionCurrent(),
        ds.getDailySessionCurrent(sessionType: 'sales_orders'),
      ]);
      dailySessionPayload.value = payloads[0];
      salesOrdersDailySessionPayload.value = payloads[1];
      try {
        final requests = await ds.getPendingDailyClosing();
        pendingDailyClosingRequests.assignAll(requests);
        pendingDailyClosingCount.value = requests.length;
      } catch (_) {
        pendingDailyClosingRequests.clear();
        pendingDailyClosingCount.value = [
          payloads[0].pendingClosingRequestId,
          payloads[1].pendingClosingRequestId,
        ].whereType<int>().toSet().length;
      }
      try {
        pendingSalesCancellationRequests
            .assignAll(await ds.getPendingCancellations());
      } catch (_) {
        pendingSalesCancellationRequests.clear();
      }
    } catch (_) {
      dailySessionPayload.value = null;
      salesOrdersDailySessionPayload.value = null;
      pendingDailyClosingCount.value = 0;
      pendingDailyClosingRequests.clear();
      pendingSalesCancellationRequests.clear();
    } finally {
      isDailySessionLoading(false);
    }
  }

  Future<DailySessionPayload?> loadSalesOrdersDailySession() async {
    try {
      final payload = await Get.find<SalesDatasource>()
          .getDailySessionCurrent(sessionType: 'sales_orders');
      salesOrdersDailySessionPayload.value = payload;
      return payload;
    } catch (_) {
      salesOrdersDailySessionPayload.value = null;
      return null;
    }
  }

  Future<void> reviewSalesCancellationInline(
    SalesCancellationRequestModel request, {
    required bool approve,
  }) async {
    try {
      final ds = Get.find<SalesDatasource>();
      if (approve) {
        await ds.approveSalesCancellation(request.id);
      } else {
        await ds.rejectSalesCancellation(request.id);
      }
      await loadDailySession();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message:
            approve ? 'تمت الموافقة على طلب الإلغاء' : 'تم رفض طلب الإلغاء',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    }
  }

  Future<void> rejectDailyClosingInline(int requestId) async {
    try {
      final ds = Get.find<SalesDatasource>();
      await ds.rejectDailyClosing(closingRequestId: requestId);
      await loadDailySession();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'تم رفض طلب إغلاق الصندوق',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    }
  }

  Future<void> approveDailyClosingInline(
      DailyClosingRequestModel request) async {
    final needsTransfers = request.cashCounts
            .any((row) => row.amountToTransfer > 0) ||
        request.salesOrdersCashCounts.any((row) => row.amountToTransfer > 0);
    if (needsTransfers) {
      Get.snackbar(
        'تنبيه',
        'هذا الطلب يحتاج اختيار صناديق ترحيل؛ افتح التفاصيل لاختيارها.',
        backgroundColor: Colors.orange,
      );
      return;
    }
    try {
      final ds = Get.find<SalesDatasource>();
      await ds.approveDailyClosing(
        closingRequestId: request.id,
        transfers: const [],
      );
      await loadDailySession();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'تمت الموافقة على إغلاق الصندوق',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    }
  }

  bool get hasInstantSalesData => salesService.instantSalesTasks.isNotEmpty;

  bool get hasProfitSalesData => salesService.filterProfitSalesTasks.isNotEmpty;

  int get visibleInstantSalesCount => orderedInstantSalesGroupsFiltered
      .fold<int>(0, (total, group) => total + group.value.length);

  int get visibleProfitSalesCount => salesService.filterProfitSalesTasks.values
      .fold<int>(0, (total, sales) => total + sales.length);

  /// The whole selected day, regardless of the composition filter. Search
  /// results can span several days, so their total includes all returned days.
  double get instantSalesDayTotal {
    final searching = instantSalesSearchQuery.value.trim().isNotEmpty;
    final selected = _dateOnly(selectedInstantSalesDate.value);
    return salesService.instantSalesTasks.values
        .expand((sales) => sales)
        .where((sale) =>
            !sale.isCancelled &&
            (searching || _dateOnly(sale.date) == selected))
        .fold<double>(
            0, (total, sale) => total + SalesAmountFormat.parse(sale.totalCost));
  }

  double get profitSalesDayTotal {
    final searching = profitSalesSearchQuery.value.trim().isNotEmpty;
    final selected = _dateOnly(selectedProfitSalesDate.value);
    return salesService.filterProfitSalesTasks.values
        .expand((sales) => sales)
        .where((sale) =>
            !sale.isCancelled &&
            (searching || _dateOnly(sale.createdAt) == selected))
        .fold<double>(
            0, (total, sale) => total + SalesAmountFormat.parse(sale.totalCost));
  }

  int instantSalesCompositionCount(int mode) {
    if (mode == 0) return visibleInstantSalesCount;
    return orderedInstantSalesGroups
        .expand((group) => group.value)
        .where((sale) {
      if (mode == 1) return sale.compositionKind == 'package';
      if (mode == 2) return sale.compositionKind == 'mixed';
      return sale.compositionKind == 'product';
    }).length;
  }

  void applyDailyBoxToPayment(
    PaymentController payment, {
    String currency = 'شيكل',
    bool salesOrders = false,
  }) {
    final payload = salesOrders
        ? salesOrdersDailySessionPayload.value
        : dailySessionPayload.value;
    final rows =
        salesOrders ? payload?.salesOrdersCurrencies : payload?.currencies;
    final row = rows?.firstWhereOrNull((item) => item.currency == currency);
    if (row == null) {
      payment.clearDailySalesBox();
      payment.boxIdController.clear();
      payment.selectedBox.value = null;
      return;
    }
    payment.applyDailySalesBox(
      boxId: row.dailyBoxId,
      boxName: row.dailyBoxName,
      currency: row.currency,
    );
  }

  List<ShownBoxesModel> get dailyBoxesForProfitPicker {
    final payload = dailySessionPayload.value;
    if (payload == null) return [];
    return payload.currencies
        .map(
          (row) => ShownBoxesModel(
            boxId: row.dailyBoxId,
            boxName: row.dailyBoxName,
            totalBalance: row.boxBalance,
            isShown: false,
            currency: row.currency,
            type: 'daily_sales',
          ),
        )
        .toList();
  }

  bool showSalesBlockedMessage({bool salesOrders = false}) {
    final payload = salesOrders
        ? salesOrdersDailySessionPayload.value
        : dailySessionPayload.value;
    if (payload == null) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: salesOrders
            ? 'salesOrdersDailyNoSessionOpen'.tr
            : 'salesDailyNoSessionOpen'.tr,
      );
      return true;
    }
    if (payload.allowsSales) return false;

    final message = payload.isBlockingPreviousDay
        ? 'salesDailyPreviousDayOpen'.tr
        : payload.blockedByOtherSession
            ? 'salesDailyDrawerOpenByOther'.trParams({
                'employee': payload.blockedByEmployeeName ?? '',
              })
            : payload.needsManualOpen
                ? (salesOrders
                    ? 'salesOrdersDailyNoSessionOpen'.tr
                    : 'salesDailyNoSessionOpen'.tr)
                : payload.isClosingRequested
                    ? 'salesDailyClosingPending'.tr
                    : payload.isReopenPending
                        ? 'salesDailyReopenPending'.tr
                        : 'salesDailyDayClosed'.tr;
    AppFailureNotice.show(
      title: 'error'.tr,
      message: message,
    );
    return true;
  }

  Future<bool> confirmPreviousDaySaleIfNeeded() async {
    await loadDailySession();
    final payload = dailySessionPayload.value;

    if (payload == null || !payload.allowsSales) {
      showSalesBlockedMessage();
      return false;
    }

    if (!payload.shouldWarnPreviousDaySale) {
      return true;
    }

    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('salesDailyPreviousDaySaleWarningTitle'.tr),
        content: Text(
          'salesDailyPreviousDaySaleWarningBody'.trParams({
            'date': payload.previousDayBusinessDate ?? '',
            'employee': payload.previousDayOwnerName ?? '',
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Get.back(result: true),
            child: Text('continue'.tr),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<bool> prepareCreateNavigation(Map<String, String> item) async {
    if (item['salesReturn'] == 'true') {
      return true;
    }
    final salesOrders = item['freshSalesOrder'] == 'true';
    if (salesOrders) {
      return true;
    }
    final payload = await prepareSaleDrawer(this);
    if (payload == null) return false;

    if (!payload.allowsSales) {
      showSalesBlockedMessage();
      return false;
    }

    return _confirmUsingOtherOpenDrawer(payload);
  }

  Future<bool> ensureSalesOrderCanBeConfirmed() async {
    final payload = await prepareSaleDrawer(this, salesOrders: true);
    if (payload == null) return false;

    if (!payload.allowsSales) {
      showSalesBlockedMessage(salesOrders: true);
      return false;
    }

    return _confirmUsingOtherOpenDrawer(payload);
  }

  Future<bool> _confirmUsingOtherOpenDrawer(
    DailySessionPayload payload,
  ) async {
    if (!payload.blockedByOtherSession) return true;

    final owner = payload.blockedByEmployeeName ?? 'موظف آخر';
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('تنبيه الصندوق اليومي'),
        content: Text(
          'سيتم تسجيل هذه العملية في صندوق $owner المفتوح حاليًا. هل تريد المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('continue'.tr),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<bool> ensureInstantSaleCanBeFinalized() async {
    if (activeEditInstantSaleId.value != null) {
      return true;
    }

    await loadDailySession();
    var payload = dailySessionPayload.value;
    if (payload?.canFinalizeClosing == true && !payload!.allowsSales) {
      payload = await prepareSaleDrawer(this);
      if (payload == null) return false;
    }

    if (payload != null && payload.allowsSales) {
      final payment = _instantSalePayment;
      final dailyBox = payload.rowForCurrency('شيكل');
      if (dailyBox == null || dailyBox.dailyBoxId <= 0) {
        payment?.clearDailySalesBox();
        payment?.boxIdController.clear();
        payment?.selectedBox.value = null;
        AppFailureNotice.show(
          title: 'error'.tr,
          message: 'salesDailyNoSessionOpen'.tr,
        );
        return false;
      }
      if (payment != null) {
        payment.applyDailySalesBox(
          boxId: dailyBox.dailyBoxId,
          boxName: dailyBox.dailyBoxName,
          currency: dailyBox.currency,
        );
      }
      if (!payload.shouldWarnPreviousDaySale) {
        return true;
      }
      final confirmed = await Get.dialog<bool>(
        AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text('salesDailyPreviousDaySaleWarningTitle'.tr),
          content: Text(
            'salesDailyPreviousDaySaleWarningBody'.trParams({
              'date': payload.previousDayBusinessDate ?? '',
              'employee': payload.previousDayOwnerName ?? '',
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr),
            ),
            TextButton(
              onPressed: () => Get.back(result: true),
              child: Text('continue'.tr),
            ),
          ],
        ),
      );
      return confirmed == true;
    }

    final suspended =
        await _saveCurrentInstantSaleAsHiddenSuspended(currentStep: 'checkout');
    if (!suspended) {
      return false;
    }
    await _showSuspendedBecauseNoDrawerDialog();
    return false;
  }

  Future<bool> _saveCurrentInstantSaleAsHiddenSuspended({
    required String currentStep,
  }) async {
    try {
      await saveLocalInstantSaleDraft();
      return hasLocalInstantSaleDraft;
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
      return false;
    }
  }

  Future<void> _showSuspendedBecauseNoDrawerDialog() async {
    final dialogContext = Get.overlayContext ?? Get.context;
    if (dialogContext == null) return;

    final openDrawer = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('salesDailyInvoiceSuspendedNoDrawerTitle'.tr),
        content: Text('salesDailyInvoiceSuspendedNoDrawerBody'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('salesDailyOpenDrawer'.tr),
          ),
        ],
      ),
    );

    if (openDrawer != true) return;

    try {
      await requestDailyOpen();
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    }
  }

  Future<void> requestDailyOpen({
    String sessionType = 'instant_sales',
    List<Map<String, dynamic>> openingCounts = const [],
    List<Map<String, dynamic>> salesOrdersOpeningCounts = const [],
    bool confirmOpeningVariance = false,
  }) async {
    final ds = Get.find<SalesDatasource>();
    debugPrint(
      '[SalesDailyOpenDebug][Controller] start openingCounts=$openingCounts confirmOpeningVariance=$confirmOpeningVariance currentPayload=${dailySessionPayload.value?.session?.id}/${dailySessionPayload.value?.session?.status}',
    );
    try {
      final message = await ds.openDailySession(
        sessionType: sessionType,
        openingCounts: openingCounts,
        salesOrdersOpeningCounts: salesOrdersOpeningCounts,
        confirmOpeningVariance: confirmOpeningVariance,
      );
      debugPrint('[SalesDailyOpenDebug][Controller] apiMessage=$message');
      await loadDailySession();
      debugPrint(
        '[SalesDailyOpenDebug][Controller] afterLoad session=${dailySessionPayload.value?.session?.id}/${dailySessionPayload.value?.session?.status} canCreate=$canCreateSales',
      );
      AppSuccessNotice.show(title: 'success'.tr, message: message);
    } catch (e) {
      debugPrint('[SalesDailyOpenDebug][Controller] error=$e');
      rethrow;
    }
  }

  Future<void> requestDailyReopen({required String reason}) async {
    final ds = Get.find<SalesDatasource>();
    final message = await ds.requestDailyReopen(reason: reason);
    await loadDailySession();
    AppSuccessNotice.show(title: 'success'.tr, message: message);
  }

  Future<String> submitDailyClosing({
    required List<Map<String, dynamic>> cashCounts,
    List<Map<String, dynamic>> salesOrdersCashCounts = const [],
    String? lateCloseReason,
    int? sessionId,
    List<Map<String, dynamic>>? transfers,
    String? reviewNotes,
  }) async {
    final ds = Get.find<SalesDatasource>();
    final message = await ds.requestDailyClosing(
      cashCounts: cashCounts,
      salesOrdersCashCounts: salesOrdersCashCounts,
      lateCloseReason: lateCloseReason,
      sessionId: sessionId,
      transfers: transfers,
      reviewNotes: reviewNotes,
    );
    await loadDailySession();
    return message;
  }

  Future<String> directCloseDailySession({
    required List<Map<String, dynamic>> cashCounts,
    List<Map<String, dynamic>> salesOrdersCashCounts = const [],
    required int sessionId,
    required List<Map<String, dynamic>> transfers,
    String? reviewNotes,
  }) async {
    final ds = Get.find<SalesDatasource>();
    final message = await ds.directCloseDailySession(
      cashCounts: cashCounts,
      salesOrdersCashCounts: salesOrdersCashCounts,
      sessionId: sessionId,
      transfers: transfers,
      reviewNotes: reviewNotes,
    );
    await loadDailySession();
    return message;
  }

  Future<void> requestSaleCancellation({
    required String saleType,
    required String saleId,
    required String reason,
  }) async {
    final ds = Get.find<SalesDatasource>();
    await ds.requestSalesCancellation(
      saleType: saleType,
      saleId: saleId,
      reason: reason,
    );
    Helpers.showCustomDialogSuccess(
      context: Get.context!,
      title: 'success'.tr,
      message: 'salesDailyCancelRequested'.tr,
    );
  }

  void setInstantSalesPackageFilter(int mode) {
    if (instantSalesPackageFilter.value == mode) return;
    instantSalesPackageFilter.value = mode;
    notifySalesListChanged();
  }

  /// Instant sales grouped by date, optionally filtered by package presence.
  List<MapEntry<String, List<InstantSalesModel>>>
      get orderedInstantSalesGroupsFiltered {
    final mode = instantSalesPackageFilter.value;
    return orderedInstantSalesGroups
        .map(
          (entry) => MapEntry(
            entry.key,
            entry.value.where((sale) {
              if (mode == 0) return true;
              final kind = sale.compositionKind;
              if (mode == 1) return kind == 'package';
              if (mode == 2) return kind == 'mixed';
              return kind == 'product';
            }).toList(),
          ),
        )
        .where((entry) => entry.value.isNotEmpty)
        .toList();
  }

  final items = <ItemModel>[ItemModel()].obs;
  final RxList<InstantSaleCartLine> cartLines = <InstantSaleCartLine>[].obs;
  final RxInt cartRevision = 0.obs;
  final RxString instantSaleProductSearch = ''.obs;
  final RxBool productsLoading = false.obs;
  final RxBool instantSalePickerSearchLoading = false.obs;
  Timer? _instantSalePickerSearchDebounce;
  int _productsFetchSerial = 0;
  final RxInt productsListVersion = 0.obs;

  /// عرض المحجوز على بطاقات المنتج (طلبية أو بيع فوري).
  final RxBool pickerReservedStockEnabled = false.obs;

  /// مودال التحذير عند الإضافة (تدفق الطلبية فقط).
  final RxBool salesOrderStockMode = false.obs;

  /// تدفق إضافة قطع من شاشة الصيانة.
  final RxBool maintenancePickerFlow = false.obs;

  void setMaintenancePickerFlow(bool enabled) {
    maintenancePickerFlow.value = enabled;
  }

  bool confirmMaintenancePickerAndPop() {
    if (!canContinueFromPicker) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'instantSaleCartEmpty'.tr,
      );
      return false;
    }
    Get.back(result: true);
    return true;
  }

  void enablePickerReservedStock({bool salesOrderFlow = false}) {
    pickerReservedStockEnabled.value = true;
    if (salesOrderFlow) {
      salesOrderStockMode.value = true;
    }
  }

  void disablePickerReservedStock() {
    pickerReservedStockEnabled.value = false;
    salesOrderStockMode.value = false;
    maintenancePickerFlow.value = false;
  }

  void disablePickerReservedStockAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!Get.isRegistered<SalesController>()) return;
      disablePickerReservedStock();
    });
  }

  bool get shouldWarnReservedStock =>
      pickerReservedStockEnabled.value || salesOrderStockMode.value;

  final RxList<StoreSectionModel> pickerStoreSections =
      <StoreSectionModel>[].obs;
  final RxnString pickerLocationSectionId = RxnString();

  StockDatasource get _stockDatasource {
    AppDependencyRegistry.ensureStock();
    return Get.find<StockDatasource>();
  }

  Future<void> ensurePickerStoreSectionsLoaded({bool force = false}) async {
    if (!force && pickerStoreSections.isNotEmpty) return;
    try {
      final list = await _stockDatasource.getStoreSections();
      pickerStoreSections.assignAll(list);
    } catch (_) {}
  }

  bool productMatchesPickerLocation(ProductModel product) {
    final sectionId = pickerLocationSectionId.value;
    if (sectionId == null || sectionId.isEmpty) return true;
    final filters = sectionId
        .split(',')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (filters.isEmpty) return true;

    final productSection = product.storeSectionId?.trim();
    if ((productSection == null || productSection.isEmpty) &&
        filters.any(isUnassignedStoreSectionFilter)) {
      return true;
    }
    return productSection != null && filters.contains(productSection);
  }

  Future<void> applyPickerLocationFilter({
    String? sectionId,
  }) async {
    pickerLocationSectionId.value = sectionId;
    await getAllProducts(showLoading: false);
    update();
  }

  Future<void> clearPickerLocationFilter() async {
    pickerLocationSectionId.value = null;
    await getAllProducts(showLoading: false);
    update();
  }

  void clearPickerLocationFilterOnReset() {
    pickerLocationSectionId.value = null;
  }

  Timer? _autoSuspendDebounce;
  Timer? _localDraftDebounce;
  Future<void>? _autoSuspendRequest;
  bool _isAutoSuspendingInstantSale = false;
  bool _activeSuspendedSaleIsAuto = false;
  bool _isRestoringLocalInstantSaleDraft = false;

  void bumpCartRevision() {
    cartRevision.value++;
    _scheduleAutoSuspendLargeInstantSale();
    _scheduleLocalInstantSaleDraftSave();
  }

  void _scheduleAutoSuspendLargeInstantSale() {
    _autoSuspendDebounce?.cancel();

    if (maintenancePickerFlow.value) return;
    if (_instantSaleSubmitInFlight) return;
    if (activeEditInstantSaleId.value != null) return;
    if (!canContinueFromPicker) return;
    if (activeSuspendedSaleId.value != null && !_activeSuspendedSaleIsAuto) {
      return;
    }

    _autoSuspendDebounce = Timer(const Duration(milliseconds: 900), () {
      final request = _autoSuspendInstantSale();
      _autoSuspendRequest = request;
      request.whenComplete(() {
        if (identical(_autoSuspendRequest, request)) {
          _autoSuspendRequest = null;
        }
      });
    });
  }

  Future<void> _settleAutoSuspendBeforeSubmit() async {
    _autoSuspendDebounce?.cancel();
    final pending = _autoSuspendRequest;
    if (pending != null) {
      await pending;
    }
  }

  Future<void> _autoSuspendInstantSale() async {
    if (_isAutoSuspendingInstantSale) return;
    if (activeEditInstantSaleId.value != null) return;
    if (!canContinueFromPicker) return;
    if (activeSuspendedSaleId.value != null && !_activeSuspendedSaleIsAuto) {
      return;
    }

    _isAutoSuspendingInstantSale = true;
    try {
      await saveLocalInstantSaleDraft();
    } catch (e) {
      assert(() {
        debugPrint('[SalesController.autoSuspendInstantSale] $e');
        return true;
      }());
    } finally {
      _isAutoSuspendingInstantSale = false;
    }
  }

  bool get _shouldKeepLocalInstantSaleDraft =>
      activeEditInstantSaleId.value == null && canContinueFromPicker;

  void _scheduleLocalInstantSaleDraftSave() {
    _localDraftDebounce?.cancel();
    if (maintenancePickerFlow.value) return;
    if (_isRestoringLocalInstantSaleDraft) return;

    if (!_shouldKeepLocalInstantSaleDraft) {
      return;
    }

    _localDraftDebounce = Timer(
      const Duration(milliseconds: 500),
      saveLocalInstantSaleDraft,
    );
  }

  Future<void> saveLocalInstantSaleDraft() async {
    if (_isRestoringLocalInstantSaleDraft) return;
    if (!_shouldKeepLocalInstantSaleDraft) return;

    final payload = buildInstantSaleSuspendPayload();
    if (payload['product_id'] == null && payload['offer_package_id'] == null) {
      return;
    }

    await GetStorage().write(
      kInstantSaleLocalDraftKey,
      jsonEncode({
        'saved_at': DateTime.now().toIso8601String(),
        'payload': payload,
      }),
    );
  }

  Future<void> clearLocalInstantSaleDraft() async {
    await GetStorage().remove(kInstantSaleLocalDraftKey);
  }

  Map<String, dynamic>? _readLocalInstantSaleDraftPayload() {
    final raw = GetStorage().read(kInstantSaleLocalDraftKey);
    if (raw == null) return null;

    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map) return null;
      final payload = decoded['payload'];
      if (payload is Map) {
        return Map<String, dynamic>.from(payload);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  bool get hasLocalInstantSaleDraft =>
      _readLocalInstantSaleDraftPayload() != null;

  bool get hasUnsavedInstantSaleWork =>
      activeEditInstantSaleId.value == null &&
      activeSuspendedSaleId.value == null &&
      canContinueFromPicker;

  Future<bool> promptRestoreLocalInstantSaleDraft(BuildContext context) async {
    if (activeSuspendedSaleId.value != null ||
        activeEditInstantSaleId.value != null ||
        canContinueFromPicker) {
      return false;
    }

    final payload = _readLocalInstantSaleDraftPayload();
    if (payload == null) return false;

    final restore = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('instantSaleDraftRestoreTitle'.tr),
        content: Text('instantSaleDraftRestoreBody'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('discard'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('restore'.tr),
          ),
        ],
      ),
    );

    if (restore != true) {
      await clearLocalInstantSaleDraft();
      return false;
    }

    _isRestoringLocalInstantSaleDraft = true;
    try {
      resetInstantSaleForm(renewFormKey: true);
      await loadOfferPackagesForSale();
      await hydrateFromSuspendedPayload(payload);
      await clearLocalInstantSaleDraft();
      return true;
    } finally {
      _isRestoringLocalInstantSaleDraft = false;
    }
  }

  Future<bool> confirmLeaveInstantSaleFlow(BuildContext context) async {
    if (!hasUnsavedInstantSaleWork) return true;

    if (!context.mounted) return false;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade300),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                color: Color(0xFFEA580C),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'instantSaleLeaveWarningTitle'.tr,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111827),
                ),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'instantSaleLeaveWarningBody'.tr,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: Color(0xFF4B5563),
                ),
              ),
              const SizedBox(height: 16),
              _InstantSaleLeaveOption(
                icon: Icons.pause_circle_outline_rounded,
                label: 'suspendInvoice'.tr,
                color: AppColors.primaryColor,
                onTap: () => Navigator.pop(ctx, 'suspend'),
              ),
              const SizedBox(height: 8),
              _InstantSaleLeaveOption(
                icon: Icons.save_outlined,
                label: 'instantSaleLeaveKeepLocal'.tr,
                color: const Color(0xFF2563EB),
                onTap: () => Navigator.pop(ctx, 'local'),
              ),
              const SizedBox(height: 8),
              _InstantSaleLeaveOption(
                icon: Icons.delete_outline_rounded,
                label: 'instantSaleLeaveDiscard'.tr,
                color: const Color(0xFFDC2626),
                onTap: () => Navigator.pop(ctx, 'discard'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'stay'),
                child: Text('instantSaleLeaveStay'.tr),
              ),
            ],
          ),
        ),
      ),
    );

    if (action == 'suspend') {
      if (!context.mounted) return false;
      final saved = await suspendInstantSale(
        context,
        currentStep: Get.currentRoute == AppRoutes.NEWINSTANTSALESCREEN
            ? 'checkout'
            : 'product_picker',
      );
      if (saved) {
        await clearLocalInstantSaleDraft();
      }
      return false;
    }

    if (action == 'local') {
      await saveLocalInstantSaleDraft();
      return true;
    }

    if (action == 'discard') {
      resetInstantSaleForm(renewFormKey: true);
      await clearLocalInstantSaleDraft();
      return true;
    }

    return false;
  }

  void _bumpProductsList() => productsListVersion.value++;

  ProductModel? productById(String id) {
    final i = products.indexWhere((p) => p.id == id);
    return i >= 0 ? products[i] : null;
  }

  void patchProductPrices(
    String productId, {
    required double unitPrice,
    double? wholesalePrice,
  }) {
    final i = products.indexWhere((p) => p.id == productId);
    if (i >= 0) {
      products[i] = products[i].copyWith(
        unitPrice: unitPrice,
        wholesalePrice: wholesalePrice ?? products[i].wholesalePrice,
      );
      _bumpProductsList();
    }
  }

  final RxBool savingProductPrice = false.obs;

  /// يتأكد أن سعر المفرق معرّف قبل إضافة المنتج للسلة.
  Future<ProductModel?> ensureProductPricesForPicker(
      ProductModel product) async {
    if (product.hasCustomPrice &&
        product.customPrice != null &&
        product.customPrice! > 0) {
      return product;
    }
    if (product.unitPrice > 0) return product;

    final dialogResult = await showInstantSalePriceDialog(product);
    if (dialogResult == null) return null;

    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 120));

    if (!Get.isRegistered<SalesController>()) return null;

    savingProductPrice(true);
    final result = await updateProductRetailPriceUsecase.call(
      productId: product.id,
      normailPrice: dialogResult.retailPrice,
      wholesalePrice:
          dialogResult.wholesalePrice > 0 ? dialogResult.wholesalePrice : null,
    );
    savingProductPrice(false);

    return result.fold<ProductModel?>(
      (f) {
        AppFailureNotice.show(
          title: 'error'.tr,
          message: f.errMessage,
        );
        return null;
      },
      (prices) {
        patchProductPrices(
          product.id,
          unitPrice: prices.retail,
          wholesalePrice: prices.wholesale > 0 ? prices.wholesale : null,
        );
        AppSuccessNotice.show(
          title: 'success'.tr,
          message: 'instantSaleProductPricesSaved'.tr,
        );
        return productById(product.id) ??
            product.copyWith(
              unitPrice: prices.retail,
              wholesalePrice: prices.wholesale > 0
                  ? prices.wholesale
                  : product.wholesalePrice,
            );
      },
    );
  }

  int get cartDistinctCount => cartLines.length;

  int get cartTotalPieces {
    var n = 0;
    for (final line in cartLines) {
      n += int.tryParse(line.quantityText) ?? 0;
    }
    return n;
  }

  int cartQtyForProduct(String productId) {
    var sum = 0;
    for (final line in cartLines) {
      if (line.productId == productId && !line.isDisposed) {
        sum += int.tryParse(line.quantityText) ?? 0;
      }
    }
    return sum;
  }

  int _paidCartIndexForProduct(String productId) => cartLines.indexWhere(
        (line) => !line.isBonus && line.productId == productId,
      );

  int _bonusQuantityForVariant(String productId, String? sizeColorId) {
    return cartLines
        .where((line) =>
            line.isBonus &&
            line.productId == productId &&
            line.sizeColorId == sizeColorId)
        .fold<int>(0, (total, line) => total + line.quantityValue);
  }

  int projectedStockForCartLine(InstantSaleCartLine line) {
    final quantity = cartLines
        .where((other) => other.cartLineKey == line.cartLineKey)
        .fold<int>(0, (total, other) => total + other.quantityValue);
    return line.stock - quantity;
  }

  int? _cartIndexForVariantLine(String cartLineKey) {
    final i = cartLines.indexWhere(
      (l) => !l.isBonus && l.cartLineKey == cartLineKey,
    );
    return i >= 0 ? i : null;
  }

  void onInstantSaleProductSearchChanged(String value) {
    instantSaleProductSearch.value = value;
    _instantSalePickerSearchDebounce?.cancel();

    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      instantSalePickerSearchLoading(false);
      getAllProducts(showLoading: false);
      return;
    }

    instantSalePickerSearchLoading(true);
    _instantSalePickerSearchDebounce = Timer(
      const Duration(milliseconds: 180),
      () async {
        await getAllProducts(showLoading: false);
        instantSalePickerSearchLoading(false);
      },
    );
  }

  String _normalizePickerSearchText(String raw) {
    var s = raw.trim().toLowerCase();
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    s = s.replaceAll(RegExp(r'[أإآ]'), 'ا');
    s = s.replaceAll('ى', 'ي');
    return s;
  }

  bool _pickerSearchMatches(String query, String haystack) {
    if (query.isEmpty) return true;
    final h = _normalizePickerSearchText(haystack);
    final q = _normalizePickerSearchText(query);
    if (h.isEmpty) return false;
    if (h.contains(q)) return true;

    var hi = 0;
    for (var i = 0; i < q.length; i++) {
      final c = q[i];
      var found = false;
      while (hi < h.length) {
        if (h[hi] == c) {
          found = true;
          hi++;
          break;
        }
        hi++;
      }
      if (!found) return false;
    }
    return true;
  }

  List<String> _pickerSearchAliasesForToken(String token) {
    switch (_normalizePickerSearchText(token)) {
      case 'لوحه':
      case 'لوحة':
        return const [
          'لوحة',
          'لوحه',
          'كومبيوتر',
          'كمبيوتر',
          'كنترولر',
          'controller',
        ];
      case 'w':
      case 'وات':
      case 'واط':
        return const ['w', 'وات', 'واط'];
      case 'فحمات':
      case 'فحمه':
      case 'فحمة':
        return const ['فحمات', 'فحمة', 'فحمه', 'فرامل', 'بريك', 'brake'];
      case 'مربع':
        return const ['مربع', 'مربعة', 'square'];
      case 'ضوء':
        return const ['ضوء', 'ضو', 'ليت', 'لمبة', 'لمبه', 'كشاف', 'light'];
      case 'مدور':
        return const ['مدور', 'دائري', 'دائرة', 'round'];
      case 'مجوز':
        return const ['مجوز', 'زوج', 'جوز', 'مزدوج', 'double'];
      case 'اكس':
      case 'أكس':
        return const ['اكس', 'أكس', 'محور', 'اكسل', 'axle', 'motor'];
      case 'قاعدة':
        return const ['قاعدة', 'حامل', 'بيت', 'base', 'holder'];
      case 'بطارية':
        return const ['بطارية', 'بطاريه', 'battery'];
      case 'بلحة':
      case 'بلحه':
        return const ['بلحة', 'بلحه', 'فيشة', 'فيشه', 'مدخل', 'سوكت', 'socket'];
      case 'شاحن':
        return const ['شاحن', 'شحن', 'charger'];
      case 'انثى':
      case 'انتى':
        return const ['انثى', 'انتى', 'female', 'f'];
      case 'حساسات':
      case 'حساس':
        return const ['حساسات', 'حساس', 'sensor'];
      case 'ماطور':
      case 'ماتور':
      case 'موتور':
        return const ['ماطور', 'ماتور', 'موتور', 'motor'];
      case 'ضروس':
      case 'ضرس':
        return const ['ضروس', 'ضرس', 'ترس', 'تروس', 'مسنن', 'gear'];
      case 'مستقيم':
        return const ['مستقيم', 'سنتر', 'straight'];
      case 'دعسات':
      case 'دعسه':
      case 'دعسة':
        return const ['دعسات', 'دعسة', 'دعسه', 'دواسات', 'دواسة', 'pedal'];
      default:
        return [token];
    }
  }

  List<String> _pickerSearchTokens(String query) {
    final normalized = _normalizePickerSearchText(
      _normalizePastedDigits(query),
    );
    const softWords = {
      'عادي',
      'كبير',
      'كبيرة',
      'صغير',
      'صغيرة',
      'جديد',
      'جديدة',
      'قديم',
      'قديمة',
    };
    return normalized
        .split(RegExp(r'[\s,،/\\\-]+'))
        .map((token) => token.trim())
        .where((token) => !softWords.contains(token))
        .where((token) => token.length > 1 || RegExp(r'\d').hasMatch(token))
        .toList();
  }

  bool _pickerTokenMatchesAnyAlias(String token, List<String> fields) {
    final aliases = _pickerSearchAliasesForToken(token);
    for (final alias in aliases) {
      for (final field in fields) {
        if (_pickerSearchMatches(alias, field)) {
          return true;
        }
      }
    }
    return false;
  }

  bool productMatchesPickerSearch(ProductModel product, String query) {
    if (query.isEmpty) return true;

    final fields = <String>[
      product.nameAr,
      product.displayProductCode,
      product.id,
      product.storeSectionName ?? '',
    ];
    for (final size in product.sizes) {
      fields.add(size.size);
      for (final color in size.colorSizes) {
        fields.add(color.colorAr);
        if (color.colorEn != null) fields.add(color.colorEn!);
        if (color.colorAbbr != null) fields.add(color.colorAbbr!);
      }
    }

    if (fields.any((field) => _pickerSearchMatches(query, field))) {
      return true;
    }

    final tokens = _pickerSearchTokens(query);
    if (tokens.isEmpty) return false;
    final numericTokens =
        tokens.where((token) => RegExp(r'\d').hasMatch(token)).toList();
    for (final token in numericTokens) {
      if (!_pickerTokenMatchesAnyAlias(token, fields)) {
        return false;
      }
    }

    final matched = tokens
        .where((token) => _pickerTokenMatchesAnyAlias(token, fields))
        .length;
    final requiredMatches =
        (tokens.length * 0.6).ceil().clamp(1, tokens.length);
    return matched >= requiredMatches;
  }

  bool packageMatchesPickerSearch(OfferPackageModel package, String query) {
    if (query.isEmpty) return true;
    return _pickerSearchMatches(query, package.name);
  }

  List<ProductModel> get filteredProductsForPicker {
    final q = instantSaleProductSearch.value.trim();
    final sectionId = pickerLocationSectionId.value;

    var list = products;
    if (sectionId != null && sectionId.isNotEmpty) {
      list = list.where(productMatchesPickerLocation).toList();
    }

    if (q.isEmpty) return list;
    return list.where((p) => productMatchesPickerSearch(p, q)).toList();
  }

  List<OfferPackageModel> get filteredPackagesForPicker {
    final q = instantSaleProductSearch.value.trim();
    final sellable = offerPackagesForSale.where(
      (p) => p.isActive && p.maxSellableQuantity > 0,
    );
    if (q.isEmpty) return sellable.toList();
    return sellable.where((p) => packageMatchesPickerSearch(p, q)).toList();
  }

  int get pickerGridItemCount {
    final hasLocationFilter = pickerLocationSectionId.value != null &&
        pickerLocationSectionId.value!.isNotEmpty;
    final packages = hasLocationFilter ? 0 : filteredPackagesForPicker.length;
    return packages + filteredProductsForPicker.length;
  }

  bool get canContinueFromPicker =>
      (isPackageSale.value && selectedPackageId.value != null) ||
      cartDistinctCount > 0;

  bool get hasSelectedPackage =>
      isPackageSale.value && selectedPackageId.value != null;

  int get pickerSelectionCount {
    var n = cartDistinctCount;
    if (hasSelectedPackage) n += 1;
    return n;
  }

  List<Map<String, dynamic>> buildCartOtherProductsPayload() {
    final payload = cartLines.map((line) {
      final map = <String, dynamic>{
        'product_id': line.productId,
        'product_name': line.productName,
        'product_image': line.imageUrl,
        'image_url': line.imageUrl,
        'cost': line.priceText,
        'is_bonus': line.isBonus,
        'quantity': line.quantityText,
        'type': line.isProjectSale.value ? 'project' : 'normal',
      };
      final projectId = line.projectId.value;
      if (projectId != null && projectId.isNotEmpty) {
        map['project_id'] = projectId;
      }
      if (line.sizeColorId != null && line.sizeColorId!.isNotEmpty) {
        map['size_color_id'] = line.sizeColorId;
      }
      if (line.sizeId != null && line.sizeId!.isNotEmpty) {
        map['size_id'] = line.sizeId;
      }
      if (line.sizeLabel != null && line.sizeLabel!.isNotEmpty) {
        map['size_label'] = line.sizeLabel;
      }
      if (line.colorLabel != null && line.colorLabel!.isNotEmpty) {
        map['color_label'] = line.colorLabel;
      }
      return map;
    }).toList();
    _suspendedInstantSaleDebug('buildCartOtherProductsPayload', {
      'cartLines': cartLines.map(_cartLineSuspendedDebugSnapshot).toList(),
      'payload': payload.map(_payloadLineSuspendedDebugSnapshot).toList(),
    });
    return payload;
  }

  void _clearPackageSelection() {
    isPackageSale.value = false;
    selectedPackageId.value = null;
    items.first.quantityController.text = '1';
    items.first.priceController.clear();
    calculateGrandTotal();
  }

  void selectPackageForPicker(OfferPackageModel package) {
    isPackageSale.value = true;
    onOfferPackageSelected(package);
    bumpCartRevision();
  }

  void togglePackageForPicker(OfferPackageModel package) {
    if (isPackageSale.value && selectedPackageId.value == package.id) {
      _clearPackageSelection();
      bumpCartRevision();
      return;
    }
    selectPackageForPicker(package);
  }

  void adjustPackagePickerQuantity(int delta) {
    if (!isPackageSale.value || selectedPackageId.value == null) return;
    final pkg = selectedOfferPackage;
    if (pkg == null) return;

    final current =
        int.tryParse(items.first.quantityController.text.trim()) ?? 1;
    final next = current + delta;
    if (next < 1) {
      _clearPackageSelection();
      bumpCartRevision();
      return;
    }
    if (next > pkg.maxSellableQuantity) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'packageQtyExceedsAvailable'.trParams({
          'qty': '$next',
          'max': '${pkg.maxSellableQuantity}',
        }),
      );
      return;
    }
    items.first.quantityController.text = next.toString();
    calculateGrandTotal();
    bumpCartRevision();
  }

  /// ضغطة على البطاقة: منتج بسيط يُضاف/يُزال؛ منتج بألوان يفتح اختيار التركيبة.
  Future<void> toggleProductInCart(
    ProductModel product, {
    BuildContext? context,
  }) async {
    if (product.hasVariants && product.sizes.isNotEmpty) {
      await _pickVariantAndAddToCart(product, context: context);
      return;
    }

    final idx = _paidCartIndexForProduct(product.id);
    if (idx >= 0) {
      removeCartLine(idx);
      bumpCartRevision();
      return;
    }
    await _addProductToCartOnce(product);
  }

  Future<bool> _confirmSalesOrderReservedStock({
    required ProductModel product,
    int? sizeColorId,
    int requestedQty = 1,
  }) async {
    if (!shouldWarnReservedStock) return true;
    if (!Get.isRegistered<SalesOrdersController>()) return true;
    return Get.find<SalesOrdersController>().confirmReservedStockBeforeAdd(
      productId: product.id,
      productName: product.nameAr,
      sizeColorId: sizeColorId,
      requestedQty: requestedQty +
          _bonusQuantityForVariant(product.id, sizeColorId?.toString()),
    );
  }

  Future<bool> confirmInstantSaleNegativeStockIfNeeded({
    BuildContext? context,
    required String productName,
    required int stock,
    required int requestedQty,
  }) async {
    if (isAdjustmentInstantSale || requestedQty <= stock) return true;

    final dialogContext = context ?? Get.overlayContext ?? Get.context;
    if (dialogContext == null) return true;

    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('instantSaleNegativeStockWarningTitle'.tr),
        content: Text(
          'instantSaleNegativeStockWarningBody'.trParams({
            'product': productName,
            'stock': '$stock',
            'quantity': '$requestedQty',
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('continue'.tr),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<void> incrementProductInCart(
    ProductModel product, {
    BuildContext? context,
  }) async {
    if (product.hasVariants && product.sizes.isNotEmpty) {
      await _pickVariantAndAddToCart(product, context: context);
      return;
    }

    final idx = _paidCartIndexForProduct(product.id);
    if (idx < 0) {
      await _addProductToCartOnce(product);
      return;
    }

    final resolved = productById(product.id) ?? product;
    final stock = int.tryParse(resolved.stock) ?? 0;
    final line = cartLines[idx];
    final next = (int.tryParse(line.quantityController.text.trim()) ?? 0) + 1;
    if (!await _confirmSalesOrderReservedStock(
      product: resolved,
      requestedQty: next,
    )) {
      return;
    }
    if (!await confirmInstantSaleNegativeStockIfNeeded(
      productName: resolved.nameAr,
      stock: stock,
      requestedQty: next + _bonusQuantityForVariant(resolved.id, null),
    )) {
      return;
    }
    line.quantityController.text = next.toString();
    _refreshTierPriceForCartLine(line);
    line.recalculateTotal();
    calculateGrandTotal();
    bumpCartRevision();
  }

  Future<void> _pickVariantAndAddToCart(
    ProductModel product, {
    BuildContext? context,
  }) async {
    var resolved = productById(product.id) ?? product;
    final priced = await ensureProductPricesForPicker(resolved);
    if (priced == null) return;
    resolved = productById(product.id) ?? priced;

    if (!resolved.hasVariants || resolved.sizes.isEmpty) {
      await _addProductToCartOnce(resolved);
      return;
    }

    final picks = await _showVariantPicker(resolved);
    if (picks == null || picks.isEmpty) return;

    final selectedVariantIds = picks.map((pick) => pick.variant.id).toSet();
    for (final pick in picks) {
      final sizeColorId = int.tryParse(pick.variant.id);
      final totalQuantity =
          pick.quantity + _bonusQuantityForVariant(resolved.id, pick.variant.id);
      final existingIdx = _cartIndexForVariantLine(
        '${resolved.id}::${pick.variant.id}',
      );
      if (existingIdx != null) {
        final line = cartLines[existingIdx];
        if (!await _confirmSalesOrderReservedStock(
          product: resolved,
          sizeColorId: sizeColorId,
          requestedQty: pick.quantity,
        )) {
          return;
        }
        if (!await confirmInstantSaleNegativeStockIfNeeded(
          productName:
              '${resolved.nameAr} - ${pick.size.size} / ${pick.variant.colorAr}',
          stock: pick.variant.stock,
          requestedQty: totalQuantity,
        )) {
          return;
        }
        line.quantityController.text = pick.quantity.toString();
        line.priceController.text = _formatUnitPrice(pick.unitPrice);
        line.recalculateTotal();
        calculateGrandTotal();
        bumpCartRevision();
        continue;
      }

      if (!await _confirmSalesOrderReservedStock(
        product: resolved,
        sizeColorId: sizeColorId,
        requestedQty: pick.quantity,
      )) {
        return;
      }
      if (!await confirmInstantSaleNegativeStockIfNeeded(
        productName:
            '${resolved.nameAr} - ${pick.size.size} / ${pick.variant.colorAr}',
        stock: pick.variant.stock,
        requestedQty: totalQuantity,
      )) {
        return;
      }

      addCartLine(
        InstantSaleCartLine.fromProduct(
          resolved,
          quantity: pick.quantity.toString(),
          unitPrice: _formatUnitPrice(pick.unitPrice),
          sizeColorId: pick.variant.id,
          sizeId: pick.size.id,
          sizeLabel: pick.size.size,
          colorLabel: pick.variant.colorAr,
          variantStock: pick.variant.stock,
          variantImageUrl: pick.variant.imageUrl,
        ),
      );
    }

    for (var i = cartLines.length - 1; i >= 0; i--) {
      final line = cartLines[i];
      if (!line.isBonus &&
          line.productId == resolved.id &&
          line.sizeColorId != null &&
          line.sizeColorId!.isNotEmpty &&
          !selectedVariantIds.contains(line.sizeColorId)) {
        removeCartLine(i);
      }
    }
    bumpCartRevision();
  }

  Future<List<SalesVariantPickerResult>?> _showVariantPicker(
    ProductModel product,
  ) {
    final ctx = Get.context;
    if (ctx == null) return Future.value(null);
    return showSalesVariantPickerSheet(
      context: ctx,
      product: product,
      initialLines: cartLines
          .where((line) =>
              !line.isDisposed &&
              !line.isBonus &&
              line.productId == product.id &&
              line.sizeColorId != null &&
              line.sizeColorId!.isNotEmpty)
          .toList(growable: false),
    );
  }

  Future<void> _addProductToCartOnce(ProductModel product) async {
    final resolved = await ensureProductPricesForPicker(product);
    if (resolved == null) return;

    final stock = int.tryParse(resolved.stock) ?? 0;
    if (!await confirmInstantSaleNegativeStockIfNeeded(
      productName: resolved.nameAr,
      stock: stock,
      requestedQty: 1 + _bonusQuantityForVariant(resolved.id, null),
    )) {
      return;
    }
    if (!await _confirmSalesOrderReservedStock(
      product: resolved,
      requestedQty: 1,
    )) {
      return;
    }
    final unitPrice = await resolveDefaultUnitPrice(resolved);
    addCartLine(
      InstantSaleCartLine.fromProduct(resolved, unitPrice: unitPrice),
    );
    bumpCartRevision();
  }

  void decrementProductInCart(String productId) {
    final idx = cartLines.lastIndexWhere((l) => l.productId == productId);
    if (idx < 0) return;
    final line = cartLines[idx];
    final current = int.tryParse(line.quantityController.text.trim()) ?? 1;
    if (current <= 1) {
      removeCartLine(idx);
    } else {
      line.quantityController.text = (current - 1).toString();
      _refreshTierPriceForCartLine(line);
      line.recalculateTotal();
      calculateGrandTotal();
    }
    bumpCartRevision();
  }

  void setCartLineQuantity(int index, int qty) {
    if (index < 0 || index >= cartLines.length) return;
    final line = cartLines[index];
    // The quantity dialog already confirms stock shortages before applying it.
    final safe = qty.clamp(1, 999999);
    line.quantityController.text = safe.toString();
    _refreshTierPriceForCartLine(line);
    line.recalculateTotal();
    calculateGrandTotal();
    bumpCartRevision();
  }

  Future<void> adjustCartLineQuantity(int index, int delta) async {
    if (index < 0 || index >= cartLines.length) return;
    final line = cartLines[index];
    final current = int.tryParse(line.quantityController.text.trim()) ?? 1;
    final next = current + delta;
    if (next < 1) {
      removeCartLine(index);
      bumpCartRevision();
      return;
    }
    if (!await confirmInstantSaleNegativeStockIfNeeded(
      productName: line.displayName,
      stock: line.stock,
      requestedQty: line.stock - projectedStockForCartLine(line) + delta,
    )) {
      return;
    }
    line.quantityController.text = next.toString();
    _refreshTierPriceForCartLine(line);
    line.recalculateTotal();
    calculateGrandTotal();
    bumpCartRevision();
  }

  double? lammahCash;

  void openInstantSaleCheckout({bool fromResume = false, bool lammahReview = false}) {
    final hasPackage = hasSelectedPackage;
    final hasProducts = cartLines.isNotEmpty;

    if (!hasPackage && !hasProducts) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'instantSaleCartEmpty'.tr,
      );
      return;
    }

    if (hasPackage) {
      final qtyError = validatePackageSaleQuantity(
        items.first.quantityController.text,
      );
      if (qtyError != null) {
        AppFailureNotice.show(
          title: 'error'.tr,
          message: qtyError,
        );
        return;
      }
    }

    if (hasProducts && !hasPackage) {
      syncCartToItems();
    }

    Get.toNamed(isAdjustmentInstantSale
        ? AppRoutes.NEWADJUSTMENTSALESCREEN
        : AppRoutes.NEWINSTANTSALESCREEN, arguments: lammahReview ? {'lammahReview': true} : null);
  }

  void openSalesOrderCheckout() {
    syncCartToItems();
    Get.toNamed(AppRoutes.SALESORDERCHECKOUTSCREEN);
  }

  Future<void> openInstantSaleProductPicker() async {
    setInstantSaleAdjustmentMode(false);
    await getAllProducts();
    await Get.toNamed(AppRoutes.INSTANTSALEPRODUCTPICKER);
  }

  final RxInt suspendedInvoicesCount = 0.obs;
  final RxnInt activeSuspendedSaleId = RxnInt();
  String? _activeSuspendedPayloadHash;
  Map<String, dynamic> _activeSuspendedOriginalPayload = {};
  final RxnInt activeEditInstantSaleId = RxnInt();

  String? get activeSuspendedReferenceCode =>
      activeSuspendedSaleId.value == null || _activeSuspendedSaleIsAuto
          ? null
          : 'ع-${activeSuspendedSaleId.value}';

  String? get activeAutoSuspendedReferenceCode =>
      activeSuspendedSaleId.value != null && _activeSuspendedSaleIsAuto
          ? 'م-${activeSuspendedSaleId.value}'
          : null;

  String? get activeEditInstantSaleReference =>
      activeEditInstantSaleId.value == null
          ? null
          : '${activeEditInstantSaleId.value}';

  bool get isEditingInstantSale => activeEditInstantSaleId.value != null;

  Future<void> loadSuspendedInvoicesCount() async {
    try {
      suspendedInvoicesCount.value =
          await Get.find<SalesImplement>().getSuspendedInstantSalesCount();
    } catch (_) {
      suspendedInvoicesCount.value = 0;
    }
  }

  void clearActiveSuspendedSale() {
    activeSuspendedSaleId.value = null;
    _activeSuspendedSaleIsAuto = false;
    _activeSuspendedPayloadHash = null;
    _activeSuspendedOriginalPayload = {};
  }

  Future<bool?> _confirmSuspendedBuyerChange(
    BuildContext context,
    Map<String, dynamic> payload,
  ) async {
    if (activeSuspendedSaleId.value == null ||
        !SuspendedInvoiceGuard.needsBuyerConfirmation(
          _activeSuspendedOriginalPayload,
          payload,
        )) {
      return false;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('suspendedInvoiceBuyerChangedTitle'.tr),
        content: Text('suspendedInvoiceBuyerChangedMessage'.trParams({
          'reference': activeSuspendedReferenceCode ??
              activeAutoSuspendedReferenceCode ??
              '',
          'original':
              _activeSuspendedOriginalPayload['buyer_name']?.toString() ?? '-',
          'current': payload['buyer_name']?.toString() ?? '-',
        })),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('suspendedInvoiceConfirmBuyerChange'.tr),
          ),
        ],
      ),
    );
    return confirmed == true ? true : null;
  }

  void clearActiveEditInstantSale() {
    activeEditInstantSaleId.value = null;
    _closedDayEditMode = null;
    _closedDayEditReason = null;
    _restorationUnitCosts.clear();
    _originalEditLineDetails.clear();
  }

  Map<String, dynamic> buildInstantSaleSuspendPayload() {
    final hasPackage = hasSelectedPackage;
    if (cartLines.isNotEmpty && !hasPackage) {
      syncCartToItems();
    }

    final List<Map<String, dynamic>> otherProductsList;
    final List<Map<String, dynamic>>? cartPayload =
        cartLines.isNotEmpty ? buildCartOtherProductsPayload() : null;

    if (hasPackage) {
      otherProductsList = cartPayload ?? <Map<String, dynamic>>[];
    } else if (cartPayload != null && cartPayload.isNotEmpty) {
      otherProductsList =
          cartPayload.length > 1 ? cartPayload.skip(1).toList() : [];
    } else if (items.length > 1) {
      otherProductsList = items.skip(1).map((item) {
        final map = <String, dynamic>{
          'product_id': item.selectedItem.value,
          'cost': item.priceController.text,
          'quantity': item.quantityController.text,
          'type': item.selectedCustomersSellers.value ? 'project' : 'normal',
        };
        final projectId = item.selectedValue.value;
        if (projectId != null && projectId.isNotEmpty) {
          map['project_id'] = projectId;
        }
        return map;
      }).toList();
    } else {
      otherProductsList = [];
    }

    final map = <String, dynamic>{
      'discount':
          discountController.text.isEmpty ? '0' : discountController.text,
      'total_cost': totalCost.value.toString(),
      'notes': instantSaleNotesText,
      'additional_notes': instantSaleNotesPayload(),
      'type': items.first.selectedCustomersSellers.value ? 'project' : 'normal',
      'sale_kind': currentInstantSaleKind,
      'buyer_type': _paymentBuyerType,
    };
    final editInstantSaleId = activeEditInstantSaleId.value;
    if (editInstantSaleId != null) {
      map['source_instant_sale_id'] = editInstantSaleId;
    }

    final projectId = items.first.selectedValue.value;
    if (items.first.selectedCustomersSellers.value &&
        projectId != null &&
        projectId.isNotEmpty) {
      map['project_id'] = projectId;
    }
    if (_paymentBuyerId != null && _paymentBuyerId!.isNotEmpty) {
      map['buyer_id'] = _paymentBuyerId;
    }
    if (_paymentSellerId != null && _paymentSellerId!.isNotEmpty) {
      map['seller_id'] = _paymentSellerId;
    }
    if (_paymentBuyerName != null && _paymentBuyerName!.isNotEmpty) {
      map['buyer_name'] = _paymentBuyerName;
    }
    if (_paymentBoxId != null && _paymentBoxId!.isNotEmpty) {
      map['payment_box_id'] = _paymentBoxId;
      map['payment_box_name'] = _paymentBoxName;
      map['payment_box_value'] = _paymentBoxValue ?? '0';
    }

    if (hasPackage) {
      map['offer_package_id'] = selectedPackageId.value;
      map['is_bonus'] = false;
      map['quantity'] = items.first.quantityController.text;
      map['cost'] = items.first.priceController.text;
      if (otherProductsList.isNotEmpty) {
        map['other_products'] = otherProductsList;
      }
    } else if ((cartPayload != null && cartPayload.isNotEmpty) ||
        (items.isNotEmpty &&
            items.first.selectedItem.value.toString().isNotEmpty)) {
      final mainLine = cartPayload?.isNotEmpty == true
          ? cartPayload!.first
          : <String, dynamic>{
              'product_id': items.first.selectedItem.value,
              'quantity': items.first.quantityController.text,
              'cost': items.first.priceController.text,
            };
      map['product_id'] = mainLine['product_id'];
      map['quantity'] = mainLine['quantity'];
      map['cost'] = mainLine['cost'];
      map['is_bonus'] = mainLine['is_bonus'] ?? false;
      if (mainLine['size_color_id'] != null) {
        map['size_color_id'] = mainLine['size_color_id'];
      }
      if (mainLine['size_id'] != null) {
        map['size_id'] = mainLine['size_id'];
      }
      if (mainLine['product_name'] != null) {
        map['product_name'] = mainLine['product_name'];
      }
      if (mainLine['product_image'] != null) {
        map['product_image'] = mainLine['product_image'];
      }
      if (mainLine['image_url'] != null) {
        map['image_url'] = mainLine['image_url'];
      }
      if (mainLine['size_label'] != null) {
        map['size_label'] = mainLine['size_label'];
      }
      if (mainLine['color_label'] != null) {
        map['color_label'] = mainLine['color_label'];
      }
      if (otherProductsList.isNotEmpty) {
        map['other_products'] = otherProductsList;
      }
    }

    _mergeLiveCheckoutPaymentIntoPayload(map);
    if (isAdjustmentInstantSale) {
      map.remove('payment_box_id');
      map.remove('payment_box_name');
      map['payment_box_value'] = '0';
    }

    _suspendedInstantSaleDebug('buildInstantSaleSuspendPayload', {
      'hasPackage': hasPackage,
      'cartLines': cartLines.map(_cartLineSuspendedDebugSnapshot).toList(),
      'payloadKeys': map.keys.toList(),
      'payloadLines': _payloadSuspendedLinesDebugSnapshot(map),
      'otherProductsRaw': map['other_products'],
    });

    return map;
  }

  /// Reads payment form on checkout screen (before submit) into suspend payload.
  void _mergeLiveCheckoutPaymentIntoPayload(Map<String, dynamic> map) {
    final payment = _instantSalePayment;
    if (payment == null) return;

    final live = payment.buildInstantSaleBuyerPayload();

    final buyerType = live['buyer_type']?.toString();
    if (buyerType != null && buyerType.isNotEmpty) {
      map['buyer_type'] = buyerType;
    }

    final buyerId = live['buyer_id']?.toString();
    if (buyerId != null && buyerId.isNotEmpty) {
      map['buyer_id'] = buyerId;
      map.remove('seller_id');
    }

    final sellerId = live['seller_id']?.toString();
    if (sellerId != null && sellerId.isNotEmpty) {
      map['seller_id'] = sellerId;
      map.remove('buyer_id');
    }

    final buyerName = live['buyer_name']?.toString();
    if (buyerName != null && buyerName.isNotEmpty) {
      map['buyer_name'] = buyerName;
    }

    final boxId = live['payment_box_id']?.toString();
    if (boxId != null && boxId.isNotEmpty) {
      map['payment_box_id'] = boxId;
      final boxName = live['payment_box_name']?.toString();
      if (boxName != null && boxName.isNotEmpty) {
        map['payment_box_name'] = boxName;
      }
      final cash = live['payment_box_value']?.toString() ?? '0';
      map['payment_box_value'] = SalesAmountFormat.parse(cash).toString();
    }

    applyBuyerFromPayment(live);
  }

  Future<bool> suspendInstantSale(
    BuildContext context, {
    required String currentStep,
  }) async {
    _instantSaleDebug('suspend requested', {
      'currentStep': currentStep,
      'activeSuspendedSaleId': activeSuspendedSaleId.value,
      'activeEditInstantSaleId': activeEditInstantSaleId.value,
      'cartLines': cartLines.length,
      'items': items.length,
      'hasPackage': hasSelectedPackage,
      'totalCost': totalCost.value,
    });
    if (activeEditInstantSaleId.value != null) return false;

    if (!canContinueFromPicker) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'instantSaleCartEmpty'.tr,
      );
      return false;
    }

    await _settleAutoSuspendBeforeSubmit();
    if (!context.mounted) return false;

    final suspendNote = await _askSuspendedInvoiceNote(context);

    isLoading(true);
    try {
      final payload = buildInstantSaleSuspendPayload();
      _instantSaleDebug('suspend payload built', {
        'keys': payload.keys.toList(),
        'productId': payload['product_id'],
        'offerPackageId': payload['offer_package_id'],
        'quantity': payload['quantity'],
        'totalCost': payload['total_cost'],
        'buyerType': payload['buyer_type'],
        'buyerId': payload['buyer_id'],
        'sellerId': payload['seller_id'],
        'paymentBoxId': payload['payment_box_id'],
        'otherProductsCount': payload['other_products'] is List
            ? (payload['other_products'] as List).length
            : 0,
      });
      _suspendedInstantSaleDebug('suspend payload built', {
        'currentStep': currentStep,
        'activeSuspendedSaleId': activeSuspendedSaleId.value,
        'payloadLines': _payloadSuspendedLinesDebugSnapshot(payload),
        'rawOtherProducts': payload['other_products'],
      });
      if (!context.mounted) return false;
      final confirmBuyerChange =
          await _confirmSuspendedBuyerChange(context, payload);
      if (confirmBuyerChange == null) return false;
      final result = await Get.find<SalesImplement>().suspendInstantSale(
        currentStep: currentStep,
        payload: payload,
        saveType: 'manual',
        suspendedInstantSaleId: activeSuspendedSaleId.value,
        note: suspendNote,
        expectedPayloadHash: _activeSuspendedPayloadHash,
        confirmBuyerChange: confirmBuyerChange,
      );

      return await result.fold(
        (failure) async {
          _instantSaleDebug('suspend failed', {
            'message': failure.errMessage,
            'data': failure.data,
          });
          Helpers.showCustomDialogError(
            context: context,
            title: 'error'.tr,
            message: failure.errMessage,
          );
          return false;
        },
        (message) async {
          _instantSaleDebug('suspend success', message);
          _suspendedInstantSaleDebug('suspend success', message);
          await _leaveInstantSaleFlow();
          await clearLocalInstantSaleDraft();
          clearActiveSuspendedSale();
          resetInstantSaleForm();
          await loadSuspendedInvoicesCount();
          Helpers.showCustomDialogSuccess(
            context: Get.context ?? context,
            title: 'success'.tr,
            message: message,
          );
          return true;
        },
      );
    } finally {
      isLoading(false);
    }
  }

  Future<String?> _askSuspendedInvoiceNote(BuildContext context) async {
    final noteCtrl = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'suspendedInvoiceNoteOnSuspendTitle'.tr,
          style: const TextStyle(color: Color(0xFF374151)),
        ),
        content: TextField(
          controller: noteCtrl,
          minLines: 2,
          maxLines: 4,
          textInputAction: TextInputAction.newline,
          decoration: InputDecoration(
            hintText: 'suspendedInvoiceNoteHint'.tr,
            hintStyle: const TextStyle(color: Color(0xFF6B7280)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
          ),
          style: const TextStyle(color: Color(0xFF374151)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text(
              'skip'.tr,
              style: const TextStyle(color: Color(0xFF374151)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, noteCtrl.text.trim()),
            child: Text(
              'save'.tr,
              style: const TextStyle(color: Color(0xFF374151)),
            ),
          ),
        ],
      ),
    );

    return result == null || result.trim().isEmpty ? null : result.trim();
  }

  Future<bool> resumeSuspendedInstantSale(
    SuspendedInstantSaleModel sale,
  ) async {
    _instantSaleDebug('resume requested', {
      'suspendedId': sale.id,
      'currentStep': sale.currentStep,
      'payloadKeys': sale.payload.keys.toList(),
    });
    _suspendedInstantSaleDebug('resume requested', {
      'suspendedId': sale.id,
      'referenceCode': sale.referenceCode,
      'currentStep': sale.currentStep,
      'summaryLabel': sale.summaryLabel,
      'payloadKeys': sale.payload.keys.toList(),
      'payloadLines': _payloadSuspendedLinesDebugSnapshot(sale.payload),
      'rawOtherProducts': sale.payload['other_products'],
    });
    try {
      clearActiveEditInstantSale();
      resetInstantSaleForm(renewFormKey: true);
      activeSuspendedSaleId.value = sale.id;
      _activeSuspendedSaleIsAuto = sale.isAutoSaved;
      _activeSuspendedPayloadHash = sale.payloadHash;
      _activeSuspendedOriginalPayload = Map<String, dynamic>.from(sale.payload);
      setInstantSaleAdjustmentMode(
        sale.payload['sale_kind'] == kInstantSaleKindAdjustment,
      );
      await loadOfferPackagesForSale();
      await hydrateFromSuspendedPayload(sale.payload);

      if (Get.currentRoute == AppRoutes.SUSPENDEDINVOICESSCREEN) {
        Get.back();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      await Get.toNamed(isAdjustmentInstantSale
          ? AppRoutes.ADJUSTMENTSALEPRODUCTPICKER
          : AppRoutes.INSTANTSALEPRODUCTPICKER);
      return true;
    } catch (e) {
      _instantSaleDebug('resume failed', e);
      clearActiveSuspendedSale();
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
      return false;
    }
  }

  Future<void> hydrateFromSuspendedPayload(Map<String, dynamic> payload) async {
    _suspendedInstantSaleDebug('hydrate start', {
      'payloadKeys': payload.keys.toList(),
      'payloadLines': _payloadSuspendedLinesDebugSnapshot(payload),
      'rawOtherProducts': payload['other_products'],
    });
    discountController.text = payload['discount']?.toString() ?? '0';

    clearInstantSaleNotes(dispose: true);
    final additionalNotes = payload['additional_notes'];
    if (additionalNotes is List) {
      for (final raw in additionalNotes) {
        if (raw is Map) {
          addInstantSaleNoteLine();
          final idx = instantSaleNotes.length - 1;
          instantSaleNotes[idx].text.text = raw['text']?.toString() ?? '';
          instantSaleNotes[idx].amount.text = raw['amount']?.toString() ?? '0';
        }
      }
    }

    applyBuyerFromPayment({
      'buyer_type': payload['buyer_type'] ?? 'unknown',
      'buyer_id': payload['buyer_id'],
      'seller_id': payload['seller_id'],
      'buyer_name': payload['buyer_name'],
      'payment_box_id': payload['payment_box_id'],
      'payment_box_name': payload['payment_box_name'],
      'payment_box_value': payload['payment_box_value'],
    });
    await ensurePickerPartnersLoaded();
    syncPickerPartnerFromPayment();
    await getAllProducts();

    final offerPackageId = payload['offer_package_id'];
    if (offerPackageId != null && '$offerPackageId'.isNotEmpty) {
      isPackageSale.value = true;
      selectedPackageId.value = int.tryParse('$offerPackageId');
      items.first.quantityController.text =
          payload['quantity']?.toString() ?? '1';
      items.first.priceController.text = payload['cost']?.toString() ?? '';
      final pkg = selectedOfferPackage;
      if (pkg == null && offerPackagesForSale.isNotEmpty) {
        final match = offerPackagesForSale
            .firstWhereOrNull((p) => p.id == selectedPackageId.value);
        if (match != null) {
          items.first.priceController.text = _formatUnitPrice(match.price);
        }
      }
    } else {
      isPackageSale.value = false;
      selectedPackageId.value = null;
    }

    final lineMaps = <Map<String, dynamic>>[];
    if (offerPackageId == null && payload['product_id'] != null) {
      lineMaps.add({
        'product_id': payload['product_id'],
        'quantity': payload['quantity'] ?? '1',
        'cost': payload['cost'] ?? '0',
        'is_bonus': payload['is_bonus'],
        'type': payload['type'] ?? 'normal',
        'project_id': payload['project_id'],
        'size_color_id': payload['size_color_id'],
        'size_id': payload['size_id'],
        'product_name': payload['product_name'],
        'product_image': payload['product_image'],
        'image_url': payload['image_url'],
        'size_label': payload['size_label'],
        'color_label': payload['color_label'],
      });
    }
    final otherProducts = payload['other_products'];
    if (otherProducts is List) {
      for (final raw in otherProducts) {
        if (raw is Map) {
          lineMaps.add(Map<String, dynamic>.from(raw));
        }
      }
    }

    _suspendedInstantSaleDebug('hydrate line maps', {
      'count': lineMaps.length,
      'lines': lineMaps.map(_payloadLineSuspendedDebugSnapshot).toList(),
    });

    clearCartLines(deferDispose: false);
    for (final line in lineMaps) {
      _addHydratedCartLine(line);
    }

    if (!hasSelectedPackage && lineMaps.isNotEmpty) {
      syncCartToItems();
      final first = lineMaps.first;
      items.first.selectedCustomersSellers.value =
          first['type']?.toString() == 'project';
      final projectId = first['project_id']?.toString();
      if (projectId != null && projectId.isNotEmpty) {
        items.first.selectedValue.value = projectId;
      }
    } else if (payload['type']?.toString() == 'project') {
      items.first.selectedCustomersSellers.value = true;
      final projectId = payload['project_id']?.toString();
      if (projectId != null && projectId.isNotEmpty) {
        items.first.selectedValue.value = projectId;
      }
    }

    calculateGrandTotal();
    bumpCartRevision();
    _suspendedInstantSaleDebug('hydrate finished', {
      'cartLines': cartLines.map(_cartLineSuspendedDebugSnapshot).toList(),
      'items': items.length,
      'totalCost': totalCost.value,
    });
  }

  void _addHydratedCartLine(Map<String, dynamic> line) {
    final productId = line['product_id']?.toString() ?? '';
    if (productId.isEmpty) return;

    final product = products.firstWhereOrNull((p) => p.id == productId) ??
        ProductModel(
          id: productId,
          nameAr: line['product_name']?.toString() ?? 'منتج',
          stock: '999',
          projects: const [],
        );

    var sizeColorId = line['size_color_id']?.toString();
    if (sizeColorId != null && sizeColorId.isEmpty) sizeColorId = null;
    var sizeId = line['size_id']?.toString();
    if (sizeId != null && sizeId.isEmpty) sizeId = null;
    var sizeLabel = line['size_label']?.toString();
    if (sizeLabel != null && sizeLabel.isEmpty) sizeLabel = null;
    var colorLabel = line['color_label']?.toString();
    if (colorLabel != null && colorLabel.isEmpty) colorLabel = null;
    var variantImageUrl =
        (line['product_image'] ?? line['image_url'])?.toString();
    if (variantImageUrl != null && variantImageUrl.isEmpty) {
      variantImageUrl = null;
    }
    int? variantStock;

    if (sizeColorId != null && product.sizes.isNotEmpty) {
      for (final size in product.sizes) {
        for (final color in size.colorSizes) {
          if (color.id == sizeColorId) {
            sizeId ??= size.id;
            sizeLabel ??= size.size;
            colorLabel ??= color.colorAr;
            if (color.imageUrl.isNotEmpty) {
              variantImageUrl ??= color.imageUrl;
            }
            variantStock = color.stock;
            break;
          }
        }
        if (variantStock != null) break;
      }
    }

    _suspendedInstantSaleDebug('add hydrated cart line', {
      'raw': _payloadLineSuspendedDebugSnapshot(line),
      'productFound': products.any((p) => p.id == productId),
      'productHasVariants': product.hasVariants,
      'resolved': {
        'product_id': product.id,
        'product_name': product.nameAr,
        'product_image': product.imageUrl,
        'size_color_id': sizeColorId,
        'size_id': sizeId,
        'size_label': sizeLabel,
        'color_label': colorLabel,
        'variant_image_url': variantImageUrl,
        'variant_stock': variantStock,
      },
    });

    final isBonus = asBool(line['is_bonus']);
    addCartLine(
      InstantSaleCartLine.fromProduct(
        product,
        quantity: line['quantity']?.toString(),
        unitPrice: isBonus ? null : line['cost']?.toString(),
        isBonus: isBonus,
        projectSale: line['type']?.toString() == 'project',
        projectId: line['project_id']?.toString(),
        sizeColorId: sizeColorId,
        sizeId: sizeId,
        sizeLabel: sizeLabel,
        colorLabel: colorLabel,
        variantStock: variantStock,
        variantImageUrl: variantImageUrl,
      ),
    );
  }

  Future<void> hydrateFromSalesOrder(SalesOrderDetailModel order) async {
    clearActiveSuspendedSale();
    clearActiveEditInstantSale();
    resetInstantSaleForm();

    await ensurePickerPartnersLoaded();

    discountController.text = SalesAmountFormat.display(order.discount);
    for (final note in order.additionalNotes) {
      instantSaleNotes.add(InstantSaleNoteLine(
        text: note.text,
        amount: note.amount.toString(),
      ));
    }

    final orderPartnerType =
        order.partnerType ?? (order.customerId != null ? 'customer' : null);
    final orderPartnerId = order.partnerId ?? order.customerId;
    applyBuyerFromPayment({
      'buyer_type': orderPartnerType ?? 'unknown',
      if (orderPartnerType == 'customer' && orderPartnerId != null)
        'buyer_id': orderPartnerId.toString(),
      if (orderPartnerType == 'seller' && orderPartnerId != null)
        'seller_id': orderPartnerId.toString(),
      'buyer_name': order.customerName,
      if (order.paymentBoxId != null)
        'payment_box_id': order.paymentBoxId.toString(),
      if (order.paymentAmount > 0)
        'payment_box_value': order.paymentAmount.toString(),
    });

    resolvePartnerFromOrderSnapshot(
      partnerType: orderPartnerType,
      partnerId: orderPartnerId,
      customerId: order.customerId,
      name: order.customerName,
      phone: order.customerPhone,
    );
    await getAllProducts();

    clearCartLines(deferDispose: false);
    for (final item in order.items) {
      _addHydratedCartLine({
        'product_id': item.productId.toString(),
        'quantity': item.quantity.toString(),
        'cost': item.unitPrice.toString(),
        'product_name': item.productName,
        'size_id': item.sizeId?.toString(),
        'size_color_id': item.sizeColorId?.toString(),
        'size_label': item.sizeLabel,
        'color_label': item.colorLabel,
      });
    }
    calculateGrandTotal();
    bumpCartRevision();
  }

  Future<void> hydrateFromInvoice(InvoiceModel invoice) async {
    discountController.text = invoice.discount;
    _restorationUnitCosts.clear();
    _originalEditLineDetails.clear();
    if (!invoice.isPackageSale &&
        invoice.productId != null &&
        invoice.productId!.isNotEmpty) {
      _originalEditLineDetails[invoice.id] = {
        'name': invoice.displayProductNameOnly,
        'quantity': invoice.quantity,
      };
    }
    for (final sub in invoice.subProducts) {
      _originalEditLineDetails[sub.id] = {
        'name': sub.displayProductName,
        'quantity': sub.quantity,
      };
    }

    clearInstantSaleNotes(dispose: true);
    for (final note in invoice.additionalNotes) {
      addInstantSaleNoteLine();
      final idx = instantSaleNotes.length - 1;
      instantSaleNotes[idx].text.text = note.text;
      instantSaleNotes[idx].amount.text = note.amount;
    }

    final isEditingInstantSale = activeEditInstantSaleId.value != null;
    final buyerPayload = <String, dynamic>{
      'buyer_type': invoice.buyerType,
      'buyer_name': invoice.buyerName,
      'payment_box_value': invoice.paymentBoxValue,
    };
    if (!isEditingInstantSale) {
      buyerPayload['payment_box_id'] = invoice.paymentBoxId;
      buyerPayload['payment_box_name'] = invoice.paymentBoxName;
    }
    if (invoice.sellerId != null) {
      buyerPayload['seller_id'] = invoice.sellerId;
    } else if (invoice.buyerId != null) {
      buyerPayload['buyer_id'] = invoice.buyerId;
    }
    applyBuyerFromPayment(buyerPayload);
    await ensurePickerPartnersLoaded();
    syncPickerPartnerFromPayment();
    await getAllProducts();

    if (invoice.isPackageSale && invoice.offerPackageId != null) {
      isPackageSale.value = true;
      selectedPackageId.value = invoice.offerPackageId;
      items.first.quantityController.text = invoice.quantity;
      items.first.priceController.text = invoice.cost;
    } else {
      isPackageSale.value = false;
      selectedPackageId.value = null;
    }

    final lineMaps = <Map<String, dynamic>>[];
    if (!invoice.isPackageSale &&
        invoice.productId != null &&
        invoice.productId!.isNotEmpty) {
      lineMaps.add({
        'product_id': invoice.productId,
        'quantity': invoice.quantity,
        'cost': invoice.cost,
        'is_bonus': invoice.isBonus,
        'type': invoice.lineType ??
            (invoice.saleStatus == 'project' ? 'project' : 'normal'),
        'project_id': invoice.projectId,
        'size_color_id': invoice.sizeColorId,
        'size_id': invoice.sizeId,
        'product_name': invoice.displayProductNameOnly,
        'size_label': invoice.sizeLabel,
        'color_label': invoice.colorLabel,
      });
    }

    final subLines = invoice.isPackageSale
        ? invoice.additionalProductLines
        : invoice.subProducts;

    for (final sub in subLines) {
      if (sub.productId == null || sub.productId!.isEmpty) continue;
      lineMaps.add({
        'product_id': sub.productId,
        'quantity': sub.quantity,
        'cost': sub.cost,
        'is_bonus': sub.isBonus,
        'type': sub.lineType ?? 'normal',
        'project_id': sub.projectId,
        'size_color_id': sub.sizeColorId,
        'size_id': sub.sizeId,
        'product_name': sub.productNameBase ?? sub.productName,
        'size_label': sub.sizeLabel,
        'color_label': sub.colorLabel,
      });
    }

    clearCartLines(deferDispose: false);
    for (final line in lineMaps) {
      _addHydratedCartLine(line);
    }

    if (!hasSelectedPackage && lineMaps.isNotEmpty) {
      syncCartToItems();
      final first = lineMaps.first;
      items.first.selectedCustomersSellers.value =
          first['type']?.toString() == 'project';
      final projectId = first['project_id']?.toString();
      if (projectId != null && projectId.isNotEmpty) {
        items.first.selectedValue.value = projectId;
      }
    } else if (invoice.lineType == 'project' ||
        invoice.saleStatus == 'project') {
      items.first.selectedCustomersSellers.value = true;
      final projectId = invoice.projectId;
      if (projectId != null && projectId.isNotEmpty) {
        items.first.selectedValue.value = projectId;
      }
    }

    calculateGrandTotal();
    bumpCartRevision();
  }

  Future<bool> _prepareClosedDayEditDecision(InvoiceModel invoice) async {
    if (!invoice.isSalesDailySessionClosed || invoice.isAdjustmentSale) {
      _closedDayEditMode = null;
      _closedDayEditReason = null;
      return true;
    }

    final dialogContext = Get.overlayContext ?? Get.context;
    if (dialogContext == null) return false;

    final reasonCtrl = TextEditingController();
    try {
      final result = await showDialog<Map<String, String>?>(
        context: dialogContext,
        barrierDismissible: false,
        builder: (ctx) {
          Future<Map<String, String>?> closeWithMode(String mode) async {
            final reason = reasonCtrl.text.trim();
            if (reason.isEmpty) {
              AppFailureNotice.show(
                title: 'error'.tr,
                message: 'سبب تعديل فاتورة من صندوق مغلق مطلوب.',
              );
              return null;
            }

            final isAdministrative = mode == 'administrative_correction';
            final confirmed = await showDialog<bool>(
              context: ctx,
              barrierDismissible: false,
              builder: (confirmCtx) => AlertDialog(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                title: Text(
                  isAdministrative
                      ? 'تأكيد التصحيح الإداري'
                      : 'تأكيد تسوية مالية اليوم',
                  style: const TextStyle(color: Color(0xFF374151)),
                ),
                content: Text(
                  isAdministrative
                      ? 'يمكنك تعديل المنتجات والكميات والأسعار والخصم والملاحظات ومبلغ الدفع.\n\nسيتم تحديث الفاتورة والدين والمخزون حسب التعديل.\n\nلن يتم تسجيل أي إضافة أو سحب على الصندوق القديم أو صندوق اليوم، ولن يتم فتح الترحيل القديم.'
                      : 'يمكنك تعديل المنتجات والكميات والأسعار والخصم والملاحظات ومبلغ الدفع.\n\nسيتم تحديث الفاتورة والدين والمخزون حسب التعديل.\n\nفرق مبلغ الدفع فقط سيتم تسجيله على صندوق اليوم كحركة تسوية. الصندوق القديم والترحيل القديم لن يتغيرا، والفاتورة تبقى مربوطة بصندوقها القديم.',
                  style: const TextStyle(color: Color(0xFF4B5563), height: 1.4),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(confirmCtx, false),
                    child: Text('cancel'.tr),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(confirmCtx, true),
                    child: const Text('استمرار'),
                  ),
                ],
              ),
            );
            if (confirmed != true) return null;

            return {
              'mode': mode,
              'reason': reason,
            };
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: const Text(
              'تعديل فاتورة من صندوق مغلق',
              style: TextStyle(color: Color(0xFF374151)),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'اختر كيف بدك نعالج الفرق. التصحيح الإداري لا يحرك أي صندوق، والتسوية المالية تسجل فرق الدفع على صندوق اليوم.',
                  style: TextStyle(color: Color(0xFF4B5563), height: 1.35),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: reasonCtrl,
                  minLines: 2,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: 'سبب التعديل',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                  ),
                  style: const TextStyle(color: Color(0xFF374151)),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, null),
                child: Text('cancel'.tr),
              ),
              TextButton(
                onPressed: () async {
                  final payload =
                      await closeWithMode('administrative_correction');
                  if (payload != null && ctx.mounted) {
                    Navigator.pop(ctx, payload);
                  }
                },
                child: const Text('تصحيح إداري'),
              ),
              TextButton(
                onPressed: () async {
                  final payload =
                      await closeWithMode('today_financial_settlement');
                  if (payload != null && ctx.mounted) {
                    Navigator.pop(ctx, payload);
                  }
                },
                child: const Text('تسوية مالية اليوم'),
              ),
            ],
          );
        },
      );

      if (result == null) return false;
      _closedDayEditMode = result['mode'];
      _closedDayEditReason = result['reason'];
      return true;
    } finally {
      reasonCtrl.dispose();
    }
  }

  Future<void> openEditInstantSaleFlow(
    BuildContext context,
    InstantSalesModel sale,
  ) async {
    if (sale.isCancelled) {
      Helpers.showCustomDialogError(
        context: context,
        title: 'error'.tr,
        message: 'instantSaleAlreadyCancelled'.tr,
      );
      return;
    }
    setInstantSaleAdjustmentMode(sale.isAdjustmentSale);
    isLoading(true);
    try {
      clearActiveSuspendedSale();
      clearActiveEditInstantSale();
      resetInstantSaleForm();
      setInstantSaleAdjustmentMode(sale.isAdjustmentSale);

      final invoice =
          await invoiceModelUsecase.call(invoiceId: sale.id.toString());
      if ((invoice.status ?? '').toLowerCase() == 'cancelled') {
        AppFailureNotice.show(
          title: 'error'.tr,
          message: 'instantSaleAlreadyCancelled'.tr,
        );
        return;
      }

      await loadOfferPackagesForSale();

      if (!await _prepareClosedDayEditDecision(invoice)) {
        clearActiveEditInstantSale();
        resetInstantSaleForm();
        return;
      }

      activeEditInstantSaleId.value = sale.id;
      await hydrateFromInvoice(invoice);
      setInstantSaleAdjustmentMode(invoice.isAdjustmentSale);

      isLoading(false);
      await Get.toNamed(invoice.isAdjustmentSale
          ? AppRoutes.ADJUSTMENTSALEPRODUCTPICKER
          : AppRoutes.INSTANTSALEPRODUCTPICKER);
    } catch (e) {
      clearActiveEditInstantSale();
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isLoading(false);
    }
  }

  Future<void> openEditInstantSaleFromInvoice(BuildContext context) async {
    final invoice = invoiceModel;
    if (invoice == null) return;
    if ((invoice.status ?? '').toLowerCase() == 'cancelled') {
      Helpers.showCustomDialogError(
        context: context,
        title: 'error'.tr,
        message: 'instantSaleAlreadyCancelled'.tr,
      );
      return;
    }

    isLoading(true);
    try {
      clearActiveSuspendedSale();
      clearActiveEditInstantSale();
      resetInstantSaleForm();
      setInstantSaleAdjustmentMode(invoice.isAdjustmentSale);
      await loadOfferPackagesForSale();
      if (!await _prepareClosedDayEditDecision(invoice)) return;

      activeEditInstantSaleId.value = int.tryParse(invoice.id.toString());
      if (activeEditInstantSaleId.value == null) return;
      await hydrateFromInvoice(invoice);
      isLoading(false);
      await Get.toNamed(invoice.isAdjustmentSale
          ? AppRoutes.ADJUSTMENTSALEPRODUCTPICKER
          : AppRoutes.INSTANTSALEPRODUCTPICKER);
    } catch (e) {
      clearActiveEditInstantSale();
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isLoading(false);
    }
  }

  void applySuspendedPaymentToController(PaymentController payment) {
    if (_paymentBoxId != null && _paymentBoxId!.isNotEmpty) {
      payment.boxIdController.text = _paymentBoxId!;
    }
    if (_paymentBoxValue != null && _paymentBoxValue!.isNotEmpty) {
      payment.cashValueController.text =
          SalesAmountFormat.display(double.tryParse(_paymentBoxValue!) ?? 0);
      _instantSalePaymentAmountTouched = true;
    }
    final buyerId = _paymentBuyerId;
    final sellerId = _paymentSellerId;
    if (buyerId != null && buyerId.isNotEmpty) {
      payment.selectedCustomersSellers.value = true;
      payment.partnerIdController.text = buyerId;
    } else if (sellerId != null && sellerId.isNotEmpty) {
      payment.selectedCustomersSellers.value = false;
      payment.partnerIdController.text = sellerId;
    } else if (_paymentBuyerName != null &&
        _paymentBuyerName!.isNotEmpty &&
        _paymentBuyerName != '-') {
      payment.selectedCustomersSellers.value =
          _paymentBuyerType == 'customer' || _paymentBuyerType == 'trader';
    }
    payment.restorePartnerSelectionFromId();
    refreshInstantSalePaymentSummary();
  }

  Future<void> startNewInstantSaleFlow() async {
    clearActiveSuspendedSale();
    clearActiveEditInstantSale();
    resetInstantSaleForm();
    isPackageSale.value = false;
    await openInstantSaleProductPicker();
  }

  final RxBool isPackageSale = false.obs;
  final RxnInt selectedPackageId = RxnInt();
  final RxList<OfferPackageModel> offerPackagesForSale =
      <OfferPackageModel>[].obs;

  /// Filled from payment screen (طريقة القبض) after successful receipt.
  String _paymentBuyerType = 'unknown';
  String? _paymentBuyerId;
  String? _paymentSellerId;
  String? _paymentBuyerName;
  String? _paymentBoxId;
  String? _paymentBoxName;
  String? _paymentBoxValue;
  String? _closedDayEditMode;
  String? _closedDayEditReason;
  bool get isClosedDayAdministrativeCorrection =>
      _closedDayEditMode == 'administrative_correction';
  bool get isUnpaidClosedDayCorrection =>
      isClosedDayAdministrativeCorrection &&
      SalesAmountFormat.parse(_paymentBoxValue ?? '') == 0;
  final Map<int, double> _restorationUnitCosts = <int, double>{};
  final Map<int, Map<String, String>> _originalEditLineDetails =
      <int, Map<String, String>>{};

  void applyBuyerFromPayment(Map<String, dynamic> result) {
    _paymentBuyerType = result['buyer_type']?.toString() ?? 'unknown';
    final id = result['buyer_id']?.toString();
    _paymentBuyerId = (id != null && id.isNotEmpty) ? id : null;
    final sellerId = result['seller_id']?.toString();
    _paymentSellerId =
        (sellerId != null && sellerId.isNotEmpty) ? sellerId : null;
    final name = result['buyer_name']?.toString();
    _paymentBuyerName = (name != null && name.isNotEmpty) ? name : null;
    final boxId = result['payment_box_id']?.toString();
    _paymentBoxId = (boxId != null && boxId.isNotEmpty) ? boxId : null;
    final boxName = result['payment_box_name']?.toString();
    _paymentBoxName = (boxName != null && boxName.isNotEmpty) ? boxName : null;
    final boxValue = result['payment_box_value']?.toString();
    _paymentBoxValue =
        (boxValue != null && boxValue.isNotEmpty) ? boxValue : null;
    _syncPickerPartnerObservables();
    syncPickerPartnerFromPayment();
  }

  void _syncPickerPartnerObservables() {
    pickerBuyerIdRx.value = _paymentBuyerId;
    pickerSellerIdRx.value = _paymentSellerId;
  }

  void _clearPaymentBuyer() {
    _paymentBuyerType = 'unknown';
    _paymentBuyerId = null;
    _paymentSellerId = null;
    _paymentBuyerName = null;
    _paymentBoxId = null;
    _paymentBoxName = null;
    _paymentBoxValue = null;
    pickerSelectedPartner.value = null;
    _syncPickerPartnerObservables();
  }

  // --- Picker partner (optional buyer at product selection) ---

  final RxBool pickerPartnerIsCustomer = true.obs;
  final Rxn<SellerModel> pickerSelectedPartner = Rxn<SellerModel>();
  final RxnString pickerBuyerIdRx = RxnString();
  final RxnString pickerSellerIdRx = RxnString();
  final RxList<SellerModel> pickerCustomersList = <SellerModel>[].obs;
  final RxList<SellerModel> pickerSellersList = <SellerModel>[].obs;
  final RxBool pickerPartnersLoading = false.obs;

  bool get hasPickerPartner {
    final buyerId = pickerBuyerIdRx.value;
    final sellerId = pickerSellerIdRx.value;
    return (buyerId != null && buyerId.isNotEmpty) ||
        (sellerId != null && sellerId.isNotEmpty);
  }

  bool get hasPaymentSnapshot {
    return hasPickerPartner ||
        (_paymentBuyerName != null &&
            _paymentBuyerName!.isNotEmpty &&
            _paymentBuyerName != '-');
  }

  String? get pickerPersonType {
    if (_paymentSellerId != null && _paymentSellerId!.isNotEmpty) {
      return 'seller';
    }
    if (_paymentBuyerId != null && _paymentBuyerId!.isNotEmpty) {
      return 'customer';
    }
    return null;
  }

  String? get pickerPersonId => _paymentSellerId ?? _paymentBuyerId;

  Future<void> ensurePickerPartnersLoaded() async {
    if (pickerCustomersList.isNotEmpty && pickerSellersList.isNotEmpty) {
      return;
    }
    pickerPartnersLoading(true);
    try {
      final customers = await allCustomersSellersUsecase.call(
        endPoint: EndPoints.all_customers,
      );
      pickerCustomersList.assignAll(customers);
      final sellers = await allCustomersSellersUsecase.call(
        endPoint: EndPoints.all_sellers,
      );
      pickerSellersList.assignAll(sellers);
    } finally {
      pickerPartnersLoading(false);
    }
  }

  void setPickerPartnerTab({required bool isCustomer}) {
    pickerPartnerIsCustomer.value = isCustomer;
    pickerSelectedPartner.value = null;
    _clearPaymentBuyer();
    getAllProducts().then(
      (_) => refreshCartPricesForPartner().then((_) => bumpCartRevision()),
    );
  }

  Future<void> onPickerPartnerSelected(SellerModel? partner) async {
    if (partner == null) {
      await clearPickerPartner();
      return;
    }
    pickerSelectedPartner.value = partner;
    final isCustomer = pickerPartnerIsCustomer.value;
    if (isCustomer) {
      applyBuyerFromPayment({
        'buyer_type': 'customer',
        'buyer_id': partner.id.toString(),
        'buyer_name': partner.name,
      });
    } else {
      applyBuyerFromPayment({
        'buyer_type': 'seller',
        'seller_id': partner.id.toString(),
        'buyer_name': partner.name,
      });
    }
    await getAllProducts();
    await refreshCartPricesForPartner();
    bumpCartRevision();
  }

  Future<void> clearPickerPartner() async {
    pickerSelectedPartner.value = null;
    _clearPaymentBuyer();
    await getAllProducts();
    await refreshCartPricesForPartner();
    bumpCartRevision();
  }

  Future<void> openAddPickerPartner(bool isSeller) async {
    final isCustomer = !isSeller;
    final result = await showQuickPartnerDialog(isCustomer: isCustomer);
    if (result == null) return;
    (isCustomer ? pickerCustomersList : pickerSellersList)
        .insert(0, result.partner);
    pickerPartnerIsCustomer.value = isCustomer;
    await onPickerPartnerSelected(result.partner);
    applyQuickPartnerAddress(result);
  }

  void applyQuickPartnerAddress(QuickPartnerResult result) {
    final orders = SalesOrderStockContext.controller;
    if (orders == null) return;
    orders.clearPartnerAddress();
    orders.partnerAddresses.clear();
    orders.customerNameController.text = result.partner.name;
    orders.customerPhoneController.text = result.partner.phone;
    final address = result.address;
    if (address != null) {
      orders.partnerAddresses.add(address);
      orders.selectPartnerAddress(address, parcelPrice: totalCost.value);
    }
  }

  final RxBool pickerQuickAddLoading = false.obs;

  /// إضافة سريعة لزبون/تاجر من شاشة اختيار الطرف، ثم اختياره مباشرة.
  /// تُعيد true عند النجاح.
  Future<bool> quickAddPartner({
    required String name,
    required String phone,
    required bool isCustomer,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return false;

    final formattedPhone =
        phone.trim().isEmpty ? '' : PhoneFormatHelper.forApi(phone);

    pickerQuickAddLoading(true);
    try {
      final datasource = Get.find<GeneralDataListDatasource>();
      final response = await datasource.addPerson(
        data: AddPersonEntity(
          isEdit: false,
          name: trimmedName,
          personType: isCustomer ? 'customer' : 'seller',
          customerCategory: isCustomer ? 'retail' : 'wholesale',
          phone: formattedPhone,
          subPhone: '',
          address: '',
          jobTitle: '',
          facebookUsername: '',
          facebookLink: '',
          instagramUsername: '',
          instagramLink: '',
          relatedPeople: '',
          relativePhone: '',
          relativeJobTitle: '',
          workAddress: '',
          iDImage: const [],
          licenseImage: const [],
        ),
        customerId: '',
        sellerId: '',
      );

      if (response is Map && response['status'] == 'success') {
        final newId = isCustomer
            ? (response['customer_id'] as num?)?.toInt()
            : (response['seller_id'] as num?)?.toInt();
        if (newId == null) {
          _showQuickAddError('tryAgain'.tr);
          return false;
        }

        final model = SellerModel(
          id: newId,
          name: trimmedName,
          phone: formattedPhone,
        );
        pickerPartnerIsCustomer.value = isCustomer;
        if (isCustomer) {
          pickerCustomersList.insert(0, model);
        } else {
          pickerSellersList.insert(0, model);
        }
        await onPickerPartnerSelected(model);

        AppSuccessNotice.show(
          title: 'success'.tr,
          message: response['message']?.toString() ?? 'success'.tr,
        );
        return true;
      }

      _showQuickAddError(_extractQuickAddError(response));
      return false;
    } on ServerException catch (e) {
      _showQuickAddError(e.errorModel.errorMessage);
      return false;
    } catch (_) {
      _showQuickAddError('tryAgain'.tr);
      return false;
    } finally {
      pickerQuickAddLoading(false);
    }
  }

  Future<void> applyWhatsAppCommerceDraft(Map<String, dynamic> draft) async {
    final customerData = draft['customer'];
    final rawItems = draft['items'];
    if (customerData is! Map || rawItems is! List || rawItems.isEmpty) {
      throw StateError('مسودة سلة واتساب غير مكتملة.');
    }

    await ensurePickerPartnersLoaded();
    final customer = Map<String, dynamic>.from(customerData);
    final customerId = int.tryParse(customer['id']?.toString() ?? '');
    if (customerId == null) {
      throw StateError('تعذر تحديد زبون سلة واتساب.');
    }
    var partner = pickerCustomersList.firstWhereOrNull(
      (item) => item.id == customerId,
    );
    partner ??= SellerModel(
      id: customerId,
      name: customer['name']?.toString() ?? 'زبون واتساب',
      phone: customer['phone']?.toString() ?? '',
    );
    if (!pickerCustomersList.any((item) => item.id == customerId)) {
      pickerCustomersList.insert(0, partner);
    }
    pickerPartnerIsCustomer.value = true;
    await onPickerPartnerSelected(partner);

    clearCartLines(deferDispose: false);
    for (final rawItem in rawItems) {
      if (rawItem is! Map) continue;
      final item = Map<String, dynamic>.from(rawItem);
      final productId = item['product_id']?.toString() ?? '';
      final quantity = int.tryParse(item['quantity']?.toString() ?? '') ?? 0;
      final stock = int.tryParse(item['stock']?.toString() ?? '') ?? 0;
      if (productId.isEmpty || quantity <= 0 || stock <= 0) continue;
      final price = double.tryParse(item['unit_price']?.toString() ?? '') ?? 0;
      addCartLine(InstantSaleCartLine(
        productId: productId,
        productName: item['product_name']?.toString() ?? 'منتج',
        imageUrl: item['image']?.toString() ?? '',
        stock: stock,
        sizeColorId: item['size_color_id']?.toString(),
        sizeId: item['size_id']?.toString(),
        sizeLabel: item['size_label']?.toString(),
        colorLabel: item['color_label']?.toString(),
        initialQuantity: quantity.toString(),
        initialPrice: _formatUnitPrice(price),
      ));
    }
    if (cartLines.isEmpty) {
      throw StateError('منتجات السلة غير متوفرة حالياً.');
    }
    syncCartToItems();
    calculateGrandTotal();
    bumpCartRevision();
  }

  String _extractQuickAddError(dynamic response) {
    if (response is Map) {
      final errors = response['errors'];
      if (errors is Map) {
        final buffer = StringBuffer();
        errors.forEach((key, value) {
          if (value is List && value.isNotEmpty) {
            buffer.writeln('- ${value.first}');
          }
        });
        final text = buffer.toString().trim();
        if (text.isNotEmpty) return text;
      }
      final message = response['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return 'tryAgain'.tr;
  }

  void _showQuickAddError(String message) {
    AppFailureNotice.show(
      title: 'error'.tr,
      message: message,
    );
  }

  void syncPickerPartnerFromPayment() {
    if (_paymentSellerId != null && _paymentSellerId!.isNotEmpty) {
      pickerPartnerIsCustomer.value = false;
      var match = pickerSellersList.firstWhereOrNull(
        (e) => e.id.toString() == _paymentSellerId,
      );
      final id = int.tryParse(_paymentSellerId!);
      if (match == null && id != null) {
        match = SellerModel(
          id: id,
          name: _paymentBuyerName?.trim().isNotEmpty == true
              ? _paymentBuyerName!.trim()
              : '#$id',
          phone: '',
        );
        pickerSellersList.insert(0, match);
      }
      pickerSelectedPartner.value = match;
      _syncPickerPartnerObservables();
      return;
    }
    if (_paymentBuyerId != null && _paymentBuyerId!.isNotEmpty) {
      pickerPartnerIsCustomer.value = true;
      var match = pickerCustomersList.firstWhereOrNull(
        (e) => e.id.toString() == _paymentBuyerId,
      );
      final id = int.tryParse(_paymentBuyerId!);
      if (match == null && id != null) {
        match = SellerModel(
          id: id,
          name: _paymentBuyerName?.trim().isNotEmpty == true
              ? _paymentBuyerName!.trim()
              : '#$id',
          phone: '',
        );
        pickerCustomersList.insert(0, match);
      }
      pickerSelectedPartner.value = match;
      _syncPickerPartnerObservables();
      return;
    }
    pickerSelectedPartner.value = null;
    _syncPickerPartnerObservables();
  }

  void resolvePartnerFromOrderSnapshot({
    String? partnerType,
    int? partnerId,
    int? customerId,
    String? name,
    String? phone,
  }) {
    SellerModel? match;

    final exactType = partnerType == 'seller'
        ? 'seller'
        : partnerType == 'customer' || customerId != null
            ? 'customer'
            : null;
    final exactId = partnerId ?? customerId;
    if (exactType != null && exactId != null) {
      final isCustomer = exactType == 'customer';
      final partners = isCustomer ? pickerCustomersList : pickerSellersList;
      match = partners.firstWhereOrNull((e) => e.id == exactId);
      match ??= SellerModel(
        id: exactId,
        name: name?.trim().isNotEmpty == true ? name!.trim() : '#$exactId',
        phone: phone ?? '',
      );
      if (!partners.any((e) => e.id == exactId)) {
        partners.insert(0, match);
      }
      pickerPartnerIsCustomer.value = isCustomer;
      pickerSelectedPartner.value = match;
      _paymentBuyerType = exactType;
      _paymentBuyerId = isCustomer ? exactId.toString() : null;
      _paymentSellerId = isCustomer ? null : exactId.toString();
      _paymentBuyerName = match.name;
      _syncPickerPartnerObservables();
      return;
    }

    if (customerId != null) {
      pickerPartnerIsCustomer.value = true;
      match = pickerCustomersList.firstWhereOrNull((e) => e.id == customerId);
    }

    final normalizedPhone = _normalizePhone(phone);
    if (match == null && normalizedPhone.isNotEmpty) {
      match = pickerCustomersList.firstWhereOrNull(
        (e) => _normalizePhone(e.phone) == normalizedPhone,
      );
      match ??= pickerSellersList.firstWhereOrNull(
        (e) => _normalizePhone(e.phone) == normalizedPhone,
      );
    }

    final trimmedName = name?.trim() ?? '';
    if (match == null && trimmedName.isNotEmpty) {
      match = pickerCustomersList.firstWhereOrNull(
        (e) => e.name.trim() == trimmedName,
      );
      match ??= pickerSellersList.firstWhereOrNull(
        (e) => e.name.trim() == trimmedName,
      );
    }

    if (match == null) return;

    final isCustomer = pickerCustomersList.any((e) => e.id == match!.id);
    pickerPartnerIsCustomer.value = isCustomer;
    pickerSelectedPartner.value = match;
    if (isCustomer) {
      _paymentBuyerType = 'customer';
      _paymentBuyerId = match.id.toString();
      _paymentSellerId = null;
    } else {
      _paymentBuyerType = 'seller';
      _paymentSellerId = match.id.toString();
      _paymentBuyerId = null;
    }
    _paymentBuyerName = match.name;
    _syncPickerPartnerObservables();
  }

  String _normalizePhone(String? phone) {
    if (phone == null) return '';
    return phone.replaceAll(RegExp(r'\D'), '');
  }

  Future<CustomerProductPriceHistory?> fetchLinePriceHistory({
    required String productId,
    String? sizeColorId,
    int limit = 5,
  }) async {
    try {
      if (hasPickerPartner) {
        return await getCustomerProductPriceHistoryUsecase.call(
          personType: pickerPersonType,
          personId: pickerPersonId,
          productId: productId,
          sizeColorId: sizeColorId,
          limit: limit,
        );
      }
      return await getCustomerProductPriceHistoryUsecase.call(
        productId: productId,
        sizeColorId: sizeColorId,
        limit: limit,
      );
    } catch (_) {
      return null;
    }
  }

  bool get isWholesalePartner =>
      hasPickerPartner && pickerPersonType == 'seller';

  double catalogUnitPriceForProduct(
    ProductModel product, {
    int quantity = 1,
    double? variantRetailPrice,
    double? variantWholesalePrice,
  }) {
    final tierPrice = product.tierPriceForQuantity(quantity);
    if (tierPrice != null && tierPrice > 0) {
      return tierPrice;
    }
    if (product.hasCustomPrice &&
        product.customPrice != null &&
        product.customPrice! > 0) {
      return product.customPrice!;
    }
    if (isWholesalePartner) {
      final wholesale =
          (variantWholesalePrice != null && variantWholesalePrice > 0)
              ? variantWholesalePrice
              : product.wholesalePrice;
      return wholesale > 0 ? wholesale : 0;
    }
    final retail = (variantRetailPrice != null && variantRetailPrice > 0)
        ? variantRetailPrice
        : product.unitPrice;
    return retail > 0 ? retail : 0;
  }

  String displayPriceLabelForProduct(
    ProductModel product, {
    String? cartLinePrice,
    double? variantRetailPrice,
    double? variantWholesalePrice,
  }) {
    if (cartLinePrice != null && cartLinePrice.trim().isNotEmpty) {
      final parsed = SalesAmountFormat.parse(cartLinePrice);
      if (parsed > 0) return SalesAmountFormat.displayShekel(parsed);
    }
    final unit = catalogUnitPriceForProduct(
      product,
      quantity: 1,
      variantRetailPrice: variantRetailPrice,
      variantWholesalePrice: variantWholesalePrice,
    );
    if (unit > 0) return SalesAmountFormat.displayShekel(unit);
    return isWholesalePartner
        ? 'instantSaleNoWholesalePrice'.tr
        : 'instantSaleNoRetailPrice'.tr;
  }

  double? variantRetailPriceForLine({
    required ProductModel product,
    String? sizeColorId,
  }) {
    if (sizeColorId == null || sizeColorId.isEmpty) return null;
    for (final size in product.sizes) {
      for (final color in size.colorSizes) {
        if (color.id == sizeColorId) return color.normailPrice;
      }
    }
    return null;
  }

  double? variantWholesalePriceForLine({
    required ProductModel product,
    String? sizeColorId,
  }) {
    if (sizeColorId == null || sizeColorId.isEmpty) return null;
    for (final size in product.sizes) {
      for (final color in size.colorSizes) {
        if (color.id == sizeColorId) return color.wholesalePrice;
      }
    }
    return null;
  }

  Future<void> _refreshTierPriceForCartLine(InstantSaleCartLine line) async {
    if (line.isDisposed || line.isBonus) return;
    final product = productById(line.productId);
    if (product == null || product.priceTiers.isEmpty) return;
    final quantity = int.tryParse(line.quantityText) ?? 1;
    final price = await resolveDefaultUnitPrice(
      product,
      quantity: quantity,
      sizeColorId: line.sizeColorId,
      variantRetailPrice: variantRetailPriceForLine(
        product: product,
        sizeColorId: line.sizeColorId,
      ),
      variantWholesalePrice: variantWholesalePriceForLine(
        product: product,
        sizeColorId: line.sizeColorId,
      ),
    );
    if (line.isDisposed || line.isBonus || price == null || price.isEmpty) {
      return;
    }
    if (line.priceController.text.trim() == price) return;
    line.priceController.text = price;
    line.recalculateTotal();
    calculateGrandTotal();
    syncCartToItems();
  }

  Future<void> refreshCartPricesForPartner() async {
    if (cartLines.isEmpty) return;
    for (final line in cartLines) {
      if (line.isDisposed || line.isBonus) continue;
      final product = productById(line.productId);
      if (product == null) continue;
      final price = await resolveDefaultUnitPrice(
        product,
        quantity: int.tryParse(line.quantityText) ?? 1,
        sizeColorId: line.sizeColorId,
        variantRetailPrice: variantRetailPriceForLine(
          product: product,
          sizeColorId: line.sizeColorId,
        ),
        variantWholesalePrice: variantWholesalePriceForLine(
          product: product,
          sizeColorId: line.sizeColorId,
        ),
      );
      if (!line.isDisposed &&
          !line.isBonus &&
          price != null &&
          price.isNotEmpty) {
        line.priceController.text = price;
        line.recalculateTotal();
      }
    }
    calculateGrandTotal();
    syncCartToItems();
    bumpCartRevision();
  }

  Future<void> promptProductQuantity(
    BuildContext context,
    ProductModel product,
  ) async {
    if (product.hasVariants && product.sizes.isNotEmpty) return;

    final resolved = productById(product.id) ?? product;
    final stock = int.tryParse(resolved.stock) ?? 0;

    final idx = _paidCartIndexForProduct(product.id);
    final current =
        idx >= 0 ? (int.tryParse(cartLines[idx].quantityText) ?? 1) : 1;

    final result = await showInstantSaleQuantityDialog(
      context,
      initialQuantity: current,
      maxQuantity: 999999,
      stockHint: isAdjustmentInstantSale
          ? 'adjustmentSaleNoStockCheck'.tr
          : SalesOrderStockContext.controller?.stockHintForProduct(resolved.id),
    );
    if (result == null) return;

    if (!await confirmInstantSaleNegativeStockIfNeeded(
      productName: resolved.nameAr,
      stock: stock,
      requestedQty: result + _bonusQuantityForVariant(resolved.id, null),
    )) {
      return;
    }

    if (!await _confirmSalesOrderReservedStock(
      product: resolved,
      requestedQty: result,
    )) {
      return;
    }

    if (idx < 0) {
      final priced = await ensureProductPricesForPicker(resolved);
      if (priced == null) return;

      final unitPrice = await resolveDefaultUnitPrice(
        priced,
        quantity: result,
      );
      addCartLine(
        InstantSaleCartLine.fromProduct(
          priced,
          quantity: result.toString(),
          unitPrice: unitPrice,
        ),
      );
      bumpCartRevision();
      return;
    }

    setCartLineQuantity(idx, result);
  }

  void setProductCartQuantity(String productId, int qty) {
    final idx = _paidCartIndexForProduct(productId);
    if (idx < 0) return;
    setCartLineQuantity(idx, qty);
  }

  Future<String?> resolveDefaultUnitPrice(
    ProductModel product, {
    int quantity = 1,
    String? sizeColorId,
    double? variantRetailPrice,
    double? variantWholesalePrice,
  }) async {
    final hasPartner = hasPickerPartner;
    final isSeller = hasPartner && pickerPersonType == 'seller';

    final tierPrice = product.tierPriceForQuantity(quantity);
    if (tierPrice != null && tierPrice > 0) {
      return _formatUnitPrice(tierPrice);
    }

    if (product.hasCustomPrice &&
        product.customPrice != null &&
        product.customPrice! > 0) {
      return _formatUnitPrice(product.customPrice!);
    }

    if (isSeller) {
      final wholesale =
          (variantWholesalePrice != null && variantWholesalePrice > 0)
              ? variantWholesalePrice
              : product.wholesalePrice;
      if (wholesale > 0) return _formatUnitPrice(wholesale);
      return null;
    } else {
      final retail = (variantRetailPrice != null && variantRetailPrice > 0)
          ? variantRetailPrice
          : product.unitPrice;
      if (retail > 0) return _formatUnitPrice(retail);
      return null;
    }
  }

  void resetInstantSaleForm({bool renewFormKey = true}) {
    lammahCash = null;
    clearActiveSuspendedSale();
    noteController.clear();
    clearInstantSaleNotes(dispose: false);
    totalCostController.clear();
    discountController.clear();
    totalController.clear();
    isPackageSale.value = false;
    selectedPackageId.value = null;
    packageLineTotal.value = 0;
    clearPickerLocationFilterOnReset();
    clearCartLines(deferDispose: false);
    for (final e in items) {
      e.quantityController.clear();
      e.priceController.clear();
      e.selectedItem.value = '';
    }
    while (items.length > 1) {
      items.removeLast();
    }
    totalCost.value = 0.0;
    instantSalePaidAmount.value = 0;
    _instantSalePaymentAmountTouched = false;
    pickerPartnerIsCustomer.value = true;
    _clearPaymentBuyer();
    if (renewFormKey) {
      _renewInstantSaleFormKey();
    }
    bumpCartRevision();
  }

  void clearCartLines({bool deferDispose = true}) {
    final oldLines = List<InstantSaleCartLine>.from(cartLines);
    cartLines.clear();
    _syncCartLineTotalWorkers();
    bumpCartRevision();

    void disposeLines() {
      for (final line in oldLines) {
        line.dispose();
      }
    }

    if (deferDispose) {
      WidgetsBinding.instance.addPostFrameCallback((_) => disposeLines());
    } else {
      disposeLines();
    }
  }

  void addCartLine(InstantSaleCartLine line) {
    final existingIndex = cartLines.indexWhere(
      (existing) =>
          !existing.isDisposed &&
          existing.isBonus == line.isBonus &&
          existing.cartLineKey == line.cartLineKey,
    );
    if (existingIndex >= 0) {
      final existing = cartLines[existingIndex];
      final existingQty = int.tryParse(existing.quantityText) ?? 0;
      final incomingQty = int.tryParse(line.quantityText) ?? 0;
      final nextQty = existingQty + (incomingQty > 0 ? incomingQty : 1);
      existing.quantityController.text = nextQty.toString();
      _refreshTierPriceForCartLine(existing);
      if (existing.priceText.trim().isEmpty &&
          line.priceText.trim().isNotEmpty) {
        existing.priceController.text = line.priceText;
      }
      existing.recalculateTotal();
      WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
      calculateGrandTotal();
      bumpCartRevision();
      return;
    }

    cartLines.add(line);
    calculateGrandTotal();
    bumpCartRevision();
  }

  bool get canMarkInstantSaleBonus =>
      !isAdjustmentInstantSale && !maintenancePickerFlow.value;

  void setCartLineBonus(int index, bool isBonus) {
    if (!canMarkInstantSaleBonus || index < 0 || index >= cartLines.length) {
      return;
    }
    final line = cartLines[index];
    line.isBonus = isBonus;
    line.recalculateTotal();
    calculateGrandTotal();
    if (!hasSelectedPackage) syncCartToItems();
    bumpCartRevision();
  }

  void setCartLinePrice(int index, String price) {
    if (index < 0 || index >= cartLines.length) return;
    final line = cartLines[index];
    if (line.isBonus) return;
    line.priceController.text = price;
    line.recalculateTotal();
    calculateGrandTotal();
    syncCartToItems();
    bumpCartRevision();
  }

  void applyHistoricalPriceToCartLine(int index, double price) {
    setCartLinePrice(index, _formatUnitPrice(price));
  }

  void updateCartLine(int index, InstantSaleCartLine line) {
    if (index < 0 || index >= cartLines.length) return;
    final old = cartLines[index];
    cartLines[index] = line;
    calculateGrandTotal();
    bumpCartRevision();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void removeCartLine(int index) {
    if (index < 0 || index >= cartLines.length) return;
    final old = cartLines.removeAt(index);
    syncCartToItems();
    calculateGrandTotal();
    bumpCartRevision();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void syncCartToItems() {
    // The first item holds the package, while cartLines holds extra products.
    if (hasSelectedPackage) return;
    while (items.length > 1) {
      items.removeLast();
    }
    if (cartLines.isEmpty) {
      items.first.selectedItem.value = '';
      items.first.quantityController.clear();
      items.first.priceController.clear();
      return;
    }
    for (var i = 0; i < cartLines.length; i++) {
      final line = cartLines[i];
      final ItemModel item;
      if (i == 0) {
        item = items.first;
      } else {
        item = ItemModel();
        items.add(item);
      }
      item.selectedItem.value = line.productId;
      item.quantityController.text = line.quantityText;
      item.priceController.text = line.priceText;
      item.selectedCustomersSellers.value = line.isProjectSale.value;
      item.selectedValue.value = line.projectId.value;
      item.recalculateTotal();
    }
  }

  PaymentController? get _instantSalePayment {
    if (!Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
      return null;
    }
    return Get.find<PaymentController>(tag: kInstantSalePaymentTag);
  }

  static void _releaseInstantSalePaymentController() {
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
        Get.delete<PaymentController>(tag: kInstantSalePaymentTag);
      }
    });
  }

  /// إغلاق شاشة الدفع ثم اختيار المنتجات قبل تفريغ السلة (تجنّب disposed controllers).
  Future<void> _leaveInstantSaleFlow() async {
    const saleRoutes = {
      AppRoutes.NEWINSTANTSALESCREEN,
      AppRoutes.INSTANTSALEPRODUCTPICKER,
      AppRoutes.NEWADJUSTMENTSALESCREEN,
      AppRoutes.ADJUSTMENTSALEPRODUCTPICKER,
    };
    var guard = 0;
    while (guard < 4 && saleRoutes.contains(Get.currentRoute)) {
      Get.back();
      guard++;
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  /// يملأ المبلغ النقدي من الإجمالي فقط إذا الحقل فارغ (لا يمسح صفراً أدخله المستخدم).
  void refreshInstantSalePaymentSummary() {
    final payment = _instantSalePayment;
    if (payment == null) {
      instantSalePaidAmount.value = 0;
      return;
    }
    instantSalePaidAmount.value =
        SalesAmountFormat.parse(payment.cashValueController.text);
  }

  /// Same as [refreshInstantSalePaymentSummary] but for flows using a custom payment controller tag
  /// (e.g. sales orders checkout uses `kSalesOrderPaymentTag`).
  void refreshInstantSalePaymentSummaryForTag(String paymentTag) {
    if (!Get.isRegistered<PaymentController>(tag: paymentTag)) {
      instantSalePaidAmount.value = 0;
      return;
    }
    final payment = Get.find<PaymentController>(tag: paymentTag);
    instantSalePaidAmount.value =
        SalesAmountFormat.parse(payment.cashValueController.text);
  }

  void syncPaymentCashFromTotal({bool onlyIfCashEmpty = false}) {
    if (isAdjustmentInstantSale) {
      instantSalePaidAmount.value = 0;
      return;
    }
    final payment = _instantSalePayment;
    if (payment == null) return;

    final current = payment.cashValueController.text.trim();
    final currentAmount = SalesAmountFormat.parse(current);
    final exceedsInvoiceTotal = currentAmount > totalCost.value + 0.0001;
    if (isClosedDayAdministrativeCorrection &&
        _instantSalePaymentAmountTouched) {
      payment.instantSaleBoxLogNote = buildInstantSalePaymentBoxNote();
      refreshInstantSalePaymentSummary();
      return;
    }
    if ((_instantSalePaymentAmountTouched && !exceedsInvoiceTotal) ||
        (onlyIfCashEmpty && current.isNotEmpty && !exceedsInvoiceTotal)) {
      payment.instantSaleBoxLogNote = buildInstantSalePaymentBoxNote();
      refreshInstantSalePaymentSummary();
      return;
    }

    payment.cashValueController.text =
        SalesAmountFormat.display(totalCost.value);
    payment.instantSaleBoxLogNote = buildInstantSalePaymentBoxNote();
    refreshInstantSalePaymentSummary();
  }

  void markInstantSalePaymentAmountTouched() {
    _instantSalePaymentAmountTouched = true;
    refreshInstantSalePaymentSummary();
  }

  bool _validateInstantSaleRemainingBuyer(PaymentController payment) {
    final paidAmount = isAdjustmentInstantSale
        ? 0.0
        : SalesAmountFormat.parse(payment.cashValueController.text);
    final remaining = (totalCost.value - paidAmount).clamp(0, double.infinity);
    final hasPartner = payment.partnerIdController.text.trim().isNotEmpty;

    if (remaining <= 0.0001 || hasPartner) {
      return true;
    }

    AppFailureNotice.show(
      title: 'error'.tr,
      message: 'عند وجود مبلغ باقي يجب اختيار زبون أو تاجر.',
    );
    return false;
  }

  /// Single step: قبض then create instant sale.
  Future<void> submitInstantSaleWithPayment(BuildContext context) async {
    if (_instantSaleSubmitInFlight) {
      _instantSaleDebug('submit ignored because another submit is running');
      return;
    }

    _instantSaleSubmitInFlight = true;
    try {
      await _settleAutoSuspendBeforeSubmit();
      _instantSaleDebug('submit with payment requested', {
        'hasPackage': hasSelectedPackage,
        'cartLines': cartLines.length,
        'items': items.length,
        'activeSuspendedSaleId': activeSuspendedSaleId.value,
        'activeEditInstantSaleId': activeEditInstantSaleId.value,
        'saleKind': currentInstantSaleKind,
        'totalCost': totalCost.value,
      });
      if (!(instantSaleFormKey.currentState?.validate() ?? false)) return;

      final hasPackage = hasSelectedPackage;
      final hasProducts = cartLines.isNotEmpty;

      if (!hasPackage && !hasProducts) {
        AppFailureNotice.show(
          title: 'error'.tr,
          message: 'instantSaleCartEmpty'.tr,
        );
        return;
      }

      if (hasPackage) {
        final qtyError = validatePackageSaleQuantity(
          items.first.quantityController.text,
        );
        if (qtyError != null && !isAdjustmentInstantSale) {
          AppFailureNotice.show(
            title: 'error'.tr,
            message: qtyError,
          );
          return;
        }
      }

      if (hasProducts && !hasPackage) {
        syncCartToItems();
      }

      if (!isAdjustmentInstantSale &&
          !await ensureInstantSaleCanBeFinalized()) {
        return;
      }

      final payment = _instantSalePayment;
      if (payment == null) return;
      if (!_validateInstantSaleRemainingBuyer(payment)) return;

      payment.instantSaleBoxLogNote = buildInstantSalePaymentBoxNote();

      isLoading(true);
      if (isAdjustmentInstantSale) {
        final buyer = payment.buildInstantSaleBuyerPayload();
        buyer.remove('payment_box_id');
        buyer.remove('payment_box_name');
        buyer['payment_box_value'] = '0';
        applyBuyerFromPayment(buyer);
        // ignore: use_build_context_synchronously
        await addInstantSale(context, previousDayWarningConfirmed: true);
        return;
      }

      final rawPaidText = payment.cashValueController.text;
      final paidAmount = SalesAmountFormat.parse(
        rawPaidText,
      );
      if (paidAmount > totalCost.value + 0.0001) {
        AppFailureNotice.show(
          title: 'error'.tr,
          message: 'instantSalePaidExceedsTotal'.tr,
        );
        return;
      }
      _instantSaleEditZeroDebug(
        'before payment decision',
        {
          'activeEditInstantSaleId': activeEditInstantSaleId.value,
          'activeSuspendedSaleId': activeSuspendedSaleId.value,
          'rawPaidText': rawPaidText,
          'parsedPaidAmount': paidAmount,
          'totalCost': totalCost.value,
          'paymentBoxId': payment.boxIdController.text,
          'paymentBoxCash': payment.cashValueController.text,
        },
      );
      // DRB posts the receipt with the invoice under one operation ID.
      if (PlatformRuntime.installed ||
          activeSuspendedSaleId.value != null ||
          isClosedDayAdministrativeCorrection ||
          paidAmount <= 0.0001) {
        final buyer = payment.buildInstantSaleBuyerPayload();
        if (isClosedDayAdministrativeCorrection) {
          buyer['payment_box_value'] =
              SalesAmountFormat.parse(rawPaidText).toString();
        }
        _instantSaleEditZeroDebug(
          'skip pre-receive and save invoice directly',
          {
            'activeEditInstantSaleId': activeEditInstantSaleId.value,
            'activeSuspendedSaleId': activeSuspendedSaleId.value,
            'paidAmount': paidAmount,
            'buyer': buyer,
          },
        );
        _instantSaleDebug('payment payload without pre-receive', {
          'activeSuspendedSaleId': activeSuspendedSaleId.value,
          'activeEditInstantSaleId': activeEditInstantSaleId.value,
          'paidAmount': paidAmount,
          'buyer': buyer,
        });
        applyBuyerFromPayment(buyer);
        _instantSaleEditZeroDebug(
          'after applyBuyerFromPayment',
          {
            'activeEditInstantSaleId': activeEditInstantSaleId.value,
            'paymentBuyerType': _paymentBuyerType,
            'paymentBuyerId': _paymentBuyerId,
            'paymentSellerId': _paymentSellerId,
            'paymentBoxId': _paymentBoxId,
            'paymentBoxName': _paymentBoxName,
            'paymentBoxValue': _paymentBoxValue,
          },
        );
        // ignore: use_build_context_synchronously
        await addInstantSale(context, previousDayWarningConfirmed: true);
        return;
      }

      // ignore: use_build_context_synchronously
      final buyer = await payment.submitReceiveForInstantSale(context);
      _instantSaleDebug('payment result', buyer);
      if (buyer == null) return;

      applyBuyerFromPayment(buyer);
      // ignore: use_build_context_synchronously
      await addInstantSale(context, previousDayWarningConfirmed: true);
    } finally {
      _instantSaleSubmitInFlight = false;
      isLoading(false);
    }
  }

  Future<void> loadOfferPackagesForSale() async {
    try {
      final ds = Get.find<SalesDatasource>();
      final list = await ds.getOfferPackagesForSale();
      offerPackagesForSale.assignAll(list);
      _syncSelectedOfferPackageAfterReload(list);
    } catch (_) {
      offerPackagesForSale.clear();
    }
  }

  /// تحديث شاشة إدارة الباكيجات إن كانت مفتوحة في الذاكرة.
  Future<void> refreshOfferPackagesInventoryIfOpen() async {
    if (Get.isRegistered<OfferPackagesController>()) {
      await Get.find<OfferPackagesController>().loadPackages();
    }
  }

  void _syncSelectedOfferPackageAfterReload(List<OfferPackageModel> list) {
    final selectedId = selectedPackageId.value;
    if (selectedId == null) {
      return;
    }

    final pkg = list.firstWhereOrNull((p) => p.id == selectedId);
    if (pkg == null) {
      selectedPackageId.value = null;
      items.first.priceController.clear();
      items.first.quantityController.text = '1';
    } else {
      items.first.priceController.text = _formatUnitPrice(pkg.price);
    }
    calculateGrandTotal();
  }

  void setPackageSaleMode(bool value) {
    isPackageSale.value = value;
    if (value) {
      while (items.length > 1) {
        items.removeLast();
      }
      items.first.selectedItem.value = '';
      loadOfferPackagesForSale();
    } else {
      selectedPackageId.value = null;
    }
    calculateGrandTotal();
  }

  OfferPackageModel? get selectedOfferPackage => offerPackagesForSale
      .firstWhereOrNull((p) => p.id == selectedPackageId.value);

  void onOfferPackageSelected(OfferPackageModel? pkg) {
    if (pkg == null) {
      selectedPackageId.value = null;
      items.first.priceController.clear();
      items.first.quantityController.text = '1';
      calculateGrandTotal();
      return;
    }
    selectedPackageId.value = pkg.id;
    items.first.priceController.text = _formatUnitPrice(pkg.price);
    items.first.quantityController.text = '1';
    calculateGrandTotal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      instantSaleFormKey.currentState?.validate();
    });
  }

  String _formatUnitPrice(double price) {
    if (price == price.roundToDouble()) {
      return price.toInt().toString();
    }
    return price.toStringAsFixed(2);
  }

  /// رسالة تحقق واضحة لكمية بيع الباكيج (تُستخدم في نموذج البيع الفوري).
  String? validatePackageSaleQuantity(String? value) {
    final pkg = selectedOfferPackage;
    if (pkg == null) {
      return 'packageSelectFirst'.tr;
    }

    final raw = value?.trim() ?? '';
    if (raw.isEmpty) {
      return 'packageSaleQtyRequired'.tr;
    }

    final qty = int.tryParse(raw);
    if (qty == null) {
      return 'packageSaleQtyInvalid'.tr;
    }
    if (qty < 1) {
      return 'packageSaleQtyRequired'.tr;
    }

    final max = pkg.maxSellableQuantity;
    if (max < 1) {
      return 'packageNotAvailableForSale'.tr;
    }
    if (qty > max) {
      return 'packageQtyExceedsAvailable'.trParams({
        'qty': '$qty',
        'max': '$max',
      });
    }
    return null;
  }

  String? packageSaleQuantityHelperText() {
    final pkg = selectedOfferPackage;
    if (pkg == null) {
      return null;
    }
    final max = pkg.maxSellableQuantity;
    if (max < 1) {
      return 'packageNotAvailableForSale'.tr;
    }
    return 'packageSaleMaxAvailable'.trParams({'max': '$max'});
  }

  void addItem() {
    ItemModel newItem = ItemModel();
    newItem.total.listen((_) => calculateGrandTotal());
    items.add(newItem);
    listKey.currentState?.insertItem(
      items.length - 1,
      duration: const Duration(milliseconds: 300),
    );
  }

  void removeItem(int index) {
    if (items.length > 1) {
      items.removeAt(index);
    }
    calculateGrandTotal();
  }

  final RxDouble totalCost = 0.0.obs;
  final RxDouble instantSalePaidAmount = 0.0.obs;
  bool _instantSalePaymentAmountTouched = false;

  double get instantSaleRemainingAmount =>
      (totalCost.value - instantSalePaidAmount.value).clamp(0, double.infinity);
  final RxDouble packageLineTotal = 0.0.obs;
  final Map<InstantSaleCartLine, Worker> _cartLineTotalWorkers = {};

  void _syncCartLineTotalWorkers() {
    final activeLines = cartLines.where((line) => !line.isDisposed).toSet();
    for (final line in _cartLineTotalWorkers.keys.toList()) {
      if (!activeLines.contains(line)) {
        _cartLineTotalWorkers.remove(line)?.dispose();
      }
    }
    for (final line in activeLines) {
      _cartLineTotalWorkers.putIfAbsent(
        line,
        () => ever(line.lineTotal, (_) {
          if (!_controllerDisposed) calculateGrandTotal();
        }),
      );
    }
  }

  void calculateGrandTotal() {
    // Price and quantity controllers can change outside a field's onChanged.
    // Keep the invoice total in sync with the current cart in every edit flow.
    _syncCartLineTotalWorkers();
    double total = 0;

    if (hasSelectedPackage) {
      final pkg = selectedOfferPackage;
      final unitPrice = pkg?.price ??
          SalesAmountFormat.parse(items.first.priceController.text);
      final qty = SalesAmountFormat.parse(items.first.quantityController.text);
      final lineTotal = unitPrice * qty;
      packageLineTotal.value = lineTotal;
      items.first.syncLineTotal(lineTotal);
      total += lineTotal;
    } else {
      packageLineTotal.value = 0;
    }

    if (cartLines.isNotEmpty) {
      for (final line in cartLines) {
        total += line.lineTotal.value;
      }
    } else if (!hasSelectedPackage) {
      for (final item in items) {
        total += item.total.value;
      }
    }
    final discount = SalesAmountFormat.parse(discountController.text);

    final calculatedTotal = (total - discount + instantSaleNotesTotal)
        .clamp(0, double.infinity)
        .toDouble();
    totalCost.value = calculatedTotal;
    totalController.text = SalesAmountFormat.display(totalCost.value);
    syncPaymentCashFromTotal();
    refreshInstantSalePaymentSummary();
  }

  // متغير للتحكم في قائمة الإضافة
  final RxBool isAddMenuOpen = false.obs;

  late AnimationController animController;
  late Animation<double> opacityAnimation;
  late Animation<double> sizeAnimation;
  Worker? _addMenuAnimationWorker;
  Worker? _itemsTotalWorker;
  bool _controllerDisposed = false;

  void toggleAddMenu() {
    if (_controllerDisposed) return;
    isAddMenuOpen.value = !isAddMenuOpen.value;
  }

  List<Map<String, String>> addList = [
    {
      'title': 'newInstantSale',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.INSTANTSALEPRODUCTPICKER,
      'freshInstantSale': 'true',
    },
    {
      'title': 'فاتورة مرتجع مبيعات',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.SALESRETURNPERSON,
      'salesReturn': 'true',
    },
    {
      'title': 'adjustmentSale',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.ADJUSTMENTSALEPRODUCTPICKER,
      'freshInstantSale': 'true',
      'saleKind': kInstantSaleKindAdjustment,
    },
    {
      'title': 'salesOrderNew',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.NEWSALESORDERSCREEN,
      'freshSalesOrder': 'true',
    },
    {
      'title': 'newCashProfit',
      'icon': AssetsManager.moneyIcon,
      'route': AppRoutes.NEWCASHPROFITSCREEN,
    },
  ];

  // add profit sale
  void clearProfitSaleForm() {
    editingProfitSale.value = null;
    noteController.clear();
    totalCostController.clear();
    profitSaleImage.value = null;
    profitSaleVideo.value = null;
  }

  Future<void> openEditProfitSale(ProfitSale sale) async {
    if (sale.isCancelled) return;
    editingProfitSale.value = sale;
    noteController.text = sale.notes;
    totalCostController.text =
        SalesAmountFormat.display(SalesAmountFormat.parse(sale.totalCost));
    profitSaleImage.value = null;
    profitSaleVideo.value = null;
    await Get.toNamed(AppRoutes.NEWCASHPROFITSCREEN);
  }

  Future<bool> addProfitSale(
    BuildContext context, {
    Map<String, dynamic>? paymentPayload,
    bool previousDayWarningConfirmed = false,
  }) async {
    if (formKey.currentState!.validate()) {
      if (!previousDayWarningConfirmed &&
          !await confirmPreviousDaySaleIfNeeded()) {
        return false;
      }
      isLoading(true);
      final result = await addProfitSaleUsecase.call(
        notes: noteController.text,
        totalCost: totalCostController.text,
        buyerType: paymentPayload?['buyer_type']?.toString(),
        buyerId: paymentPayload?['buyer_id']?.toString(),
        sellerId: paymentPayload?['seller_id']?.toString(),
        buyerName: paymentPayload?['buyer_name']?.toString(),
        paymentBoxId: paymentPayload?['payment_box_id']?.toString(),
        paymentBoxName: paymentPayload?['payment_box_name']?.toString(),
        paymentBoxValue: paymentPayload?['payment_box_value']?.toString(),
        image: profitSaleImage.value,
        video: profitSaleVideo.value,
      );
      final saved = await result.fold<Future<bool>>(
        (failure) {
          String errorMessages = '';
          bool permissionsAdded = false;
          final errors = failure.data?['errors'] as Map<String, dynamic>?;
          if (errors != null) {
            errors.forEach((key, value) {
              if (key.startsWith('permissions')) {
                if (!permissionsAdded) {
                  errorMessages += "Permissions: ${value.first}\n";
                  permissionsAdded = true;
                }
              } else {
                for (var msg in value) {
                  errorMessages += "- $key: $msg\n";
                }
              }
            });
          } else {
            errorMessages = failure.data?['message'] ?? failure.errMessage;
          }
          final serverError = failure.data?['error']?.toString();
          if (serverError != null && serverError.trim().isNotEmpty) {
            errorMessages += '\n$serverError';
          }
          Helpers.showCustomDialogError(
            context: context,
            title: failure.errMessage,
            message: errorMessages,
          );
          return Future.value(false);
        },
        (success) async {
          clearProfitSaleForm();
          await refreshAllSalesData(showLoading: true);
          if (Get.currentRoute == AppRoutes.NEWCASHPROFITSCREEN) {
            Get.back();
          }
          Helpers.showCustomDialogSuccess(
            context: Get.context ?? context,
            title: 'success'.tr,
            message: success,
          );
          return true;
        },
      );
      isLoading(false);
      return saved;
    }
    isLoading(false);
    return false;
  }

  Future<bool> submitProfitSaleWithPayment(BuildContext context) async {
    if (!(formKey.currentState?.validate() ?? false)) return false;
    if (!isEditingProfitSale && !await confirmPreviousDaySaleIfNeeded()) {
      return false;
    }
    if (!context.mounted) return false;
    final submitContext = context;
    if (!Get.isRegistered<PaymentController>(tag: kProfitSalePaymentTag)) {
      return false;
    }

    final payment = Get.find<PaymentController>(tag: kProfitSalePaymentTag);
    final total = SalesAmountFormat.parse(totalCostController.text);
    final paidAmount =
        SalesAmountFormat.parse(payment.cashValueController.text);
    if (paidAmount > total + 0.0001) {
      Helpers.showCustomDialogError(
        context: submitContext,
        title: 'error'.tr,
        message: 'instantSalePaidExceedsTotal'.tr,
      );
      return false;
    }
    payment.instantSaleBoxLogNote =
        'قبض بيع ربحي بقيمة ${totalCostController.text}';

    isLoading(true);
    try {
      final paymentPayload = payment.buildOptionalProfitSalePayload();
      final bool saved;
      if (isEditingProfitSale) {
        saved = await updateProfitSale(paymentPayload: paymentPayload);
      } else {
        if (!submitContext.mounted) return false;
        saved = await addProfitSale(
          submitContext,
          paymentPayload: paymentPayload,
          previousDayWarningConfirmed: true,
        );
      }
      if (saved) {
        payment.clearPaymentForm();
      }
      return saved;
    } finally {
      isLoading(false);
    }
  }

  Future<bool> updateProfitSale({
    required Map<String, dynamic> paymentPayload,
  }) async {
    final sale = editingProfitSale.value;
    if (sale == null) return false;

    final result = await Get.find<SalesImplement>().editProfitSale(
      profitSaleId: sale.id.toString(),
      notes: noteController.text,
      totalCost: totalCostController.text,
      buyerType: paymentPayload['buyer_type']?.toString() ?? 'unknown',
      buyerId: paymentPayload['buyer_id']?.toString(),
      sellerId: paymentPayload['seller_id']?.toString(),
      buyerName: paymentPayload['buyer_name']?.toString() ??
          (sale.customerId == null && sale.sellerId == null
              ? sale.buyerName
              : null),
      paymentBoxValue: paymentPayload['payment_box_value']?.toString(),
      image: profitSaleImage.value,
      video: profitSaleVideo.value,
    );
    return result.fold<Future<bool>>(
      (failure) async {
        AppFailureNotice.show(
          title: failure.errMessage,
          message: failure.data?['message']?.toString() ?? failure.errMessage,
        );
        return false;
      },
      (success) async {
        clearProfitSaleForm();
        await refreshAllSalesData(showLoading: true);
        if (Get.currentRoute == AppRoutes.NEWCASHPROFITSCREEN) Get.back();
        AppSuccessNotice.show(title: 'success'.tr, message: success);
        return true;
      },
    );
  }

  Future<void> completeActiveSuspendedInstantSale(BuildContext context) async {
    final suspendedId = activeSuspendedSaleId.value;
    if (suspendedId == null) return;

    isLoading(true);
    try {
      final payload = buildInstantSaleSuspendPayload();
      final confirmBuyerChange =
          await _confirmSuspendedBuyerChange(context, payload);
      if (confirmBuyerChange == null) return;
      _instantSaleDebug('complete suspended requested', {
        'suspendedId': suspendedId,
        'payloadKeys': payload.keys.toList(),
        'productId': payload['product_id'],
        'offerPackageId': payload['offer_package_id'],
        'quantity': payload['quantity'],
        'totalCost': payload['total_cost'],
        'buyerType': payload['buyer_type'],
        'buyerId': payload['buyer_id'],
        'sellerId': payload['seller_id'],
        'paymentBoxId': payload['payment_box_id'],
      });
      final result =
          await Get.find<SalesImplement>().completeSuspendedInstantSale(
        suspendedInstantSaleId: suspendedId,
        payload: payload,
        expectedPayloadHash: _activeSuspendedPayloadHash,
        confirmBuyerChange: confirmBuyerChange,
      );

      await result.fold(
        (failure) async {
          _instantSaleDebug('complete suspended failed', {
            'message': failure.errMessage,
            'data': failure.data,
          });
          String errorMessages = failure.errMessage;
          final errors = failure.data?['errors'] as Map<String, dynamic>?;
          if (errors != null) {
            errors.forEach((key, value) {
              for (final msg in value) {
                errorMessages += '\n- $key: $msg';
              }
            });
          }
          Helpers.showCustomDialogError(
            context: context,
            title: failure.errMessage,
            message: errorMessages,
          );
        },
        (success) async {
          _instantSaleDebug('complete suspended success', success);
          FocusManager.instance.primaryFocus?.unfocus();

          while (Get.isBottomSheetOpen == true) {
            Get.back();
          }

          await _leaveInstantSaleFlow();
          await clearLocalInstantSaleDraft();

          if (!isClosed) {
            _instantSalePayment?.clearPaymentForm();
            _releaseInstantSalePaymentController();
            clearActiveSuspendedSale();
            resetInstantSaleForm();
          }

          await loadSuspendedInvoicesCount();
          await refreshAllSalesData(showLoading: false);

          if (!isClosed) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (isClosed) return;
              await loadOfferPackagesForSale();
              getAllProducts();
              final dialogContext = Get.overlayContext ?? Get.context;
              if (dialogContext != null && dialogContext.mounted) {
                Helpers.showCustomDialogSuccess(
                  context: dialogContext,
                  title: 'success'.tr,
                  message: success,
                );
              }
            });
          }
        },
      );
    } finally {
      isLoading(false);
    }
  }

  List<int> _missingRestorationCostLineIds(Map<String, dynamic>? errors) {
    if (errors == null) return const [];
    final ids = <int>[];
    for (final key in errors.keys) {
      const prefix = 'restoration_unit_costs.';
      if (!key.startsWith(prefix)) continue;
      final id = int.tryParse(key.substring(prefix.length));
      if (id != null) ids.add(id);
    }
    return ids;
  }

  Future<Map<int, double>?> _showRestorationCostsDialog(
    BuildContext context,
    List<int> lineIds,
    Map<String, dynamic>? serverContext,
  ) async {
    final details = <int, Map<String, dynamic>>{};
    for (final id in lineIds) {
      details[id] = <String, dynamic>{
        ...?_originalEditLineDetails[id],
        if (serverContext?[id.toString()] is Map)
          ...Map<String, dynamic>.from(serverContext![id.toString()] as Map),
      };
    }
    return showDialog<Map<int, double>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RestorationCostsDialog(
        lineIds: lineIds,
        details: details,
        initialValues: Map<int, double>.from(_restorationUnitCosts),
      ),
    );
  }

  // add instant sale
  Future<void> addInstantSale(
    BuildContext context, {
    bool previousDayWarningConfirmed = false,
  }) async {
    if (activeEditInstantSaleId.value == null &&
        !previousDayWarningConfirmed &&
        !await confirmPreviousDaySaleIfNeeded()) {
      return;
    }

    if (activeEditInstantSaleId.value == null &&
        activeSuspendedSaleId.value != null) {
      _instantSaleDebug('addInstantSale redirected to complete suspended', {
        'activeSuspendedSaleId': activeSuspendedSaleId.value,
      });
      if (!context.mounted) return;
      await completeActiveSuspendedInstantSale(context);
      return;
    }

    isLoading(true);
    try {
      final cartPayload = cartLines.isNotEmpty
          ? buildCartOtherProductsPayload()
          : (hasSelectedPackage ? buildCartOtherProductsPayload() : null);
      _instantSaleDebug('add instant sale requested', {
        'mode': activeEditInstantSaleId.value == null ? 'create' : 'edit',
        'activeEditInstantSaleId': activeEditInstantSaleId.value,
        'hasPackage': isPackageSale.value,
        'selectedPackageId': selectedPackageId.value,
        'productId': isPackageSale.value
            ? ''
            : items.first.selectedItem.value.toString(),
        'quantity': items.first.quantityController.text,
        'cost': items.first.priceController.text,
        'discount':
            discountController.text.isEmpty ? '0' : discountController.text,
        'totalCost': totalCost.value.toString(),
        'type':
            items.first.selectedCustomersSellers.value ? 'project' : 'normal',
        'projectId': items.first.selectedCustomersSellers.value
            ? items.first.selectedValue.value
            : '',
        'buyerType': _paymentBuyerType,
        'buyerId': _paymentBuyerId,
        'sellerId': _paymentSellerId,
        'buyerName': _paymentBuyerName,
        'paymentBoxId': _paymentBoxId,
        'paymentBoxValue': _paymentBoxValue,
        'closedDayEditMode': _closedDayEditMode,
        'cartPayloadCount': cartPayload?.length ?? 0,
        'itemsCount': items.length,
        'notesLength': instantSaleNotesText.length,
        'additionalNotesCount': instantSaleNotes.length,
      });
      final result = await addInstantSalesUsecase.call(
        productId: isPackageSale.value
            ? ''
            : items.first.selectedItem.value.toString(),
        quantity: items.first.quantityController.text,
        cost: items.first.priceController.text,
        discount:
            discountController.text.isEmpty ? '0' : discountController.text,
        totalCost: totalCost.value.toString(),
        note: instantSaleNotesText,
        additionalNotes: instantSaleNotesPayload(),
        type: items.first.selectedCustomersSellers.value ? 'project' : 'normal',
        projectId: items.first.selectedCustomersSellers.value
            ? items.first.selectedValue.value!
            : '',
        otherProducts: hasSelectedPackage ? RxList<ItemModel>() : items,
        cartOtherProducts: cartPayload,
        buyerType: _paymentBuyerType,
        buyerId: _paymentBuyerId,
        sellerId: _paymentSellerId,
        buyerName: _paymentBuyerName,
        paymentBoxId: _paymentBoxId,
        paymentBoxName: _paymentBoxName,
        paymentBoxValue: _paymentBoxValue,
        saleKind: currentInstantSaleKind,
        offerPackageId:
            isPackageSale.value ? selectedPackageId.value?.toString() : null,
        instantSaleId: activeEditInstantSaleId.value?.toString(),
        closedDayEditMode: _closedDayEditMode,
        closedDayEditReason: _closedDayEditReason,
        restorationUnitCosts:
            _restorationUnitCosts.isEmpty ? null : _restorationUnitCosts,
      );
      var retryWithRestorationCosts = false;
      await result.fold(
        (failure) async {
          _instantSaleDebug('add instant sale failed', {
            'message': failure.errMessage,
            'data': failure.data,
          });
          String errorMessages = '';
          bool permissionsAdded = false;
          final errors = failure.data?['errors'] as Map<String, dynamic>?;
          final missingCostLineIds = _missingRestorationCostLineIds(errors);
          if (missingCostLineIds.isNotEmpty && context.mounted) {
            final costs = await _showRestorationCostsDialog(
              context,
              missingCostLineIds,
              failure.data?['restoration_cost_context'] is Map
                  ? Map<String, dynamic>.from(
                      failure.data!['restoration_cost_context'] as Map,
                    )
                  : null,
            );
            if (costs != null) {
              _restorationUnitCosts.addAll(costs);
              retryWithRestorationCosts = true;
            }
            return;
          }
          if (errors != null) {
            errors.forEach(
              (key, value) {
                if (key.startsWith('permissions')) {
                  if (!permissionsAdded) {
                    errorMessages += "Permissions: ${value.first}\n";
                    permissionsAdded = true;
                  }
                } else {
                  for (var msg in value) {
                    errorMessages += "- $key: $msg\n";
                  }
                }
              },
            );
          } else {
            errorMessages = failure.data?['message'] ?? failure.errMessage;
          }
          Helpers.showCustomDialogError(
            context: context,
            title: failure.errMessage,
            message: errorMessages,
          );
        },
        (success) async {
          _instantSaleDebug('add instant sale success', success);
          FocusManager.instance.primaryFocus?.unfocus();

          while (Get.isBottomSheetOpen == true) {
            Get.back();
          }

          await _leaveInstantSaleFlow();
          await clearLocalInstantSaleDraft();

          if (!isClosed) {
            _instantSalePayment?.clearPaymentForm();
            _releaseInstantSalePaymentController();
            resetInstantSaleForm();
            clearActiveEditInstantSale();
            clearActiveSuspendedSale();
          }

          await refreshAllSalesData(showLoading: false);

          if (!isClosed) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (isClosed) return;
              await loadOfferPackagesForSale();
              getAllProducts();
              final dialogContext = Get.overlayContext ?? Get.context;
              if (dialogContext != null && dialogContext.mounted) {
                Helpers.showCustomDialogSuccess(
                  context: dialogContext,
                  title: 'success'.tr,
                  message: 'operationCompletedSuccessfully'.tr,
                );
              }
            });
          }
        },
      );
      if (retryWithRestorationCosts && context.mounted) {
        await addInstantSale(
          context,
          previousDayWarningConfirmed: true,
        );
      }
    } finally {
      isLoading(false);
    }
  }

  // get profit sales
  void getProfitSales({bool loding = false}) {
    fetchProfitSales(clearCache: false, showLoading: loding);
  }

  /// Reload instant + profit sales (after create / edit / cancel or pull-to-refresh).
  Future<void> refreshAllSalesData({bool showLoading = false}) async {
    await Future.wait([
      fetchInstantSales(clearCache: true, showLoading: showLoading),
      fetchProfitSales(clearCache: true, showLoading: showLoading),
      loadOfferPackagesForSale(),
      refreshOfferPackagesInventoryIfOpen(),
      loadDailySession(),
      loadSuspendedInvoicesCount(),
    ]);
    notifySalesListChanged();
  }

  Future<void> refreshSales() => refreshAllSalesData(showLoading: false);

  Future<void> fetchInstantSales({
    bool clearCache = true,
    bool showLoading = false,
  }) async {
    if (clearCache) {
      salesService.instantSalesTasks.clear();
      salesService.filterInstantSalesTasks.clear();
      salesListRevision.value++;
    }
    final shouldShowLoader =
        showLoading || salesService.instantSalesTasks.isEmpty;
    if (shouldShowLoader) {
      isLoading(true);
    }
    try {
      final sales = await getInstantSalesUsecase.call(
        search: instantSalesSearchQuery.value.trim().isEmpty
            ? null
            : instantSalesSearchQuery.value.trim(),
        date: selectedInstantSalesDateParam,
        sortDirection: instantSalesSortDirection,
      );
      if (clearCache) {
        salesService.instantSalesTasks.clear();
      }
      _groupInstantSalesIntoMaps(sales);
      salesListRevision.value++;
    } catch (e) {
      // Background list load — must not crash handover or other flows.
      assert(() {
        debugPrint('[SalesController.fetchInstantSales] $e');
        return true;
      }());
    } finally {
      if (shouldShowLoader) {
        isLoading(false);
      }
    }
  }

  Future<void> fetchProfitSales({
    bool clearCache = true,
    bool showLoading = false,
  }) async {
    if (clearCache) {
      salesService.profitSalesTasks.clear();
      salesService.filterProfitSalesTasks.clear();
      salesListRevision.value++;
    }
    if (showLoading) {
      isLoading(true);
    }
    try {
      final list = await getProfitSalesUsecase.call(
        date: selectedProfitSalesDateParam,
        search: profitSalesSearchQuery.value.trim().isEmpty
            ? null
            : profitSalesSearchQuery.value.trim(),
      );
      if (clearCache) {
        salesService.profitSalesTasks.clear();
      }
      for (final profitSale in list) {
        final dateKey =
            '${profitSale.createdAt.year}-${profitSale.createdAt.month}-${profitSale.createdAt.day}';
        salesService.profitSalesTasks
            .putIfAbsent(dateKey, () => [])
            .add(profitSale);
      }
      _syncFilteredProfitSales();
      salesListRevision.value++;
    } catch (e) {
      assert(() {
        debugPrint('[SalesController.fetchProfitSales] $e');
        return true;
      }());
    } finally {
      if (showLoading) {
        isLoading(false);
      }
    }
  }

  // get instant sales
  void getInstantSales({bool loding = false, bool clearCache = false}) {
    fetchInstantSales(clearCache: clearCache, showLoading: loding);
  }

  InvoiceModel? invoiceModel;
  int _invoiceLoadRequest = 0;

  Future<void> getInvoice({required String invoiceId}) async {
    final request = ++_invoiceLoadRequest;
    invoiceModel = null;
    isLoading(true);
    update();
    try {
      final invoice = await invoiceModelUsecase.call(invoiceId: invoiceId);
      if (request == _invoiceLoadRequest) invoiceModel = invoice;
    } catch (_) {
      if (request == _invoiceLoadRequest) invoiceModel = null;
      rethrow;
    } finally {
      if (request == _invoiceLoadRequest) {
        isLoading(false);
        update();
      }
    }
  }

  Future<void> openInstantSaleBillDetails(String invoiceId) async {
    // Show the destination immediately; its body already handles loading.
    // Handle failures here even if the user leaves before the request finishes.
    getInvoice(invoiceId: invoiceId).catchError((Object error) {
      AppFailureNotice.show(title: 'error'.tr, message: error.toString());
    });
    await Get.toNamed(AppRoutes.INSTANTSALEBILLDETAILSSCREEN);
  }

  // بيانات العرض بعد الفلترة
  void filterLists(bool isFilter) {
    isLoading(true);
    final from = DateTime.tryParse(fromDateController.text);
    final to = DateTime.tryParse(toDateController.text);

    if (from == null && to == null) {
      _syncFilteredProfitSales();
      salesService.filterInstantSalesTasks
          .assignAll(salesService.instantSalesTasks);
      salesListRevision.value++;
      isFilter ? Get.back() : null;
      isLoading(false);
      return;
    }

    final Map<String, List<ProfitSale>> newMap = Map.fromEntries(
      salesService.profitSalesTasks.entries.map((entry) {
        final list = entry.value.where((task) {
          final start = task.createdAt;
          final end = task.updatedAt;
          // لو فيه from فقط
          if (from != null && to == null) {
            return start.isAtSameMomentAs(from) || start.isAfter(from);
          }
          // لو فيه to فقط
          if (to != null && from == null) {
            return end.isAtSameMomentAs(to) || end.isBefore(to);
          }
          // لو الاتنين موجودين
          if (from != null && to != null) {
            final startsOk =
                start.isAtSameMomentAs(from) || start.isAfter(from);
            final endsOk = end.isAtSameMomentAs(to) || end.isBefore(to);
            return startsOk && endsOk;
          }
          return true;
        }).toList();
        return MapEntry(entry.key, list);
      }).where((e) => e.value.isNotEmpty),
    );

    final Map<String, List<InstantSalesModel>> newMap2 = Map.fromEntries(
      salesService.instantSalesTasks.entries.map((entry) {
        final list = entry.value.where((task) {
          final start = task.date;
          final end = task.date;
          // لو فيه from فقط
          if (from != null && to == null) {
            return start.isAtSameMomentAs(from) || start.isAfter(from);
          }
          // لو فيه to فقط
          if (to != null && from == null) {
            return end.isAtSameMomentAs(to) || end.isBefore(to);
          }
          // لو الاتنين موجودين
          if (from != null && to != null) {
            final startsOk =
                start.isAtSameMomentAs(from) || start.isAfter(from);
            final endsOk = end.isAtSameMomentAs(to) || end.isBefore(to);
            return startsOk && endsOk;
          }
          return true;
        }).toList();
        return MapEntry(entry.key, list);
      }).where((e) => e.value.isNotEmpty),
    );
    isLoading(false);

    salesService.filterProfitSalesTasks.assignAll(newMap);
    salesService.filterInstantSalesTasks.assignAll(newMap2);
    notifySalesListChanged();
    isFilter ? Get.back() : null;
  }

  // get all products
  static const int allPastedProductRequestsIndex = -1;
  final List<ProductModel> products = [];
  final RxList<PastedInstantSaleProductRequest> pastedProductRequests =
      <PastedInstantSaleProductRequest>[].obs;
  final RxInt activePastedProductRequestIndex =
      allPastedProductRequestsIndex.obs;
  final RxMap<int, String> pastedProductSelections = <int, String>{}.obs;

  bool get hasPastedProductRequests => pastedProductRequests.isNotEmpty;
  bool get isShowingAllPastedProductRequests =>
      activePastedProductRequestIndex.value == allPastedProductRequestsIndex;

  PastedInstantSaleProductRequest? get activePastedProductRequest {
    if (pastedProductRequests.isEmpty) return null;
    final index = activePastedProductRequestIndex.value;
    if (index == allPastedProductRequestsIndex) return null;
    if (index < 0 || index >= pastedProductRequests.length) {
      return pastedProductRequests.first;
    }
    return pastedProductRequests[index];
  }

  String _normalizePastedDigits(String raw) {
    const digits = {
      '٠': '0',
      '١': '1',
      '٢': '2',
      '٣': '3',
      '٤': '4',
      '٥': '5',
      '٦': '6',
      '٧': '7',
      '٨': '8',
      '٩': '9',
      '۰': '0',
      '۱': '1',
      '۲': '2',
      '۳': '3',
      '۴': '4',
      '۵': '5',
      '۶': '6',
      '۷': '7',
      '۸': '8',
      '۹': '9',
    };
    var text = raw;
    digits.forEach((from, to) {
      text = text.replaceAll(from, to);
    });
    return text;
  }

  PastedInstantSaleProductRequest? _parsePastedProductLine(String raw) {
    final normalized = _normalizePastedDigits(raw).trim();
    if (normalized.isEmpty) return null;

    var quantity = 1;
    var searchText = normalized;
    final qtyPatterns = <RegExp>[
      RegExp(r'(?:عدد|كمية|qty|quantity)\s*[:：]?\s*(\d+)',
          caseSensitive: false),
      RegExp(r'[xX×]\s*(\d+)\s*$'),
      RegExp(r'(\d+)\s*(?:حبة|قطع|قطعة)\s*$', caseSensitive: false),
    ];

    for (final pattern in qtyPatterns) {
      final match = pattern.firstMatch(searchText);
      if (match == null) continue;
      quantity = int.tryParse(match.group(1) ?? '') ?? 1;
      searchText = searchText.replaceFirst(match.group(0) ?? '', '').trim();
      break;
    }

    searchText = searchText
        .replaceAll(RegExp(r'[-–—]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (searchText.isEmpty) return null;

    return PastedInstantSaleProductRequest(
      rawLine: raw.trim(),
      searchText: searchText,
      quantity: quantity < 1 ? 1 : quantity,
    );
  }

  Future<List<ProductPasteLineSuggestion>> suggestSaleSentence(String text) =>
      Get.find<SalesDatasource>().getProductPasteSuggestions(
        text: text,
        useAi: true,
        customerId: pickerPersonType == 'customer' ? pickerPersonId : null,
        sellerId: pickerPersonType == 'seller' ? pickerPersonId : null,
        storeSectionId: pickerLocationSectionId.value,
      );

  Future<String> transcribeSaleSentence(String path) =>
      Get.find<SalesDatasource>().transcribeSaleSentence(path);

  Future<void> rememberSaleSentenceAlias(String alias, ProductModel product) =>
      Get.find<SalesDatasource>().saveProductPasteAlias(
        aliasText: alias,
        productId: product.id,
      );

  Future<bool> addProductFromSaleSentence(
    BuildContext context,
    ProductModel product,
    int quantity,
  ) async {
    final lease = PlatformRuntime.lease;
    final partner = (pickerPersonType, pickerPersonId);
    final location = pickerLocationSectionId.value;
    bool active() =>
        !isClosed &&
        context.mounted &&
        (!PlatformRuntime.installed || PlatformRuntime.valid(lease)) &&
        partner == (pickerPersonType, pickerPersonId) &&
        location == pickerLocationSectionId.value;
    if (!active() ||
        quantity < 1 ||
        quantity > 999999 ||
        !productMatchesPickerLocation(product)) {
      return false;
    }

    final priced = await ensureProductPricesForPicker(product);
    if (!active() || priced == null) return false;

    Future<bool> confirmStock(String label, int stock, int quantity,
        {String? variantId}) async {
      if (!active()) return false;
      final index = variantId == null
          ? _paidCartIndexForProduct(priced.id)
          : _cartIndexForVariantLine('${priced.id}::$variantId') ?? -1;
      final existing =
          index < 0 ? 0 : int.tryParse(cartLines[index].quantityText) ?? 0;
      final total = existing + quantity;
      if (total > 999999) {
        AppFailureNotice.show(
            title: 'error'.tr, message: 'saleSentenceQuantityLimit'.tr);
        return false;
      }
      return await _confirmSalesOrderReservedStock(
            product: priced,
            sizeColorId: int.tryParse(variantId ?? ''),
            requestedQty: total,
          ) &&
          context.mounted &&
          active() &&
          await confirmInstantSaleNegativeStockIfNeeded(
            context: context,
            productName: label,
            stock: stock,
            requestedQty:
                total + _bonusQuantityForVariant(priced.id, variantId),
          );
    }

    if (priced.hasVariants && priced.sizes.isNotEmpty) {
      if (!context.mounted || !active()) return false;
      final variants = await showSalesVariantPickerSheet(
        context: context,
        product: priced,
        sentenceQuantity: quantity,
      );
      if (!active() || variants == null || variants.isEmpty) return false;
      for (final pick in variants) {
        if (!await confirmStock(
          '${priced.nameAr} - ${pick.size.size} / ${pick.variant.colorAr}',
          pick.variant.stock,
          pick.quantity,
          variantId: pick.variant.id,
        )) {
          return false;
        }
      }
      if (!active()) return false;
      for (final pick in variants) {
        addCartLine(InstantSaleCartLine.fromProduct(
          priced,
          quantity: '${pick.quantity}',
          unitPrice: _formatUnitPrice(pick.unitPrice),
          sizeColorId: pick.variant.id,
          sizeId: pick.size.id,
          sizeLabel: pick.size.size,
          colorLabel: pick.variant.colorAr,
          variantStock: pick.variant.stock,
          variantImageUrl: pick.variant.imageUrl,
        ));
      }
      bumpCartRevision();
      return true;
    }

    if (!await confirmStock(
            priced.nameAr, int.tryParse(priced.stock) ?? 0, quantity) ||
        !active()) {
      return false;
    }
    final price = await resolveDefaultUnitPrice(priced, quantity: quantity);
    if (!active()) return false;
    addCartLine(InstantSaleCartLine.fromProduct(priced,
        unitPrice: price, quantity: '$quantity'));
    bumpCartRevision();
    return true;
  }

  Future<void> applyPastedProductList(String text) async {
    final serverLines = await previewPastedProductList(text);
    if (serverLines) return;

    final parsed = text
        .split(RegExp(r'\r?\n'))
        .map(_parsePastedProductLine)
        .whereType<PastedInstantSaleProductRequest>()
        .toList();
    if (parsed.isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'instantSalePasteListEmpty'.tr,
      );
      return;
    }

    pastedProductRequests.assignAll(parsed);
    pastedProductSelections.clear();
    activePastedProductRequestIndex.value = allPastedProductRequestsIndex;
    instantSaleProductSearch.value = '';
    await getAllProducts(showLoading: false);
  }

  Future<bool> previewPastedProductList(String text) async {
    if (text.trim().isEmpty) return false;
    try {
      final ds = Get.find<SalesDatasource>();
      final lines = await ds.getProductPasteSuggestions(
        text: text,
        customerId: pickerPersonType == 'customer' ? pickerPersonId : null,
        sellerId: pickerPersonType == 'seller' ? pickerPersonId : null,
      );
      if (lines.isEmpty) return false;
      pastedProductRequests.assignAll(
        lines.map(
          (line) => PastedInstantSaleProductRequest(
            rawLine: line.rawLine,
            searchText: line.searchText,
            quantity: line.quantity,
            suggestions: line.suggestions,
          ),
        ),
      );
      pastedProductSelections.clear();
      activePastedProductRequestIndex.value = allPastedProductRequestsIndex;
      instantSaleProductSearch.value = '';
      final productsById = <String, ProductModel>{};
      for (final line in lines) {
        for (final suggestion in line.suggestions) {
          productsById[suggestion.product.id] = suggestion.product;
        }
      }
      if (productsById.isNotEmpty) {
        products
          ..clear()
          ..addAll(productsById.values);
        _bumpProductsList();
      } else {
        await getAllProducts(showLoading: false);
      }
      return true;
    } catch (e) {
      assert(() {
        debugPrint('[SalesController.previewPastedProductList] $e');
        return true;
      }());
      return false;
    }
  }

  Future<void> selectPastedProductRequest(int index) async {
    if (index < 0 || index >= pastedProductRequests.length) return;
    activePastedProductRequestIndex.value = index;
    instantSaleProductSearch.value = pastedProductRequests[index].searchText;
    final suggestedProducts = <String, ProductModel>{};
    for (final suggestion in pastedProductRequests[index].suggestions) {
      suggestedProducts[suggestion.product.id] = suggestion.product;
    }
    if (suggestedProducts.isNotEmpty) {
      products
        ..clear()
        ..addAll(suggestedProducts.values);
      _bumpProductsList();
      return;
    }
    await getAllProducts(showLoading: false);
  }

  Future<void> addProductFromPastedSuggestionAt(
    int index,
    ProductModel product, {
    BuildContext? context,
  }) async {
    await selectPastedProductRequest(index);
    if (context != null && !context.mounted) return;
    await addProductFromPastedSuggestion(product, context: context);
  }

  Future<void> showAllPastedProductSuggestions() async {
    if (pastedProductRequests.isEmpty) return;
    activePastedProductRequestIndex.value = allPastedProductRequestsIndex;
    instantSaleProductSearch.value = '';
    final suggestedProducts = <String, ProductModel>{};
    for (final line in pastedProductRequests) {
      for (final suggestion in line.suggestions) {
        suggestedProducts[suggestion.product.id] = suggestion.product;
      }
    }
    if (suggestedProducts.isNotEmpty) {
      products
        ..clear()
        ..addAll(suggestedProducts.values);
      _bumpProductsList();
      return;
    }
    await getAllProducts(showLoading: false);
  }

  void clearPastedProductRequests() {
    pastedProductRequests.clear();
    pastedProductSelections.clear();
    activePastedProductRequestIndex.value = allPastedProductRequestsIndex;
  }

  bool pastedRequestHasSelection(int index) {
    final productId = pastedProductSelections[index];
    return productId != null && productId.isNotEmpty;
  }

  String? pastedRequestSelectedProductName(int index) {
    final productId = pastedProductSelections[index];
    if (productId == null || productId.isEmpty) return null;
    if (index >= 0 && index < pastedProductRequests.length) {
      for (final suggestion in pastedProductRequests[index].suggestions) {
        if (suggestion.product.id == productId) {
          return suggestion.product.nameAr;
        }
      }
    }
    for (final product in products) {
      if (product.id == productId) return product.nameAr;
    }
    return productById(productId)?.nameAr;
  }

  bool pastedRequestSelectedProduct(ProductModel product) {
    final index = activePastedProductRequestIndex.value;
    if (index != allPastedProductRequestsIndex) {
      return pastedProductSelections[index] == product.id;
    }
    return pastedProductSelections.values.contains(product.id);
  }

  bool productMatchesActivePastedRequest(ProductModel product) {
    final request = activePastedProductRequest;
    if (request == null) return false;
    return productMatchesPickerSearch(product, request.searchText);
  }

  String? pastedRequestLabelForProduct(ProductModel product) {
    final request = activePastedProductRequest;
    if (request != null) {
      if (!productMatchesPickerSearch(product, request.searchText)) {
        return null;
      }
      return '${request.searchText} × ${request.quantity}';
    }

    final labels = <String>[];
    for (var i = 0; i < pastedProductRequests.length; i++) {
      final line = pastedProductRequests[i];
      final suggested = line.suggestions.any((s) => s.product.id == product.id);
      if (suggested || pastedProductSelections[i] == product.id) {
        labels.add('${line.searchText} × ${line.quantity}');
      }
    }
    return labels.isEmpty ? null : labels.take(2).join(' / ');
  }

  Future<void> addProductFromPastedSuggestion(
    ProductModel product, {
    BuildContext? context,
  }) async {
    var request = activePastedProductRequest;
    if (request == null && hasPastedProductRequests) {
      final matchingIndexes = <int>[];
      for (var i = 0; i < pastedProductRequests.length; i++) {
        final line = pastedProductRequests[i];
        if (line.suggestions.any((s) => s.product.id == product.id)) {
          matchingIndexes.add(i);
        }
      }
      if (matchingIndexes.isNotEmpty) {
        activePastedProductRequestIndex.value = matchingIndexes.first;
        request = activePastedProductRequest;
      }
    }
    if (request == null) {
      await toggleProductInCart(product, context: context);
      return;
    }

    if (product.hasVariants && product.sizes.isNotEmpty) {
      await _pickVariantAndAddToCart(product, context: context);
      return;
    }

    var resolved = await ensureProductPricesForPicker(product);
    if (resolved == null) return;
    resolved = productById(resolved.id) ?? resolved;

    final stock = int.tryParse(resolved.stock) ?? 0;
    if (!await confirmInstantSaleNegativeStockIfNeeded(
      productName: resolved.nameAr,
      stock: stock,
      requestedQty: request.quantity,
    )) {
      return;
    }

    final qty = request.quantity.clamp(1, request.quantity);
    final existingIdx = _paidCartIndexForProduct(resolved.id);
    final requestedQty = existingIdx >= 0
        ? (int.tryParse(cartLines[existingIdx].quantityText) ?? 0) + qty
        : qty;
    if (!await _confirmSalesOrderReservedStock(
      product: resolved,
      requestedQty: requestedQty,
    )) {
      return;
    }

    if (existingIdx >= 0) {
      final line = cartLines[existingIdx];
      line.quantityController.text =
          requestedQty.clamp(1, requestedQty).toString();
      _refreshTierPriceForCartLine(line);
      line.recalculateTotal();
      calculateGrandTotal();
    } else {
      final unitPrice = await resolveDefaultUnitPrice(
        resolved,
        quantity: qty,
      );
      addCartLine(
        InstantSaleCartLine.fromProduct(
          resolved,
          quantity: qty.toString(),
          unitPrice: unitPrice,
        ),
      );
    }
    final activeIndex = activePastedProductRequestIndex.value;
    if (activeIndex != allPastedProductRequestsIndex) {
      pastedProductSelections[activeIndex] = resolved.id;
    }
    try {
      await Get.find<SalesDatasource>().saveProductPasteAlias(
        aliasText: request.searchText,
        productId: resolved.id,
      );
    } catch (e) {
      assert(() {
        debugPrint('[SalesController.saveProductPasteAlias] $e');
        return true;
      }());
    }
    bumpCartRevision();
  }

  Future<void> getAllProducts({bool showLoading = true}) async {
    final requestId = ++_productsFetchSerial;
    if (showLoading) {
      productsLoading(true);
    }
    try {
      final result = await getAllProductsUsecase.call(
        customerId: pickerPersonType == 'customer' ? pickerPersonId : null,
        sellerId: pickerPersonType == 'seller' ? pickerPersonId : null,
        search:
            hasPastedProductRequests ? null : instantSaleProductSearch.value,
        storeSectionId: pickerLocationSectionId.value,
      );
      if (requestId != _productsFetchSerial) return;
      products
        ..clear()
        ..addAll(result);
      final isFilteredSearch = instantSaleProductSearch.value.trim().isNotEmpty;
      final shouldPruneCartLines = hasPickerPartner &&
          cartLines.isNotEmpty &&
          !isFilteredSearch &&
          activeEditInstantSaleId.value == null;
      if (shouldPruneCartLines) {
        final availableIds = products.map((product) => product.id).toSet();
        for (var i = cartLines.length - 1; i >= 0; i--) {
          if (!availableIds.contains(cartLines[i].productId)) {
            removeCartLine(i);
          }
        }
        syncCartToItems();
      }
    } catch (e) {
      if (requestId != _productsFetchSerial) return;
      assert(() {
        debugPrint('[SalesController.getAllProducts] $e');
        return true;
      }());
    } finally {
      if (requestId == _productsFetchSerial) {
        productsLoading(false);
        instantSalePickerSearchLoading(false);
        _bumpProductsList();
      }
    }
  }

  /// Note sent with payment receive so box history matches cancel wording.
  String buildInstantSalePaymentBoxNote() {
    final lineLabels = <String>[];

    if (hasSelectedPackage) {
      final pkg = selectedOfferPackage;
      final pkgName = pkg?.name.trim();
      final qty = items.first.quantityController.text.trim();
      if (pkgName != null && pkgName.isNotEmpty) {
        lineLabels.add('$pkgName × ${qty.isEmpty ? '1' : qty}');
      }
    }

    for (final line in cartLines) {
      lineLabels.add('${line.productName} × ${line.quantityText}');
    }

    if (lineLabels.isEmpty) {
      for (final item in items) {
        final productId = item.selectedItem.value.trim();
        if (productId.isEmpty) {
          continue;
        }
        final qty = item.quantityController.text.trim();
        if (qty.isEmpty || qty == '0') {
          continue;
        }
        final product =
            products.firstWhereOrNull((p) => p.id.toString() == productId);
        final name = product != null && product.nameAr.trim().isNotEmpty
            ? product.nameAr
            : 'منتج';
        lineLabels.add('$name × $qty');
      }
    }

    return BoxLogNoteFormat.instantSaleReceive(
      lineLabels: lineLabels,
      amount: SalesAmountFormat.display(totalCost.value),
    );
  }

  /// After cancel/edit: refresh sales list, stock, success toast (auto-closes).
  Future<void> _completeInstantSaleListAction(BuildContext context) async {
    if (Get.currentRoute == AppRoutes.INSTANTSALEBILLDETAILSSCREEN) {
      Get.back();
    }
    await refreshAllSalesData(showLoading: true);
    getAllProducts();
    Helpers.showCustomDialogSuccess(
      context: Get.context ?? context,
      title: 'success'.tr,
      message: 'operationCompletedSuccessfully'.tr,
    );
  }

  void showInstantSaleActionsSheet(
    BuildContext context,
    InstantSalesModel sale,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => InstantSaleActionsSheet(
        sale: sale,
        onViewInvoice: () async {
          Navigator.of(ctx).pop();
          try {
            await openInstantSaleBillDetails(sale.id.toString());
          } catch (_) {
            AppFailureNotice.show(title: 'error'.tr, message: 'failed'.tr);
          }
        },
        onEdit: () {
          Navigator.of(ctx).pop();
          openEditInstantSaleFlow(context, sale);
        },
        onCancel: () {
          Navigator.of(ctx).pop();
          confirmCancelInstantSale(context, sale);
        },
      ),
    );
  }

  Future<void> confirmCancelInstantSale(
    BuildContext context,
    InstantSalesModel sale,
  ) async {
    if (sale.isCancelled) {
      Helpers.showCustomDialogError(
        context: context,
        title: 'error'.tr,
        message: 'instantSaleAlreadyCancelled'.tr,
      );
      return;
    }

    final confirmed = await InstantSaleActionDialog.showCancelConfirm(context);

    if (confirmed != true) return;

    isLoading(true);
    try {
      final result = await Get.find<SalesImplement>().cancelInstantSale(
        instantSaleId: sale.id.toString(),
      );
      await result.fold(
        (failure) async {
          final msg = failure.errMessage;
          if (msg.contains('sales_daily_cancel_request_required') ||
              msg.contains('أرسل طلب إلغاء')) {
            await _promptCancellationRequest(
              context,
              saleType: 'instant',
              saleId: sale.id.toString(),
            );
            return;
          }
          Helpers.showCustomDialogError(
            context: context,
            title: 'error'.tr,
            message: failure.errMessage,
          );
        },
        (_) async {
          await _completeInstantSaleListAction(context);
        },
      );
    } finally {
      isLoading(false);
    }
  }

  Future<void> _promptCancellationRequest(
    BuildContext context, {
    required String saleType,
    required String saleId,
  }) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('salesDailyCancelRequestTitle'.tr),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'salesDailyCancelReasonHint'.tr,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('submit'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      reasonCtrl.dispose();
      return;
    }
    final reason = reasonCtrl.text;
    reasonCtrl.dispose();
    await requestSaleCancellation(
      saleType: saleType,
      saleId: saleId,
      reason: reason,
    );
  }

  Future<void> confirmCancelProfitSale(
    BuildContext context,
    ProfitSale sale,
  ) async {
    if (sale.isCancelled) {
      Helpers.showCustomDialogError(
        context: context,
        title: 'error'.tr,
        message: 'instantSaleAlreadyCancelled'.tr,
      );
      return;
    }

    final confirmed = await InstantSaleActionDialog.showCancelConfirm(context);
    if (confirmed != true) return;

    isLoading(true);
    try {
      final result = await Get.find<SalesImplement>().cancelProfitSale(
        profitSaleId: sale.id.toString(),
      );
      await result.fold(
        (failure) async {
          final msg = failure.errMessage;
          if (msg.contains('sales_daily_cancel_request_required') ||
              msg.contains('أرسل طلب إلغاء')) {
            await _promptCancellationRequest(
              context,
              saleType: 'profit',
              saleId: sale.id.toString(),
            );
            return;
          }
          final serverError = failure.data?['error']?.toString();
          Helpers.showCustomDialogError(
            context: context,
            title: 'error'.tr,
            message: serverError != null && serverError.trim().isNotEmpty
                ? '${failure.errMessage}\n$serverError'
                : failure.errMessage,
          );
        },
        (_) async {
          await _completeInstantSaleListAction(context);
        },
      );
    } finally {
      isLoading(false);
    }
  }

  // get ongoing projects
  final ApiConsumer api = Get.find<DioConsumer>();
  final List<OngoingProject> ongoingProjects = [];

  void getOngoingProjects() async {
    try {
      final result = await api.get(EndPoints.ongoingProjects);
      final raw = result.data['ongoing projects'];
      if (raw is! List) return;
      ongoingProjects.clear();
      ongoingProjects.addAll(
        raw
            .whereType<Map>()
            .map((e) => OngoingProject.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
    } catch (e) {
      assert(() {
        debugPrint('[SalesController.getOngoingProjects] $e');
        return true;
      }());
    }
  }

  @override
  void onInit() {
    super.onInit();
    _controllerDisposed = false;
    final routeArguments = Get.arguments;
    if (routeArguments is Map) {
      final requestedTab = int.tryParse('${routeArguments['salesTab'] ?? ''}');
      if (requestedTab != null && requestedTab >= 0 && requestedTab <= 3) {
        currentTab.value = requestedTab;
      }
    }
    loadDailySession();
    loadSuspendedInvoicesCount();
    getInstantSales();
    getProfitSales(loding: false);
    getOngoingProjects();
    getAllProducts();
    loadOfferPackagesForSale();
    animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    opacityAnimation = Tween<double>(begin: 0, end: 1).animate(animController);
    sizeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: animController, curve: Curves.fastOutSlowIn),
    );

    _addMenuAnimationWorker = ever(isAddMenuOpen, (bool open) {
      if (_controllerDisposed) return;
      if (open) {
        animController.forward();
      } else {
        animController.reverse();
      }
    });
    _itemsTotalWorker = ever(items, (_) {
      if (!_controllerDisposed) calculateGrandTotal();
    });
    discountController.addListener(_scheduleLocalInstantSaleDraftSave);
  }

  @override
  void onClose() {
    _controllerDisposed = true;
    _addMenuAnimationWorker?.dispose();
    _itemsTotalWorker?.dispose();
    for (final worker in _cartLineTotalWorkers.values) {
      worker.dispose();
    }
    _cartLineTotalWorkers.clear();
    discountController.removeListener(_scheduleLocalInstantSaleDraftSave);
    animController.dispose();
    discountController.dispose();
    totalController.dispose();
    noteController.dispose();
    totalCostController.dispose();
    fromDateController.dispose();
    toDateController.dispose();
    instantSalesSearchController.dispose();
    profitSalesSearchController.dispose();
    clearInstantSaleNotes(dispose: true);
    _instantSalesSearchDebounce?.cancel();
    _profitSalesSearchDebounce?.cancel();
    _instantSalePickerSearchDebounce?.cancel();
    _autoSuspendDebounce?.cancel();
    _localDraftDebounce?.cancel();
    super.onClose();
  }

  double get instantSaleNotesTotal => instantSaleNotes.fold<double>(
        0,
        (sum, line) => sum + SalesAmountFormat.parse(line.amount.text),
      );

  String get instantSaleNotesText => instantSaleNotes
      .map((line) => line.text.text.trim())
      .where((text) => text.isNotEmpty)
      .join('\n');

  void addInstantSaleNoteLine() {
    instantSaleNotes.add(InstantSaleNoteLine());
    _scheduleLocalInstantSaleDraftSave();
  }

  void saveInstantSaleNoteLine({
    int? index,
    required String text,
    required String amount,
  }) {
    if (index != null && index >= 0 && index < instantSaleNotes.length) {
      instantSaleNotes[index].text.text = text;
      instantSaleNotes[index].amount.text = amount;
      instantSaleNotes.refresh();
    } else {
      instantSaleNotes.add(InstantSaleNoteLine(text: text, amount: amount));
    }
    calculateGrandTotal();
    _scheduleLocalInstantSaleDraftSave();
  }

  void removeInstantSaleNoteLine(int index) {
    if (index < 0 || index >= instantSaleNotes.length) return;
    final line = instantSaleNotes.removeAt(index);
    line.dispose();
    calculateGrandTotal();
    _scheduleLocalInstantSaleDraftSave();
  }

  void clearInstantSaleNotes({bool dispose = true}) {
    for (final line in instantSaleNotes) {
      if (dispose) {
        line.dispose();
      } else {
        line.clear();
      }
    }
    instantSaleNotes.clear();
  }

  List<Map<String, dynamic>> instantSaleNotesPayload() {
    return instantSaleNotes
        .map((line) => {
              'text': line.text.text.trim(),
              'amount': SalesAmountFormat.parse(line.amount.text),
            })
        .where((line) =>
            (line['text'] as String).isNotEmpty ||
            ((line['amount'] as double) > 0))
        .toList();
  }
}

class InstantSaleNoteLine {
  InstantSaleNoteLine({String text = '', String amount = ''})
      : text = TextEditingController(text: text),
        amount = TextEditingController(text: amount);

  final TextEditingController text;
  final TextEditingController amount;

  void dispose() {
    text.dispose();
    amount.dispose();
  }

  void clear() {
    text.clear();
    amount.clear();
  }
}

class ItemModel {
  final RxString selectedItem = ''.obs;
  final RxBool selectedCustomersSellers = false.obs;
  final RxnString selectedValue = RxnString();
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController priceController = TextEditingController();

  final RxDouble total = 0.0.obs;

  ItemModel() {
    priceController.addListener(_updateTotal);
    quantityController.addListener(_updateTotal);
  }

  void _updateTotal() {
    final price = SalesAmountFormat.parse(priceController.text);
    final quantity = SalesAmountFormat.parse(quantityController.text);
    total.value = price * quantity;
  }

  void syncLineTotal(double value) {
    total.value = value;
  }

  void recalculateTotal() => _updateTotal();

  void onClose() {
    priceController.dispose();
    quantityController.dispose();
  }
}

class _RestorationCostsDialog extends StatefulWidget {
  const _RestorationCostsDialog({
    required this.lineIds,
    required this.details,
    required this.initialValues,
  });

  final List<int> lineIds;
  final Map<int, Map<String, dynamic>> details;
  final Map<int, double> initialValues;

  @override
  State<_RestorationCostsDialog> createState() =>
      _RestorationCostsDialogState();
}

class _RestorationCostsDialogState extends State<_RestorationCostsDialog> {
  late final Map<int, TextEditingController> _controllers;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final id in widget.lineIds)
        id: TextEditingController(
          text: widget.initialValues[id]?.toString() ?? '',
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _price(dynamic value) {
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    if (number == null) return 'غير متوفرة';
    return number == number.roundToDouble()
        ? '${number.toInt()} شيكل'
        : '${number.toStringAsFixed(2)} شيكل';
  }

  Widget _fact(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: Color(0xFF374151),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  void _submit() {
    final result = <int, double>{};
    for (final id in widget.lineIds) {
      final value = tryParseLocalizedAmount(_controllers[id]!.text);
      if (value == null || value < 0) {
        setState(() {
          _validationMessage = 'أدخل تكلفة صحيحة لكل الأصناف قبل المتابعة.';
        });
        return;
      }
      result[id] = value;
    }
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: const Color(0xFFF7F7F8),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'تكلفة الأصناف وقت البيع',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w800,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'أدخل تكلفة الوحدة التي كانت معتمدة وقت البيع. الأسعار الحالية أدناه للمساعدة فقط ولن تُعتمد تلقائياً.',
                  style: TextStyle(color: Color(0xFF374151)),
                ),
                const SizedBox(height: 14),
                for (final id in widget.lineIds) ...[
                  Builder(builder: (_) {
                    final details = widget.details[id] ?? const {};
                    final name = details['name']?.toString() ??
                        details['product_name']?.toString() ??
                        'سطر الفاتورة #$id';
                    final quantity = details['quantity']?.toString() ?? '-';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFEFF1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFD1D5DB)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              color: Color(0xFF111827),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _fact('الكمية', quantity),
                              _fact(
                                'التكلفة الحالية',
                                _price(details['current_inventory_cost']),
                              ),
                              _fact(
                                'سعر الجملة',
                                _price(details['wholesale_price']),
                              ),
                              _fact(
                                'سعر البيع',
                                _price(details['sale_price']),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _controllers[id],
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: const [
                              LocalizedNumberInputFormatter(decimal: true),
                            ],
                            style: const TextStyle(color: Color(0xFF111827)),
                            decoration: const InputDecoration(
                              labelText: 'تكلفة الوحدة وقت البيع',
                              suffixText: 'شيكل',
                              filled: true,
                              fillColor: Color(0xFFF3F4F6),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                if (_validationMessage != null)
                  Text(
                    _validationMessage!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE5E7EB),
              foregroundColor: const Color(0xFF5B4AB8),
            ),
            onPressed: _submit,
            child: const Text('اعتماد ومتابعة'),
          ),
        ],
      ),
    );
  }
}
