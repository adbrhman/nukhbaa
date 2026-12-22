/// The words of the Elite Cup card (NK185, migration 0190).
///
/// The server decides every pair, day and result; these only say, in
/// Arabic, what it decided. A wire value this build does not know is shown
/// as the nearest neutral word, never as an error.
library;

import 'package:contracts/contracts.dart';

import 'h2h_texts.dart';

/// The card's title.
const String h2hCupTitle = 'كأس النخبة';

/// A cup day (1 to 5, the match days of the cup, not the calendar's) by its
/// number.
String h2hCupDayName(int day) => switch (day) {
  1 => 'اليوم الأول',
  2 => 'اليوم الثاني',
  3 => 'اليوم الثالث',
  4 => 'اليوم الرابع',
  5 => 'اليوم الخامس',
  _ => 'اليوم $day',
};

/// A player's name, or a neutral word when the server has none.
String h2hCupNameOf(H2hCupPlayerDto player) =>
    player.displayName.trim().isEmpty ? 'لاعب' : player.displayName.trim();

/// The path of [place] (the place the player finished in his elite group).
String h2hCupPathName(int place) => switch (place) {
  1 => 'مسار أوائل المجموعات',
  2 => 'مسار ثواني المجموعات',
  3 => 'مسار ثوالث المجموعات',
  _ => 'مسار الكأس',
};

/// Whether [rounds] are the rounds of the single bracket cup (December 2026
/// on): only that cup has a round of 16 and a quarter-final. The three-path
/// months have the semi-final and the final alone.
bool h2hCupRoundsAreBracket(Iterable<String> rounds) => rounds.any(
  (String r) => r == 'round32' || r == 'round16' || r == 'quarter',
);

/// Whether [path] is the one path of the bracket cup.
bool h2hCupIsBracket(H2hCupBoardPathDto path) =>
    h2hCupRoundsAreBracket(path.stages.map((H2hCupBoardStageDto s) => s.round));

/// The name of the bracket's only path: the cup itself.
const String h2hCupBracketPathName = h2hCupTitle;

/// The name of [path] in a sentence, for the bracket or for a place's path.
String h2hCupBoardPathName(H2hCupBoardPathDto path) =>
    h2hCupIsBracket(path) ? h2hCupBracketPathName : h2hCupPathName(path.place);

/// A stage by its round wire value.
String h2hCupRoundName(String round) => switch (round) {
  'round32' => 'دور الـ32',
  'round16' => 'دور الـ16',
  'quarter' => 'ربع النهائي',
  'semi' => 'نصف النهائي',
  'final' => 'النهائي',
  _ => 'مرحلة',
};

/// Where a stage stands, in words.
String h2hCupPhaseName(String phase) => switch (phase) {
  'scheduled' => 'مجدولة',
  'live' => 'جارية',
  'decided' => 'انتهت',
  'skipped' => 'لا تُلعب',
  _ => 'بانتظار الجدولة',
};

/// Why a pair went one way.
String h2hCupOutcomeName(String? outcome) => switch (outcome) {
  'points' => 'بفارق النقاط',
  'exact' => 'تعادل نقاط وحُسمت بالنتائج الصحيحة',
  // NK320_01
  'direction' => 'تعادل النقاط والنتائج الدقيقة وحُسمت بالاتجاه الصحيح',
  // NK322_01
  'league' => 'تعادل كامل حتى في الاتجاه الصحيح وحُسمت بنقاط الشهر',
  'walkover' => 'لغياب الخصم',
  'both_absent' => 'غاب الطرفان',
  _ => '',
};

/// The line under a stage that has no day yet.
String h2hCupWaitingLine(H2hCupStageDto stage) =>
    'يُحدَّد اليوم بعد انتهاء المرحلة السابقة · المتوقع الجولة '
    '${stage.expectedDay}';

// NK315_02
/// The board's empty state: no cup stands for the month yet.
const String h2hCupBoardEmpty =
    'لم يقم كأس النخبة بعد. تظهر هنا مبارياته وتوقعات الخصوم حين يبدأ.';

