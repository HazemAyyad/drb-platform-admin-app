import 'package:flutter/material.dart';

enum BusinessActivity {
  supermarket('سوبرماركت أو بقالة', 'باركود وكاشير واستلام بضاعة',
      Icons.point_of_sale_outlined),
  restaurant('مطعم أو كافيه', 'منيو وطاولات وطلبات ومطبخ', Icons.restaurant),
  retail('متجر تجزئة', 'منتجات ومخزون ومبيعات', Icons.storefront_outlined),
  general('نشاط آخر', 'إعداد عام حسب احتياجات محلك', Icons.category_outlined);

  const BusinessActivity(this.label, this.description, this.icon);

  final String label;
  final String description;
  final IconData icon;

  static BusinessActivity? parse(Object? value) {
    for (final activity in values) {
      if (activity.name == value) return activity;
    }
    return null;
  }
}

class ActivityJourney extends StatelessWidget {
  const ActivityJourney({
    super.key,
    required this.title,
    required this.description,
    required this.step,
    required this.child,
  });

  final String title;
  final String description;
  final int step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? const Color(0xff1d2a2a) : Colors.white;
    final border = dark ? const Color(0xff394d4b) : const Color(0xffdce7df);
    const brand = Color(0xff102d2a);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor:
            dark ? const Color(0xff101a1b) : const Color(0xffedf3ef),
        body: SafeArea(
          child: LayoutBuilder(builder: (context, bounds) {
            final wide = bounds.maxWidth >= 850;
            final banner = ColoredBox(
              color: brand,
              child: Padding(
                padding: EdgeInsets.all(wide ? 36 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        color: Colors.white,
                        tooltip: 'رجوع',
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const Icon(Icons.storefront_outlined,
                          color: Colors.white),
                      const SizedBox(width: 8),
                      const Text('إدارة المحلات',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ]),
                    if (wide)
                      const Text('جهّز محلك\nحسب طريقة شغلك.',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 36,
                              fontWeight: FontWeight.bold)),
                    if (wide)
                      const Text('منصة إدارة المحلات',
                          style: TextStyle(color: Color(0xffc5d7d2))),
                  ],
                ),
              ),
            );
            final form = Center(
              child: SingleChildScrollView(
                key: ValueKey(step),
                padding: EdgeInsets.all(wide ? 24 : 14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surface,
                      border: Border.all(color: border),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(wide ? 28 : 16),
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: ColorScheme.fromSeed(
                              seedColor: const Color(0xff076c55),
                              primary: dark
                                  ? const Color(0xff70dfba)
                                  : const Color(0xff076c55),
                              brightness:
                                  dark ? Brightness.dark : Brightness.light),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(spacing: 8, runSpacing: 6, children: [
                              for (final (index, label) in [
                                'النشاط',
                                'المؤسسة',
                                'التحقق',
                                'المحل',
                                'التجهيز'
                              ].indexed)
                                Chip(
                                    label: Text(label),
                                    backgroundColor: index == step
                                        ? (dark
                                            ? const Color(0xff193f37)
                                            : const Color(0xffe3f3ec))
                                        : surface,
                                    side: BorderSide(color: border)),
                            ]),
                            const SizedBox(height: 10),
                            Text(title,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Text(description),
                            const SizedBox(height: 20),
                            child,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            return wide
                ? Row(children: [
                    Expanded(flex: 43, child: SizedBox.expand(child: banner)),
                    Expanded(flex: 57, child: form)
                  ])
                : Column(children: [banner, Expanded(child: form)]);
          }),
        ),
      ),
    );
  }
}
