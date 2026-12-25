// NKsqd08e
/// The Arabic words of the daily duels of a `duels` group (sqd08e).
///
/// The server decides every rule and result; these only say what it decided.
/// A wire value this build does not know is shown as a neutral dash, never
/// as an error.
library;

import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

import '../../core/error/error_presenter.dart';

/// The section's name.
const String groupDuelsTitle = 'مواجهات اليوم';

/// In place of a day not written yet (or a group that plays none).
const String groupDuelDayNone = 'لا مواجهات في هذا اليوم بعد.';

/// Said of a day none of whose matches was settled: it counts for nobody.
const String groupDuelDayCancelled = 'أُلغي هذا اليوم: لم تُحسم مبارياته.';

/// In place of standings of a cycle that does not exist.
const String groupDuelStandingsNone =
    'لا ترتيب بعد. يظهر بعد حسم مباريات أول يوم.';

/// The line above the standings, saying which cycle and how far it has come.
String groupDuelCycleLine(int cycleNo, int settledDays, int daysInCycle) =>
    'الدورة $cycleNo · $settledDays من ${_daysCounted(daysInCycle)}';

/// «4 أيام», «11 يوماً»: the counted noun follows the number (scr18).
String _daysCounted(int days) {
  if (days == 2) return 'يومين';
  final int tail = days % 100;
  if (tail >= 3 && tail <= 10) return '$days أيام';
  return tail >= 11 ? '$days يوماً' : '$days يوم';
}

/// What the standings say while every day of the cycle is settled.
const String groupDuelCycleComplete = 'اكتملت الدورة.';

// NKsqd10r4
/// Said of a member whose name is gone (they left the group): never the raw
/// id.
const String groupDuelFormerMember = 'عضو سابق';

/// A member's name in words; a missing or blank one is [groupDuelFormerMember].
String groupDuelMemberName(String? name) {
  final String trimmed = (name ?? '').trim();
  return trimmed.isEmpty ? groupDuelFormerMember : trimmed;
}

/// How the duel ended, in words: who won, or a level duel.
String groupDuelOutcomeLabel(GroupDuelDayPairDto duel) {
  if (duel.firstPoints > duel.secondPoints) {
    return 'فاز ${groupDuelMemberName(duel.firstName)}';
  }
  if (duel.secondPoints > duel.firstPoints) {
    return 'فاز ${groupDuelMemberName(duel.secondName)}';
  }
  return 'تعادل';
}

/// The standings' column of a member's wins, draws and losses.
String groupDuelRecordLabel(int wins, int draws, int losses) =>
    'فوز $wins · تعادل $draws · خسارة $losses';

// NKsqd16
/// The word before a member's latest duel in the standings.
const String groupDuelLastDuelPrefix = 'آخر مواجهة';

/// A member's latest duel from the member's side, own points first.
///
/// Null (no line) when the member has played none or the outcome token is
/// one this build does not know.
String? groupDuelLastDuelLabel(GroupDuelLastDuelDto? duel) {
  if (duel == null) return null;
  final String opponent = groupDuelMemberName(duel.opponentName);
  final String score = '${duel.ownPoints}–${duel.opponentPoints}';
  final String? said = switch (duel.outcome) {
    GroupDuelLastDuelDto.outcomeWin => 'فاز على $opponent $score',
    GroupDuelLastDuelDto.outcomeLoss => 'خسر أمام $opponent $score',
    GroupDuelLastDuelDto.outcomeDraw => 'تعادل مع $opponent $score',
    _ => null,
  };
  return said == null ? null : '$groupDuelLastDuelPrefix: $said';
}

// NKsqd12
/// Names the big number of a standings line.
const String groupDuelLeagueUnit = 'نقاط';

/// Names the small number of a standings line: the points of the matches.
String groupDuelMatchPointsLabel(int points) => '$points نقطة مباريات';

/// The one line above the standings: how the league points are given and how
/// a tie is broken, in the order the server ranks.
const String groupDuelStandingsLegend =
    'نقاط الدوري: فوز 3 · تعادل 1 · خسارة 0. عند التساوي: الأكثر فوزاً ثم الأكثر نقاط مباريات.';

// NKsqd13
/// Said under the place of a member who shares it with another: an equal
/// place is not a mistake.
const String groupDuelSharedRank = 'مشترك';

/// The title of the sheet that says how the league works.
const String groupDuelRulesTitle = 'كيف تعمل المواجهات؟';

/// The league's rules, said once behind the info button of the standings:
/// the lines themselves carry no rule.
const String groupDuelRulesText =
    'كل يوم تلاقي عضواً من الشلة، والأكثر نقاطاً في مباريات اليوم يفوز.\n'
    'نقاط الدوري: فوز 3 · تعادل 1 · خسارة 0.\n'
    'عند التساوي: الأكثر فوزاً ثم الأكثر نقاط مباريات.';

/// A refused read or command in words; a code with no words of its own is
/// left to [ErrorPresenter].
String groupDuelErrorMessage(AppError error) => switch (error.code) {
  'group.not_a_member' => 'هذه المواجهات لأعضاء الشلة فقط.',
  'group_duel.day_malformed' => 'التاريخ غير صحيح.',
  'group_duel.cycle_malformed' => 'رقم الدورة غير صحيح.',
  'group_duels.unavailable' => 'مواجهات الشلة غير متاحة الآن.',
  _ => ErrorPresenter.message(error),
};