/// The board could not be read.
const String h2hCupBoardLoadFailed = 'تعذّر تحميل لوحة الكأس';

/// The retry button under a failed board.
const String h2hCupBoardRetry = 'إعادة المحاولة';

/// In place of a player's pick of a fixture that has not kicked off.
const String h2hCupPickHidden = 'تظهر بعد انطلاق المباراة';

/// A player other than the caller whose fixture kicked off without his pick.
const String h2hCupNoPickOther = 'لم يتوقع';

/// The caller's own side of a fixture he did not predict.
const String h2hCupNoPickMine = 'لم تتوقع';

/// A fixture that counts for neither player.
const String h2hCupBoardVoidNote =
    'لا تُحتسب: أُجّلت أو خرجت من يوم المرحلة أو تأخّرت نتيجتها.';

/// A fixture with no registered kickoff (it counts as not started).
const String h2hCupNoKickoff = 'بلا موعد';

/// A kickoff as `HH:MM` on the Riyadh clock, or a word when the fixture has
/// none, never a bare dash.
String h2hCupKickoffLabel(String? iso) {
  if (iso == null || DateTime.tryParse(iso) == null) return h2hCupNoKickoff;
  return h2hKickoffTime(iso);
}

// NK362F_texts
/// What a stage without pairs says: skipped; in the bracket cup every round
/// after the first takes its pairs from the winners of the round before it,
/// nothing is drawn for it; else not drawn yet.
String h2hCupBoardStageEmpty(
  String phase, {
  String round = '',
  bool bracket = false,
  String firstRound = 'round16',
}) {
  if (phase == 'skipped') return 'لا تُلعب هذه المرحلة في هذا المسار';
  if (bracket && round != firstRound) {
    return 'تتحدد المواجهات بفائزي المرحلة السابقة';
  }
  return 'تُسحب المواجهات عند جدولة المرحلة';
}

/// How a decided pair ended, or an empty string while it is undecided.
String h2hCupBoardPairResult(H2hCupBoardPairDto pair) {
  if (!pair.decided) return '';
  final String? winner = pair.winnerUserId;
  if (winner == null) return 'انتهت بلا فائز';
  final H2hCupPlayerDto won = pair.home.userId == winner
      ? pair.home
      : pair.away;
  return 'الفائز: ${h2hCupNameOf(won)}';
}

/// A path's title line once decided.
String h2hCupBoardTitleLine(H2hCupTitleDto title, {bool bracket = false}) {
  final H2hCupPlayerDto? champion = title.champion;
  if (bracket) {
    if (champion == null) return 'اللقب شاغر';
    return champion.isMe
        ? 'أنت بطل كأس النخبة'
        : 'بطل كأس النخبة: ${h2hCupNameOf(champion)}';
  }
  if (champion == null) return 'اللقب شاغر في هذا المسار';
  return champion.isMe
      ? 'أنت بطل هذا المسار'
      : 'بطل المسار: ${h2hCupNameOf(champion)}';
}

/// The extras under a revealed pick: the double, the exact hit, the points.
String h2hCupPickExtras(H2hPickDto pick) => <String>[
  if (pick.isDouble) 'مضاعفة',
  if (pick.exact) 'دقيقة',
  if (pick.points != null) '+${pick.points} ن',
].join(' · ');

// NK331_01
/// The section headings of the cup tab (script 331). A player who is in the
/// cup reads "your duel now", the fixtures of that duel, "your path" and the
/// other paths; one who only watches reads the three paths in their place.
const String h2hCupNowHeading = 'مواجهتك الآن';

/// The heading of the fixtures of the caller's duel.
const String h2hCupFixturesHeading = 'مباريات المواجهة';

/// The heading of the caller's own path, for a player who is in the cup.
const String h2hCupMyPathHeading = 'مسارك';

/// The heading of the paths the caller is not in.
const String h2hCupOtherPathsHeading = 'بقية المسارات';

/// The heading of the three paths, for a player who only watches.
const String h2hCupThreePathsHeading = 'المسارات الثلاثة';

