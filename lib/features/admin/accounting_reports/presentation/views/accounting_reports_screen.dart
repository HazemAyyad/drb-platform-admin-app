import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../../routes/app_routes.dart';
import 'sales_purchases_expenses_report_screen.dart';

class AccountingReportsScreen extends StatelessWidget {
  const AccountingReportsScreen({Key? key}) : super(key: key);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تقارير محاسبية')),
        body: Directionality(
            textDirection: TextDirection.rtl,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text('اختر التقرير المطلوب',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold))),
                _card(
                    'إجمالي المبيعات',
                    'حسب الزبون أو الشهر أو اليوم، مع الخصومات والمرتجعات والنسب.',
                    Icons.bar_chart_rounded,
                    AppRoutes.SALESACCOUNTINGSCREEN),
                _card(
                    SalesPurchasesExpensesReportScreen.title,
                    'تفصيل يومي أو إجمالي للفترة المختارة.',
                    Icons.table_chart_outlined,
                    AppRoutes.SALESPURCHASESEXPENSESREPORTSCREEN),
                _card(
                    'كشف حركات المصاريف',
                    'الحركات والسندات والرصيد المدور، حسب المصروف والصندوق والفترة.',
                    Icons.receipt_long_outlined,
                    AppRoutes.EXPENSEACCOUNTINGSCREEN),
                _card(
                    'تقرير المصروفات التجميعي',
                    'إجمالي كل مصروف ونسبته وعدد حركاته، مع أعلى المصروفات.',
                    Icons.pie_chart_outline,
                    AppRoutes.EXPENSESUMMARYSCREEN),
                _card(
                    'كشف حساب',
                    'للزبون أو المورد، مع المدين والدائن والرصيد المدوّر.',
                    Icons.account_balance_wallet_outlined,
                    AppRoutes.PARTYACCOUNTSTATEMENTSCREEN),
                _card(
                    'قائمة الدخل المفصّلة',
                    'الإيرادات وتكلفة المبيعات وتفصيل المصاريف وصافي الربح أو الخسارة.',
                    Icons.account_balance_outlined,
                    AppRoutes.INCOMEACCOUNTINGSCREEN),
                _card(
                    'تقرير أرباح المبيعات',
                    'حسب الفاتورة أو أصنافها، وربحية مجمعة حسب الصنف مع الرسوم البيانية.',
                    Icons.trending_up,
                    AppRoutes.SALESPROFITREPORTSCREEN),
              ],
            )),
      );
  Widget _card(String title, String description, IconData icon, String route) =>
      Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: Icon(icon),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Padding(
              padding: const EdgeInsets.only(top: 6), child: Text(description)),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Get.toNamed(route),
        ),
      );
}
