import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import '../../../../../core/helpers/app_navigation.dart';
import '../../../../../core/helpers/sweet_success_dialog.dart';
import 'package:doctorbike/routes/app_routes.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:image_picker/image_picker.dart';
import '../widgets/product_photo_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../../core/errors/expentions.dart';
import '../../../../../core/errors/failure.dart';
import '../../../../../core/helpers/server_validation_messages.dart';
import '../../../../../core/media/media_upload_preparer.dart';
import '../../../../../core/services/initial_bindings.dart';
import '../../../../../core/utils/app_colors.dart';
import '../../../../../core/utils/assets_manger.dart';
import '../../../../../core/utils/desktop_layout.dart';
import '../../../sales/data/models/product_model.dart';
import '../../data/datasources/stock_datasource.dart';
import '../../data/models/all_stock_products_model.dart';
import '../../data/models/negative_stock_item_model.dart';
import '../../data/models/product_details_model.dart';
import '../../data/models/quick_edit_product_model.dart';
import '../../data/models/stock_products_page_result.dart';
import '../../data/models/product_stock_movement_model.dart';
import '../../data/models/store_section_model.dart';
import '../../domain/product_location_utils.dart';
import '../../domain/inventory_cost_currency.dart';
import '../../domain/stock_location_interactor.dart';
import '../utils/stock_search_history_storage.dart';
import '../../domain/stock_product_filters.dart';
import '../widgets/product_location_action_sheet.dart';
import '../widgets/product_location_confirm_screen.dart';
import '../../domain/usecases/add_combination_usecase.dart';
import '../../domain/usecases/get_all_stock_usecase.dart';
import '../../domain/usecases/get_archived_usecase.dart';
import '../../domain/usecases/get_categories_usecase.dart';
import '../../domain/usecases/get_main_categories_usecase.dart';
import '../../domain/usecases/get_product_details_usecase.dart';
import '../../domain/usecases/get_product_size_options_usecase.dart';
import '../../domain/usecases/move_to_archive_usecase.dart';
import '../../domain/usecases/save_product_full_usecase.dart';
import '../../domain/usecases/search_products_usecase.dart';
import 'offer_packages_controller.dart';
import '../../../../../core/helpers/app_success_notice.dart';

import '../../../../../core/helpers/app_failure_notice.dart';
import '../../../../../platform/tenant_scope.dart';

class StockController extends GetxController with GetTickerProviderStateMixin {
  final GetAllStockUsecase getAllStockUsecase;
  final GetProductDetailsUsecase getProductDetailsUsecase;
  final MoveToArchiveUsecase moveToArchiveUsecase;
  final GetArchivedUsecase getArchivedUsecase;
  final GetCategoriesUsecase getCategoriesUsecase;
  final GetMainCategoriesUsecase getMainCategoriesUsecase;
  final SearchProductsUsecase searchProductsUsecase;
  final AddCombinationUsecase addCombinationUsecase;
  final SaveProductFullUsecase saveProductFullUsecase;
  final GetProductSizeOptionsUsecase getProductSizeOptionsUsecase;
  final StockLocationInteractor stockLocationInteractor;
  final StockDatasource stockDatasource;

  StockController({
    required this.getAllStockUsecase,
    required this.getProductDetailsUsecase,
    required this.moveToArchiveUsecase,
    required this.getArchivedUsecase,
    required this.getCategoriesUsecase,
    required this.getMainCategoriesUsecase,
    required this.searchProductsUsecase,
    required this.addCombinationUsecase,
    required this.saveProductFullUsecase,
    required this.getProductSizeOptionsUsecase,
    required this.stockLocationInteractor,
    required this.stockDatasource,
  });

  final TextEditingController productNameController = TextEditingController();
  final TextEditingController productDetailsController =
      TextEditingController();
  final TextEditingController subCategoryController = TextEditingController();
  final TextEditingController stockController = TextEditingController();
  final TextEditingController minimumStockController = TextEditingController();
  final TextEditingController wholesalePricesController =
      TextEditingController();
  final TextEditingController retailPricesController = TextEditingController();
  final TextEditingController discountPercentageController =
      TextEditingController();
  final TextEditingController selectPurchaseController =
      TextEditingController();
  final TextEditingController purchasePriceController = TextEditingController();
  final TextEditingController nameEngController = TextEditingController();
  final TextEditingController nameAbreeController = TextEditingController();
  final TextEditingController descriptionEngController =
      TextEditingController();
  final TextEditingController descriptionAbreeController =
      TextEditingController();
  final TextEditingController manufactureYearController =
      TextEditingController();
  final TextEditingController modelController = TextEditingController();
  final TextEditingController rateController = TextEditingController();
  final TextEditingController minSalePriceController = TextEditingController();
  final TextEditingController listPriceController = TextEditingController();
  final TextEditingController rotationDateController = TextEditingController();
  final TextEditingController openingQuantityController =
      TextEditingController();
  final TextEditingController openingUnitCostController =
      TextEditingController();
  final TextEditingController openingCurrencyController =
      TextEditingController(text: inventoryCostCurrency);
  final TextEditingController openingNotesController = TextEditingController();
  final RxBool addOpeningStock = false.obs;

  final RxBool isForcedSale = false.obs;
  final RxBool isShowProduct = true.obs;
  final RxBool isNewItemProduct = true.obs;
  final RxBool isMoreSalesProduct = false.obs;

  final RxList<String> selectedSubCategoryIds = <String>[].obs;

  /// Main category is optional when creating a product from a purchase.
  final Rxn<String> selectedMainCategoryId = Rxn<String>();

  final List<XFile> pendingNormalImages = [];
  final List<XFile> pendingViewImages = [];
  final List<XFile> pendingThreeDImages = [];
  XFile? pendingVideo;

  final RxList<ProductMediaItem> existingNormalMedia = <ProductMediaItem>[].obs;
  final RxList<ProductMediaItem> existingViewMedia = <ProductMediaItem>[].obs;
  final RxList<ProductMediaItem> existingThreeDMedia = <ProductMediaItem>[].obs;
  final RxList<String> pendingDeleteNormalIds = <String>[].obs;
  final RxList<String> pendingDeleteViewIds = <String>[].obs;
  final RxList<String> pendingDeleteThreeDIds = <String>[].obs;
  final RxBool pendingDeleteExistingVideo = false.obs;
  String? existingVideoUrlForEdit;

  final TextEditingController closeoutsMinimumSaleController =
      TextEditingController();
  final TextEditingController closeoutsProductNameController =
      TextEditingController();
  final scrollController = ScrollController();
  final showScrollToTopButton = false.obs;
  final RxBool isProductsCsvBusy = false.obs;

  final tabs = [
    if (StockController._canAccessFullStock) ...[
      'products',
      'clearance',
      'productComposition',
      'storeLocationTab',
      'offerPackages',
      'deletedProducts',
      if (userType == 'admin') 'negativeStock',
      'الممنوع من البيع',
    ],
    if (canQuickEditProducts) 'quickEditProducts',
  ].obs;

  final currentTab = 0.obs;

  static bool get _canAccessFullStock =>
      userType == 'admin' ||
      employeePermissions.contains(stockPermissionId) ||
      employeePermissionNames.contains('Stock');

  bool get canAccessFullStock => StockController._canAccessFullStock;

  bool get isSaleBlockedTab =>
      tabs.contains('الممنوع من البيع') &&
      currentTab.value == tabs.indexOf('الممنوع من البيع');

  final saleBlockedRefreshVersion = 0.obs;

  bool get isQuickEditTab =>
      currentTab.value == tabs.indexOf('quickEditProducts');

  bool get isNegativeStockTab =>
      currentTab.value == tabs.indexOf('negativeStock') &&
      tabs.contains('negativeStock');

  void changeTab(int index) {
    if (index != currentTab.value) {
      exitLocationSelection();
      exitDeleteSelection();
    }
    currentTab.value = index;
    if (isSaleBlockedTab) {
      saleBlockedRefreshVersion.value++;
    } else if (isNegativeStockTab) {
      if (negativeStockItems.isEmpty) {
        Future<void>(() async => loadNegativeStock());
      }
    } else if (index == 3) {
      Future<void>(() async => ensureStoreSectionsLoaded());
      if (selectedLocationSectionId.value != null) {
        Future<void>(() async => selectLocationFilter(
              selectedLocationSectionId.value,
            ));
      }
    } else if (index == 4) {
      if (Get.isRegistered<OfferPackagesController>()) {
        final packagesCtrl = Get.find<OfferPackagesController>();
        if (packagesCtrl.packages.isEmpty) {
          Future<void>(() async => packagesCtrl.loadPackages());
        }
      }
    } else if (index == 5) {
      if (deletedProducts.isEmpty) {
        _resetPaginationForCurrentTab();
        Future<void>(() async => getAllProducts());
      }
    } else if (isQuickEditTab) {
      if (quickEditRows.isEmpty) {
        resetQuickEditPagination();
        Future<void>(() async => getQuickEditProducts());
      }
    } else {
      final needsLoad = (index == 0 && allProducts.isEmpty) ||
          (index == 1 && allClearances.isEmpty) ||
          (index == 2 && allCombinations.isEmpty);
      if (needsLoad) {
        _resetPaginationForCurrentTab();
        Future<void>(() async => getAllProducts());
      }
    }
    update();
  }

  final RxList<StoreSectionModel> storeSections = <StoreSectionModel>[].obs;
  final RxnString selectedProductStoreSectionId = RxnString();
  final RxList<AllStockProductsModel> locationFilterProducts =
      <AllStockProductsModel>[].obs;
  final RxnString selectedLocationSectionId = RxnString();
  final RxInt locationFilterTotalCount = 0.obs;
  final RxInt productListTotalCount = 0.obs;
  final RxBool locationProductsLoadingMore = false.obs;
  final RxBool locationTableView = false.obs;
  final RxSet<String> locationPriceSavingKeys = <String>{}.obs;
  int locationProductsPage = 1;
  int locationProductsLastPage = 1;
  bool _selectingAllLocationProducts = false;

  final RxBool locationSelectionActive = false.obs;
  final RxBool deleteSelectionActive = false.obs;
  final RxList<String> selectedProductIds = <String>[].obs;
  final RxList<String> swapGroupAIds = <String>[].obs;
  final RxList<String> swapGroupBIds = <String>[].obs;
  final RxBool pickingSwapGroupB = false.obs;
  final RxBool isLocationActionBusy = false.obs;
  final RxBool isProductDeleteBusy = false.obs;

  bool get canPickProductLocation =>
      canAccessFullStock && (currentTab.value == 0 || currentTab.value == 3);

  bool get canUseLocationQuickEditTable => canQuickEditProducts;

  bool get canDeleteProducts {
    if (!canAccessFullStock || isQuickEditTab) return false;
    if (currentTab.value == 0) return true;
    if (currentTab.value != 3) return false;
    final sectionId = selectedLocationSectionId.value;
    return sectionId != null && sectionId.isNotEmpty;
  }

  bool get productSelectionActive =>
      locationSelectionActive.value || deleteSelectionActive.value;

  bool get canExecuteSwap =>
      swapGroupAIds.isNotEmpty && swapGroupBIds.isNotEmpty;

  bool isProductSelected(String productId) => deleteSelectionActive.value
      ? selectedProductIds.contains(productId)
      : swapGroupAIds.contains(productId) || swapGroupBIds.contains(productId);

  bool isProductInSwapGroupA(String productId) =>
      swapGroupAIds.contains(productId);

  bool isProductInSwapGroupB(String productId) =>
      swapGroupBIds.contains(productId);

  void _syncSelectedProductIds() {
    selectedProductIds.assignAll([...swapGroupAIds, ...swapGroupBIds]);
  }

  void toggleProductSelection(String productId) {
    if (deleteSelectionActive.value) {
      if (selectedProductIds.contains(productId)) {
        selectedProductIds.remove(productId);
        if (selectedProductIds.isEmpty) {
          exitDeleteSelection();
        }
      } else {
        selectedProductIds.add(productId);
      }
      return;
    }
    if (swapGroupAIds.contains(productId)) {
      swapGroupAIds.remove(productId);
      _syncSelectedProductIds();
      if (selectedProductIds.isEmpty) {
        exitLocationSelection();
      }
      return;
    }
    if (swapGroupBIds.contains(productId)) {
      swapGroupBIds.remove(productId);
      _syncSelectedProductIds();
      if (selectedProductIds.isEmpty) {
        exitLocationSelection();
      }
      return;
    }
    locationSelectionActive.value = true;
    if (pickingSwapGroupB.value) {
      swapGroupBIds.add(productId);
    } else {
      swapGroupAIds.add(productId);
    }
    _syncSelectedProductIds();
  }

  void startLocationSelection(String productId) {
    if (!canPickProductLocation) return;
    exitDeleteSelection();
    locationSelectionActive.value = true;
    if (!isProductSelected(productId)) {
      swapGroupAIds.add(productId);
      _syncSelectedProductIds();
    }
  }

  void startLocationSelectionMode() {
    if (!canPickProductLocation) return;
    exitDeleteSelection();
    locationSelectionActive.value = true;
    pickingSwapGroupB.value = false;
  }

  void startSwapGroupBPicking() {
    pickingSwapGroupB.value = true;
  }

  void exitLocationSelection() {
    locationSelectionActive.value = false;
    selectedProductIds.clear();
    swapGroupAIds.clear();
    swapGroupBIds.clear();
    pickingSwapGroupB.value = false;
  }

  void startDeleteSelection([String? productId]) {
    if (!canDeleteProducts) return;
    exitLocationSelection();
    deleteSelectionActive.value = true;
    if (productId != null &&
        productId.isNotEmpty &&
        !selectedProductIds.contains(productId)) {
      selectedProductIds.add(productId);
    }
  }

  bool get canSelectAllLocationDeleteProducts =>
      deleteSelectionActive.value &&
      currentTab.value == 3 &&
      locationFilterProducts.isNotEmpty;

  bool get allLocationDeleteProductsSelected {
    if (!canSelectAllLocationDeleteProducts) return false;
    return locationFilterProducts.every(
      (product) => selectedProductIds.contains(product.productId),
    );
  }

