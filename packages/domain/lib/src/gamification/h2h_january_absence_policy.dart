/// Relegation for absence in groups 1 to 16, from January 2027 (NK447,
/// owner's decisions in `docs/handoff/absence-relegation-plan.md`).
///
/// * The month's round 1: a player who predicted none of it goes down, and
///   his substitute plays from round 1.
/// * From round 2: the first missed round is a warning; missing the very
///   next counted round takes him down.
/// * The count starts at the January round 1 and never runs on from the
///   month before.
///
/// Pure: no clock, no database.
library;

import 'package:domain/src/gamification/h2h_absence_policy.dart';

// NK447a_new
/// What the January rules do to the holder of a seat.
enum H2hJanuaryVerdict {
  /// Nothing: he played his latest counted round, or has none yet.
  none,

  /// He missed one round after round 1: he is warned.
  warn,

  /// He missed the month's round 1: he goes down, and his substitute plays
  /// from round 1.
  relegateOpening,

  /// He missed two counted rounds in a row: he goes down from the next one.
  relegate,
}

/// A verdict with the missed rounds behind it.
final class H2hJanuaryAbsence {
  /// Creates a verdict.
  const H2hJanuaryAbsence({required this.verdict, required this.absentRounds});

  /// What to do.
  final H2hJanuaryVerdict verdict;

  /// The missed rounds that led to it, oldest first; empty for
  /// [H2hJanuaryVerdict.none].
  final List<H2hCountedRound> absentRounds;
}

/// The January 2027 rules of absence for the top groups.
final class H2hJanuaryAbsencePolicy {
  const H2hJanuaryAbsencePolicy._();

  /// The last group these rules cover: المجموعة 1 to 16.
  static const int lastTopGroup = 16;

  /// The round whose absence takes a player down at once.
  static const int openingRound = 1;

  /// Missed counted rounds in a row that take a player down after the
  /// opening round.
  static const int relegationStreak = 2;

  /// Whether the month of [monthStart] is played by these rules: January
  /// 2027 and every month after it. Judged by the month, never by today.
  static bool appliesTo(DateTime monthStart) => monthStart.year >= 2027;

  /// Whether group [number], as players see it, is one of the top groups.
  static bool isTopGroup(int number) => number >= 1 && number <= lastTopGroup;

  /// What the rules do to the holder of [seat], over [counted] (the counted
  /// rounds; excused and void ones are left out by the caller, so they
  /// neither count nor break a run).
  ///
  /// Only the rounds of [monthStart] from the round he took the seat count.
  /// A missed opening round stays due until he is moved, whatever he played
  /// afterwards; a player already moved is left out by the caller.
  static H2hJanuaryAbsence absenceOf({
    required H2hHeldSeat seat,
    required List<H2hCountedRound> counted,
    required DateTime monthStart,
  }) {
    final own = <H2hCountedRound>[
      for (final round in counted)
        if (round.monthStart.year == monthStart.year &&
            round.monthStart.month == monthStart.month &&
            round.number >= seat.fromRound)
          round,
    ]..sort((a, b) => a.number.compareTo(b.number));

    for (final round in own) {
      if (round.number == openingRound &&
          !round.present.contains(seat.userId)) {
        return H2hJanuaryAbsence(
          verdict: H2hJanuaryVerdict.relegateOpening,
          absentRounds: List<H2hCountedRound>.unmodifiable([round]),
        );
      }
    }

    final run = H2hAbsencePolicy.absenceRun(seat.userId, own);
    final verdict = run.isEmpty
        ? H2hJanuaryVerdict.none
        : (run.length >= relegationStreak
              ? H2hJanuaryVerdict.relegate
              : H2hJanuaryVerdict.warn);
    return H2hJanuaryAbsence(verdict: verdict, absentRounds: run);
  }
}
