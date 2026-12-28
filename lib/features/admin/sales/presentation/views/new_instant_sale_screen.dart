import '../widgets/new_instant_sale/lammah_button.dart';
import '../utils/sales_amount_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import 'package:doctorbike/core/helpers/app_button.dart';
import 'package:doctorbike/core/helpers/custom_app_bar.dart';

import '../../../../../core/services/theme_service.dart';
import '../../../../../core/utils/app_colors.dart';
import '../../../../../routes/app_routes.dart';
import '../widgets/new_instant_sale/instant_sale_cart_sheet.dart';
import '../../../boxes/data/repositories/boxes_implement.dart';
import '../../../boxes/domain/usecases/get_shown_box_usecase.dart';
import '../../../checks/data/repositories/checks_implement.dart';
import '../../../checks/domain/usecases/all_customers_sellers_usecase.dart';
import '../../../payment_method/data/repositories/payment_implement.dart';
import '../../../payment_method/domain/usecases/add_payment_usecase.dart';
import '../../../payment_method/presentation/controllers/payment_controller.dart';
import '../controllers/sales_controller.dart';
import '../widgets/new_instant_sale/add_new_instant_sale.dart';
import '../widgets/new_instant_sale/discount_widget.dart';
import '../widgets/new_instant_sale/instant_sale_payment_section.dart';

class NewInstantSaleScreen extends StatefulWidget {
  const NewInstantSaleScreen({Key? key}) : super(key: key);

  @override
  State<NewInstantSaleScreen> createState() => _NewInstantSaleScreenState();
}

class _NewInstantSaleScreenState extends State<NewInstantSaleScreen> {
  bool _lammahReady = false;