/// The heading of the bracket's one path, for a player who only watches.
const String h2hCupBracketPathHeading = 'مسار الكأس';

/// The heading over the paths shown apart from the caller's own: the other
/// paths when he is in one, else the bracket's path or the three paths.
String h2hCupPathsHeading(
  Iterable<H2hCupBoardPathDto> paths, {
  required bool mine,
}) {
  if (mine) return h2hCupOtherPathsHeading;
  return paths.any(h2hCupIsBracket)
      ? h2hCupBracketPathHeading
      : h2hCupThreePathsHeading;
}

/// The heading of the tree of rounds.
const String h2hCupTreeHeading = 'شجرة الأدوار';

/// The badge of a fixture that is being played.
const String h2hCupLiveBadge = 'مباشر الآن';

/// The badge [fixture] wears, or null when it is not being played. Only the
/// server's state decides: nothing here reads the clock.
String? h2hCupBoardLiveBadge(H2hCupBoardFixtureDto fixture) =>
    fixture.state == 'live' ? h2hCupLiveBadge : null;

/// The stage of [path] that stands now: the first one still to play, else the
/// last one, or null for a path without stages. A stage left out of the path
/// (`skipped`) is not still to play.
H2hCupBoardStageDto? h2hCupBoardFocusStage(H2hCupBoardPathDto path) {
  for (final H2hCupBoardStageDto stage in path.stages) {
    if (stage.phase != 'decided' && stage.phase != 'skipped') return stage;
  }
  return path.stages.isEmpty ? null : path.stages.last;
}

/// The path of [board] the caller is in: the one where he has a pair or the
/// bye of a stage. A player who only watches is in none, so this is null.
H2hCupBoardPathDto? h2hCupBoardMyPath(H2hCupBoardDto board) {
  for (final H2hCupBoardPathDto path in board.paths) {
    for (final H2hCupBoardStageDto stage in path.stages) {
      if (stage.bye?.isMe ?? false) return path;
      for (final H2hCupBoardPairDto pair in stage.pairs) {
        if (pair.home.isMe || pair.away.isMe) return path;
      }
    }
  }
  return null;
}

/// The duel "your duel now" shows: the caller's path, its stage and his pair.
typedef H2hCupNow = ({
  H2hCupBoardPathDto path,
  H2hCupBoardStageDto stage,
  H2hCupBoardPairDto pair,
});

/// The caller's pair in the first stage of his path that is not decided, or
/// null when he only watches, or has no pair in that stage (a bye, a stage
/// not drawn yet, or a stage he is out of), or his path is over.
H2hCupNow? h2hCupBoardNow(H2hCupBoardDto board) {
  final H2hCupBoardPathDto? path = h2hCupBoardMyPath(board);
  if (path == null) return null;
  for (final H2hCupBoardStageDto stage in path.stages) {
    if (stage.phase == 'decided' || stage.phase == 'skipped') continue;
    for (final H2hCupBoardPairDto pair in stage.pairs) {
      if (pair.home.isMe || pair.away.isMe) {
        return (path: path, stage: stage, pair: pair);
      }
    }
    return null;
  }
  return null;
}

/// The fixture of [pair] the duel stands at: the one being played, else the
/// first that has not started (the server sends them by kickoff), or null
/// when every fixture is finished or void.
H2hCupBoardFixtureDto? h2hCupBoardCurrentFixture(H2hCupBoardPairDto pair) {
  for (final H2hCupBoardFixtureDto fixture in pair.fixtures) {
    if (fixture.state == 'live') return fixture;
  }
  for (final H2hCupBoardFixtureDto fixture in pair.fixtures) {
    if (fixture.state == 'not_started') return fixture;
  }
  return null;
}

/// A path's status line: its title once decided, else the stage it stands at
/// and where that stage stands.
String h2hCupBoardPathStatus(H2hCupBoardPathDto path) {
  final H2hCupTitleDto? title = path.title;
  if (title != null) {
    return h2hCupBoardTitleLine(title, bracket: h2hCupIsBracket(path));
  }
  final H2hCupBoardStageDto? stage = h2hCupBoardFocusStage(path);
  if (stage == null) return h2hCupPhaseName('waiting');
  return '${h2hCupRoundName(stage.round)} · ${h2hCupPhaseName(stage.phase)}';
}