  Future<void> toggleAllLocationDeleteProducts() async {
    if (!canSelectAllLocationDeleteProducts ||
        _selectingAllLocationProducts ||
        locationProductsLoadingMore.value) {
      return;
    }
    _selectingAllLocationProducts = true;
    final sectionId = selectedLocationSectionId.value;
    try {
      while (locationProductsPage < locationProductsLastPage) {
        final previousPage = locationProductsPage;
        await loadMoreLocationFilterProducts();
        if (selectedLocationSectionId.value != sectionId ||
            !canSelectAllLocationDeleteProducts) {
          return;
        }
        if (locationProductsPage <= previousPage) {
          AppFailureNotice.show(
            title: 'error'.tr,
            message: 'تعذر تحميل كل المنتجات. جرّب تحديد الكل مرة أخرى.',
          );
          return;
        }
      }
      final productIds = locationFilterProducts
          .map((product) => product.productId)
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      if (allLocationDeleteProductsSelected) {
        selectedProductIds.removeWhere(productIds.contains);
        if (selectedProductIds.isEmpty) {
          exitDeleteSelection();
        }
      } else {
        selectedProductIds.assignAll(productIds.toSet().toList());
      }
    } finally {
      _selectingAllLocationProducts = false;
    }
  }

  void exitDeleteSelection() {
    deleteSelectionActive.value = false;
    if (!locationSelectionActive.value) {
      selectedProductIds.clear();
    }
  }

  Future<void> confirmDeleteSelectedProducts(BuildContext context) async {
    if (selectedProductIds.isEmpty || isProductDeleteBusy.value) return;

    final count = selectedProductIds.length;
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('deleteSelectedProducts'.tr),
        content: Text(
          'deleteSelectedProductsConfirm'.tr.replaceAll(
                '@count',
                count.toString(),
              ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Get.back(result: true),
            child: Text(
              'delete'.tr,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final ids = selectedProductIds
        .map((id) => int.tryParse(id))
        .whereType<int>()
        .toList();
    if (ids.isEmpty) return;

    try {
      isProductDeleteBusy(true);
      final deleted = await stockDatasource.deleteProducts(productIds: ids);
      final idSet = ids.map((id) => id.toString()).toSet();
      allProducts.removeWhere((product) => idSet.contains(product.productId));
      locationFilterProducts
          .removeWhere((product) => idSet.contains(product.productId));
      final remainingTotal = productListTotalCount.value - deleted;
      productListTotalCount.value = remainingTotal < 0 ? 0 : remainingTotal;
      final remainingLocationTotal = locationFilterTotalCount.value - deleted;
      locationFilterTotalCount.value =
          remainingLocationTotal < 0 ? 0 : remainingLocationTotal;
      deletedProducts.clear();
      _deletedProductsPage = 1;
      _hasMoreDeletedProducts = true;
      exitDeleteSelection();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productsDeletedSuccessfully'.tr.replaceAll(
              '@count',
              deleted.toString(),
            ),
      );
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isProductDeleteBusy(false);
      update();
    }
  }

  Future<void> showLocationActionSheetForProduct(
    BuildContext context,
    AllStockProductsModel product,
  ) async {
    if (!canPickProductLocation) return;
    startLocationSelection(product.productId);
    final action = await showProductLocationActionSheet(context);
    if (!context.mounted) return;
    if (action == null) {
      Get.snackbar(
        'locationMultiSelectHintTitle'.tr,
        'locationMultiSelectHint'.tr,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.secondaryColor,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
      return;
    }
    if (action == ProductLocationAction.move) {
      await openMoveSelectedDialog(context);
    } else if (action == ProductLocationAction.swap) {
      if (swapGroupAIds.isEmpty) return;
      startSwapGroupBPicking();
      Get.snackbar(
        'swapProductLocation'.tr,
        'swapPickGroupB'.tr,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.secondaryColor,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
    }
  }

  List<AllStockProductsModel> _productsByIds(List<String> ids) {
    final byId = <String, AllStockProductsModel>{};
    for (final p in allProducts) {
      byId[p.productId] = p;
    }
    for (final p in locationFilterProducts) {
      byId[p.productId] = p;
    }
    return ids
        .map((id) => byId[id])
        .whereType<AllStockProductsModel>()
        .toList();
  }

  List<AllStockProductsModel> getSelectedProductsList() =>
      _productsByIds(selectedProductIds);

  String _sectionNameById(String sectionId) {
    for (final s in storeSections) {
      if (s.id == sectionId) return s.name;
    }
    return sectionId;
  }

  Future<void> openMoveSelectedDialog(BuildContext context) async {
    if (selectedProductIds.isEmpty) return;
    await ensureStoreSectionsLoaded();
    if (!context.mounted) return;
    final activeSections =
        storeSections.where((s) => s.isActive).toList(growable: false);
    if (activeSections.isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'noData'.tr,
      );
      return;
    }
    final picked = await showProductLocationMoveDialog(
      context: context,
      sections: activeSections,
    );
    if (!context.mounted || picked == null) return;
    final products = getSelectedProductsList();
    final confirmed = await showProductLocationMoveConfirm(
      context,
      products: products,
      targetSectionName: _sectionNameById(picked.sectionId),
    );
    if (!context.mounted || !confirmed) return;
    await executeMoveSelectedProducts(sectionId: picked.sectionId);
  }

  Future<void> executeMoveSelectedProducts({
    required String sectionId,
  }) async {
    if (selectedProductIds.isEmpty) return;
    final ids = selectedProductIds
        .map((id) => int.tryParse(id))
        .whereType<int>()
        .toList();
    if (ids.isEmpty) return;
    try {
      isLocationActionBusy.value = true;
      await stockLocationInteractor.moveProducts(
        productIds: ids,
        sectionId: sectionId,
      );
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productsLocationMoved'.tr,
      );
      exitLocationSelection();
      await refreshAfterStoreSectionsChanged();
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isLocationActionBusy.value = false;
    }
  }

  Future<void> executeSwapSelectedProducts({BuildContext? context}) async {
    if (!canExecuteSwap) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'swapNeedsTwoGroups'.tr,
      );
      return;
    }
    final idsA =
        swapGroupAIds.map((id) => int.tryParse(id)).whereType<int>().toList();
    final idsB =
        swapGroupBIds.map((id) => int.tryParse(id)).whereType<int>().toList();
    if (idsA.isEmpty || idsB.isEmpty) return;