  SalesController get controller => Get.find<SalesController>();

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    final adjustmentFlow =
        Get.currentRoute == AppRoutes.NEWADJUSTMENTSALESCREEN ||
            (args is Map && args['saleKind'] == kInstantSaleKindAdjustment);
    controller.setInstantSaleAdjustmentMode(adjustmentFlow);
    _ensurePaymentController();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
        final payment =
            Get.find<PaymentController>(tag: kInstantSalePaymentTag);
        if (controller.activeSuspendedSaleId.value == null &&
            controller.activeEditInstantSaleId.value == null) {
          payment.clearPaymentForm();
        }
      }
      if (!controller.isAdjustmentInstantSale) {
        await controller.loadDailySession();
      }
      if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
        if (!controller.isAdjustmentInstantSale) {
          controller.applyDailyBoxToPayment(
            Get.find<PaymentController>(tag: kInstantSalePaymentTag),
          );
        }
      }
      if (!controller.isAdjustmentInstantSale) {
        controller.loadOfferPackagesForSale();
      }
      controller.syncCartToItems();
      controller.syncPaymentCashFromTotal();
      controller.refreshInstantSalePaymentSummary();
      if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
        final payment =
            Get.find<PaymentController>(tag: kInstantSalePaymentTag);
        if (controller.activeSuspendedSaleId.value != null ||
            controller.activeEditInstantSaleId.value != null) {
          await payment.getAllCustomersAndSellers();
          controller.applySuspendedPaymentToController(payment);
        } else if (controller.hasPickerPartner) {
          await payment.getAllCustomersAndSellers();
          controller.applySuspendedPaymentToController(payment);
        }
      }
      if (mounted &&
          controller.activeSuspendedSaleId.value == null &&
          controller.activeEditInstantSaleId.value == null) {
        await controller.promptRestoreLocalInstantSaleDraft(context);
      }
      if (!mounted) return;
      if (args is Map && args['lammahReview'] == true) {
        final cash = controller.lammahCash;
        if (cash != null) {
          final payment =
              Get.find<PaymentController>(tag: kInstantSalePaymentTag);
          final total = controller.totalCost.value;
          if (cash <= total) {
            controller.lammahCash = null;
            payment.cashValueController.text =
                SalesAmountFormat.display(cash < 0 ? total : cash);
            controller.markInstantSalePaymentAmountTouched();
          }
        }
      }
      if (mounted) setState(() => _lammahReady = true);
    });
  }

  void _ensurePaymentController() {
    if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
      final existing = Get.find<PaymentController>(tag: kInstantSalePaymentTag);
      existing.forInstantSale = true;
      return;
    }

    final pc = PaymentController(
      allCustomersSellersUsecase: AllCustomersSellersUsecase(
        checksRepository: Get.find<ChecksImplement>(),
      ),
      getShownBoxUsecase: GetShownBoxUsecase(
        boxesRepository: Get.find<BoxesImplement>(),
      ),
      addPaymentUsecase: AddPaymentUsecase(
        paymentRepository: Get.find<PaymentImplement>(),
      ),
    );
    pc.forInstantSale = true;
    Get.put(pc, tag: kInstantSalePaymentTag);
  }

  void _releasePaymentController() {
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
        Get.delete<PaymentController>(tag: kInstantSalePaymentTag);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<PaymentController>(tag: kInstantSalePaymentTag)) {
      return Scaffold(
        appBar: CustomAppBar(title: 'newInstantSale'.tr, action: false),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          _releasePaymentController();
          return;
        }
        await _handleBackPressed();
      },
      child: Scaffold(
        appBar: CustomAppBar(
          title: controller.isAdjustmentInstantSale
              ? 'newAdjustmentSale'
              : 'newInstantSale',
          action: false,
          onPressedBack: _handleBackPressed,
          actions: [
            Obx(() {
              final _ = controller.cartRevision.value;
              final n = controller.pickerSelectionCount;
              final packageOnly = controller.hasSelectedPackage && n == 1;
              return IconButton(
                onPressed: () => showInstantSaleCartSheet(context),
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      color: AppColors.primaryColor,
                      size: 26.sp,
                    ),
                    if (n > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          padding: EdgeInsets.all(4.w),
                          decoration: BoxDecoration(
                            color: packageOnly
                                ? const Color(0xFFE65100)
                                : Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$n',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
        floatingActionButton: _lammahReady &&
                !controller.isAdjustmentInstantSale &&
                !controller.isEditingInstantSale
            ? LammahButton(
                sales: controller,
                payment:
                    Get.find<PaymentController>(tag: kInstantSalePaymentTag),
                autoOpen: Get.arguments is Map &&
                    Get.arguments['lammahReview'] == true,
              )
            : null,
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 24.w),
          child: Form(
            key: controller.instantSaleFormKey,
            child: Column(
              children: [
                SizedBox(height: 5.h),
                Obx(
                  () => controller.isAdjustmentInstantSale
                      ? Container(
                          width: double.infinity,
                          margin: EdgeInsets.only(bottom: 12.h),
                          padding: EdgeInsets.all(12.w),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(8.r),
                            border: Border.all(
                              color: const Color(0xFFF97316),
                            ),
                          ),
                          child: Text(
                            'adjustmentSaleNotice'.tr,
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF9A3412),
                              height: 1.35,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const AddNewInstantSaleWidget(),
                Divider(
                  color: ThemeService.isDark.value
                      ? AppColors.primaryColor
                      : AppColors.secondaryColor,
                  thickness: 0.8,
                  height: 1,
                ),
                SizedBox(height: 10.h),
                const DiscountWidget(),
                SizedBox(height: 16.h),
                Divider(
                  color: Colors.grey.shade300,
                  height: 1,
                ),
                SizedBox(height: 12.h),
                InstantSalePaymentSection(
                  showPaymentFields: !controller.isAdjustmentInstantSale,
                ),
                SizedBox(height: 20.h),
                Obx(
                  () {
                    final autoSuspendedRef =
                        controller.activeAutoSuspendedReferenceCode;
                    if (autoSuspendedRef != null) {
                      return Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: _InstantSaleStatusBanner(
                          icon: Icons.cloud_done_outlined,
                          color: const Color(0xFF15803D),
                          text:
                              '${'instantSaleAutoSavedSuspended'.tr}: $autoSuspendedRef',
                        ),
                      );
                    }
                    final suspendedRef =
                        controller.activeSuspendedReferenceCode;
                    if (suspendedRef != null) {
                      return Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: _InstantSaleStatusBanner(
                          icon: Icons.pause_circle_outline,
                          color: const Color(0xFFE65100),
                          text:
                              '${'suspendedInvoiceResuming'.tr}: $suspendedRef',
                        ),
                      );
                    }
                    final editRef = controller.activeEditInstantSaleReference;
                    if (editRef != null) {
                      return Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: _InstantSaleStatusBanner(
                          icon: Icons.edit_outlined,
                          color: const Color(0xFF1565C0),
                          text: '${'instantSaleEditing'.tr}: #$editRef',
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
                Obx(
                  () => controller.isEditingInstantSale
                      ? const SizedBox.shrink()
                      : OutlinedButton.icon(
                          onPressed: () => controller.suspendInstantSale(
                            context,
                            currentStep: 'checkout',
                          ),
                          icon: const Icon(Icons.pause_circle_outline),
                          label: Text('suspendInvoice'.tr),
                        ),
                ),
                SizedBox(height: 12.h),
                AppButton(
                  isLoading: controller.isLoading,
                  text: controller.isAdjustmentInstantSale
                      ? 'saveAdjustmentSale'.tr
                      : 'complete'.tr,
                  textStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                  onPressed: () =>
                      controller.submitInstantSaleWithPayment(context),
                ),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleBackPressed() async {
    if (!mounted) return;
    _releasePaymentController();
    Get.back();
  }
}

class _InstantSaleStatusBanner extends StatelessWidget {
  const _InstantSaleStatusBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 17.sp),
          SizedBox(width: 7.w),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.sp,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