// NK332_01
/// The words of the duel card (script 332). The server decides every figure;
/// these only say what it sent. The caller's own mark under his name in the
/// card.
const String h2hCupYouLabel = 'أنت';

/// The label under the points of the duel.
const String h2hCupDuelPointsLabel = 'نقاط المواجهة';

/// In place of the duel's points when the server sends none for the pair.
const String h2hCupVersus = 'ضد';

/// The caller's own pick of the fixture the duel stands at.
const String h2hCupMyPickLabel = 'توقعك';

/// The opponent's pick of that fixture.
const String h2hCupTheirPickLabel = 'توقعه';

/// What closes the line under two picks of a fixture that has not finished.
const String h2hCupSettlesAtFullTime = 'تُحسم بعد صافرة النهاية';

/// The distance between two picks, in goals: the gap of the home goals plus
/// the gap of the away goals. A figure of the display only, never points.
int h2hCupPickGap(H2hPickDto a, H2hPickDto b) =>
    (a.homeGoals - b.homeGoals).abs() + (a.awayGoals - b.awayGoals).abs();

/// The distance between two picks, in words.
String h2hCupPickGapLine(int goals) => switch (goals) {
  0 => 'التوقعان متطابقان',
  1 => 'المسافة بين التوقعين هدف واحد',
  2 => 'المسافة بين التوقعين هدفان',
  <= 10 => 'المسافة بين التوقعين $goals أهداف',
  _ => 'المسافة بين التوقعين $goals هدفاً',
};

// NK333_01
/// The words of the path sections (script 333). The server decides every
/// stage, day and champion; these only say what it sent.
const String h2hCupChampionBadge = 'بطل';

/// Said of the caller on the bye of a stage: he is through without a pair.
const String h2hCupMyByeLine = 'تأهلت مباشرة';

/// A path by its short name, as a row of the paths names it.
String h2hCupPathShortName(int place) => switch (place) {
  1 => 'أوائل المجموعات',
  2 => 'ثواني المجموعات',
  3 => 'ثوالث المجموعات',
  _ => 'الكأس',
};

/// [path] by its short name: the cup itself for the bracket.
String h2hCupBoardPathShortName(H2hCupBoardPathDto path) =>
    h2hCupIsBracket(path)
    ? h2hCupBracketPathName
    : h2hCupPathShortName(path.place);

/// A stage of a path as a title: the round, then its Riyadh day when it has
/// one (`نصف النهائي · 25 نوفمبر`).
String h2hCupBoardStageTitle(H2hCupBoardStageDto stage) {
  final String? day = stage.day;
  final String round = h2hCupRoundName(stage.round);
  return day == null ? round : '$round · ${h2hDayLabel(day)}';
}

/// The line under a stage of the caller's own path: where the stage stands,
/// then his opponent and how the duel ended, or that he is through on the
/// bye.
String h2hCupMyStageLine(H2hCupBoardStageDto stage) {
  H2hCupBoardPairDto? mine;
  for (final H2hCupBoardPairDto pair in stage.pairs) {
    if (pair.home.isMe || pair.away.isMe) mine = pair;
  }
  final List<String> parts = <String>[h2hCupPhaseName(stage.phase)];
  if (mine != null) {
    final H2hCupPlayerDto opponent = mine.home.isMe ? mine.away : mine.home;
    parts.add('$h2hCupVersus ${h2hCupNameOf(opponent)}');
    final String result = h2hCupBoardPairResult(mine);
    if (result.isNotEmpty) parts.add(result);
  } else if (stage.bye?.isMe ?? false) {
    parts.add(h2hCupMyByeLine);
  }
  return parts.join(' · ');
}

/// The last step of a path: its champion once decided, else who it waits for.
String h2hCupBoardChampionLine(H2hCupBoardPathDto path) {
  final H2hCupTitleDto? title = path.title;
  final bool bracket = h2hCupIsBracket(path);
  return title == null
      ? 'بطل ${bracket ? h2hCupTitle : h2hCupPathName(path.place)}'
      : h2hCupBoardTitleLine(title, bracket: bracket);
}

