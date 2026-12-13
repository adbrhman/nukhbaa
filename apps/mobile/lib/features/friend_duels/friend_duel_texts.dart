/// The Arabic words of the friend duel rooms (غرف التحدّي, migration 0235).
///
/// The server decides every rule and result; these only say what it decided.
/// A wire value this build does not know is shown as a neutral dash, never
/// as an error.
library;

import 'package:shared/shared.dart';

import '../../core/error/error_presenter.dart';

// NKfdl24
/// The section's name.
const String friendDuelsTitle = 'غرف التحدّي';

/// In place of the list of a league with no room.
const String friendDuelsEmpty = 'لا توجد غرف تحدّي بعد.';

/// The seats a room may have, as `FriendDuelPolicy` allows them. The server
/// checks the choice again.
const List<int> friendDuelSizes = <int>[10, 12, 14, 16, 18, 20];

/// The longest room name the server accepts.
const int friendDuelNameMaxLength = 80;

// NKtmd11b texts
/// The longest team name the server accepts.
const int friendDuelTeamNameMaxLength = 40;

// NKtmd11a texts
/// The kinds of room, as the wire names them: the single players' room
/// first, then the room of teams (`FriendDuelDto.mode`).
const List<String> friendDuelModes = <String>['individual', 'teams'];

/// The numbers of teams a team room may have, as `FriendDuelTeamPolicy`
/// allows them: even, 2 to 8. The server checks the choice again.
const List<int> friendDuelTeamCounts = <int>[2, 4, 6, 8];

/// The players a team may hold, its leader included, as
/// `FriendDuelTeamPolicy` allows them: even, 6 to 30. Every team of a room
/// has the same size. The server checks the choice again.
const List<int> friendDuelTeamSizes = <int>[
  6,
  8,
  10,
  12,
  14,
  16,
  18,
  20,
  22,
  24,
  26,
  28,
  30,
];

/// A kind of room in words; a wire value this build does not know is a
/// dash.
String friendDuelModeLabel(String mode) => switch (mode) {
  'individual' => 'فردي',
  'teams' => 'فرق',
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

/// A refused read or command in words; a code with no words of its own is
/// left to [ErrorPresenter].
String friendDuelErrorMessage(AppError error) => switch (error.code) {
  'friend_duels.paused' => 'غرف التحدّي متوقفة حاليًا.',
  'group.not_a_member' ||
  'friend_duel.not_group_member' => 'هذه الغرف لأعضاء الدوري فقط.',
  'friend_duel.invalid_size' => 'العدد زوجي من 10 إلى 20.',
  // NKtmd11a errors
  'friend_duel.invalid_team_count' => 'عدد الفرق زوجي من 2 إلى 8.',
  'friend_duel.invalid_team_size' => 'حجم الفريق زوجي من 6 إلى 30.',
  'friend_duel.team_name_empty' => 'اكتب اسم الفريق.',
  'friend_duel.team_name_too_long' =>
    'اسم الفريق $friendDuelTeamNameMaxLength حرفًا على الأكثر.',
  'friend_duel.team_name_taken' => 'في الغرفة فريق بهذا الاسم.',
  'friend_duel.already_leads_team' => 'أنت قائد فريق في هذه الغرفة.',
  'friend_duel.teams_full' => 'فُتحت كل فرق الغرفة.',
  'friend_duel.organizer_team_reserved' => 'آخر فريق محجوز لصاحب الغرفة.',
  // NKtmd11c errors
  'friend_duel.team_full' => 'اكتمل عدد الفريق.',
  'friend_duel.team_not_found' => 'الفريق غير موجود.',
  'friend_duel.not_team_leader' => 'هذا لقائد الفريق فقط.',
  'friend_duel.leader_cannot_leave' => 'القائد لا يغادر فريقه.',
  'friend_duel.organizer_leads_own_team' => 'صاحب الغرفة يقود فريقه بنفسه.',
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
  _ => ErrorPresenter.message(error),
};
