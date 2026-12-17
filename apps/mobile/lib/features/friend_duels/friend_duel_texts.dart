/// The Arabic words of the friend duel rooms (تحدّي الغرف, migration 0235).
///
/// The server decides every rule and result; these only say what it decided.
/// A wire value this build does not know is shown as a neutral dash, never
/// as an error.
library;

import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

import '../../core/error/error_presenter.dart';

// NKfdl24
/// The section's name.
const String friendDuelsTitle = 'تحدّي الغرف';

/// NKfrc01: what the section is, under its name.
const String friendDuelsSectionHint =
    'منافسة داخل غرفة من أعضاء شلتك: فردية (من 10 إلى 20 لاعباً) أو فرق '
    'النخبة (كل فريق من 6 إلى 30). تبدأ بعد اكتمالها وموافقة إدارة '
    'التطبيق.';

/// In place of the list of a league with no room.
const String friendDuelsEmpty =
    'لا توجد غرف بعد. أنشئ الأولى وادعُ أعضاء شلتك للانضمام.';

/// The seats a room may have, as `FriendDuelPolicy` allows them. The server
/// checks the choice again.
const List<int> friendDuelSizes = <int>[10, 12, 14, 16, 18, 20];

/// The longest room name the server accepts.
const int friendDuelNameMaxLength = 80;

// NKtmd11b texts
/// The longest team name the server accepts.
const int friendDuelTeamNameMaxLength = 40;

// NKtlg10g
/// Texts of the distribution page.
const String friendDuelDistributionTitle = 'توزيع اللاعبين';
const String friendDuelDragHint =
    'اسحب لاعبًا مطوّلًا، أو اضغط لاعبًا ثم بديله أو اسم الفريق.';
const String friendDuelAutoButton = 'توزيع تلقائي';
const String friendDuelBalanceTitle = 'توازن الفرق';
const String friendDuelBalanceWarning = 'الفرق غير متوازنة.';
const String friendDuelStartButton = 'ابدأ المنافسة';
const String friendDuelStartNote = 'تُقفل الفرق وتُرسل الغرفة للموافقة.';
const String friendDuelStartUnbalanced =
    'الفرق غير متوازنة. هل تبدأ رغم ذلك؟ تُقفل الفرق بعد البدء.';
const String friendDuelStartNeedsFull = 'يبدأ بعد اكتمال كل الفرق.';
const String friendDuelStarted = 'أُرسلت الغرفة للموافقة.';
const String friendDuelNotDone = 'لم يتم. أعد المحاولة.';

// NKfrd01
/// Said under the automatic distribution while fewer than two teams are open.
const String friendDuelAutoNeedsTeams =
    'يلزم فتح فريقين على الأقل ليعمل التوزيع التلقائي.';
const String friendDuelTeamsLocked = 'قُفلت الفرق.';
const String friendDuelPickToSwap = 'الفريق مكتمل: اختر لاعبًا للتبديل.';

// NKtmd11a texts
/// The kinds of room, as the wire names them: the single players' room
/// first, then the room of teams (`FriendDuelDto.mode`).
const List<String> friendDuelModes = <String>['individual', 'teams'];

// NKtlg09 counts
/// The numbers of teams a team room may have, as `FriendDuelTeamPolicy`
/// allows them: any number from 2 to 8 (migration 0244 lifted the parity
/// rule; an odd count gives the extra team a bye). The server checks the
/// choice again.
const List<int> friendDuelTeamCounts = <int>[2, 3, 4, 5, 6, 7, 8];

// NKtlg09 sizes
/// The players a team may hold, its leader included, as
/// `FriendDuelTeamPolicy` allows them: any number from 6 to 30 (migration
/// 0244 lifted the parity rule). Every team of a room has the same size. The
/// server checks the choice again.
final List<int> friendDuelTeamSizes = List<int>.generate(
  25,
  (int i) => 6 + i,
  growable: false,
);