    final ctx = context ?? Get.context;
    if (ctx == null) return;
    final groupA = _productsByIds(swapGroupAIds);
    final groupB = _productsByIds(swapGroupBIds);
    await ensureStoreSectionsLoaded();
    if (!ctx.mounted) return;
    final activeSections =
        storeSections.where((s) => s.isActive).toList(growable: false);
    if (activeSections.isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'noData'.tr,
      );
      return;
    }
    final swapTargets = await showSwapGroupTargetsDialog(
      context: ctx,
      sections: activeSections,
    );
    if (!ctx.mounted ||
        swapTargets == null ||
        swapTargets.groupA == null ||
        swapTargets.groupB == null) {
      return;
    }

    final confirmed = await showProductLocationSwapConfirm(
      ctx,
      groupA: groupA,
      groupB: groupB,
      targets: swapTargets,
    );
    if (!ctx.mounted || !confirmed) return;

    try {
      isLocationActionBusy.value = true;
      await stockLocationInteractor.swapProductGroups(
        groupA: idsA,
        groupB: idsB,
        groupATarget: swapTargets.groupA!,
        groupBTarget: swapTargets.groupB!,
      );
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productsLocationSwapped'.tr,
      );
      exitLocationSelection();
      await refreshAfterStoreSectionsChanged();
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isLocationActionBusy.value = false;
    }
  }

  String? get selectedProductSectionName {
    final id = selectedProductStoreSectionId.value;
    if (id == null || id.isEmpty) return null;
    for (final s in storeSections) {
      if (s.id == id) return s.name;
    }
    return null;
  }

  Future<void> refreshStoreSections() async {
    try {
      final list =
          await stockLocationInteractor.loadSections(includeInactive: true);
      storeSections.assignAll(list);
      update();
    } catch (_) {}
  }

  /// Reload sections, product list, and location tab after section CRUD.
  Future<void> refreshAfterStoreSectionsChanged() async {
    final filterSectionId = productListFilters.value.storeSectionId;
    final locationSectionId = selectedLocationSectionId.value;
    final editSectionId = selectedProductStoreSectionId.value;

    await refreshStoreSections();

    final sectionIds = storeSections.map((s) => s.id).toSet();

    if (editSectionId != null && !sectionIds.contains(editSectionId)) {
      selectedProductStoreSectionId.value = null;
      final p = productDetails.value;
      if (p != null) {
        p.storeSectionId = null;
        p.storeSectionName = null;
        productDetails.refresh();
      }
    } else if (editSectionId != null) {
      final p = productDetails.value;
      if (p != null) {
        p.storeSectionName = selectedProductSectionName;
        productDetails.refresh();
      }
    }

    if (filterSectionId != null &&
        !isUnassignedStoreSectionFilter(filterSectionId) &&
        !sectionIds.contains(filterSectionId)) {
      productListFilters.value = productListFilters.value.copyWith(
        clearStoreSectionId: true,
      );
      selectedLocationSectionId.value = null;
    }

    await reloadProductsList();

    if (locationSectionId != null &&
        !isUnassignedStoreSectionFilter(locationSectionId) &&
        !sectionIds.contains(locationSectionId)) {
      selectedLocationSectionId.value = null;
      locationFilterProducts.clear();
    } else if (selectedLocationSectionId.value != null) {
      await selectLocationFilter(selectedLocationSectionId.value);
    }

    update();
  }

  Future<void> reloadProductsList() async {
    _productsPage = 1;
    _hasMoreProducts = true;
    allProducts.clear();
    final filters = productListFilters.value.hasActiveFilters
        ? productListFilters.value
        : null;
    final showLoader = currentTab.value == 0;
    try {
      if (showLoader) {
        isLoading(true);
        update();
      }
      final result = await getAllStockUsecase.call(
        page: 1,
        ifCombinations: false,
        ifCloseouts: false,
        filters: filters,
      );
      _mergeStockItems(allProducts, result.products);
      productListTotalCount.value = filters != null ? result.total : 0;
      _productsPage = 2;
      _hasMoreProducts = result.currentPage < result.lastPage;
    } on ServerFailure {
      // Snackbar already shown in StockImplement.
    } on NoConnectionFailure catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errMessage,
      );
    } finally {
      if (showLoader) {
        isLoading(false);
      }
      update();
    }
  }

  Future<void> refreshVisibleProductsAfterCostChange() async {
    final query = stockSearchActiveQuery.value.trim();
    if (query.isNotEmpty) {
      await getSearchProducts(name: query);
      return;
    }
    if (currentTab.value == 3 && selectedLocationSectionId.value != null) {
      await selectLocationFilter(selectedLocationSectionId.value);
      return;
    }
    if (currentTab.value == 0) {
      await reloadProductsList();
      return;
    }
    await pullToRefresh();
  }

  Future<void> ensureStoreSectionsLoaded() async {
    if (storeSections.isEmpty) {
      await refreshStoreSections();
    }
  }

  Future<void> selectLocationFilter(String? sectionId) async {
    exitDeleteSelection();
    selectedLocationSectionId.value = sectionId;
    locationFilterProducts.clear();
    locationFilterTotalCount.value = 0;
    locationProductsPage = 1;
    locationProductsLastPage = 1;
    if (sectionId == null || sectionId.isEmpty) {
      update();
      return;
    }
    isLoading(true);
    update();
    try {
      final res = await stockLocationInteractor.loadProductsByLocation(
        sectionId: sectionId,
        page: 1,
        perPage: locationTableView.value ? 40 : 15,
      );
      locationFilterProducts.assignAll(res.products);
      locationProductsPage = res.currentPage;
      locationProductsLastPage = res.lastPage;
      locationFilterTotalCount.value = res.total;
    } catch (_) {
      locationFilterProducts.clear();
      locationFilterTotalCount.value = 0;
    } finally {
      isLoading(false);
      update();
    }
  }

  Future<void> loadMoreLocationFilterProducts() async {
    final sectionId = selectedLocationSectionId.value;
    if (sectionId == null ||
        sectionId.isEmpty ||
        locationProductsLoadingMore.value) {
      return;
    }
    if (locationProductsPage >= locationProductsLastPage) {
      return;
    }
    locationProductsLoadingMore.value = true;
    update();
    try {
      final next = locationProductsPage + 1;
      final res = await stockLocationInteractor.loadProductsByLocation(
        sectionId: sectionId,
        page: next,
        perPage: locationTableView.value ? 40 : 15,
      );
      if (selectedLocationSectionId.value != sectionId) return;
      for (final p in res.products) {
        if (!locationFilterProducts.any((x) => x.productId == p.productId)) {
          locationFilterProducts.add(p);
        }
      }
      locationProductsPage = res.currentPage;
      locationProductsLastPage = res.lastPage;
    } catch (_) {
    } finally {
      locationProductsLoadingMore.value = false;
      update();
    }
  }

  Future<void> setLocationTableView(bool enabled) async {
    if (!canUseLocationQuickEditTable || locationTableView.value == enabled) {
      return;
    }
    locationTableView.value = enabled;
    final sectionId = selectedLocationSectionId.value;
    if (sectionId != null && sectionId.isNotEmpty) {
      await selectLocationFilter(sectionId);
    } else {
      update();
    }
  }

  bool isLocationPriceSaving(String productId, String field) {
    return locationPriceSavingKeys.contains('$productId:$field');
  }

  Future<void> saveLocationProductPrice({
    required AllStockProductsModel product,
    required String field,
    required String value,
  }) async {
    if (!canUseLocationQuickEditTable) return;
    final trimmed = value.trim();
    const numericFields = {
      'normailPrice',
      'wholesalePrice',
      'price',
      'min_sale_price',
      'stock',
      'min_stock',
      'discount',
      'rotation_date',
    };
    const requiredTextFields = {'product_code', 'nameAr'};
    if (requiredTextFields.contains(field) && trimmed.isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'invalidValue'.tr,
      );
      return;
    }
    if (numericFields.contains(field) &&
        (trimmed.isEmpty || double.tryParse(trimmed) == null)) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'invalidPrice'.tr,
      );
      return;
    }

    final key = '${product.productId}:$field';
    if (locationPriceSavingKeys.contains(key)) return;
    locationPriceSavingKeys.add(key);
    try {
      final updated = await stockDatasource.updateQuickEditProductPrice(
        productId: product.productId,
        field: field,
        value: trimmed,
      );
      final index = locationFilterProducts.indexWhere(
        (p) => p.productId == product.productId,
      );
      if (index != -1) {
        locationFilterProducts[index] = updated;
      }
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productUpdatedSuccess'.tr,
      );
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } finally {
      locationPriceSavingKeys.remove(key);
    }
  }

  void setProductStoreSection(String? sectionId) {
    selectedProductStoreSectionId.value = sectionId;
    update();
  }

  Future<void> createStoreSection({required String name}) async {
    final section = await stockLocationInteractor.createSection(name: name);
    storeSections.add(section);
    selectedProductStoreSectionId.value = section.id;
    update();
  }

  Future<void> deactivateStoreSection(String id) async {
    await stockLocationInteractor.deactivateSection(id);
    await refreshAfterStoreSectionsChanged();
  }

  void _resetEditMediaState() {
    existingNormalMedia.clear();
    existingViewMedia.clear();
    existingThreeDMedia.clear();
    pendingDeleteNormalIds.clear();
    pendingDeleteViewIds.clear();
    pendingDeleteThreeDIds.clear();
    pendingDeleteExistingVideo.value = false;
    existingVideoUrlForEdit = null;
  }

  List<ProductMediaItem> _mediaItemsForEdit(
    List<ProductMediaItem>? items,
    List<String>? urls,
  ) {
    if (items != null && items.isNotEmpty) {
      return items
          .where(
            (e) =>
                e.id.isNotEmpty &&
                (e.url ?? '').isNotEmpty &&
                e.url != 'no image',
          )
          .toList();
    }
    return [];
  }

  void toggleSubCategory(String id) {
    if (selectedSubCategoryIds.contains(id)) {
      selectedSubCategoryIds.remove(id);
    } else {
      selectedSubCategoryIds.add(id);
    }
    update();
  }

  Future<void> pickNormalImages() async {
    final files = await pickProductPhotos();
    if (files.isNotEmpty) {
      pendingNormalImages.addAll(files);
      update();
    }
  }

  Future<void> pickViewImages() async {
    final files = await pickProductPhotos();
    if (files.isNotEmpty) {
      pendingViewImages.addAll(files);
      update();
    }
  }

  Future<void> pickThreeDImages() async {
    final files = await pickProductPhotos();
    if (files.isNotEmpty) {
      pendingThreeDImages.addAll(files);
      update();
    }
  }

  static const _allowedVideoSuffixes = ['.mp4', '.mov', '.avi', '.webm'];

  Future<void> pickProductVideo() async {
    final f = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (f == null) return;
    final name = f.name.toLowerCase();
    final ok = _allowedVideoSuffixes.any((e) => name.endsWith(e));
    if (!ok) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'videoFormatInvalid'.tr,
      );
      return;
    }
    pendingVideo = f;
    if (existingVideoUrlForEdit != null &&
        existingVideoUrlForEdit!.isNotEmpty) {
      pendingDeleteExistingVideo.value = true;
    }
    update();
  }

  void clearPendingMedia() {
    pendingNormalImages.clear();
    pendingViewImages.clear();
    pendingThreeDImages.clear();
    pendingVideo = null;
    update();
  }

  void removePendingNormalAt(int index) {
    if (index >= 0 && index < pendingNormalImages.length) {
      pendingNormalImages.removeAt(index);
    }
    update();
  }

  void removePendingViewAt(int index) {
    if (index >= 0 && index < pendingViewImages.length) {
      pendingViewImages.removeAt(index);
    }
    update();
  }

  void removePendingThreeDAt(int index) {
    if (index >= 0 && index < pendingThreeDImages.length) {
      pendingThreeDImages.removeAt(index);
    }
    update();
  }

  Future<void> confirmRemoveExistingNormal(ProductMediaItem item) async {
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: Text('deleteMediaConfirmTitle'.tr),
        content: Text('deleteMediaConfirmMessage'.tr),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr)),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('delete'.tr),
          ),
        ],
      ),
      barrierDismissible: false,
    );
    if (ok == true) {
      existingNormalMedia.removeWhere((e) => e.id == item.id);
      if (item.id.isNotEmpty) {
        pendingDeleteNormalIds.add(item.id);
      }
      update();
    }
  }

  Future<void> confirmRemoveExistingView(ProductMediaItem item) async {
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: Text('deleteMediaConfirmTitle'.tr),
        content: Text('deleteMediaConfirmMessage'.tr),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr)),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('delete'.tr),
          ),
        ],
      ),
      barrierDismissible: false,
    );
    if (ok == true) {
      existingViewMedia.removeWhere((e) => e.id == item.id);
      if (item.id.isNotEmpty) {
        pendingDeleteViewIds.add(item.id);
      }
      update();
    }
  }

  Future<void> confirmRemoveExistingThreeD(ProductMediaItem item) async {
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: Text('deleteMediaConfirmTitle'.tr),
        content: Text('deleteMediaConfirmMessage'.tr),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr)),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('delete'.tr),
          ),
        ],
      ),
      barrierDismissible: false,
    );
    if (ok == true) {
      existingThreeDMedia.removeWhere((e) => e.id == item.id);
      if (item.id.isNotEmpty) {
        pendingDeleteThreeDIds.add(item.id);
      }
      update();
    }
  }

  Future<void> confirmRemoveExistingVideo() async {
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: Text('deleteMediaConfirmTitle'.tr),
        content: Text('deleteVideoConfirmMessage'.tr),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr)),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('delete'.tr),
          ),
        ],
      ),
      barrierDismissible: false,
    );
    if (ok == true) {
      pendingDeleteExistingVideo.value = true;
      existingVideoUrlForEdit = null;
      pendingVideo = null;
      update();
    }
  }

  late AnimationController animController;
  late Animation<double> opacityAnimation;
  late Animation<double> sizeAnimation;

  void toggleAddMenu() {
    isAddMenuOpen.value = !isAddMenuOpen.value;
  }

  final items = <SizedModel>[].obs;

  final RxList<String> productSizeOptions = <String>[].obs;

  Future<void> loadProductSizeOptions({String? productId}) async {
    try {
      final list =
          await getProductSizeOptionsUsecase.call(productId: productId);
      productSizeOptions.assignAll(list);
    } catch (_) {
      productSizeOptions.clear();
    }
    update();
  }

  void addSized() {
    items.add(SizedModel());
    update();
  }

  void removeItem(int index) {
    if (index < 0 || index >= items.length) {
      return;
    }
    items.removeAt(index);
    update();
  }

  void addColorToSize(int sizeIndex) {
    items[sizeIndex].colors.add(ColorModel());
    update();
  }

  void removeColorFromSize(int sizeIndex, int colorIndex) {
    if (items[sizeIndex].colors.length > 1) {
      items[sizeIndex].colors.removeAt(colorIndex);
    }
    update();
  }

  void addEmptySizeColorRow() {
    final sz = SizedModel();
    sz.colors.add(ColorModel());
    items.add(sz);
    update();
  }

  Future<void> pickSizeColorImage(int sizeIdx, int colorIdx) async {
    if (sizeIdx < 0 || sizeIdx >= items.length) return;
    final colors = items[sizeIdx].colors;
    if (colorIdx < 0 || colorIdx >= colors.length) return;
    final files = await pickProductPhotos(multiple: false);
    if (files.isEmpty) return;
    final picked = files.single;
    colors[colorIdx].pendingImage = picked;
    update();
  }

  void clearSizeColorImage(int sizeIdx, int colorIdx) {
    if (sizeIdx < 0 || sizeIdx >= items.length) return;
    final colors = items[sizeIdx].colors;
    if (colorIdx < 0 || colorIdx >= colors.length) return;
    colors[colorIdx].pendingImage = null;
    colors[colorIdx].existingImageUrl = null;
    colors[colorIdx].clearImage = true;
    update();
  }

  /// Add a new color entry under an existing or new size block.
  void addSizeColorEntry({
    required String size,
    required String colorAr,
    required String colorEn,
    required String colorAbbr,
    required String qty,
    required String price,
    String wholesalePrice = '',
    String discount = '',
    String openingCost = '',
  }) {
    SizedModel? existingSized;
    for (final s in items) {
      if (s.sizeController.text.trim() == size.trim()) {
        existingSized = s;
        break;
      }
    }
    final c = ColorModel();
    c.colorController.text = colorAr;
    c.colorEnController.text = colorEn;
    c.colorAbbrController.text = colorAbbr;
    c.quantityController.text = qty;
    c.priceController.text = price;
    c.wholesalePriceController.text = wholesalePrice;
    c.discountController.text = discount;
    c.openingCostController.text = openingCost;

    if (existingSized != null) {
      existingSized.colors.add(c);
    } else {
      final newSized = SizedModel();
      newSized.sizeController.text = size;
      newSized.colors.clear();
      newSized.colors.add(c);
      items.add(newSized);
    }
    update();
  }

  /// Update an existing color entry (by size/color index).
  void updateSizeColorEntry({
    required int sizeIdx,
    required int colorIdx,
    required String size,
    required String colorAr,
    required String colorEn,
    required String colorAbbr,
    required String qty,
    required String price,
    String wholesalePrice = '',
    String discount = '',
    String openingCost = '',
  }) {
    if (sizeIdx < 0 || sizeIdx >= items.length) return;
    final sz = items[sizeIdx];
    sz.sizeController.text = size;
    if (colorIdx < 0 || colorIdx >= sz.colors.length) return;
    final c = sz.colors[colorIdx];
    c.colorController.text = colorAr;
    c.colorEnController.text = colorEn;
    c.colorAbbrController.text = colorAbbr;
    c.quantityController.text = qty;
    c.priceController.text = price;
    c.wholesalePriceController.text = wholesalePrice;
    c.discountController.text = discount;
    c.openingCostController.text = openingCost;
    update();
  }

  /// Remove a color entry; removes its parent size block if it was the last color.
  void removeSizeColorEntry(int sizeIdx, int colorIdx) {
    if (sizeIdx < 0 || sizeIdx >= items.length) return;
    final sz = items[sizeIdx];
    if (colorIdx < 0 || colorIdx >= sz.colors.length) return;
    sz.colors[colorIdx].onClose();
    sz.colors.removeAt(colorIdx);
    if (sz.colors.isEmpty) {
      sz.onClose();
      items.removeAt(sizeIdx);
    }
    update();
  }

  int get productStockTotal {
    final v = int.tryParse(stockController.text.trim());
    return v == null || v < 0 ? 0 : v;
  }

  int totalSizeColorQuantity({
    int? excludeSizeIdx,
    int? excludeColorIdx,
  }) {
    var sum = 0;
    for (var i = 0; i < items.length; i++) {
      final sz = items[i];
      for (var j = 0; j < sz.colors.length; j++) {
        if (excludeSizeIdx == i && excludeColorIdx == j) {
          continue;
        }
        final q = int.tryParse(sz.colors[j].quantityController.text.trim());
        if (q != null && q > 0) {
          sum += q;
        }
      }
    }
    return sum;
  }

  /// Returns localized error message key suffix or null if valid.
  String? validateSizeColorQuantity(
    String qty, {
    int? excludeSizeIdx,
    int? excludeColorIdx,
  }) {
    final parsed = int.tryParse(qty.trim());
    if (parsed == null || parsed < 0) {
      return 'sizeColorQtyInvalid';
    }
    final stock = productStockTotal;
    if (parsed > stock) {
      return 'sizeColorQtyExceedsStock';
    }
    final others = totalSizeColorQuantity(
      excludeSizeIdx: excludeSizeIdx,
      excludeColorIdx: excludeColorIdx,
    );
    if (others + parsed > stock) {
      return 'sizeColorTotalExceedsStock';
    }
    return null;
  }

  String? validateAllSizeColorQuantities() {
    if (items.isEmpty) {
      return null;
    }
    final stock = productStockTotal;
    final total = totalSizeColorQuantity();
    if (total > stock) {
      return 'sizeColorTotalExceedsStock';
    }
    for (var i = 0; i < items.length; i++) {
      for (var j = 0; j < items[i].colors.length; j++) {
        final q = items[i].colors[j].quantityController.text.trim();
        final err = validateSizeColorQuantity(
          q,
          excludeSizeIdx: i,
          excludeColorIdx: j,
        );
        if (err != null) {
          return err;
        }
      }
    }
    return null;
  }

  /// Flat list of size+color entries for table display.
  List<SizeColorEntry> get flatSizeColorEntries {
    final result = <SizeColorEntry>[];
    for (var i = 0; i < items.length; i++) {
      final sz = items[i];
      for (var j = 0; j < sz.colors.length; j++) {
        result.add(SizeColorEntry(
          sizeIdx: i,
          colorIdx: j,
          size: sz.sizeController.text,
          color: sz.colors[j],
        ));
      }
    }
    return result;
  }

  final newComposition = <NewCompositionModel>[NewCompositionModel()].obs;

  void addComposition() {
    newComposition.add(NewCompositionModel());
    update();
  }

  void removeComposition(int index) {
    if (newComposition.length > 1) {
      newComposition.removeAt(index);
    }
    update();
  }

  final RxInt totalCost = 0.obs;
  final RxInt totalQuantity = 0.obs;

  void calculateGrandTotal() {
    int cost = 0;
    int quantity = 0;

    for (NewCompositionModel item in newComposition) {
      cost += item.totalPrice.value.toInt();
    }
    for (NewCompositionModel item in newComposition) {
      quantity += item.totalQuantity.value;
    }

    totalCost.value = cost;
    totalQuantity.value = quantity;
  }

  List<Map<String, String>> addList = [
    {
      'title': 'newClearance',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.CLOSEOUTSSCREEN,
    },
    {
      'title': 'newProductComposition',
      'icon': AssetsManager.invoiceIcon,
      'route': AppRoutes.ADDCOMBINATIONSCREEN,
    },
  ];

  final RxBool isLoading = false.obs;

  /// حفظ المنتج (إضافة/تعديل) — منفصل عن [isLoading] لقائمة المنتجات حتى لا يبقى زر الحفظ يدور بلا نهاية.
  final RxBool isSubmittingProduct = false.obs;

  final RxBool isProductLoading = false.obs;
  final RxBool isSearchLoading = false.obs;
  final TextEditingController stockSearchQueryController =
      TextEditingController();
  final RxString stockSearchActiveQuery = ''.obs;
  final RxList<String> stockSearchHistory = <String>[].obs;
  Timer? _stockSearchDebounce;
  int _stockSearchRequestSerial = 0;

  final RxBool isLoadingMore = false.obs;
  final RxBool isNegativeStockLoading = false.obs;
  final RxList<NegativeStockItemModel> negativeStockItems =
      <NegativeStockItemModel>[].obs;
  final TextEditingController negativeStockSearchController =
      TextEditingController();
  final RxString negativeStockSearch = ''.obs;
  final RxInt negativeStockMissingQuantity = 0.obs;
  final RxDouble negativeStockPendingCostQuantity = 0.0.obs;

  List<NegativeStockItemModel> get filteredNegativeStockItems {
    final query = negativeStockSearch.value.trim().toLowerCase();
    if (query.isEmpty) return negativeStockItems;
    return negativeStockItems
        .where((row) =>
            row.productName.toLowerCase().contains(query) ||
            row.productCode.toLowerCase().contains(query) ||
            (row.variantLabel?.toLowerCase().contains(query) ?? false) ||
            (row.lastCreatedByName?.toLowerCase().contains(query) ?? false) ||
            (row.lastInvoiceNumber?.toLowerCase().contains(query) ?? false))
        .toList(growable: false);
  }

  Future<void> loadNegativeStock() async {
    if (userType != 'admin' || isNegativeStockLoading.value) return;
    try {
      isNegativeStockLoading(true);
      final result = await stockDatasource.getNegativeStock();
      negativeStockItems.assignAll(result.items);
      negativeStockMissingQuantity.value = result.missingQuantity;
      negativeStockPendingCostQuantity.value = result.pendingCostQuantity;
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } finally {
      isNegativeStockLoading(false);
      update();
    }
  }

  final RxBool isAddMenuOpen = false.obs;

  /// `null` = إنشاء منتج جديد؛ وإلا تعديل المنتج ذو الـ id.
  final Rxn<String> editingProductId = Rxn<String>();

  /// إنشاء بيانات المنتج من داخل فاتورة الشراء، من دون مخزون افتتاحي.
  final RxBool purchaseProductCreationMode = false.obs;

  /// يطابق `save_scope` في الـ API: `full` أو `local_only`.
  final RxBool saveScopeFull = true.obs;

  void scrollToTop() {
    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
    );
  }

  void _onScroll() {
    if (!scrollController.hasClients) {
      return;
    }
    if (currentTab.value == 3 ||
        currentTab.value == 4 ||
        isSaleBlockedTab ||
        isNegativeStockTab ||
        isQuickEditTab) {
      if (currentTab.value == 3 &&
          scrollController.position.pixels >=
              scrollController.position.maxScrollExtent - 120) {
        Future<void>(() async => loadMoreLocationFilterProducts());
      }
      if (isQuickEditTab &&
          scrollController.position.pixels >=
              scrollController.position.maxScrollExtent - 120 &&
          quickEditHasMore &&
          !isQuickEditLoadingMore.value) {
        getQuickEditProducts(isRefresh: true);
      }
      return;
    }
    if (scrollController.position.pixels >=
        scrollController.position.maxScrollExtent - 1) {
      if (!isLoading.value && !isLoadingMore.value && _hasMoreForCurrentTab) {
        Future<void>(() async => getAllProducts(isRefresh: true));
      }
    }
  }

  final Rx<StockProductFilters> productListFilters =
      StockProductFilters.empty.obs;

  final RxList<AllStockProductsModel> allProducts =
      <AllStockProductsModel>[].obs;

  final RxList<AllStockProductsModel> allClearances =
      <AllStockProductsModel>[].obs;

  final RxList<AllStockProductsModel> allCombinations =
      <AllStockProductsModel>[].obs;
  final RxList<AllStockProductsModel> deletedProducts =
      <AllStockProductsModel>[].obs;
  final RxList<QuickEditProductRowState> quickEditRows =
      <QuickEditProductRowState>[].obs;
  final RxBool isQuickEditLoading = false.obs;
  final RxBool isQuickEditLoadingMore = false.obs;
  final RxBool quickEditOnlyUnmarked = false.obs;
  final RxnString quickEditEditingProductId = RxnString();
  int _productsPage = 1;
  int _clearancesPage = 1;
  int _combinationsPage = 1;
  int _deletedProductsPage = 1;
  int quickEditPage = 1;
  int quickEditLastPage = 1;
  bool _hasMoreProducts = true;
  bool _hasMoreClearances = true;
  bool _hasMoreCombinations = true;
  bool _hasMoreDeletedProducts = true;
  bool quickEditHasMore = true;

  int get page {
    switch (currentTab.value) {
      case 1:
        return _clearancesPage;
      case 2:
        return _combinationsPage;
      case 5:
        return _deletedProductsPage;
      default:
        return _productsPage;
    }
  }

  set page(int value) {
    switch (currentTab.value) {
      case 1:
        _clearancesPage = value;
        break;
      case 2:
        _combinationsPage = value;
        break;
      case 5:
        _deletedProductsPage = value;
        break;
      default:
        _productsPage = value;
        break;
    }
  }

  bool get _hasMoreForCurrentTab {
    switch (currentTab.value) {
      case 1:
        return _hasMoreClearances;
      case 2:
        return _hasMoreCombinations;
      case 5:
        return _hasMoreDeletedProducts;
      default:
        return _hasMoreProducts;
    }
  }

  set _hasMoreForCurrentTab(bool value) {
    switch (currentTab.value) {
      case 1:
        _hasMoreClearances = value;
        break;
      case 2:
        _hasMoreCombinations = value;
        break;
      case 5:
        _hasMoreDeletedProducts = value;
        break;
      default:
        _hasMoreProducts = value;
        break;
    }
  }

  void _resetPaginationForCurrentTab() {
    page = 1;
    _hasMoreForCurrentTab = true;
  }

  Future<void> applyProductFilters(StockProductFilters filters) async {
    productListFilters.value = filters;
    _resetPaginationForCurrentTab();
    allProducts.clear();
    await getAllProducts();
    if (stockSearchActiveQuery.value.trim().isNotEmpty) {
      await getSearchProducts(name: stockSearchActiveQuery.value);
    }
  }

  Future<void> clearProductFilters() async {
    productListFilters.value = StockProductFilters.empty;
    productListTotalCount.value = 0;
    _resetPaginationForCurrentTab();
    allProducts.clear();
    await getAllProducts();
    if (stockSearchActiveQuery.value.trim().isNotEmpty) {
      await getSearchProducts(name: stockSearchActiveQuery.value);
    }
  }

  Future<void> applyStoreLocationFilterFromFab({
    String? sectionId,
  }) async {
    if (currentTab.value != 0) {
      currentTab.value = 0;
    }
    final base = productListFilters.value;
    final filters = StockProductFilters(
      search: base.search,
      categoryId: base.categoryId,
      subCategoryId: base.subCategoryId,
      storeSectionId: sectionId,
      costPriceStatus: base.costPriceStatus,
      stockStatus: base.stockStatus,
      saleStatus: base.saleStatus,
      dateFrom: base.dateFrom,
      dateTo: base.dateTo,
      sortBy: base.sortBy,
      sortDirection: base.sortDirection,
    );
    selectedLocationSectionId.value = sectionId;
    await applyProductFilters(filters);
  }

  Future<void> clearStoreLocationFilterFromFab() async {
    final base = productListFilters.value;
    selectedLocationSectionId.value = null;
    await applyProductFilters(
      StockProductFilters(
        search: base.search,
        categoryId: base.categoryId,
        subCategoryId: base.subCategoryId,
        costPriceStatus: base.costPriceStatus,
        stockStatus: base.stockStatus,
        saleStatus: base.saleStatus,
        dateFrom: base.dateFrom,
        dateTo: base.dateTo,
        sortBy: base.sortBy,
        sortDirection: base.sortDirection,
      ),
    );
  }

  Future<void> pullToRefresh() async {
    if (isSaleBlockedTab) {
      saleBlockedRefreshVersion.value++;
      return;
    }
    if (isNegativeStockTab) {
      await loadNegativeStock();
      return;
    }
    if (isQuickEditTab) {
      if (isQuickEditLoading.value ||
          isQuickEditLoadingMore.value ||
          quickEditRows.any((row) => row.isSaving.value)) {
        return;
      }
      resetQuickEditPagination();
      await getQuickEditProducts();
      return;
    }
    if (currentTab.value == 4) {
      if (Get.isRegistered<OfferPackagesController>()) {
        await Get.find<OfferPackagesController>().pullToRefresh();
      }
      return;
    }
    if (currentTab.value == 3) {
      final sectionId = selectedLocationSectionId.value;
      await refreshStoreSections();
      if (currentTab.value == 3 &&
          sectionId != null &&
          selectedLocationSectionId.value == sectionId &&
          !isLoading.value) {
        await selectLocationFilter(sectionId);
      }
      return;
    }
    final query = stockSearchActiveQuery.value.trim();
    if (currentTab.value != 5 && query.isNotEmpty) {
      if (!isSearchLoading.value) await getSearchProducts(name: query);
      return;
    }
    if (isLoading.value || isLoadingMore.value) return;
    _resetPaginationForCurrentTab();
    if (currentTab.value == 0) {
      allProducts.clear();
    } else if (currentTab.value == 1) {
      allClearances.clear();
    } else if (currentTab.value == 2) {
      allCombinations.clear();
    } else if (currentTab.value == 5) {
      deletedProducts.clear();
    }
    await getAllProducts();
  }

  Future<void> exportProductsCsv() async {
    if (isProductsCsvBusy.value) {
      return;
    }

    try {
      isProductsCsvBusy(true);
      var exportFilters = productListFilters.value;
      final activeSearch = stockSearchActiveQuery.value.trim().isNotEmpty
          ? stockSearchActiveQuery.value.trim()
          : stockSearchQueryController.text.trim();
      if (activeSearch.isNotEmpty) {
        exportFilters = exportFilters.copyWith(search: activeSearch);
      }
      final filters = exportFilters.hasActiveFilters ? exportFilters : null;
      final bytes = await stockDatasource.exportProductsCsv(filters: filters);
      final dir = await _productsCsvExportDirectory();
      final file = File('${dir.path}/${_productsCsvFileName()}');
      await file.writeAsBytes(bytes, flush: true);
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: '${'productsExported'.tr}\n${file.path}',
      );
      await _showProductsCsvExportActions(file);
    } on ServerException catch (e) {
      _showProductsCsvError(e.errorModel.errorMessage);
    } catch (e) {
      _showProductsCsvError(e.toString());
    } finally {
      isProductsCsvBusy(false);
    }
  }

  Future<void> exportProductsImagesZip() async {
    if (isProductsCsvBusy.value) {
      return;
    }

    try {
      isProductsCsvBusy(true);
      final latest = await stockDatasource.latestProductsImagesZipExport();
      if (latest != null && latest['status']?.toString() == 'completed') {
        final shouldDownload = await Get.dialog<bool>(
          AlertDialog(
            title: Text('stockImagesReadyTitle'.tr),
            content: Text(
              'stockImagesReadyMessage'.trParams({
                'size': latest['file_size_human']?.toString() ?? '',
              }),
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(result: false),
                child: Text('startNewExport'.tr),
              ),
              FilledButton(
                onPressed: () => Get.back(result: true),
                child: Text('download'.tr),
              ),
            ],
          ),
        );
        if (shouldDownload == true) {
          isProductsCsvBusy(false);
          await downloadProductsImagesZipExport(
            latest['id']?.toString() ?? '',
          );
          return;
        }
      } else if (latest != null &&
          ['pending', 'processing'].contains(latest['status']?.toString())) {
        final processed = latest['processed_products']?.toString() ?? '0';
        final total = latest['total_products']?.toString() ?? '0';
        Get.snackbar(
          'stockImagesPreparingTitle'.tr,
          'stockImagesPreparingMessage'.trParams({
            'processed': processed,
            'total': total,
          }),
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.secondaryColor,
          colorText: Colors.white,
          duration: const Duration(seconds: 5),
        );
        return;
      }

      var exportFilters = productListFilters.value;
      final activeSearch = stockSearchActiveQuery.value.trim().isNotEmpty
          ? stockSearchActiveQuery.value.trim()
          : stockSearchQueryController.text.trim();
      if (activeSearch.isNotEmpty) {
        exportFilters = exportFilters.copyWith(search: activeSearch);
      }
      final filters = exportFilters.hasActiveFilters ? exportFilters : null;
      await stockDatasource.startProductsImagesZipExport(filters: filters);
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'stockImagesExportStarted'.tr,
      );
    } on ServerException catch (e) {
      _showProductsCsvError(e.errorModel.errorMessage);
    } catch (e) {
      _showProductsCsvError(e.toString());
    } finally {
      isProductsCsvBusy(false);
    }
  }

  StockProductFilters? currentStockImagesExportFilters() {
    var exportFilters = productListFilters.value;
    final activeSearch = stockSearchActiveQuery.value.trim().isNotEmpty
        ? stockSearchActiveQuery.value.trim()
        : stockSearchQueryController.text.trim();
    if (activeSearch.isNotEmpty) {
      exportFilters = exportFilters.copyWith(search: activeSearch);
    }
    return exportFilters.hasActiveFilters ? exportFilters : null;
  }

  Future<void> startNewProductsImagesZipExport() async {
    if (isProductsCsvBusy.value) {
      return;
    }

    try {
      isProductsCsvBusy(true);
      await stockDatasource.startProductsImagesZipExport(
        filters: currentStockImagesExportFilters(),
      );
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'stockImagesExportStarted'.tr,
      );
    } on ServerException catch (e) {
      _showProductsCsvError(e.errorModel.errorMessage);
    } catch (e) {
      _showProductsCsvError(e.toString());
    } finally {
      isProductsCsvBusy(false);
    }
  }

  Future<void> downloadProductsImagesZipExport(String exportId) async {
    if (exportId.isEmpty) return;
    if (isProductsCsvBusy.value) return;

    try {
      isProductsCsvBusy(true);
      final status = await stockDatasource.productsImagesZipExportStatus(
        exportId: exportId,
      );
      if (status == null || status['status']?.toString() != 'completed') {
        Get.snackbar(
          'stockImagesPreparingTitle'.tr,
          'stockImagesNotReadyYet'.tr,
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.secondaryColor,
          colorText: Colors.white,
        );
        return;
      }
      final bytes = await stockDatasource.downloadProductsImagesZipExport(
        exportId: exportId,
      );
      final dir = await _productsCsvExportDirectory();
      final name = status['file_name']?.toString();
      final file = File(
        '${dir.path}/${name != null && name.isNotEmpty ? name : _productsImagesZipFileName()}',
      );
      await file.writeAsBytes(bytes, flush: true);
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: '${'stockImagesExported'.tr}\n${file.path}',
      );
      await _showProductsZipExportActions(file);
    } on ServerException catch (e) {
      _showProductsCsvError(e.errorModel.errorMessage);
    } catch (e) {
      _showProductsCsvError(e.toString());
    } finally {
      isProductsCsvBusy(false);
    }
  }

  Future<void> _showProductsCsvExportActions(File file) async {
    await Get.bottomSheet<void>(
      SafeArea(
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.insert_drive_file_outlined),
                  title: const Text('فتح الملف'),
                  onTap: () async {
                    Get.back<void>();
                    await OpenFilex.open(file.path);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('فتح موقع الملف'),
                  subtitle: Text(file.parent.path),
                  onTap: () async {
                    Get.back<void>();
                    await OpenFilex.open(file.parent.path);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.ios_share_outlined),
                  title: const Text('مشاركة الملف'),
                  subtitle: const Text('واتساب، ماسنجر، تليجرام، إيميل...'),
                  onTap: () async {
                    Get.back<void>();
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [
                          XFile(
                            file.path,
                            mimeType:
                                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                            name: file.uri.pathSegments.isNotEmpty
                                ? file.uri.pathSegments.last
                                : 'products.xlsx',
                          ),
                        ],
                        text: 'ملف المنتجات',
                      ),
                    );
                  },
                ),
                const Divider(height: 8),
                ListTile(
                  leading: const Icon(Icons.close),
                  title: Text('cancel'.tr),
                  onTap: () => Get.back<void>(),
                ),
              ],
            ),
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Future<void> _showProductsZipExportActions(File file) async {
    await Get.bottomSheet<void>(
      SafeArea(
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_zip_outlined),
                  title: Text('openFile'.tr),
                  onTap: () async {
                    Get.back<void>();
                    await OpenFilex.open(file.path);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('فتح موقع الملف'),
                  subtitle: Text(file.parent.path),
                  onTap: () async {
                    Get.back<void>();
                    await OpenFilex.open(file.parent.path);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.ios_share_outlined),
                  title: Text('shareFile'.tr),
                  subtitle: const Text('واتساب، ماسنجر، تليجرام، إيميل...'),
                  onTap: () async {
                    Get.back<void>();
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [
                          XFile(
                            file.path,
                            mimeType: 'application/zip',
                            name: file.uri.pathSegments.isNotEmpty
                                ? file.uri.pathSegments.last
                                : 'stock_images.zip',
                          ),
                        ],
                        text: 'ملف صور المخزون',
                      ),
                    );
                  },
                ),
                const Divider(height: 8),
                ListTile(
                  leading: const Icon(Icons.close),
                  title: Text('cancel'.tr),
                  onTap: () => Get.back<void>(),
                ),
              ],
            ),
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Future<void> importProductsCsv() async {
    if (isProductsCsvBusy.value) {
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt', 'xlsx', 'xls'],
      allowMultiple: false,
    );
    final path = result?.files.single.path;
    if (path == null || path.isEmpty) {
      return;
    }

    try {
      isProductsCsvBusy(true);
      final preview = await stockDatasource.previewImportProductsCsv(path);
      final confirmed = await _confirmProductsCsvImport(preview);
      if (!confirmed) {
        return;
      }

      final response = await stockDatasource.importProductsCsv(path);
      final updated = response['updated']?.toString() ?? '0';
      final errors = response['errors'];
      final errorsCount = errors is List ? errors.length : 0;
      final message = errorsCount > 0
          ? '${'productsImported'.tr}: $updated - ${'productsImportErrors'.tr}: $errorsCount'
          : '${'productsImported'.tr}: $updated';

      _resetPaginationForCurrentTab();
      allProducts.clear();
      await getAllProducts();

      AppSuccessNotice.show(
        title: 'success'.tr,
        message: message,
      );
    } on ServerException catch (e) {
      _showProductsCsvError(e.errorModel.errorMessage);
    } catch (e) {
      _showProductsCsvError(e.toString());
    } finally {
      isProductsCsvBusy(false);
    }
  }

  Future<bool> _confirmProductsCsvImport(Map<String, dynamic> preview) async {
    final changesRaw = preview['changes'];
    final errorsRaw = preview['errors'];
    final changes = changesRaw is List ? changesRaw : const [];
    final errors = errorsRaw is List ? errorsRaw : const [];

    if (changes.isEmpty) {
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productsImportNoChanges'.tr,
      );
      return false;
    }

    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('productsImportPreviewTitle'.tr),
        content: SizedBox(
          width: Get.width * 0.92,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: Get.height * 0.65),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  'productsImportPreviewMessage'.trParams({
                    'count': changes.length.toString(),
                  }),
                ),
                const SizedBox(height: 12),
                ...changes.map((item) {
                  final map = item is Map ? item : const {};
                  final fieldsRaw = map['fields'];
                  final fields = fieldsRaw is List ? fieldsRaw : const [];
                  final isCreate = map['operation']?.toString() == 'create';
                  final title = isCreate
                      ? '${'newProduct'.tr}: ${map['product_name'] ?? ''}'
                      : '${map['product_name'] ?? ''} #${map['product_id'] ?? ''}';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...fields.map((field) {
                            final fieldMap = field is Map ? field : const {};
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '${fieldMap['label'] ?? ''}: ${fieldMap['old'] ?? ''} -> ${fieldMap['new'] ?? ''}',
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${'productsImportErrors'.tr}: ${errors.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ...errors.take(5).map((e) => Text(e.toString())),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('confirm'.tr),
          ),
        ],
      ),
      barrierDismissible: false,
    );

    return confirmed == true;
  }

  String _productsCsvFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');

    return 'products_${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}.xlsx';
  }

  String _productsImagesZipFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');

    return 'stock_images_${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}.zip';
  }

  Future<Directory> _productsCsvExportDirectory() async {
    if (Platform.isAndroid) {
      final downloadsDir =
          Directory('/storage/emulated/0/Download/Doctor Bike/Products');
      try {
        if (!await downloadsDir.exists()) {
          await downloadsDir.create(recursive: true);
        }
        return downloadsDir;
      } catch (_) {
        // Some Android versions block direct writes to public Downloads.
      }
    }

    final appDir = await getApplicationDocumentsDirectory();
    final fallbackDir = Directory('${appDir.path}/Doctor Bike/Products');
    if (!await fallbackDir.exists()) {
      await fallbackDir.create(recursive: true);
    }
    return fallbackDir;
  }

  void _showProductsCsvError(String message) {
    AppFailureNotice.show(
      title: 'error'.tr,
      message: message,
    );
  }

  void _mergeStockItems(
    RxList<AllStockProductsModel> target,
    List<AllStockProductsModel> incoming,
  ) {
    for (final product in incoming) {
      if (!target.any((p) => p.productId == product.productId)) {
        target.add(product);
      }
    }
  }

  Future<StockProductsPageResult> _fetchStockForCurrentTab() {
    final tab = currentTab.value;
    final perPage = DesktopLayout.isDesktopPlatform ? 60 : 15;
    final filters = tab == 0 && productListFilters.value.hasActiveFilters
        ? productListFilters.value
        : null;
    if (tab == 1) {
      return getAllStockUsecase.call(
        page: page,
        ifCombinations: false,
        ifCloseouts: true,
        perPage: perPage,
      );
    }
    if (tab == 2) {
      return getAllStockUsecase.call(
        page: page,
        ifCombinations: true,
        ifCloseouts: false,
        perPage: perPage,
      );
    }
    if (tab == 5) {
      return stockDatasource.getDeletedProducts(page: page, perPage: perPage);
    }
    return getAllStockUsecase.call(
      page: page,
      ifCombinations: false,
      ifCloseouts: false,
      filters: filters,
      perPage: perPage,
    );
  }

  void resetQuickEditPagination() {
    for (final row in quickEditRows) {
      row.dispose();
    }
    quickEditRows.clear();
    quickEditPage = 1;
    quickEditLastPage = 1;
    quickEditHasMore = true;
    quickEditEditingProductId.value = null;
  }

  Future<void> getQuickEditProducts({bool isRefresh = false}) async {
    if (!isQuickEditTab) return;
    if (isQuickEditLoading.value || isQuickEditLoadingMore.value) return;
    if (isRefresh && !quickEditHasMore) return;

    try {
      if (isRefresh) {
        isQuickEditLoadingMore(true);
      } else if (quickEditRows.isEmpty) {
        isQuickEditLoading(true);
      }

      final result = await stockDatasource.getQuickEditProducts(
        page: quickEditPage,
        perPage: 20,
        filters: productListFilters.value.hasActiveFilters
            ? productListFilters.value
            : null,
      );
      if (result.products.isEmpty) {
        quickEditHasMore = false;
        return;
      }
      quickEditLastPage = result.lastPage;
      quickEditHasMore = result.currentPage < result.lastPage;
      quickEditRows.addAll(
        result.products.map((product) => QuickEditProductRowState(product)),
      );
      quickEditPage++;
    } on ServerException catch (e) {
      if (isRefresh) {
        quickEditHasMore = false;
      }
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } finally {
      isQuickEditLoading(false);
      isQuickEditLoadingMore(false);
    }
  }

  void editQuickEditRow(QuickEditProductRowState row) {
    quickEditEditingProductId.value = row.product.productId;
    row.isEditing.value = true;
  }

  Future<void> saveQuickEditRow(QuickEditProductRowState row) async {
    if (row.isSaving.value) return;
    try {
      row.isSaving(true);
      final updated = await stockDatasource.updateQuickEditProduct(
        row.toProduct(),
        markToday: row.markedToday.value,
      );
      row.replaceProduct(updated);
      row.isEditing(false);
      quickEditEditingProductId.value = null;
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productUpdatedSuccess'.tr,
      );
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } finally {
      row.isSaving(false);
    }
  }

  Future<void> toggleQuickEditMark(QuickEditProductRowState row) async {
    if (row.isSaving.value) return;
    final next = !row.markedToday.value;
    try {
      row.markedToday.value = next;
      row.isSaving(true);
      final updated = await stockDatasource.markQuickEditProduct(
        productId: row.product.productId,
        marked: next,
      );
      row.replaceProduct(updated);
    } on ServerException catch (e) {
      row.markedToday.value = !next;
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
    } finally {
      row.isSaving(false);
    }
  }

  // Get stock list for the active tab only (avoids 3× API calls and rate limits).
  Future<void> getAllProducts({bool isRefresh = false}) async {
    final tab = currentTab.value;
    if (tab == 3 || tab == 4 || isNegativeStockTab || isSaleBlockedTab) {
      isLoading(false);
      isLoadingMore(false);
      return;
    }
    if (isLoading.value || isLoadingMore.value) {
      return;
    }
    if (isRefresh && !_hasMoreForCurrentTab) {
      return;
    }

    final listEmpty = tab == 0
        ? allProducts.isEmpty
        : tab == 1
            ? allClearances.isEmpty
            : tab == 2
                ? allCombinations.isEmpty
                : deletedProducts.isEmpty;

    try {
      if (isRefresh) {
        isLoadingMore(true);
      } else if (listEmpty) {
        isLoading(true);
      }

      final result = await _fetchStockForCurrentTab();
      if (tab != currentTab.value) {
        return;
      }
      if (result.products.isEmpty) {
        _hasMoreForCurrentTab = false;
        if (tab == 0 && page == 1) {
          productListTotalCount.value =
              productListFilters.value.hasActiveFilters ? result.total : 0;
        }
        return;
      }
      if (tab == 0) {
        if (page == 1) {
          productListTotalCount.value =
              productListFilters.value.hasActiveFilters ? result.total : 0;
        }
        _mergeStockItems(allProducts, result.products);
        _hasMoreForCurrentTab = result.currentPage < result.lastPage;
      } else if (tab == 1) {
        _mergeStockItems(allClearances, result.products);
        _hasMoreForCurrentTab = result.currentPage < result.lastPage;
      } else if (tab == 2) {
        _mergeStockItems(allCombinations, result.products);
        _hasMoreForCurrentTab = result.currentPage < result.lastPage;
      } else if (tab == 5) {
        _mergeStockItems(deletedProducts, result.products);
        _hasMoreForCurrentTab = result.currentPage < result.lastPage;
      }
      page++;
    } on ServerFailure {
      // Snackbar already shown in StockImplement.
    } on NoConnectionFailure catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errMessage,
      );
    } finally {
      isLoadingMore(false);
      isLoading(false);
      update();
    }
  }

  Rxn<ProductDetailsModel> productDetails = Rxn<ProductDetailsModel>();

  Future<bool> setProductSaleBlocked(
      ProductDetailsModel product, bool blocked) async {
    try {
      await stockDatasource.setProductSaleBlocked(
          productId: product.id, blocked: blocked);
      await getProductDetails(productId: product.id);
      saleBlockedRefreshVersion.value++;
      await reloadProductsList();
      if (stockSearchActiveQuery.value.trim().isNotEmpty) {
        await getSearchProducts(name: stockSearchActiveQuery.value);
      }
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: blocked ? 'تم منع المنتج من البيع' : 'تم السماح ببيع المنتج',
      );
      return true;
    } on ServerException catch (e) {
      AppFailureNotice.show(
          title: 'error'.tr, message: e.errorModel.errorMessage);
      return false;
    } catch (_) {
      AppFailureNotice.show(
          title: 'error'.tr, message: 'تعذر تحديث حالة البيع');
      return false;
    }
  }

  // get product details
  Future<void> getProductDetails({required String productId}) async {
    isProductLoading(true);
    productDetails.value =
        await getProductDetailsUsecase.call(productId: productId);
    isProductLoading(false);
    update();
  }

  Future<bool> adjustProductStock({
    required String productId,
    String? sizeColorId,
    required int actualQuantity,
    required String reason,
    String? notes,
    double? unitCost,
    String currency = 'شيكل',
  }) async {
    try {
      await stockDatasource.adjustProductStock(
        productId: productId,
        sizeColorId: sizeColorId,
        actualQuantity: actualQuantity,
        reason: reason,
        notes: notes,
        unitCost: unitCost,
        currency: currency,
      );
      await getProductDetails(productId: productId);
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productUpdatedSuccess'.tr,
      );
      return true;
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
      return false;
    } catch (_) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'somethingWrong'.tr,
      );
      return false;
    }
  }

  Future<bool> updateProductCostPrice({
    required String productId,
    String? sizeColorId,
    required double costPrice,
    required String reason,
    String? notes,
    String currency = 'شيكل',
  }) async {
    try {
      await stockDatasource.updateProductCostPrice(
        productId: productId,
        sizeColorId: sizeColorId,
        costPrice: costPrice,
        reason: reason,
        notes: notes,
        currency: currency,
      );
      await getProductDetails(productId: productId);
      await reloadProductsList();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: 'productUpdatedSuccess'.tr,
      );
      return true;
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
      return false;
    } catch (_) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'somethingWrong'.tr,
      );
      return false;
    }
  }

  Future<bool> initializeProductInventoryCost({
    required String productId,
    String? sizeColorId,
    required double unitCost,
    required String reason,
    String? notes,
    String currency = 'شيكل',
    bool referenceOnly = false,
  }) async {
    try {
      await stockDatasource.initializeProductInventoryCost(
        productId: productId,
        sizeColorId: sizeColorId,
        unitCost: unitCost,
        reason: reason,
        notes: notes,
        currency: currency,
        referenceOnly: referenceOnly,
      );
      await getProductDetails(productId: productId);
      await reloadProductsList();
      AppSuccessNotice.show(
        title: 'success'.tr,
        message: referenceOnly
            ? 'تم حفظ التكلفة المرجعية دون تغيير الرصيد.'
            : 'تم تسجيل تكلفة المخزون الناقصة بنجاح.',
      );
      return true;
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
      return false;
    } catch (_) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'somethingWrong'.tr,
      );
      return false;
    }
  }

  Future<StockMovementsPageResult?> loadStockMovements({
    required String productId,
    int page = 1,
    int perPage = 50,
    String? dateFrom,
    String? dateTo,
    String? type,
  }) async {
    try {
      return await stockDatasource.getProductStockMovements(
        productId: productId,
        page: page,
        perPage: perPage,
        dateFrom: dateFrom,
        dateTo: dateTo,
        type: type,
      );
    } on ServerException catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.errorModel.errorMessage,
      );
      return null;
    } catch (_) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'somethingWrong'.tr,
      );
      return null;
    }
  }

  // get product
  List<AllStockProductsModel> archived = [];
  void getArchived() async {
    archived.isNotEmpty ? isProductLoading(false) : isProductLoading(true);
    archived.assignAll(await getArchivedUsecase.call());
    isProductLoading(false);
    update();
  }

  // search products
  final RxList<AllStockProductsModel> searchProducts =
      <AllStockProductsModel>[].obs;

  void loadStockSearchHistory() {
    stockSearchHistory.assignAll(StockSearchHistoryStorage.load());
  }

  Future<void> _persistStockSearchHistory() {
    return StockSearchHistoryStorage.save(stockSearchHistory.toList());
  }

  void addStockSearchHistory(String query) {
    final trimmed = query.trim();
    if (trimmed.length < StockSearchHistoryStorage.minQueryLength) return;

    stockSearchHistory.remove(trimmed);
    stockSearchHistory.insert(0, trimmed);
    while (stockSearchHistory.length > StockSearchHistoryStorage.maxItems) {
      stockSearchHistory.removeLast();
    }
    _persistStockSearchHistory();
  }

  void removeStockSearchHistoryItem(String query) {
    stockSearchHistory.remove(query.trim());
    _persistStockSearchHistory();
  }

  void clearStockSearchHistory() {
    stockSearchHistory.clear();
    _persistStockSearchHistory();
  }

  void applyStockSearchHistory(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    stockSearchQueryController.text = trimmed;
    stockSearchQueryController.selection = TextSelection.collapsed(
      offset: trimmed.length,
    );
    stockSearchActiveQuery.value = trimmed;
    getSearchProducts(name: trimmed);
  }

  void onStockSearchQueryChanged(String value) {
    stockSearchActiveQuery.value = value;
    _stockSearchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _stockSearchRequestSerial++;
      searchProducts.clear();
      isSearchLoading(false);
      update();
      return;
    }
    searchProducts.clear();
    isSearchLoading(true);
    _stockSearchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => getSearchProducts(name: trimmed),
    );
  }

  Future<void> getSearchProducts({required String name}) async {
    final query = name.trim();
    if (query.isEmpty) return;
    final requestId = ++_stockSearchRequestSerial;
    isSearchLoading(true);
    try {
      final result = await searchProductsUsecase.call(
        name: query,
        saleStatus:
            currentTab.value == 0 ? productListFilters.value.saleStatus : null,
      );
      if (requestId != _stockSearchRequestSerial ||
          stockSearchActiveQuery.value.trim() != query) {
        return;
      }
      searchProducts.assignAll(result);
      addStockSearchHistory(query);
    } finally {
      if (requestId == _stockSearchRequestSerial) {
        isSearchLoading(false);
        update();
      }
    }
  }

  // get categories & projects
  /// Main categories (`get/all/categories`).
  List<ProductModel> mainCategories = [];

  /// All subcategories with optional [ProductModel.mainCategoryId] for filtering.
  List<ProductModel> allSubCategories = [];

  List<ProductModel> projects = [];

  /// Subcategories for the multi-select: filtered by main when set; otherwise
  /// only already-selected subs (e.g. edit with multiple mains) so chips stay visible.
  List<ProductModel> getFilteredSubCategories() {
    final mid = selectedMainCategoryId.value;
    if (mid == null || mid.isEmpty) {
      if (selectedSubCategoryIds.isNotEmpty) {
        final selectedSet = selectedSubCategoryIds.toSet();
        return allSubCategories
            .where((s) => selectedSet.contains(s.id))
            .toList();
      }
      return <ProductModel>[];
    }
    return allSubCategories
        .where((s) => s.mainCategoryId != null && s.mainCategoryId == mid)
        .toList();
  }

  void setMainCategory(String? id) {
    final nextTrim = id?.trim();
    final prev = selectedMainCategoryId.value?.trim();
    final prevNonEmpty = prev != null && prev.isNotEmpty;
    final nextIsEmpty = nextTrim == null || nextTrim.isEmpty;
    selectedMainCategoryId.value = nextIsEmpty ? null : nextTrim;
    if (nextIsEmpty) {
      selectedSubCategoryIds.clear();
    } else if (prevNonEmpty && prev != nextTrim) {
      // Switched main category: remove old sub selections (they belonged to the previous main).
      selectedSubCategoryIds.clear();
    } else {
      syncSelectedSubCategoriesWithMainCategory();
    }
    _syncSubCategoryControllerText();
    update();
  }

  void _syncSubCategoryControllerText() {
    if (selectedSubCategoryIds.isEmpty) {
      subCategoryController.clear();
    } else {
      subCategoryController.text = selectedSubCategoryIds.first;
    }
  }

  /// Drops subcategories that do not belong to the current main category.
  /// If main is cleared, clears all sub selections.
  void syncSelectedSubCategoriesWithMainCategory() {
    final mid = selectedMainCategoryId.value;
    if (mid == null || mid.isEmpty) {
      selectedSubCategoryIds.clear();
      update();
      return;
    }
    final allowed = allSubCategories
        .where((s) => s.mainCategoryId == mid)
        .map((s) => s.id)
        .toSet();
    selectedSubCategoryIds.removeWhere((id) => !allowed.contains(id));
    update();
  }

  Future<void> getCategories() async {
    mainCategories.assignAll(await getMainCategoriesUsecase.call());
    allSubCategories
        .assignAll(await getCategoriesUsecase.call(isProject: false));
    projects.assignAll(await getCategoriesUsecase.call(isProject: true));
    isProductLoading(false);
    update();
  }

  // move product to archive
  void moveProductToArchive({
    required BuildContext context,
    required String productId,
    required bool isMove,
  }) async {
    isLoading(true);
    final result = await moveToArchiveUsecase.call(
      productId: productId,
      isMove: isMove,
    );

    result.fold(
      (failure) {
        isLoading(false);

        Get.back();
        AppFailureNotice.show(
          title: failure.errMessage,
          message: failure.data['message'],
        );
      },
      (success) async {
        getAllProducts();
        Get.back();
        AppSuccessNotice.show(
          title: 'success'.tr,
          message: success,
        );
        Future.delayed(
          const Duration(milliseconds: 1000),
          () {
            Get.back();
          },
        );
      },
    );
    isLoading(false);
  }

  // Add combination
  void addCombination() async {
    isLoading(true);
    final result = await addCombinationUsecase.call(
      productId: closeoutsProductsId,
      combination: newComposition,
    );

    result.fold(
      (failure) {
        isLoading(false);

        Get.back();
        AppFailureNotice.show(
          title: failure.errMessage,
          message: failure.data['message'],
        );
      },
      (success) async {
        getAllProducts();
        Get.back();
        AppSuccessNotice.show(
          title: 'success'.tr,
          message: success,
        );
        Future.delayed(
          const Duration(milliseconds: 1000),
          () {
            Get.back();
          },
        );
      },
    );
    isLoading(false);
  }

  String closeoutsProductsId = '';

  /// نموذج فارغ لإضافة منتج من شاشة المخزون.
  void prepareCreateProduct({bool fromPurchase = false}) {
    purchaseProductCreationMode.value = fromPurchase;
    editingProductId.value = null;
    saveScopeFull.value = false;
    productNameController.clear();
    productDetailsController.clear();
    nameEngController.clear();
    nameAbreeController.clear();
    descriptionEngController.clear();
    descriptionAbreeController.clear();
    subCategoryController.clear();
    selectedMainCategoryId.value = null;
    selectedSubCategoryIds.clear();
    stockController.text = '0';
    minimumStockController.clear();
    wholesalePricesController.clear();
    retailPricesController.clear();
    discountPercentageController.clear();
    selectPurchaseController.clear();
    purchasePriceController.clear();
    manufactureYearController.text = '0';
    modelController.clear();
    rateController.text = '4';
    minSalePriceController.clear();
    listPriceController.clear();
    rotationDateController.clear();
    addOpeningStock.value = false;
    openingQuantityController.clear();
    openingUnitCostController.clear();
    openingCurrencyController.text = inventoryCostCurrency;
    openingNotesController.clear();
    isShowProduct.value = true;
    isNewItemProduct.value = true;
    isMoreSalesProduct.value = false;
    clearPendingMedia();
    _resetEditMediaState();
    selectedProductStoreSectionId.value = null;
    for (final el in items) {
      el.onClose();
    }
    items.clear();
    isForcedSale.value = false;
    if (fromPurchase) {
      Future<void>(() async => getCategories());
      if (canAccessFullStock) {
        loadProductSizeOptions(productId: null);
        Future<void>(() async => ensureStoreSectionsLoaded());
      }
    } else {
      loadProductSizeOptions(productId: null);
      Future<void>(() async => ensureStoreSectionsLoaded());
    }
    update();
  }

  Future<bool> initProductDetails() async {
    purchaseProductCreationMode.value = false;
    final p = productDetails.value;
    if (p == null) {
      return false;
    }
    addOpeningStock.value = false;
    openingQuantityController.clear();
    openingUnitCostController.clear();
    openingCurrencyController.text = inventoryCostCurrency;
    openingNotesController.clear();
    if (mainCategories.isEmpty || allSubCategories.isEmpty) {
      await getCategories();
    }

    selectedProductStoreSectionId.value = p.storeSectionId;
    editingProductId.value = p.id;
    saveScopeFull.value = false;
    productNameController.text = p.nameAr;
    productDetailsController.text = p.descriptionAr ?? '';
    nameEngController.text = p.nameEng;
    nameAbreeController.text = p.nameAbree ?? '';
    descriptionEngController.text = p.descriptionEng ?? '';
    descriptionAbreeController.text = p.descriptionAbree ?? '';
    selectedSubCategoryIds.clear();
    final flatSubs = p.subCategoryIds;
    if (flatSubs != null && flatSubs.isNotEmpty) {
      for (final sid in flatSubs) {
        if (sid.isNotEmpty) {
          selectedSubCategoryIds.add(sid);
        }
      }
    } else if (p.productSubCategories != null) {
      for (final s in p.productSubCategories!) {
        final sid = s.subCategoryId;
        if (sid != null && sid.isNotEmpty) {
          selectedSubCategoryIds.add(sid);
        }
      }
    }

    selectedMainCategoryId.value = null;
    final cid = p.categoryId;
    if (cid != null && cid.isNotEmpty) {
      selectedMainCategoryId.value = cid;
    }
    if (selectedMainCategoryId.value != null &&
        selectedMainCategoryId.value!.isNotEmpty) {
      syncSelectedSubCategoriesWithMainCategory();
    }
    _syncSubCategoryControllerText();
    stockController.text = p.stock?.toString() ?? '0';
    minimumStockController.text = p.minStock?.toString() ?? '';
    retailPricesController.text = p.normailPrice?.toString() ?? '';
    wholesalePricesController.text = p.wholesalePrice?.toString() ?? '';
    purchasePriceController.clear();
    if (p.purchasePrices != null && p.purchasePrices!.isNotEmpty) {
      final cost = p.purchasePrices!.first.price?.trim();
      if (cost != null && cost.isNotEmpty && cost != '0' && cost != 'null') {
        purchasePriceController.text = cost;
      }
    }
    discountPercentageController.text = p.discount?.toString() ?? '0';
    manufactureYearController.text = p.manufactureYear?.toString() ?? '0';
    modelController.text = p.model ?? '';
    rateController.text = p.rate?.toString() ?? '4';
    minSalePriceController.text = p.minSalePrice?.toString() ?? '';
    listPriceController.text = p.price?.toString() ?? '';
    rotationDateController.text = _formatRotationForInput(p.rotationDate);
    isShowProduct.value = _truthyDynamic(p.isShow);
    isNewItemProduct.value = _truthyDynamic(p.isNewItem);
    isMoreSalesProduct.value = _truthyDynamic(p.isMoreSales);
    if (p.projectId != null) {
      selectPurchaseController.text = p.projectId.toString();
    }
    clearPendingMedia();
    _resetEditMediaState();
    existingNormalMedia
        .assignAll(_mediaItemsForEdit(p.normalImageItems, p.normalImages));
    existingViewMedia
        .assignAll(_mediaItemsForEdit(p.viewImageItems, p.viewImages));
    existingThreeDMedia
        .assignAll(_mediaItemsForEdit(p.image3dItems, p.image3d));
    final vu = p.videoUrl?.toString();
    existingVideoUrlForEdit =
        (vu == null || vu.isEmpty || vu == 'null') ? null : vu;

    for (final el in items) {
      el.onClose();
    }
    items.clear();
    final sizesList = p.sizes;
    if (sizesList != null) {
      for (final sizeJson in sizesList) {
        final sizeModel = SizedModel();
        sizeModel.dbSizeId = sizeJson.id;
        sizeModel.sizeController.text = sizeJson.size ?? '';

        sizeModel.colors.clear();
        final colorsJson = sizeJson.colorSizes ?? [];
        for (final colorJson in colorsJson) {
          final colorModel = ColorModel();
          colorModel.dbColorId = colorJson.id;
          colorModel.colorController.text = colorJson.colorAr ?? '';
          colorModel.colorEnController.text = colorJson.colorEn ?? '';
          colorModel.colorAbbrController.text = colorJson.colorAbbr ?? '';
          colorModel.priceController.text = colorJson.normailPrice ?? '';
          colorModel.wholesalePriceController.text =
              colorJson.wholesalePrice ?? '';
          colorModel.discountController.text = colorJson.discount ?? '';
          colorModel.quantityController.text = colorJson.stock ?? '';
          colorModel.existingImageUrl = colorJson.imageUrl;
          sizeModel.colors.add(colorModel);
        }
        if (sizeModel.colors.isEmpty) {
          sizeModel.colors.add(ColorModel());
        }
        items.add(sizeModel);
      }
    }
    isForcedSale.value = p.isSoldWithPaper == '1' || p.isSoldWithPaper == 1;
    loadProductSizeOptions(productId: p.id);
    Future<void>(() async => ensureStoreSectionsLoaded());
    update();
    return true;
  }

  bool _truthyDynamic(dynamic v) {
    if (v == null) {
      return false;
    }
    if (v is bool) {
      return v;
    }
    if (v is int) {
      return v == 1;
    }
    final s = v.toString().trim().toLowerCase();
    return s == '1' || s == 'true';
  }

  String _formatRotationForInput(dynamic rotationDate) {
    if (rotationDate == null) {
      return '';
    }
    if (rotationDate is String) {
      return rotationDate.trim();
    }
    try {
      final dt = rotationDate as DateTime;
      return '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }

  Future<FormData> _buildProductFormData() async {
    final form = FormData();

    void addField(String key, String value) {
      form.fields.add(MapEntry(key, value));
    }

    addField('nameAr', productNameController.text.trim());
    addField('descriptionAr', productDetailsController.text.trim());
    addField('nameEng', nameEngController.text.trim());
    addField('nameAbree', nameAbreeController.text.trim());
    addField('descriptionEng', descriptionEngController.text.trim());
    addField('descriptionAbree', descriptionAbreeController.text.trim());
    addField(
      'discount',
      discountPercentageController.text.trim().isEmpty
          ? '0'
          : discountPercentageController.text.trim(),
    );
    addField(
      'normailPrice',
      retailPricesController.text.trim().isEmpty
          ? '0'
          : retailPricesController.text.trim(),
    );
    addField(
      'wholesalePrice',
      wholesalePricesController.text.trim().isEmpty
          ? '0'
          : wholesalePricesController.text.trim(),
    );
    addField(
      'min_stock',
      minimumStockController.text.trim().isEmpty
          ? '0'
          : minimumStockController.text.trim(),
    );
    addField('is_sold_with_paper', isForcedSale.value ? '1' : '0');
    addField(
      'save_scope',
      purchaseProductCreationMode.value
          ? 'local_only'
          : saveScopeFull.value
              ? 'full'
              : 'local_only',
    );
    if (purchaseProductCreationMode.value) {
      addField('purchase_context', '1');
    }
    addField('isShow', isShowProduct.value ? '1' : '0');
    addField('isNewItem', isNewItemProduct.value ? '1' : '0');
    addField('isMoreSales', isMoreSalesProduct.value ? '1' : '0');
    addField(
      'rate',
      rateController.text.trim().isEmpty ? '4' : rateController.text.trim(),
    );
    addField(
      'manufactureYear',
      manufactureYearController.text.trim().isEmpty
          ? '0'
          : manufactureYearController.text.trim(),
    );
    addField('model', modelController.text.trim());
    if (selectPurchaseController.text.trim().isNotEmpty) {
      addField('project_id', selectPurchaseController.text.trim());
    }
    if (minSalePriceController.text.trim().isNotEmpty) {
      addField('min_sale_price', minSalePriceController.text.trim());
    }
    if (listPriceController.text.trim().isNotEmpty) {
      addField('price', listPriceController.text.trim());
    }
    if (rotationDateController.text.trim().isNotEmpty) {
      addField('rotation_date', rotationDateController.text.trim());
    }
    final isCreating = editingProductId.value == null;
    final hasVariantOpening = isCreating &&
        addOpeningStock.value &&
        items.any((size) => size.colors.any((color) =>
            (int.tryParse(color.quantityController.text.trim()) ?? 0) > 0));
    if (isCreating && (addOpeningStock.value || hasVariantOpening)) {
      addField('opening_stock', '1');
      addField(
        'opening_currency',
        inventoryCostCurrency,
      );
      if (openingNotesController.text.trim().isNotEmpty) {
        addField('opening_notes', openingNotesController.text.trim());
      }
      if (!hasVariantOpening) {
        addField('opening_quantity', openingQuantityController.text.trim());
        addField('opening_unit_cost', openingUnitCostController.text.trim());
      }
    }
    final mainCat = selectedMainCategoryId.value?.trim();
    if (mainCat != null && mainCat.isNotEmpty) {
      addField('category_id', mainCat);
    }
    if (editingProductId.value != null) {
      addField('product_id', editingProductId.value!);
      for (final id in pendingDeleteNormalIds) {
        addField('delete_normal_image_ids[]', id);
      }
      for (final id in pendingDeleteViewIds) {
        addField('delete_view_image_ids[]', id);
      }
      for (final id in pendingDeleteThreeDIds) {
        addField('delete_three_d_image_ids[]', id);
      }
      if (pendingDeleteExistingVideo.value) {
        addField('delete_video', '1');
      }
    }

    for (final subId in selectedSubCategoryIds) {
      if (subId.trim().isNotEmpty) {
        form.fields.add(MapEntry('sub_categories[]', subId.trim()));
      }
    }

    final sectionId = selectedProductStoreSectionId.value;
    if (sectionId != null && sectionId.trim().isNotEmpty) {
      addField('store_section_id', sectionId.trim());
    } else {
      addField('store_section_id', '');
    }

    var sizeIndex = 0;
    for (final sz in items) {
      final sizeText = sz.sizeController.text.trim();
      final hasId = sz.dbSizeId != null && sz.dbSizeId!.isNotEmpty;
      if (sizeText.isEmpty && !hasId) {
        continue;
      }
      addField('sizes[$sizeIndex][size]', sizeText);
      if (hasId) {
        addField('sizes[$sizeIndex][id]', sz.dbSizeId!);
      }
      for (var j = 0; j < sz.colors.length; j++) {
        final c = sz.colors[j];
        addField(
          'sizes[$sizeIndex][color_sizes][$j][colorAr]',
          c.colorController.text.trim(),
        );
        addField(
          'sizes[$sizeIndex][color_sizes][$j][colorEn]',
          c.colorEnController.text.trim(),
        );
        addField(
          'sizes[$sizeIndex][color_sizes][$j][colorAbbr]',
          c.colorAbbrController.text.trim(),
        );
        addField(
          'sizes[$sizeIndex][color_sizes][$j][normailPrice]',
          c.priceController.text.trim().isEmpty
              ? '0'
              : c.priceController.text.trim(),
        );
        if (c.wholesalePriceController.text.trim().isNotEmpty) {
          addField(
            'sizes[$sizeIndex][color_sizes][$j][wholesalePrice]',
            c.wholesalePriceController.text.trim(),
          );
        }
        if (c.discountController.text.trim().isNotEmpty) {
          addField(
            'sizes[$sizeIndex][color_sizes][$j][discount]',
            c.discountController.text.trim(),
          );
        }
        if (isCreating &&
            addOpeningStock.value &&
            (int.tryParse(c.quantityController.text.trim()) ?? 0) > 0) {
          addField(
            'sizes[$sizeIndex][color_sizes][$j][opening_quantity]',
            c.quantityController.text.trim(),
          );
          addField(
            'sizes[$sizeIndex][color_sizes][$j][opening_unit_cost]',
            c.openingCostController.text.trim(),
          );
          addField(
            'sizes[$sizeIndex][color_sizes][$j][opening_currency]',
            inventoryCostCurrency,
          );
        }
        final cid = c.dbColorId;
        if (cid != null && cid.isNotEmpty && cid != '0') {
          addField('sizes[$sizeIndex][color_sizes][$j][id]', cid);
        }
        final pendingImg = c.pendingImage;
        if (pendingImg != null) {
          final prepared = await MediaUploadPreparer.prepareImageForUpload(
            pendingImg,
            profile: PlatformRuntime.installed
                ? ImageUploadProfile.platformProduct
                : ImageUploadProfile.general,
          );
          form.files.add(
            MapEntry(
              'sizes[$sizeIndex][color_sizes][$j][image]',
              await prepared.toMultipartFile(),
            ),
          );
        } else if (c.clearImage) {
          addField('sizes[$sizeIndex][color_sizes][$j][delete_image]', '1');
        }
      }
      sizeIndex++;
    }

    Future<void> appendFiles(
      String fieldName,
      List<XFile> files,
    ) async {
      for (final x in files) {
        final prepared = await MediaUploadPreparer.prepareImageForUpload(
          x,
          profile: PlatformRuntime.installed
              ? ImageUploadProfile.platformProduct
              : ImageUploadProfile.general,
        );
        form.files.add(
          MapEntry(
            fieldName,
            await prepared.toMultipartFile(),
          ),
        );
      }
    }

    await appendFiles('normal_images[]', pendingNormalImages);
    await appendFiles('view_images[]', pendingViewImages);
    await appendFiles('three_d_images[]', pendingThreeDImages);
    if (pendingVideo != null) {
      final v = pendingVideo!;
      final prepared = await MediaUploadPreparer.prepareVideoForUpload(
        v,
        maxBytes:
            PlatformRuntime.installed ? 50 * 1024 * 1024 : 100 * 1024 * 1024,
        compressWhenOversize: PlatformRuntime.installed,
        requireMp4: PlatformRuntime.installed,
      );
      form.files.add(
        MapEntry(
          'video',
          await prepared.toMultipartFile(),
        ),
      );
    }

    return form;
  }

  Future<void> submitProduct({BuildContext? context}) async {
    if (isSubmittingProduct.value) return;
    final purchaseFlow = purchaseProductCreationMode.value;
    final editorRoute = context == null ? null : ModalRoute.of(context);
    if (purchaseFlow) {
      addOpeningStock.value = false;
      openingQuantityController.clear();
      openingUnitCostController.clear();
    }
    if (productNameController.text.trim().isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'productNameRequired'.tr,
      );
      return;
    }
    if (productDetailsController.text.trim().isEmpty) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'productDetailsRequired'.tr,
      );
      return;
    }
    final mid = selectedMainCategoryId.value?.trim();
    if (!purchaseFlow && (mid == null || mid.isEmpty)) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: 'mainCategoryRequired'.tr,
      );
      return;
    }
    final sizeQtyErr = validateAllSizeColorQuantities();
    if (sizeQtyErr != null) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: sizeQtyErr.tr,
      );
      return;
    }

    if (selectedSubCategoryIds.isNotEmpty) {
      final knownIds = allSubCategories.map((s) => s.id).toSet();
      for (final id in selectedSubCategoryIds) {
        if (!knownIds.contains(id)) {
          AppFailureNotice.show(
            title: 'error'.tr,
            message: 'invalidCategoryCombination'.tr,
          );
          return;
        }
      }
      final allowed = allSubCategories
          .where((s) => s.mainCategoryId == mid)
          .map((s) => s.id)
          .toSet();
      for (final id in selectedSubCategoryIds) {
        if (!allowed.contains(id)) {
          AppFailureNotice.show(
            title: 'error'.tr,
            message: 'invalidCategoryCombination'.tr,
          );
          return;
        }
      }
    }

    Map<String, dynamic>? purchaseCreationResult;
    isSubmittingProduct(true);
    update();
    try {
      final wasEdit = editingProductId.value != null;
      final editedId = editingProductId.value;
      final form = await _buildProductFormData();
      final result = await saveProductFullUsecase.call(
        formData: form,
        isCreate: editingProductId.value == null,
      );
      final msg = result['message']?.toString() ?? 'success'.tr;
      final mediaExtra = result['media_warning'] ?? result['image_warning'];
      final buf = StringBuffer(msg);
      if (mediaExtra != null) {
        buf.writeln();
        buf.writeln(mediaExtra.toString());
      }

      if (!purchaseFlow) {
        allProducts.clear();
        allClearances.clear();
        allCombinations.clear();
        page = 1;
        currentTab.value = 0;
        await getAllProducts();
      }

      clearPendingMedia();
      _resetEditMediaState();
      editingProductId.value = null;

      update();

      if (!wasEdit && purchaseFlow) {
        purchaseCreationResult = <String, dynamic>{
          'product_id': result['product_id']?.toString(),
          'message': buf.toString().trim(),
        };
      } else if (wasEdit) {
        Get.back();
        if (editedId != null) {
          await getProductDetails(productId: editedId);
          await getCategories();
        }
      } else {
        AppNavigation.popToRoute(AppRoutes.STOCKSCREEN);
      }

      final createMessage = buf.toString().trim();
      if (!purchaseFlow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showSweetSuccessDialog(
            title: 'success'.tr,
            message: wasEdit ? 'productUpdatedSuccess'.tr : createMessage,
            subtitle: null,
          );
        });
      }
    } on ServerFailure catch (e) {
      final details = formatLaravelValidationErrors(
        e.data is Map<String, dynamic>
            ? Map<String, dynamic>.from(e.data as Map)
            : null,
      );
      final text = details.isEmpty ? e.errMessage : '${e.errMessage}\n$details';
      AppFailureNotice.show(
        title: 'validationErrorsTitle'.tr,
        message: text,
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'error'.tr,
        message: e.toString(),
      );
    } finally {
      isSubmittingProduct(false);
      update();
    }
    if (purchaseCreationResult != null) {
      // A late save response must never pop the purchase screen underneath.
      if (context != null) {
        if (context.mounted && editorRoute?.isCurrent == true) {
          Navigator.of(context).pop(purchaseCreationResult);
        }
      } else if (Get.currentRoute == AppRoutes.EDITPRODUCTSCREEN) {
        Get.back(result: purchaseCreationResult);
      }
    }
  }

  @override
  void onInit() {
    super.onInit();
    final routeArgs = Get.arguments;
    final isPurchaseCreateRoute = routeArgs is Map &&
        routeArgs['createProduct'] == true &&
        routeArgs['purchaseFlow'] == true;
    if (routeArgs is Map && routeArgs['createProduct'] == true) {
      prepareCreateProduct(fromPurchase: isPurchaseCreateRoute);
    }
    if (routeArgs is Map && routeArgs['stockImagesExportId'] != null) {
      final exportId = routeArgs['stockImagesExportId'].toString();
      Future<void>(() async => downloadProductsImagesZipExport(exportId));
    }
    if (!isPurchaseCreateRoute) {
      loadStockSearchHistory();
      if (isQuickEditTab) {
        getQuickEditProducts();
      } else {
        getAllProducts();
      }
    }
    if (canAccessFullStock && !isPurchaseCreateRoute) {
      getCategories();
    }
    scrollController.addListener(_onScroll);
    scrollController.addListener(() {
      if (scrollController.offset > 100) {
        showScrollToTopButton.value = true;
      } else {
        showScrollToTopButton.value = false;
      }
    });
    animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    opacityAnimation = Tween<double>(begin: 0, end: 1).animate(animController);
    sizeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: animController, curve: Curves.fastOutSlowIn),
    );

    ever(isAddMenuOpen, (bool open) {
      if (open) {
        animController.forward();
      } else {
        animController.reverse();
      }
    });
  }

  @override
  void onClose() {
    _stockSearchDebounce?.cancel();
    scrollController.removeListener(_onScroll);
    scrollController.removeListener(() {
      if (scrollController.offset > 100) {
        showScrollToTopButton.value = true;
      } else {
        showScrollToTopButton.value = false;
      }
    });
    scrollController.dispose();
    for (var element in items) {
      element.onClose();
    }
    animController.dispose();
    productNameController.dispose();
    productDetailsController.dispose();
    subCategoryController.dispose();
    stockController.dispose();
    negativeStockSearchController.dispose();
    minimumStockController.dispose();
    wholesalePricesController.dispose();
    retailPricesController.dispose();
    discountPercentageController.dispose();
    selectPurchaseController.dispose();
    purchasePriceController.dispose();
    nameEngController.dispose();
    nameAbreeController.dispose();
    descriptionEngController.dispose();
    descriptionAbreeController.dispose();
    manufactureYearController.dispose();
    modelController.dispose();
    rateController.dispose();
    minSalePriceController.dispose();
    listPriceController.dispose();
    rotationDateController.dispose();
    openingQuantityController.dispose();
    openingUnitCostController.dispose();
    openingCurrencyController.dispose();
    openingNotesController.dispose();
    closeoutsMinimumSaleController.dispose();
    closeoutsProductNameController.dispose();
    stockSearchQueryController.dispose();
    for (final row in quickEditRows) {
      row.dispose();
    }
    super.onClose();
  }
}

