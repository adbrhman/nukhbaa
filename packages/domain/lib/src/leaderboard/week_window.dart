import 'package:domain/src/competition/competition_season.dart';
import 'package:shared/shared.dart';

/// A span of kickoff instants: [fromAt] inclusive, [toAt] exclusive (UTC).
typedef WeekSpan = ({DateTime fromAt, DateTime toAt});

/// One contest week, Monday 00:00 to the next Monday 00:00 in Riyadh.
///
/// The week is not a second season: it is a window over the same fixture
/// scores the month already holds, chosen by the fixture's kickoff time, so
/// a week may straddle two months (30 November to 6 December). The app's day
/// is the Riyadh day everywhere else (`CompetitionSeason.monthOpensAt`,
/// `SendPredictionReminders`), and Riyadh has no daylight saving, so a week
/// is always exactly seven 24-hour days: Sunday 21:00 UTC to Sunday 21:00
/// UTC.
///
/// **The month a week belongs to** is the month of its Sunday (decided as an
/// assumption for owner decision 2026-12-04): the week that holds the 1st is
/// that month's first week. It only decides the tie-break span, never which
/// fixtures count: every fixture kicking off inside the week counts, in
/// whatever month it was scored.
final class WeekWindow {
  const WeekWindow._(this.monday);

  /// The week that contains [instant] (any instant, any zone).
  factory WeekWindow.containing(DateTime instant) {
    final DateTime local = instant.toUtc().add(_riyadh);
    final DateTime day = DateTime.utc(local.year, local.month, local.day);
    return WeekWindow._(
      day.subtract(Duration(days: day.weekday - DateTime.monday)),
    );
  }

  /// Parses the Monday of a week from `YYYY-MM-DD`.
  ///
  /// `week.start_malformed` when [raw] is absent, not that shape or not a real
  /// calendar day; `week.not_monday` when the day is real but is not a Monday.
  static Result<WeekWindow> tryParse(String? raw) {
    final RegExpMatch? match = raw == null ? null : _date.firstMatch(raw);
    if (match == null) {
      return const Result.err(
        AppError.validation(
          'week.start_malformed',
          'A week starts on a date written YYYY-MM-DD',
        ),
      );
    }
    final int year = int.parse(match.group(1)!);
    final int month = int.parse(match.group(2)!);
    final int day = int.parse(match.group(3)!);
    final DateTime date = DateTime.utc(year, month, day);
    // DateTime.utc rolls 31 February into March: a day that moved is not a
    // real day.
    if (date.year != year || date.month != month || date.day != day) {
      return const Result.err(
        AppError.validation(
          'week.start_malformed',
          'A week starts on a real calendar day',
        ),
      );
    }
    if (date.weekday != DateTime.monday) {
      return const Result.err(
        AppError.validation('week.not_monday', 'A week starts on a Monday'),
      );
    }
    return Result.ok(WeekWindow._(date));
  }

  static const Duration _riyadh = Duration(hours: 3);

  static final RegExp _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// The Riyadh calendar date of the week's Monday, as a UTC midnight.
  final DateTime monday;

  /// The first instant of the week (UTC): Sunday 21:00, the Riyadh Monday.
  DateTime get startAt => monday.subtract(_riyadh);

  /// The first instant after the week (UTC, exclusive).
  DateTime get endAt => startAt.add(const Duration(days: 7));

  /// The Riyadh calendar date of the week's Sunday, as a UTC midnight.
  DateTime get sunday => monday.add(const Duration(days: 6));

  /// The week's identity on the wire and in storage: its Monday, `YYYY-MM-DD`.
  String get key =>
      '${monday.year.toString().padLeft(4, '0')}-'
      '${monday.month.toString().padLeft(2, '0')}-'
      '${monday.day.toString().padLeft(2, '0')}';

  /// The year of the month this week belongs to (the month of its Sunday).
  int get year => sunday.year;

  /// The month this week belongs to (1-12): the month of its Sunday.
  int get month => sunday.month;

  /// Whether this is the first week of its month: the one that holds the 1st.
  bool get isFirstOfMonth => sunday.day <= 7;

  /// Whether the week has opened at [now].
  bool hasStartedAt(DateTime now) => !now.toUtc().isBefore(startAt);

  /// Whether the week has closed at [now].
  bool isOverAt(DateTime now) => !now.toUtc().isBefore(endAt);

  /// The kickoffs whose points break a tie for first place, as the owner
  /// decided on 2026-12-04:
  ///
  /// * the first week of a month: the previous month, whole -- including the
  ///   days it shares with this week (30 November, say);
  /// * any later week: this month from its opening up to this Monday, so the
  ///   second week looks at the first, the third at the first two, and so on.
  WeekSpan get tieBreakSpan {
    final DateTime opens = CompetitionSeason.monthOpensAt(year, month);
    if (isFirstOfMonth) {
      return (
        fromAt: CompetitionSeason.monthOpensAt(year, month - 1),
        toAt: opens,
      );
    }
    return (fromAt: opens, toAt: startAt);
  }

  @override
  bool operator ==(Object other) =>
      other is WeekWindow && other.monday == monday;

  @override
  int get hashCode => monday.hashCode;

  @override
  String toString() => 'WeekWindow($key)';
}