/// A kind of room in words; a wire value this build does not know is a
/// dash.
String friendDuelModeLabel(String mode) => switch (mode) {
  'individual' => 'فردي',
  'teams' => 'فرق النخبة',
  _ => '-',
};

/// What a team room's choices add up to: `عدد الفرق 4، وحجم الفريق 8،
/// فالمجموع 32 لاعبًا.`
String friendDuelTeamTotalLabel(int teams, int teamSize) =>
    'عدد الفرق $teams، وحجم الفريق $teamSize، '
    'فالمجموع ${teams * teamSize} لاعبًا.';

/// A room's [status] in words. Suspension is a flag, not a status, and
/// covers whatever the status is.
String friendDuelStatusLabel(String status, {bool suspended = false}) {
  if (suspended) return 'معلّقة';
  return switch (status) {
    'gathering' => 'بانتظار اكتمال العدد',
    'awaiting_approval' => 'بانتظار الموافقة',
    'running' => 'جارية',
    'final' => 'النهائي',
    'finished' => 'منتهية',
    'cancelled' => 'ملغاة',
    'rejected' => 'مرفوضة',
    _ => '-',
  };
}

/// The taken seats of a room: `7 من 10`.
String friendDuelSeatsLabel(int members, int size) => '$members من $size';

/// The champion's title: `بطل <اسم الغرفة>`.
String friendDuelChampionLabel(String roomName) => 'بطل $roomName';

/// How a decided final was won; empty while it is undecided or unknown.
String friendDuelOutcomeLabel(String? outcome) => switch (outcome) {
  'walkover' => 'حُسم لغياب الخصم',
  'points' => 'حُسم بنقاط النهائي',
  'correct' => 'حُسم بعدد النتائج الصحيحة',
  'monthly' => 'حُسم بالترتيب الشهري',
  'table' => 'حُسم بترتيب الغرفة',
  // NKtmd11d: a team final level on the night.
  'total' => 'حُسم بمجموع النقاط في الترتيب',
  _ => '',
};

// NKtlg09 texts
/// A stage of the knockout by its place from the end: the last is
/// `النهائي`, the one before it `نصف النهائي`, the one before that `ربع النهائي`.
/// Stages count from 1 up to [stageCount] (from the ties' read); a stage
/// outside that is a dash.
String friendDuelStageLabel(int stage, int stageCount) {
  if (stage < 1 || stage > stageCount) return '-';
  return switch (stageCount - stage) {
    0 => 'النهائي',
    1 => 'نصف النهائي',
    2 => 'ربع النهائي',
    _ => 'الدور $stage',
  };
}

/// A leg of a tie: 1 and 2, and 3 for the extra time; any other number is a
/// dash.
String friendDuelLegLabel(int legNo) => switch (legNo) {
  1 => 'الذهاب',
  2 => 'الإياب',
  3 => 'الوقت الإضافي',
  _ => '-',
};

// NKtlg11b3
/// What the rounds of a team room are, read from its ties
/// (`friendDuelTiesProvider`): a round is a leg of a tie, so its number alone
/// says nothing about the stage it belongs to.
typedef FriendDuelRoundNames = ({
  Map<int, String> titles,
  Set<int> finalRounds,
});

/// The title of each round that is a leg of a tie (`<stage> \u00b7 <leg>`),
/// and the numbers of the rounds that are legs of the final.
FriendDuelRoundNames friendDuelRoundNames(FriendDuelTiesDto ties) {
  final Map<int, String> titles = <int, String>{};
  final Set<int> finalRounds = <int>{};
  for (final FriendDuelTieDto tie in ties.ties) {
    final String stage = friendDuelStageLabel(tie.stage, ties.stageCount);
    for (final FriendDuelTieLegDto leg in tie.legs) {
      titles.putIfAbsent(
        leg.round,
        () => '$stage \u00b7 ${friendDuelLegLabel(leg.legNo)}',
      );
      if (tie.stage == ties.stageCount) {
        finalRounds.add(leg.round);
      }
    }
  }
  return (titles: titles, finalRounds: finalRounds);
}