class QuickEditProductRowState {
  QuickEditProductModel product;
  final RxBool isEditing = false.obs;
  final RxBool isSaving = false.obs;
  final RxBool markedToday = false.obs;

  final TextEditingController productCodeController = TextEditingController();
  final TextEditingController nameArController = TextEditingController();
  final TextEditingController nameEngController = TextEditingController();
  final TextEditingController nameAbreeController = TextEditingController();
  final TextEditingController descriptionArController = TextEditingController();
  final TextEditingController normailPriceController = TextEditingController();
  final TextEditingController wholesalePriceController =
      TextEditingController();
  final TextEditingController costPriceController = TextEditingController();
  final TextEditingController priceController = TextEditingController();
  final TextEditingController minSalePriceController = TextEditingController();
  final TextEditingController stockController = TextEditingController();
  final TextEditingController minStockController = TextEditingController();
  final TextEditingController discountController = TextEditingController();
  final TextEditingController rateController = TextEditingController();
  final TextEditingController manufactureYearController =
      TextEditingController();
  final TextEditingController modelController = TextEditingController();
  final TextEditingController rotationDateController = TextEditingController();

  bool isShow = true;
  bool isNewItem = false;
  bool isMoreSales = false;
  bool isSoldWithPaper = false;

  QuickEditProductRowState(this.product) {
    _fillControllers(product);
  }

