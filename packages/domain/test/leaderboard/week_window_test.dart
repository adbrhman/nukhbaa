import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

WeekWindow _parse(String raw) =>
    (WeekWindow.tryParse(raw) as Ok<WeekWindow>).value;

void main() {
  group('WeekWindow window', () {
    test('a Wednesday falls in the week that began on the Monday before', () {
      final window = WeekWindow.containing(DateTime.utc(2026, 12, 2, 12));

      expect(window.key, '2026-11-30');
      expect(window.startAt, DateTime.utc(2026, 11, 29, 21));
      expect(window.endAt, DateTime.utc(2026, 12, 6, 21));
    });

    test('the week turns over at Riyadh midnight, not at UTC midnight', () {
      // Sunday 21:00 UTC is Monday 00:00 in Riyadh.
      expect(
        WeekWindow.containing(DateTime.utc(2026, 11, 29, 21)).key,
        '2026-11-30',
      );
      expect(
        WeekWindow.containing(DateTime.utc(2026, 11, 29, 20, 59, 59)).key,
        '2026-11-23',
      );
    });

    test('a week belongs to the month of its Sunday', () {
      final firstOfDecember = _parse('2026-11-30');
      expect(firstOfDecember.year, 2026);
      expect(firstOfDecember.month, 12);
      expect(firstOfDecember.isFirstOfMonth, isTrue);

      final second = _parse('2026-12-07');
      expect(second.month, 12);
      expect(second.isFirstOfMonth, isFalse);

      // Its Sunday is 1 November: the week is November's first.
      final endsOnTheFirst = _parse('2026-10-26');
      expect(endsOnTheFirst.month, 11);
      expect(endsOnTheFirst.isFirstOfMonth, isTrue);
    });

    test('the first week of a month breaks ties by the whole month before', () {
      final span = _parse('2026-11-30').tieBreakSpan;

      // November in full, 30 November included: Riyadh 1 November 00:00 to
      // Riyadh 1 December 00:00.
      expect(span.fromAt, DateTime.utc(2026, 10, 31, 21));
      expect(span.toAt, DateTime.utc(2026, 11, 30, 21));
    });

    test('a later week breaks ties by the month so far', () {
      final second = _parse('2026-12-07').tieBreakSpan;
      expect(second.fromAt, DateTime.utc(2026, 11, 30, 21));
      expect(second.toAt, DateTime.utc(2026, 12, 6, 21));

      final third = _parse('2026-12-14').tieBreakSpan;
      expect(third.fromAt, DateTime.utc(2026, 11, 30, 21));
      expect(third.toAt, DateTime.utc(2026, 12, 13, 21));
    });

    test('the first week of January looks back into the old year', () {
      final window = _parse('2026-12-28');

      expect(window.year, 2027);
      expect(window.month, 1);
      expect(window.isFirstOfMonth, isTrue);
      expect(window.tieBreakSpan.fromAt, DateTime.utc(2026, 11, 30, 21));
      expect(window.tieBreakSpan.toAt, DateTime.utc(2026, 12, 31, 21));
    });

    test('a week has started and is over at its own edges', () {
      final window = _parse('2026-11-30');

      expect(window.hasStartedAt(DateTime.utc(2026, 11, 29, 20, 59)), isFalse);
      expect(window.hasStartedAt(DateTime.utc(2026, 11, 29, 21)), isTrue);
      expect(window.isOverAt(DateTime.utc(2026, 12, 6, 20, 59)), isFalse);
      expect(window.isOverAt(DateTime.utc(2026, 12, 6, 21)), isTrue);
    });

    test('a start is read from YYYY-MM-DD and must be a real Monday', () {
      expect(WeekWindow.tryParse('2026-11-30'), isA<Ok<WeekWindow>>());

      Matcher refusedWith(String code) =>
          isA<Err<WeekWindow>>().having((err) => err.error.code, 'code', code);
      expect(WeekWindow.tryParse('2026-12-01'), refusedWith('week.not_monday'));
      expect(
        WeekWindow.tryParse('2026-02-30'),
        refusedWith('week.start_malformed'),
      );
      expect(
        WeekWindow.tryParse('2026/11/30'),
        refusedWith('week.start_malformed'),
      );
      expect(WeekWindow.tryParse(''), refusedWith('week.start_malformed'));
      expect(WeekWindow.tryParse(null), refusedWith('week.start_malformed'));
    });
  });
}