/// The step of [path] that stands now, counted from 1 (the stage that
/// [h2hCupBoardFocusStage] picks), or 0 for a path without stages.
int h2hCupBoardPathStep(H2hCupBoardPathDto path) {
  final H2hCupBoardStageDto? stage = h2hCupBoardFocusStage(path);
  return stage == null ? 0 : path.stages.indexOf(stage) + 1;
}

/// The step of a path in words, for the dots that show it.
String h2hCupPathStepLabel(int step, int total) {
  final String ordinal = switch (step) {
    1 => 'الأولى',
    2 => 'الثانية',
    3 => 'الثالثة',
    _ => '$step',
  };
  final String count = total == 3 ? 'ثلاث' : '$total';
  return 'المرحلة $ordinal من $count';
}

// NK334_01
/// The words of the tree of rounds (script 334). The server decides every
/// pair, winner and champion; these only say what it sent.
const String h2hCupTreeByeNote = 'تأهل مباشرة';

/// In the final's box while its pair is not drawn: the two finalists are the
/// winners of the stage before.
const String h2hCupTreeWaitingWinner = 'بانتظار الفائز';

/// In the box of a stage that has no pairs yet and is not the final.
const String h2hCupTreeWaitingDraw = 'بانتظار السحب';

/// In the box of a stage left out of the path.
const String h2hCupTreeNotPlayed = 'لا تُلعب';

/// The label above the champion.
const String h2hCupTreeChampionLabel = 'البطل';

/// In the champion's ring while the path has no champion yet.
const String h2hCupTreeUnknown = '؟';

/// In the champion's ring when the path ended with the title vacant.
const String h2hCupTreeVacant = 'شاغر';

/// Said to a screen reader of a champion that is not decided.
const String h2hCupTreeUndecided = 'لم يُحسم بعد';

/// Under the tree: a box opens the fixtures of its pair.
const String h2hCupTreeTapHint = 'اضغط أي مربع لترى مبارياته';

// NK370_02
/// Under the day's name: each pair of the day opens its details.
const String h2hCupDaysTapHint = 'اضغط أي مواجهة لترى تفاصيلها ومبارياتها';

/// An opened pair that has no fixture registered.
const String h2hCupTreeNoFixtures = 'لا مباريات مسجّلة لهذه المواجهة بعد';

// NK362B_02
/// What a stage's box says in place of players it does not have yet: a
/// skipped stage, else the winner of the stage before (the final of the three
/// paths; every round after the first of the [bracket] cup), else the draw.
String h2hCupTreeSlotText(
  H2hCupBoardStageDto stage, {
  bool bracket = false,
  String firstRound = 'round16',
}) {
  if (stage.phase == 'skipped') return h2hCupTreeNotPlayed;
  final bool waitsWinner = bracket
      ? stage.round != firstRound
      : stage.round == 'final';
  return waitsWinner ? h2hCupTreeWaitingWinner : h2hCupTreeWaitingDraw;
}

/// Whether [player] is the winner of a decided [pair].
bool h2hCupPairWon(H2hCupBoardPairDto pair, H2hCupPlayerDto player) {
  final String? winner = pair.winnerUserId;
  return pair.decided &&
      winner != null &&
      winner.isNotEmpty &&
      winner == player.userId;
}

/// A pair's box in one sentence for a screen reader: the two players, then how
/// it ended once it has.
String h2hCupTreeBoxLabel(H2hCupBoardPairDto pair) {
  final String duel =
      '${h2hCupNameOf(pair.home)} $h2hCupVersus ${h2hCupNameOf(pair.away)}';
  final String result = h2hCupBoardPairResult(pair);
  return result.isEmpty ? duel : '$duel · $result';
}