  void _fillControllers(QuickEditProductModel value) {
    productCodeController.text = value.productCode;
    nameArController.text = value.nameAr;
    nameEngController.text = value.nameEng;
    nameAbreeController.text = value.nameAbree;
    descriptionArController.text = value.descriptionAr;
    normailPriceController.text = value.normailPrice;
    wholesalePriceController.text = value.wholesalePrice;
    costPriceController.text = value.costPrice;
    priceController.text = value.price;
    minSalePriceController.text = value.minSalePrice;
    stockController.text = value.stock;
    minStockController.text = value.minStock;
    discountController.text = value.discount;
    rateController.text = value.rate;
    manufactureYearController.text = value.manufactureYear;
    modelController.text = value.model;
    rotationDateController.text = value.rotationDate;
    isShow = value.isShow;
    isNewItem = value.isNewItem;
    isMoreSales = value.isMoreSales;
    isSoldWithPaper = value.isSoldWithPaper;
    markedToday.value = value.markedToday;
  }

  QuickEditProductModel toProduct() {
    return QuickEditProductModel(
      productId: product.productId,
      productCode: productCodeController.text.trim(),
      productImage: product.productImage,
      nameAr: nameArController.text.trim(),
      nameEng: nameEngController.text.trim(),
      nameAbree: nameAbreeController.text.trim(),
      descriptionAr: descriptionArController.text.trim(),
      descriptionEng: product.descriptionEng,
      descriptionAbree: product.descriptionAbree,
      categoryName: product.categoryName,
      subCategories: product.subCategories,
      storeSectionName: product.storeSectionName,
      normailPrice: normailPriceController.text.trim(),
      wholesalePrice: wholesalePriceController.text.trim(),
      costPrice: costPriceController.text.trim(),
      price: priceController.text.trim(),
      minSalePrice: minSalePriceController.text.trim(),
      stock: stockController.text.trim(),
      minStock: minStockController.text.trim(),
      discount: discountController.text.trim(),
      isShow: isShow,
      isNewItem: isNewItem,
      isMoreSales: isMoreSales,
      isSoldWithPaper: isSoldWithPaper,
      rate: rateController.text.trim(),
      manufactureYear: manufactureYearController.text.trim(),
      model: modelController.text.trim(),
      rotationDate: rotationDateController.text.trim(),
      projectName: product.projectName,
      lastEditMarkedAt: product.lastEditMarkedAt,
      markedToday: markedToday.value,
    );
  }

