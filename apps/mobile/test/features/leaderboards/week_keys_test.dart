// NK419a_03
/// Script 419a: the Monday keys the week board is paged by. Pure date
/// arithmetic, tested at the edges that matter: the Sunday-night turnover at
/// 21:00 UTC, a month and a year boundary, and the shapes the server refuses.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile/features/leaderboards/week_keys.dart';

void main() {
  group('WeekKeys.mondayKeyOf (the Riyadh week of an instant)', () {
    test('a Saturday belongs to the Monday before it', () {
      // Saturday 5 December 2026, 13:00 in Riyadh.
      expect(WeekKeys.mondayKeyOf(DateTime.utc(2026, 12, 5, 10)), '2026-11-30');
    });

    test('Sunday 23:59:59 in Riyadh is still the old week', () {
      expect(
        WeekKeys.mondayKeyOf(DateTime.utc(2026, 12, 6, 20, 59, 59)),
        '2026-11-30',
      );
    });

    test('Monday 00:00 in Riyadh (Sunday 21:00 UTC) opens the next week', () {
      expect(WeekKeys.mondayKeyOf(DateTime.utc(2026, 12, 6, 21)), '2026-12-07');
      expect(
        WeekKeys.mondayKeyOf(DateTime.utc(2026, 11, 29, 21)),
        '2026-11-30',
      );
      expect(
        WeekKeys.mondayKeyOf(DateTime.utc(2026, 11, 29, 20, 59, 59)),
        '2026-11-23',
      );
    });

    test('a Monday morning is its own Monday', () {
      expect(WeekKeys.mondayKeyOf(DateTime.utc(2026, 11, 30, 5)), '2026-11-30');
    });

    test('the week of 1 January reaches back into the old year', () {
      // Friday 1 January 2027, Riyadh: the week opened on 28 December.
      expect(WeekKeys.mondayKeyOf(DateTime.utc(2027, 1, 1, 9)), '2026-12-28');
    });
  });

  group('WeekKeys.shifted', () {
    test('one week back and forward', () {
      expect(WeekKeys.shifted('2026-11-30', -1), '2026-11-23');
      expect(WeekKeys.shifted('2026-11-30', 1), '2026-12-07');
      expect(WeekKeys.shifted('2026-11-30', 0), '2026-11-30');
    });

    test('crosses a month and a year', () {
      expect(WeekKeys.shifted('2026-12-28', 1), '2027-01-04');
      expect(WeekKeys.shifted('2026-01-05', -1), '2025-12-29');
      expect(WeekKeys.shifted('2026-12-07', -2), '2026-11-23');
    });

    test('several weeks at once', () {
      expect(WeekKeys.shifted('2026-12-07', -4), '2026-11-09');
    });

    test('a key that is not a Monday key moves nowhere', () {
      expect(WeekKeys.shifted('2026-12-01', 1), isNull);
      expect(WeekKeys.shifted('current', 1), isNull);
      expect(WeekKeys.shifted('', -1), isNull);
    });
  });

  group('WeekKeys.tryParse', () {
    test('a Monday key reads as that UTC date', () {
      expect(WeekKeys.tryParse('2026-11-30'), DateTime.utc(2026, 11, 30));
    });

    test('refuses a day that is not a Monday', () {
      expect(WeekKeys.tryParse('2026-12-01'), isNull);
      expect(WeekKeys.tryParse('2026-12-06'), isNull);
    });

    test('refuses malformed text and impossible dates', () {
      expect(WeekKeys.tryParse('current'), isNull);
      expect(WeekKeys.tryParse('26-11-30'), isNull);
      expect(WeekKeys.tryParse('2026-11-30 '), isNull);
      expect(WeekKeys.tryParse('2026-02-30'), isNull);
      expect(WeekKeys.tryParse('2026-13-01'), isNull);
    });
  });

  group(
    'WeekKeys.rangeLabel (the range the bar and the celebration print)',
    () {
      setUpAll(() async {
        await initializeDateFormatting('en');
        await initializeDateFormatting('ar');
      });

      test('names the Monday and the Sunday that ends the week', () {
        expect(
          WeekKeys.rangeLabel('2026-11-30', 'en'),
          '30 November \u2013 6 December',
        );
      });

      test('crosses a year boundary', () {
        expect(
          WeekKeys.rangeLabel('2026-12-28', 'en'),
          '28 December \u2013 3 January',
        );
      });

      test('names both months in Arabic', () {
        final String label = WeekKeys.rangeLabel('2026-11-30', 'ar');
        expect(label, contains('\u0646\u0648\u0641\u0645\u0628\u0631'));
        expect(label, contains('\u062f\u064a\u0633\u0645\u0628\u0631'));
      });

      test('gives back a key that is not a Monday as it came', () {
        expect(WeekKeys.rangeLabel('2026-12-01', 'en'), '2026-12-01');
        expect(WeekKeys.rangeLabel('current', 'en'), 'current');
      });
    },
  );
}