/// The champion step of [path]: the champion's name once crowned, "vacant"
/// when the path ended without one, else a question mark.
String h2hCupTreeChampionText(H2hCupBoardPathDto path) {
  final H2hCupTitleDto? title = path.title;
  if (title == null) return h2hCupTreeUnknown;
  final H2hCupPlayerDto? champion = title.champion;
  return champion == null ? h2hCupTreeVacant : h2hCupNameOf(champion);
}

/// The champion step of [path] in one sentence for a screen reader.
String h2hCupTreeChampionSemantics(H2hCupBoardPathDto path) {
  final String said = path.title == null
      ? h2hCupTreeUndecided
      : h2hCupTreeChampionText(path);
  return '$h2hCupTreeChampionLabel: $said';
}

// NK335_01
/// The words and pure helpers of the days table (script 335). The server
/// decides every stage, day and pair; these only lay out what it sent.
const String h2hCupDaysTableHeading = 'جدول الأيام';

/// One stage of one path, kept with its path for the cup day it is played.
typedef H2hCupDaySlot = ({H2hCupBoardPathDto path, H2hCupBoardStageDto stage});

/// One cup day: its number, its Riyadh date when a stage of it has one, and
/// the stages played on it (the first places' path first).
typedef H2hCupDayEntry = ({
  int cupDay,
  String? date,
  List<H2hCupDaySlot> slots,
});

/// The cup of [board] by day, in cup-day order. A day with no stage is not
/// listed.
List<H2hCupDayEntry> h2hCupBoardDays(H2hCupBoardDto board) {
  final Map<int, List<H2hCupDaySlot>> byDay = <int, List<H2hCupDaySlot>>{};
  for (final H2hCupBoardPathDto path in board.paths) {
    for (final H2hCupBoardStageDto stage in path.stages) {
      byDay.putIfAbsent(stage.cupDay, () => <H2hCupDaySlot>[]).add((
        path: path,
        stage: stage,
      ));
    }
  }
  final List<int> order = byDay.keys.toList()..sort();
  return <H2hCupDayEntry>[
    for (final int cupDay in order) _h2hCupDayEntry(cupDay, byDay[cupDay]!),
  ];
}

H2hCupDayEntry _h2hCupDayEntry(int cupDay, List<H2hCupDaySlot> slots) {
  final List<H2hCupDaySlot> sorted = <H2hCupDaySlot>[...slots]
    ..sort(
      (H2hCupDaySlot a, H2hCupDaySlot b) =>
          a.path.place.compareTo(b.path.place),
    );
  String? date;
  for (final H2hCupDaySlot slot in sorted) {
    final String? day = slot.stage.day;
    if (day != null && day.isNotEmpty) {
      date = day;
      break;
    }
  }
  return (cupDay: cupDay, date: date, slots: sorted);
}

/// The day the table opens on: the first with a stage being played, else the
/// first with a stage still to play, else the last; null when there is no day.
/// Only the server's phases decide: nothing here reads the clock.
int? h2hCupBoardDefaultDay(List<H2hCupDayEntry> days) {
  if (days.isEmpty) return null;
  for (final H2hCupDayEntry day in days) {
    if (day.slots.any((H2hCupDaySlot s) => s.stage.phase == 'live')) {
      return day.cupDay;
    }
  }
  for (final H2hCupDayEntry day in days) {
    if (day.slots.any(
      (H2hCupDaySlot s) =>
          s.stage.phase != 'decided' && s.stage.phase != 'skipped',
    )) {
      return day.cupDay;
    }
  }
  return days.last.cupDay;
}

/// A day's tab in one sentence for a screen reader: its name, then its date
/// when it has one.
String h2hCupDayTabLabel(H2hCupDayEntry day) {
  final String? date = day.date;
  final String name = h2hCupDayName(day.cupDay);
  return date == null ? name : '$name · ${h2hDayLabel(date)}';
}

/// A stage on its day as a title: the path, then the round.
String h2hCupDaySlotTitle(H2hCupDaySlot slot) =>
    '${h2hCupBoardPathShortName(slot.path)} · '
    '${h2hCupRoundName(slot.stage.round)}';

/// Where a pair stands in words: ended once decided, else its stage's phase.
String h2hCupPairStatus(H2hCupBoardStageDto stage, H2hCupBoardPairDto pair) =>
    h2hCupPhaseName(pair.decided ? 'decided' : stage.phase);