  void replaceProduct(QuickEditProductModel value) {
    product = value;
    _fillControllers(value);
  }

  void dispose() {
    productCodeController.dispose();
    nameArController.dispose();
    nameEngController.dispose();
    nameAbreeController.dispose();
    descriptionArController.dispose();
    normailPriceController.dispose();
    wholesalePriceController.dispose();
    costPriceController.dispose();
    priceController.dispose();
    minSalePriceController.dispose();
    stockController.dispose();
    minStockController.dispose();
    discountController.dispose();
    rateController.dispose();
    manufactureYearController.dispose();
    modelController.dispose();
    rotationDateController.dispose();
  }
}

class SizedModel {
  final TextEditingController sizeController = TextEditingController();
  final RxList<ColorModel> colors = <ColorModel>[].obs;
  String? dbSizeId;

  SizedModel() {
    colors.add(ColorModel());
  }
  void onClose() {
    sizeController.dispose();
    for (final c in colors) {
      c.onClose();
    }
  }
}

class ColorModel {
  final TextEditingController colorController = TextEditingController();
  final TextEditingController colorEnController = TextEditingController();
  final TextEditingController colorAbbrController = TextEditingController();
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController openingCostController = TextEditingController();
  final TextEditingController priceController = TextEditingController();
  final TextEditingController wholesalePriceController =
      TextEditingController();
  final TextEditingController discountController = TextEditingController();
  String? dbColorId;
  String? existingImageUrl;
  XFile? pendingImage;
  bool clearImage = false;