/// How a tie was decided (`FriendDuelTieDto.decidedBy`); empty while it is
/// undecided or unknown.
String friendDuelTieOutcomeLabel(String? decidedBy) => switch (decidedBy) {
  'aggregate' => 'حُسمت بمجموع الذهاب والإياب',
  'extra_time' => 'حُسمت بالوقت الإضافي',
  'tiebreak' => 'حُسمت بالترجيح',
  'bye' => 'تأهّل مباشرة',
  _ => '',
};

// NKtlg11
/// Texts of the ties page (temporary until the owner's attachment).
const String friendDuelTiesTitle = 'جولات الغرفة';
const String friendDuelTiesEmpty = 'لم تُسحب القرعة بعد.';
const String friendDuelLegPending = 'لم تُحسم بعد';
const String friendDuelQualified = 'تأهّل';

/// `الذهاب: الجولة 1، يستضيفه <الفريق>`; the extra time has no host.
String friendDuelLegHead(int legNo, int round, String? host) =>
    '${friendDuelLegLabel(legNo)}: الجولة $round'
    '${host == null ? '' : '، يستضيفه $host'}';

/// A refused read or command in words; a code with no words of its own is
/// left to [ErrorPresenter].
String friendDuelErrorMessage(AppError error) => switch (error.code) {
  'friend_duels.paused' => 'تحدّي الغرف متوقف حاليًا.',
  'group.not_a_member' ||
  'friend_duel.not_group_member' => 'هذه الغرف لأعضاء الشلة فقط.',
  'friend_duel.invalid_size' => 'العدد زوجي من 10 إلى 20.',
  // NKtmd11a errors
  'friend_duel.invalid_team_count' => 'عدد الفرق من 2 إلى 8.',
  'friend_duel.invalid_team_size' => 'حجم الفريق من 6 إلى 30.',
  'friend_duel.team_name_empty' => 'اكتب اسم الفريق.',
  'friend_duel.team_name_too_long' =>
    'اسم الفريق $friendDuelTeamNameMaxLength حرفًا على الأكثر.',
  'friend_duel.team_name_taken' => 'في الغرفة فريق بهذا الاسم.',
  'friend_duel.already_leads_team' => 'أنت مدرب فريق في هذه الغرفة.',
  'friend_duel.teams_full' => 'فُتحت كل فرق الغرفة.',
  'friend_duel.organizer_team_reserved' => 'آخر فريق محجوز لصاحب الغرفة.',
  // NKtmd11c errors
  'friend_duel.team_full' => 'اكتمل عدد الفريق.',
  'friend_duel.team_not_found' => 'الفريق غير موجود.',
  'friend_duel.not_team_leader' => 'هذا للمدرب فقط.',
  'friend_duel.leader_cannot_leave' => 'المدرب لا يغادر فريقه.',
  'friend_duel.organizer_leads_own_team' => 'صاحب الغرفة مدرب فريقه بنفسه.',
  'friend_duel.name_empty' => 'اكتب اسم الغرفة.',
  'friend_duel.name_too_long' =>
    'اسم الغرفة $friendDuelNameMaxLength حرفًا على الأكثر.',
  'friend_duel.creator_has_open_room' => 'لديك غرفة لم تنتهِ بعد.',
  'friend_duel.not_found' || 'friend_duel.deleted' => 'الغرفة غير موجودة.',
  'friend_duel.suspended' => 'الغرفة معلّقة.',
  'friend_duel.not_gathering' => 'أُغلق الانضمام إلى هذه الغرفة.',
  'friend_duel.room_full' => 'اكتمل عدد الغرفة.',
  'friend_duel.already_member' => 'أنت في هذه الغرفة.',
  'friend_duel.not_member' => 'لست في هذه الغرفة.',
  'friend_duel.not_leavable' => 'لا يمكن مغادرة الغرفة بعد الموافقة.',
  'friend_duel.creator_cannot_leave' =>
    'صاحب الغرفة لا يغادرها، بل يلغيها قبل الموافقة.',
  'friend_duel.not_creator' => 'يلغي الغرفة صاحبها فقط.',
  'friend_duel.not_cancellable' => 'لا تُلغى الغرفة بعد الموافقة. راسل الدعم.',
  'friend_duel.not_awaiting_approval' => 'الغرفة ليست بانتظار الموافقة.',
  'friend_duel.not_full' => 'لم يكتمل عدد الغرفة.',
  'friend_duel.players_changed' => 'تغيّر لاعبو الغرفة. أعد الموافقة.',
  'friend_duel.not_open' => 'الغرفة منتهية.',
  'friend_duel.already_suspended' => 'الغرفة معلّقة من قبل.',
  'friend_duel.not_suspended' => 'الغرفة ليست معلّقة.',
  'friend_duel.not_a_player' => 'جولات الغرفة للاعبيها فقط.',
  'friend_duel.not_your_round' => 'النهائي للمتأهلَين إليه فقط.',
  'friend_duel.round_invalid' => 'رقم الجولة غير صحيح.',
  'friend_duel.round_not_found' => 'هذه الجولة لم تأتِ بعد.',
  'friend_duel.not_organizer' => 'هذا لصاحب الغرفة فقط.',
  'friend_duel.teams_locked' => friendDuelTeamsLocked,
  'friend_duel.unbalanced_not_confirmed' =>
    'الفرق غير متوازنة: أكّد البدء من جديد.',
  'friend_duel.month_missing' => 'لا توجد نقاط للشهر الحالي بعد.',
  // NKfrd01
  'friend_duel.invalid_distribution' =>
    'تعذّر التوزيع. افتح فريقين على الأقل، وتأكد أن اللاعبين يتسعون في الفرق.',
  'friend_duel.teams_unavailable' => 'مواجهات الفرق غير متاحة الآن.',
  'friend_duel.not_team_room' => 'هذا الإجراء لغرف فرق النخبة فقط.',
  _ => ErrorPresenter.message(error),
};