/// A pair's row in one sentence for a screen reader: the two players, the
/// points when the server sent them, then where the pair stands.
String h2hCupDayPairLabel(H2hCupBoardStageDto stage, H2hCupBoardPairDto pair) {
  final int? home = pair.homePoints;
  final int? away = pair.awayPoints;
  final String duel =
      '${h2hCupNameOf(pair.home)} $h2hCupVersus ${h2hCupNameOf(pair.away)}';
  final String score = home == null || away == null ? '' : ' · $home : $away';
  return '$duel$score · ${h2hCupPairStatus(stage, pair)}';
}

// NK444_01
/// «بماذا فاز» (script 444): the words and pure helpers that explain a
/// decided pair, in the order the server applies the tie-breaks
/// (`H2hCupPolicy.decide`). Nothing here decides anything: the outcome, the
/// winner and every figure are the server's.
const String h2hCupWhyHeading = 'بماذا فاز';

/// The heading when neither player predicted and both went out.
const String h2hCupWhyNobodyHeading = 'لماذا خرج الطرفان';

/// Said to a screen reader of a step the decision never reached.
const String h2hCupWhyNotNeeded = 'لم يُحتج إليها';

/// Under the league step: its figures count the league's rounds alone.
const String h2hCupWhyLeagueNote =
    'أرقام جولات دوري المواجهات وحدها، وقد تختلف عن «المتصدرون».';

/// Under the league step when even the group number is level.
const String h2hCupWhyTieNote = 'تساويا في كل المعايير، فتقدم المذكور أولاً.';

/// A step of the decision, first to last.
enum H2hCupWhyStep { predicted, points, exact, direction, league }

/// The step that decided [pair], or null while it is undecided, or from a
/// server that does not say, or for a value this build does not know.
H2hCupWhyStep? h2hCupDecidingStep(H2hCupBoardPairDto pair) {
  if (!pair.decided) return null;
  return switch (pair.outcome) {
    'walkover' || 'both_absent' => H2hCupWhyStep.predicted,
    'points' => H2hCupWhyStep.points,
    'exact' => H2hCupWhyStep.exact,
    'direction' => H2hCupWhyStep.direction,
    'league' => H2hCupWhyStep.league,
    _ => null,
  };
}

/// A step by its name.
String h2hCupWhyStepName(H2hCupWhyStep step) => switch (step) {
  H2hCupWhyStep.predicted => 'من توقّع',
  H2hCupWhyStep.points => 'نقاط يوم الكأس',
  H2hCupWhyStep.exact => 'النتائج الدقيقة',
  H2hCupWhyStep.direction => 'الاتجاهات الصحيحة',
  H2hCupWhyStep.league => 'دوري المواجهات',
};

/// The card's heading for [pair].
String h2hCupWhyTitle(H2hCupBoardPairDto pair) =>
    pair.outcome == 'both_absent' ? h2hCupWhyNobodyHeading : h2hCupWhyHeading;

/// The winner of [pair], or null when it has none.
H2hCupPlayerDto? h2hCupWinnerOf(H2hCupBoardPairDto pair) {
  if (h2hCupPairWon(pair, pair.home)) return pair.home;
  if (h2hCupPairWon(pair, pair.away)) return pair.away;
  return null;
}

/// What the deciding step concludes.
String h2hCupWhyVerdict(H2hCupBoardPairDto pair) {
  final H2hCupPlayerDto? winner = h2hCupWinnerOf(pair);
  return winner == null ? 'هنا خرج الطرفان' : 'هنا فاز ${h2hCupNameOf(winner)}';
}

/// The two figures of [step] as the server sent them, or null for a step
/// that has none. The count of right directions is not stored, so that step
/// never carries a figure.
({int home, int away})? h2hCupWhyFigures(
  H2hCupBoardPairDto pair,
  H2hCupWhyStep step,
) {
  final (int?, int?) sent = switch (step) {
    H2hCupWhyStep.points => (pair.homePoints, pair.awayPoints),
    H2hCupWhyStep.exact => (pair.homeExact, pair.awayExact),
    _ => (null, null),
  };
  final int? home = sent.$1;
  final int? away = sent.$2;
  return home == null || away == null ? null : (home: home, away: away);
}