  void onClose() {
    colorController.dispose();
    colorEnController.dispose();
    colorAbbrController.dispose();
    quantityController.dispose();
    openingCostController.dispose();
    priceController.dispose();
    wholesalePriceController.dispose();
    discountController.dispose();
  }
}

class NewCompositionModel {
  final TextEditingController productIdController = TextEditingController();
  final TextEditingController productNameController = TextEditingController();
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController priceController = TextEditingController();

  final RxDouble totalPrice = 0.0.obs;

  final RxInt totalQuantity = 0.obs;

  NewCompositionModel() {
    priceController.addListener(_updateTotal);
    quantityController.addListener(_updateTotal);
  }

  void _updateTotal() {
    final price = double.tryParse(priceController.text.trim()) ?? 0;
    final quantity = double.tryParse(quantityController.text.trim()) ?? 0;
    totalPrice.value = price * quantity;
    totalQuantity.value = quantity.toInt();
  }

  void onClose() {
    productIdController.dispose();
    quantityController.dispose();
    priceController.dispose();
  }
}

/// Simple value class used by [StockController.flatSizeColorEntries].
class SizeColorEntry {
  final int sizeIdx;
  final int colorIdx;
  final String size;
  final ColorModel color;

  const SizeColorEntry({
    required this.sizeIdx,
    required this.colorIdx,
    required this.size,
    required this.color,
  });
}

