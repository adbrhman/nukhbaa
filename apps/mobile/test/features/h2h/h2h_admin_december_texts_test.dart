/// The admin's and the player's elite-group words follow the month
/// (NK362E): four groups and a substitute from group 5 before December
/// 2026, eight groups and the fall to the group below from it, and none of
/// the words names the owner's general admin.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/h2h/h2h_texts.dart';

void main() {
  const String november = '2026-11-01';
  const String december = '2026-12-01';

  group('h2hEliteRangeLabel and h2hEliteCountWords', () {
    test('four elite groups until November 2026, eight from December', () {
      expect(h2hEliteRangeLabel(november), 'مجموعات النخبة 1 إلى 4');
      expect(h2hEliteRangeLabel(december), 'مجموعات النخبة 1 إلى 8');
      expect(h2hEliteCountWords(november), 'الأربع');
      expect(h2hEliteCountWords(december), 'الثماني');
    });

    test('by the month and never by the clock', () {
      // NK440_10
      expect(h2hEliteRangeLabel('2027-01-01'), 'مجموعات النخبة 1 إلى 16');
      expect(h2hEliteRangeLabel('2026-10-01'), 'مجموعات النخبة 1 إلى 4');
      expect(h2hEliteRangeLabel(''), 'مجموعات النخبة 1 إلى 4');
    });
  });

  group('the absence tab words', () {
    test('November keeps its words to the letter', () {
      expect(
        h2hAbsenceActiveNote(november),
        'الهبوط بالغياب يعمل في مجموعات النخبة 1 إلى 4.',
      );
      expect(
        h2hAbsenceRuleNote(november),
        'تنبيه بعد غيابين متتاليين، وهبوط بعد الثالث، بديله أفضل '
        'الأنشط من المجموعة 5 فما فوق. لا هبوط بعد الجولة 19.',
      );
    });

    test('December: eight groups, the fall to the group below', () {
      expect(
        h2hAbsenceActiveNote(december),
        'الهبوط بالغياب يعمل في مجموعات النخبة 1 إلى 8.',
      );
      final String rule = h2hAbsenceRuleNote(december);
      expect(rule, contains('المجموعة التي تلي مجموعته'));
      expect(rule, contains('لا هبوط بعد الجولة 19'));
      expect(rule, isNot(contains('5 فما فوق')));
    });

    test('the December rules say the same fall', () {
      expect(
        h2hRulesForMonth(december).join(' '),
        contains('المجموعة التي تلي مجموعتك'),
      );
    });
  });

  test('none of the words names the owner general admin', () {
    for (final String month in <String>[november, december]) {
      final List<String> words = <String>[
        h2hEliteRangeLabel(month),
        h2hEliteCountWords(month),
        h2hAbsenceActiveNote(month),
        h2hAbsenceRuleNote(month),
      ];
      for (final String w in words) {
        expect(w, isNot(contains('الإدارة العامة للمالك')));
      }
    }
  });
}