/// The words under [step] when [deciding] decided the pair: a step before it
/// was level, and a step after it says nothing.
String? h2hCupWhyStepNote(
  H2hCupBoardPairDto pair,
  H2hCupWhyStep step, {
  required H2hCupWhyStep deciding,
}) {
  if (step.index > deciding.index) return null;
  final bool decisive = step == deciding;
  final H2hCupPlayerDto? winner = h2hCupWinnerOf(pair);
  switch (step) {
    case H2hCupWhyStep.predicted:
      if (!decisive) return 'توقّع الطرفان';
      if (winner == null) return 'لم يتوقع أحد منهما';
      final H2hCupPlayerDto other = winner.userId == pair.home.userId
          ? pair.away
          : pair.home;
      return 'لم يتوقع ${h2hCupNameOf(other)}';
    case H2hCupWhyStep.points:
    case H2hCupWhyStep.exact:
      return decisive ? null : 'متساويان';
    case H2hCupWhyStep.direction:
      if (!decisive) return 'متساويان';
      return winner == null ? null : 'أكثر عند ${h2hCupNameOf(winner)}';
    case H2hCupWhyStep.league:
      return null;
  }
}

/// One criterion of the league tie-break.
typedef H2hCupLeagueRow = ({String id, String label, int home, int away});

/// The league criteria of [pair] in the order the server compares them, or
/// none when a month was not sent. The group number is listed only when the
/// three figures before it are level; the lower one goes through.
List<H2hCupLeagueRow> h2hCupLeagueRows(H2hCupBoardPairDto pair) {
  final H2hCupMonthDto? home = pair.homeMonth;
  final H2hCupMonthDto? away = pair.awayMonth;
  if (home == null || away == null) return const <H2hCupLeagueRow>[];
  final List<H2hCupLeagueRow> rows = <H2hCupLeagueRow>[
    (id: 'points', label: 'نقاط التوقّع', home: home.points, away: away.points),
    (id: 'exact', label: 'النتائج الدقيقة', home: home.exact, away: away.exact),
    (
      id: 'leaguePoints',
      label: 'نقاط الدوري',
      home: home.leaguePoints,
      away: away.leaguePoints,
    ),
  ];
  if (rows.every((H2hCupLeagueRow r) => r.home == r.away)) {
    rows.add((
      id: 'group',
      label: 'رقم المجموعة (الأصغر يتقدم)',
      home: pair.home.groupNumber,
      away: pair.away.groupNumber,
    ));
  }
  return rows;
}

/// The row that decided, or -1 when every row is level.
int h2hCupLeagueDecidingRow(List<H2hCupLeagueRow> rows) =>
    rows.indexWhere((H2hCupLeagueRow r) => r.home != r.away);

/// A step in one sentence for a screen reader.
String h2hCupWhyStepLabel(
  H2hCupBoardPairDto pair,
  H2hCupWhyStep step, {
  required H2hCupWhyStep deciding,
}) {
  final String home = h2hCupNameOf(pair.home);
  final String away = h2hCupNameOf(pair.away);
  final ({int home, int away})? figures = h2hCupWhyFigures(pair, step);
  final String? note = h2hCupWhyStepNote(pair, step, deciding: deciding);
  final bool decisive = step == deciding;
  return <String>[
    '${step.index + 1}. ${h2hCupWhyStepName(step)}',
    if (figures != null) '$home ${figures.home}، $away ${figures.away}',
    ?note,
    if (decisive && step == H2hCupWhyStep.league)
      for (final H2hCupLeagueRow row in h2hCupLeagueRows(pair))
        '${row.label}: $home ${row.home}، $away ${row.away}',
    if (decisive) h2hCupWhyVerdict(pair),
    if (step.index > deciding.index) h2hCupWhyNotNeeded,
  ].join(' · ');
}