// final RxList<AllStockProductsModel> filteredProducts =
//     <AllStockProductsModel>[].obs;
// final RxList<AllStockProductsModel> filteredClearances =
//     <AllStockProductsModel>[].obs;
// final RxList<AllStockProductsModel> filteredCombinations =
//     <AllStockProductsModel>[].obs;

// Search products
// void searchedProducts(String searchQuery) {
//   if (searchQuery.isEmpty) filteredProducts;
//   if (searchQuery.isEmpty) filteredClearances;
//   if (searchQuery.isEmpty) filteredCombinations;
//   filteredProducts.value = StockServices()
//       .allProducts
//       .where((product) =>
//           product.name.toLowerCase().contains(searchQuery.toLowerCase()))
//       .toList();

//   filteredClearances.value = StockServices()
//       .allClearances
//       .where((product) =>
//           product.name.toLowerCase().contains(searchQuery.toLowerCase()))
//       .toList();

//   filteredCombinations.value = StockServices()
//       .allCombinations
//       .where((product) =>
//           product.name.toLowerCase().contains(searchQuery.toLowerCase()))
//       .toList();
// }
// move product to archive
// void moveProductToArchive({
//   required BuildContext context,
//   required String productId,
//   required bool isMove,
// }) async {
//   isLoading(true);
//   final result = await moveToArchiveUsecase.call(
//     productId: productId,
//     isMove: isMove,
//   );

//   result.fold(
//     (failure) {
//       isLoading(false);

//       Get.back();
//       Get.snackbar(
//         failure.errMessage,
//         failure.data['message'],
//         snackPosition: SnackPosition.BOTTOM,
//         duration: const Duration(milliseconds: 1500),
//       );
//     },
//     (success) async {
//       getAllProducts();
//       Get.back();
//       Get.snackbar(
//         'success'.tr,
//         success,
//         snackPosition: SnackPosition.BOTTOM,moveToArchive
//         duration: const Duration(milliseconds: 1500),
//       );
//       Future.delayed(
//         const Duration(milliseconds: 1500),
//         () {
//           Get.back();
//         },
//       );
//     },
//   );
//   isLoading(false);
// }