/// How a round of a teams room is decided, in the words a player reads.
const String friendDuelTeamsHowTo =
    'كل لاعب يتوقع نتائج مباريات الجولة، ونقاط فريقك هي مجموع نقاط لاعبيه، '
    'ومن لم يتوقع يأخذ صفراً. الفريق الأعلى مجموعاً يفوز بالجولة. '
    'كل فريق يلاقي بقية الفرق مرة، ثم يلعب الأول ضد الثاني النهائي. '
    'الرقم الظاهر في جولتك هو نقاط فريقك مقابل نقاط الخصم حتى هذه اللحظة، '
    'ويتغير مع كل مباراة تنتهي. في قائمة التوقعات: (الخصم) لاعب من الفريق '
    'المنافس، و(دبل) توقع اختاره صاحبه مضاعفاً.';

/// The line under the opponent's name on a team round's page.
const String friendDuelTeamRoundHint =
    'هنا توقعاتك وتوقعات فريقك والفريق الخصم لمباريات هذه الجولة. '
    'نقاط كل لاعب تُجمع لفريقه، والأعلى مجموعاً يفوز بالجولة. '
    'توقعات الخصم تظهر مع بداية أول مباراة.';

/// What the ties page shows, in the words a player reads.
const String friendDuelTiesHowTo =
    'هنا مواجهات الفرق بالذهاب والإياب: كل مواجهة جولتان، ونقاط كل فريق في '
    'الجولتين تُجمع. الرقم بجانب اسم الفريق هو مجموعه، والأعلى مجموعاً '
    'يتأهّل. «لم تُحسم بعد» تعني أن مباريات تلك الجولة لم تنتهِ.';
