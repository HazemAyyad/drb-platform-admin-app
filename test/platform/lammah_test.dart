import 'package:doctorbike/features/admin/sales/presentation/widgets/new_instant_sale/lammah_button.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'keeps multiple items and their specifications in one suggestion request',
      () {
    expect(
      splitLammahCommands(
        'ضيف بطارية رباعي، وبسكليت مايسرو 84 فولت 15 أمبير، '
        'وبطارية 20 حبة، والزبون حازم والدفع كاش',
      ),
      [
        'ضيف بطارية رباعي، وبسكليت مايسرو 84 فولت 15 أمبير، وبطارية 20 حبة،',
        'الزبون حازم',
        'الدفع كاش',
      ],
    );
  });
  test('requires the standalone Arabic confirmation phrase', () {
    expect(isLammahConfirmation('أكّد البيع.'), isTrue);
    expect(isLammahConfirmation('لا تأكد البيع'), isFalse);
    expect(isLammahConfirmation('بدي أقول أكّد البيع بعدين'), isFalse);
    expect(isLammahConfirmation('إتمام الفاتورة'), isFalse);
  });

  test('normalizes Arabic digits without dropping specifications', () {
    expect(normalizeLammahSpeech('شاحن ٨٤ فولت، عدد ٢'), 'شاحن 84 فولت عدد 2');
  });

  test('parses spoken cart edits without treating volts as quantity', () {
    expect(parseLammahCartEdit('خلّي الشاحن اللي في السلة قطعة وحدة'),
        (query: 'الشاحن', quantity: 1));
    expect(parseLammahCartEdit('خلي شاحن ٨٤ فولت عدد ٢'),
        (query: 'شاحن 84 فولت', quantity: 2));
    expect(parseLammahCartEdit('شيل فحمات تكترو من السلة'),
        (query: 'فحمات تكترو', quantity: null));
    expect(parseLammahCartEdit('خلي الشاحن صفر'), isNull);
    expect(parseLammahCartEdit('لا تشيل الشاحن'), isNull);
  });

  test('matches choice words and identifiers without matching partial numbers',
      () {
    expect(lammahChoiceMatches('الشاحن', 'شاحن ٨٤ فولت'), isTrue);
    expect(lammahChoiceMatches('٨٤ فولت', 'شاحن ٨٤٠ فولت'), isFalse);
    expect(lammahChoiceMatches('حازم ٢١٨', 'حازم · #218'), isTrue);
  });
}
