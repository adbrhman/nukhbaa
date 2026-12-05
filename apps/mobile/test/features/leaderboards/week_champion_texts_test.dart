// NK420b_01
/// Script 420b: the texts of the weekly champion's celebration and of the
/// weeks' record, in both languages, read straight from the generated
/// localizations. Every text exists, Arabic and English differ, the range is
/// placed where the sentence wants it, and the month's own texts, which the
/// week reuses alongside, are untouched.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/l10n/app_localizations.dart';

void main() {
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
  const String range = '30 Nov \u2013 6 Dec';

  group('the weekly champion texts', () {
    test('every text exists in both languages and they differ', () {
      final List<(String, String)> pairs = <(String, String)>[
        (ar.weekChampionTitle, en.weekChampionTitle),
        (
          ar.weekChampionCongratsLine(range),
          en.weekChampionCongratsLine(range),
        ),
        (ar.weekChampionsRecordTitle, en.weekChampionsRecordTitle),
        (ar.weekChampionsRecordEmpty, en.weekChampionsRecordEmpty),
      ];
      for (final (String arabic, String english) in pairs) {
        expect(arabic.trim(), isNotEmpty);
        expect(english.trim(), isNotEmpty);
        expect(arabic, isNot(english));
      }
    });

    test('the words the player reads', () {
      expect(ar.weekChampionTitle, 'بطل الأسبوع');
      expect(en.weekChampionTitle, 'Week champion');
      expect(ar.weekChampionsRecordTitle, 'سجل أبطال الأسابيع');
      expect(en.weekChampionsRecordTitle, 'Weekly champions record');
      expect(ar.weekChampionsRecordEmpty, 'لم يُتوَّج أي أسبوع بعد.');
      expect(en.weekChampionsRecordEmpty, 'No week has been crowned yet.');
    });

    test('the congratulation names the week range in both languages', () {
      for (final AppLocalizations l10n in <AppLocalizations>[ar, en]) {
        final String line = l10n.weekChampionCongratsLine(range);
        expect(line, contains(range));
        expect(line, isNot(contains('{')));
      }
      expect(ar.weekChampionCongratsLine(range), 'بطل أسبوع $range');
      expect(
        en.weekChampionCongratsLine(range),
        'Champion of the week of $range',
      );
    });

    test('the month texts the week reuses are untouched', () {
      expect(en.championTitleOne('September'), 'September champion');
      expect(ar.championTitleOne('سبتمبر'), 'بطل شهر سبتمبر');
      expect(en.championCongrats, 'Congratulations on the crown');
      expect(en.championsRecordTitle, 'Champions record');
    });
  });
}
