/// The words of the head-to-head league (دوري المواجهات, migration 0100).
///
/// The server decides every rule, rank and result; these only say, in
/// Arabic, what it decided. A wire value this build does not know is shown
/// as the nearest neutral word, never as an error.
library;

/// The tab's name. Only this league is called المواجهات: the fourth
/// section is المجموعة (audit M-10).
const String h2hTitle = 'المواجهات';

/// The league's name.
const String h2hLeagueName = 'دوري المواجهات';

/// The division [level] 1..4 in words.
String h2hDivisionName(int level) => switch (level) {
  1 => 'الدرجة الأولى',
  2 => 'الدرجة الثانية',
  3 => 'الدرجة الثالثة',
  _ => 'الدرجة الرابعة',
};

/// The 0-based group [index] of the open division, in words.
String h2hGroupName(int index) => 'المجموعة ${index + 1}';

/// Whether [monthStart] is a month of the elite draw (NK182): November 2026
/// on. Mirrors `H2hLeaguePolicy.usesEliteDraw`; the month is the server's,
/// never the device's clock.
bool h2hUsesEliteDraw(String monthStart) {
  final DateTime? date = DateTime.tryParse(monthStart);
  return date != null &&
      (date.year > 2026 || (date.year == 2026 && date.month >= 11));
}

// NK362C_group
/// How many elite groups the draw of [monthStart] opens: four before
/// December 2026, eight from it (`H2hLeaguePolicy.eliteGroupsOf`).
int h2hEliteGroupCount(String monthStart) {
  // NK440_04: nine from January 2027.
  if (h2hUsesJanuaryRules(monthStart)) return 9;
  return h2hUsesDecemberRules(monthStart) ? 8 : 4;
}

/// The group's number in a month of the elite draw: the elite groups
/// (division 1) are groups 1 to [eliteGroups], and the extra groups
/// (division 2) go on after them: from 5 after the four elite groups of
/// November, from 9 after the eight of December 2026 on.
int h2hGroupNumber(int division, int groupIndex, {int eliteGroups = 4}) =>
    division <= 1 ? groupIndex + 1 : groupIndex + eliteGroups + 1;

// NK362C_title
/// A group in words for [monthStart]: `المجموعة 6` from November 2026 (the
/// extra groups counted after the month's elite groups, [h2hEliteGroupCount]),
/// the division and the group (`الدرجة الثانية · المجموعة 1`) before it.
String h2hGroupTitle(String monthStart, int division, int groupIndex) {
  if (!h2hUsesEliteDraw(monthStart)) {
    return '${h2hDivisionName(division)} · ${h2hGroupName(groupIndex)}';
  }
  final int number = h2hGroupNumber(
    division,
    groupIndex,
    eliteGroups: h2hEliteGroupCount(monthStart),
  );
  return 'المجموعة $number';
}

// NK362E_texts
/// The groups that play for the elite cup: 16 from January 2027
/// (NKtg09c), the elite groups of the draw before it.
int h2hCupGroupCount(String monthStart) =>
    h2hUsesJanuaryRules(monthStart) ? 16 : h2hEliteGroupCount(monthStart);

/// Whether the group at ([division], [groupIndex]) is one of them. Groups
/// 10 to 16 of a January 2027+ month are stored in division 2.
bool h2hIsEliteGroup(String monthStart, int division, int groupIndex) =>
    division <= 1 ||
    (h2hUsesJanuaryRules(monthStart) &&
        h2hGroupNumber(
              division,
              groupIndex,
              eliteGroups: h2hEliteGroupCount(monthStart),
            ) <=
            h2hCupGroupCount(monthStart));

/// The elite groups' numbers for [monthStart]: `مجموعات النخبة 1 إلى 4`
/// before December 2026, `مجموعات النخبة 1 إلى 8` from it.
String h2hEliteRangeLabel(String monthStart) =>
    'مجموعات النخبة 1 إلى ${h2hCupGroupCount(monthStart)}';

/// The same groups counted in words: `الأربع` or `الثماني`.
String h2hEliteCountWords(String monthStart) =>
    switch (h2hCupGroupCount(monthStart)) {
      16 => 'الست عشرة',
      // NK440_05
      9 => 'التسع',
      8 => 'الثماني',
      _ => 'الأربع',
    };

/// The admin's absence tab, its status line: where the absence rules run.
// NK452a_active
String h2hAbsenceActiveNote(String monthStart) =>
    h2hUsesJanuaryRules(monthStart)
    ? 'الهبوط بالغياب يعمل في المجموعات 1 إلى 16.'
    : 'الهبوط بالغياب يعمل في ${h2hEliteRangeLabel(monthStart)}.';

/// The admin's absence tab, its rule line: from December 2026 the absent
/// player falls to the group below and the top of its table takes the
/// seat (NK388, owner 2026-11-30); before it a substitute comes from the
/// extra groups, which begin after the elite ones.
// NK452a_note
String h2hAbsenceRuleNote(String monthStart) => h2hUsesJanuaryRules(monthStart)
    ? 'من لم يتوقّع الجولة 1 يهبط منها. ومن الجولة 2 غياب جولة '
          'تنبيه، وغياب التالية هبوط إلى المجموعة 17 فما بعدها. البديل '
          'من 17 فما بعدها، وفي الجولة 1 من الاحتياط أولًا. لا هبوط '
          'بعد الجولة 19.'
    : h2hUsesDecemberRules(monthStart)
    ? 'تنبيه بعد غيابين متتاليين، وهبوط بعد الثالث إلى المجموعة التي '
          'تلي مجموعته، ويأخذ مقعده أعلى لاعب في جدولها لعب آخر 3 جولات. '
          'لا هبوط بعد الجولة 19.'
    : 'تنبيه بعد غيابين متتاليين، وهبوط بعد الثالث، بديله أفضل '
          'الأنشط من المجموعة ${h2hEliteGroupCount(monthStart) + 1} فما '
          'فوق. لا هبوط بعد الجولة 19.';

/// What the report counts under a division key: the four elite groups and
/// the extra ones from November 2026, the division before it.
String h2hDivisionTally(String monthStart, int division, int groups) {
  if (!h2hUsesEliteDraw(monthStart)) {
    return '${h2hDivisionName(division)}: $groups';
  }
  // NKtg09c: the server counts key 1 as the cup groups, key 2 the rest.
  if (h2hUsesJanuaryRules(monthStart)) {
    return division <= 1
        ? 'المجموعات 1 إلى 16: $groups'
        : 'المجموعات 17 فما بعدها: $groups';
  }
  return division <= 1
      ? 'مجموعات النخبة: $groups'
      : 'المجموعات الإضافية: $groups';
}

/// A round's result for the caller: `win`, `draw` or `loss`.
String h2hResultLabel(String result) => switch (result) {
  'win' => 'فوز',
  'draw' => 'تعادل',
  'loss' => 'خسارة',
  _ => '-',
};

/// One letter of the form strip: `win`, `draw` or `loss`.
String h2hFormLetter(String result) => switch (result) {
  'win' => 'ف',
  'draw' => 'ت',
  'loss' => 'خ',
  _ => '-',
};

/// A round's phase as the server sent it: `open` (the next round, taking
/// predictions now), `upcoming` (a later one), `live`, `settled` or
/// `voided`. Version 1 servers sent `upcoming` for every round not started.
String h2hRoundStatusLabel(String status) => switch (status) {
  'open' => 'مفتوحة',
  'live' => 'جارية',
  'settled' => 'مكتملة',
  'voided' => 'ملغاة',
  _ => 'قادمة',
};

// NK316_01
/// The five sections of a seated month, in order: the match, the table, the
/// rounds, every match of a round in the caller's group, and the Elite Cup
/// board. Each is one short word, so that five share a phone's width.
const List<String> h2hSectionLabels = <String>[
  'مواجهتي',
  'الترتيب',
  'الجولات',
  'المجموعة',
  'الكأس',
];

/// The Arabic month names, January first.
const List<String> _months = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// A `YYYY-MM-DD` Riyadh day as `7 نوفمبر`. The day is the server's and is
/// never shifted into the device's zone; a value that is not such a day is
/// shown as it arrived.
String h2hDayLabel(String isoDay) {
  final RegExpMatch? m = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})$',
  ).firstMatch(isoDay);
  if (m == null) return isoDay;
  final int month = int.parse(m.group(2)!);
  final int day = int.parse(m.group(3)!);
  if (month < 1 || month > 12) return isoDay;
  return '$day ${_months[month - 1]}';
}

/// The month of a `YYYY-MM-DD` day as `نوفمبر 2026`.
String h2hMonthLabel(String isoDay) {
  final RegExpMatch? m = RegExp(r'^(\d{4})-(\d{2})-\d{2}$').firstMatch(isoDay);
  if (m == null) return isoDay;
  final int month = int.parse(m.group(2)!);
  if (month < 1 || month > 12) return isoDay;
  return '${_months[month - 1]} ${m.group(1)}';
}

/// A round's points, as the server sent them: an integer for a player, and
/// for the group average one decimal unless it is whole.
String h2hPointsLabel(num points) {
  if (points == points.roundToDouble()) return points.round().toString();
  return points.toStringAsFixed(1);
}

/// The caller's place in the group: `3 من 20`.
String h2hRankLabel(int rank, int of) => '$rank من $of';

/// Where the month stands: the round that matters now. The most a month
/// may hold is a rule, said beside it in a smaller line
/// ([h2hRoundCapLabel]).
String h2hRoundProgressLabel(int round) => 'الجولة $round';

/// The most rounds a month may hold, under the round that matters now.
const String h2hRoundCapLabel = 'من 19 كحد أقصى';

// NK279 overrun labels
/// NK279: the time left once a league of the December rules runs past its
/// month's end (or on its last day) with rounds still to play.
const String h2hRoundsGoOnLabel = 'الجولات مستمرة';

/// NK279: under [h2hRoundsGoOnLabel].
const String h2hRoundsGoOnNote = 'حتى الجولة 19';

/// League points in words: `نقطة واحدة`, `نقطتان`, `3 نقاط`, `11 نقطة`.
String h2hLeaguePointsWords(int points) {
  if (points == 1) return 'نقطة واحدة';
  if (points == 2) return 'نقطتان';
  if (points >= 3 && points <= 10) return '$points نقاط';
  return '$points نقطة';
}

/// How far the caller is from the place above, in league points, as the
/// table the server sent reads: the leader is told so, a caller level on
/// points with the place above is told that, else the gap and the place.
String h2hGapLabel({required int myRank, int? aboveRank, int gap = 0}) {
  if (myRank == 1 || aboveRank == null) return 'أنت في الصدارة';
  if (gap <= 0) return 'متعادل بالنقاط مع المركز $aboveRank';
  return '${h2hLeaguePointsWords(gap)} عن المركز $aboveRank';
}

/// The zone the caller stands in if the month ended now.
const String h2hInPromotionZone = 'في منطقة الصعود';

/// The zone the caller stands in if the month ended now.
const String h2hInRelegationZone = 'في منطقة الهبوط';

/// The zone the caller stands in if the month ended now, in a month of the
/// elite draw: the first three places of an elite group play the Elite Cup.
const String h2hInCupZone = 'يتأهل للكأس';

/// The table's legend for the cup places: `يتأهل للكأس أول 3`.
String h2hCupLegend(int places) => 'يتأهل للكأس أول $places';

/// The whole days left in the month after today, as the server counted
/// them (Riyadh days).
String h2hDaysLeftLabel(int days) {
  if (days <= 0) return 'آخر يوم في الشهر';
  if (days == 1) return 'باقي يوم واحد';
  if (days == 2) return 'باقي يومان';
  if (days <= 10) return 'باقي $days أيام';
  return 'باقي $days يومًا';
}

/// The time left until a kickoff, in hours and minutes: `3 س 20 د`. Under
/// a minute it says so; once the kickoff has passed, the round has started.
String h2hCountdownLabel(Duration left) {
  if (left <= Duration.zero) return 'بدأت';
  if (left < const Duration(minutes: 1)) return 'أقل من دقيقة';
  final int hours = left.inHours;
  final int minutes = left.inMinutes % 60;
  if (hours == 0) return '$minutes د';
  return '$hours س $minutes د';
}

/// The opponent's name when the caller plays the group average.
const String h2hAverageOpponent = 'متوسط المجموعة';

/// NK278: from December 2026 a seat left for absence and not filled yet:
/// its opponent plays an absent opponent, never the group average.
const String h2hVacantSeat = 'مقعد شاغر';

// NK283 vacant seat wording
/// The name of an empty seat's side in a round of [day]: from December 2026
/// a vacant seat, whose opponent plays an absent opponent (NK278); before
/// it the group average. A December cycle's rounds played in January are
/// vacant seats too.
String h2hEmptySeatName(String day) =>
    h2hUsesDecemberRules(day) ? h2hVacantSeat : h2hAverageOpponent;

/// The admin's note when seating a late player in [monthStart]'s group:
/// what his seat plays before he joins.
String h2hLateSeatNote(String monthStart) => h2hUsesDecemberRules(monthStart)
    ? 'يلعب من الجولة التالية لانضمامه، ومقعده قبل ذلك شاغر: من يواجهه '
          'يعامل معاملة خصم غائب.'
    : 'يلعب من الجولة التالية لانضمامه، ومقعده يلعب متوسط المجموعة '
          'قبل ذلك.';

// NK277 waiting group (owner, 2026-11-14)
/// The last round a group may start from and still take part in the
/// month's promotion and relegation: seven rounds or more left.
const int h2hLastCountedStart = 13;

/// Players in words, for the waiting group: `لاعب واحد`, `لاعبان`,
/// `3 لاعبين`, `11 لاعبًا`.
String h2hPlayersWords(int players) {
  if (players == 1) return 'لاعب واحد';
  if (players == 2) return 'لاعبان';
  if (players >= 3 && players <= 10) return '$players لاعبين';
  return '$players لاعبًا';
}

/// On the card of a waiting group: it plays once twenty have joined, and
/// how many it still needs.
String h2hWaitingLabel(int missing) =>
    'مجموعتك في الانتظار: تبدأ مواجهاتها حين يكتمل 20 لاعبًا، '
    'وباقي ${h2hPlayersWords(missing)}.';

/// On the card of a group that started after round 1: from which round,
/// and, with fewer than seven rounds left, that nobody moves up or down.
String h2hGroupStartLabel(int round) => round > h2hLastCountedStart
    ? 'بدأت مجموعتك من الجولة $round: نتائجها محفوظة، ولا صعود منها '
          'ولا هبوط هذا الشهر.'
    : 'بدأت مجموعتك من الجولة $round.';

// NK216 walkover notes (owner's decision of 2026-11-07)
/// Under the caller's match against an absent opponent: what the round gave
/// the caller. [result] is the match's `result` (`win` or `draw`), null while
/// the round is live and the server shows points only.
String h2hWalkoverNote(String? result) => switch (result) {
  'win' => 'غاب خصمك وفزت بـ3 نقاط لأن معك توقّعًا صحيحًا واحدًا على الأقل.',
  'draw' => 'غاب خصمك، ولم يكن معك توقّع صحيح، فحصلت على نقطة واحدة فقط.',
  _ =>
    'غاب خصمك: تفوز بـ3 نقاط إن كان معك توقّع صحيح واحد على الأقل، '
        'وإلا تأخذ نقطة واحدة.',
};

/// Under another pair with an absent side. [winner] is the pair's `winner`.
String h2hPairWalkoverNote(String? winner) => switch (winner) {
  'home_point' || 'away_point' =>
    'غاب أحد طرفي المواجهة، ولم يكن مع الحاضر توقّع صحيح، فأخذ نقطة واحدة فقط.',
  'home' ||
  'away' => 'غاب أحد طرفي المواجهة، وحسمها الحاضر بتوقّع صحيح واحد على الأقل.',
  _ =>
    'غاب أحد طرفي المواجهة: يفوز الحاضر بتوقّع صحيح واحد على الأقل، '
        'وإلا يأخذ نقطة واحدة.',
};

/// The opponent's name while it is secret: the server names nobody until
/// the round's last match kicks off (decided 2026-10-25). Never read as the
/// group average.
const String h2hSecretOpponent = 'خصم سري';

/// When a secret opponent is named: at the round's last kickoff, on the
/// Riyadh clock, when the server sent it; else in words.
String h2hRevealLabel(String? revealsAt) {
  final String time = h2hKickoffTime(revealsAt);
  if (revealsAt == null || time == '—') {
    return 'يُكشف عند انطلاق آخر مباراة في الجولة';
  }
  return 'يُكشف الساعة $time';
}

/// Why nobody's match of a round is shown yet.
const String h2hSecretPairs =
    'مواجهات هذه الجولة سرية حتى انطلاق آخر مباراة فيها.';

/// Under a round whose opponents only the owner admin can read yet.
const String h2hOwnerOnlyPairs = 'سرّية عن اللاعبين، وتراها أنت وحدك.';

/// After a round's line in a player's month, when only the owner reads it.
const String h2hOwnerOnlyTag = 'سرّي عن اللاعبين';

/// In place of the opponent's picks while the opponent is secret.
const String h2hSecretPick = 'مخفي حتى كشف الخصم';

/// The name shown for a member with no display name.
const String h2hUnnamed = 'لاعب';

/// Under the list of rounds: when a round becomes known.
const String h2hRoundsNote = 'تُعلن الجولة قبل يوم مبارياتها.';

/// The rules, in the order the rules card and sheet list them.
const List<String> h2hRules = <String>[
  'في أول كل شهر يُقسَّم اللاعبون إلى درجات من 20 لاعبًا: الأولى ثم '
      'الثانية ثم الثالثة، والباقون في الرابعة.',
  'الجولة يوم مباريات يُعلن قبل يومه، وتواجه فيها لاعبًا واحدًا من '
      'مجموعتك. في الشهر 19 جولة على الأكثر.',
  'خصمك في كل جولة سري، ويُكشف عند انطلاق آخر مباراة فيها.',
  'من يجمع نقاط توقّع أكثر في الجولة يفوز بـ3 نقاط، والتعادل نقطة.',
  'من لم يتوقّع في الجولة يخسرها.',
  'المباراة التي تُؤجَّل، أو لا تُسجَّل نتيجتها حتى نهاية اليوم التالي '
      'للجولة، لا تُحتسب لأحد، وتُحسم الجولة بما لُعب.',
  'في نهاية الشهر يصعد أوائل كل درجة ويهبط أواخرها، حتى 3 لاعبين بحسب '
      'عدد المجموعة. لا صعود من الأولى ولا هبوط من الرابعة.',
  'لتدخل القرعة: توقّع في 5 أيام مختلفة على الأقل خلال الشهر السابق.',
];

// NK172 month-specific rules
/// Rules effective from December 2026; earlier months retain their own rules.
/// They tell the month as the server plays it (NK276, owner 2026-11-14;
/// NK362C, owner 2026-11-28): eight even groups of twenty, every player
/// dealt afresh each month with no carry, and the Elite Cup as one bracket
/// of sixteen in four days. NK384 (owner, 2026-11-30): everyone after the
/// first 160 is in the extra groups from group 9, twenty a group and the
/// last with what is left (NK385_01, owner 2026-11-30).
const List<String> h2hDecemberRules = <String>[
  // NK276_rules
  // NK362C_rules
  'المجموعات 1 إلى 8 تضم 160 لاعبًا، 20 في كل مجموعة، والباقون في '
      'مجموعات من 20 لاعبًا تبدأ بالمجموعة 9، وتأخذ الأخيرة ما تبقّى '
      'وتلعب فورًا، ولا طريق لها إلى كأس النخبة.',
  // NK279_rules
  'في كل جولة تواجه لاعبًا واحدًا من مجموعتك، وفي الدوري 19 جولة تُلعب '
      'كلها: إذا انتهى الشهر قبلها تستمر الجولات في الشهر التالي حتى '
      'الجولة 19، ثم الكأس.',
  'خصمك سري، ويُكشف عند انطلاق آخر مباراة في الجولة.',
  'من يجمع نقاط توقّع أكثر في الجولة يفوز بـ3 نقاط، والتعادل نقطة.',
  // NK216_13
  'إذا غاب خصمك وأنت توقّعت، تفوز بـ3 نقاط إن كان معك توقّع صحيح واحد على '
      'الأقل، وإلا تأخذ نقطة واحدة فقط. الغائب يخسر، وغيابك أنت يبقى خسارة.',
  'من لم يتوقّع في الجولة يخسرها، وإذا غاب الطرفان يخسران معًا.',
  'المباراة المؤجلة أو الخارجة من يوم الجولة، أو التي لا تُسجَّل نتيجتها '
      'حتى نهاية اليوم التالي، لا تُحتسب لأي طرف.',
  'داخل المجموعة: نقاط الدوري أولًا، ثم نقاط التوقع، ثم المواجهات '
      'بين المتعادلين، ثم الإصابات الدقيقة، ثم أسبقية المقعد.',
  // NK278_rules
  'الغياب في كل المجموعات: بعد جولتين متتاليتين بلا أي توقّع يصلك تنبيه، '
      'وبعد الثالثة تهبط قبل الجولة التالية إلى المجموعة التي تلي مجموعتك '
      '(من المجموعات 1 إلى 8 إلى المجموعة 9) ويأخذ مقعدك أعلى لاعب في '
      'جدولها لعب آخر 3 جولات، وتبقى نقاط المقعد مع المقعد: يأخذ نقاطك '
      'وتأخذ نقاطه. لا هبوط بالغياب بعد الجولة 19، '
      'ولا يهبط أحد بالغياب أكثر من مرة في الشهر.',
  // NK388_05
  'في آخر مجموعة تلعب: الغائب 3 جولات يترك مقعده وينتقل إلى مجموعة '
      'الغائبين، ويبقى المقعد شاغرًا حتى يُملأ، ومن يواجهه يعامل معاملة '
      'خصم غائب.',
  'من انتقل إلى مجموعة الغائبين يعود عند أول توقّع له إلى مجموعة تلعب غير '
      'التي تركها، من أول جولة لم تبدأ.',
  // NK362C_cup
  'كأس النخبة بعد الجولة 19 شجرة واحدة من 16 لاعبًا: أول اثنين من كل '
      'مجموعة من المجموعات 1 إلى 8، في 4 أيام مباريات ودور في كل يوم: '
      'دور الـ16 ثم ربع النهائي ثم نصف النهائي ثم النهائي، ويُتوَّج '
      'بطل كأس النخبة بلقب واحد.',
  'يُسحب دور الـ16 بقرعة متباعدة: أول المجموعة يلاقي ثاني مجموعة أخرى، '
      'فلا يلتقي لاعبان من مجموعة واحدة في الدور الأول. ومن يبقى بلا '
      'خصم في دور يمرّ إلى الذي بعده.',
  // NK320_01
  'تُحسم مواجهة الكأس بمباريات يومها وحده: من توقّع يفوز على من لم يتوقّع، '
      'ثم الأكثر نقاط توقّع، ثم الأكثر إصابات دقيقة، ثم الأكثر اتجاهات '
      'صحيحة، ثم الأفضل في دوري '
      'هذا الشهر: الأكثر نقاط توقّع فيه، ثم الأكثر إصابات دقيقة، ثم الأعلى '
      'نقاط دوري، وإذا غاب الطرفان يخسران معًا.',
  // NK318_01
  'في تبويب الكأس ترى مباريات الكأس كلها: توقعك أنت يظهر دائمًا، وتوقع '
      'كل خصم بعد انطلاق مباراته فقط، وقبل الانطلاق لا يظهر لك حتى هل '
      'توقّع.',
  'لا تُلعب الكأس في يوم فيه أقل من 6 مباريات، فتتأخر إلى يوم المباريات '
      'التالي، ولو امتدت إلى الشهر التالي. وتبدأ جولات الشهر التالي بعد '
      'آخر تتويج، ولا تبدأ قبل أول أيامه.',
  'بطل الشهر يُحسب على أيام الشهر وحدها، من أوله إلى آخره، ولو استمرت '
      'جولات المواجهات بعده.',
  // NK362C_draw
  'لا صعود ولا هبوط بين الأشهر: في أول كل شهر يُوزَّع المؤهلون من جديد، '
      'مرتَّبين بأداء الشهر السابق: الأقل غيابًا (مباريات بلا توقّع) أولًا، '
      'ثم الأكثر نقاطًا، ثم الأكثر نتائج صحيحة، ثم الأكثر إصابات دقيقة. '
      'ويُوزَّع أول 160 على المجموعات الثماني بالتساوي بتوزيع متعرّج حتى لا '
      'تُظلَم مجموعة، والباقون في المجموعات الإضافية.',
  'متصدّر كل مجموعة في نهاية الشهر بطل مجموعته، ويحصل على شارة بطل '
      'المواجهات.',
  'يُحتسب تصحيح النتائج حتى إغلاق الدوري: بعد 3 ساعات من نهاية الشهر، أو '
      'من نهاية يوم الجولة 19 إن جاء بعده، مع اكتمال النتائج، أو بعد 3 أيام '
      'على الأكثر. والنتيجة المتأخرة بعد نهاية اليوم التالي للجولة لا '
      'تُحتسب لها.',
  'لتبقى في المجموعات الشهر التالي توقّع في 5 أيام مختلفة على الأقل خلال '
      'الشهر، ومن لم يبلغها يخرج.',
  // NK388_10
  'اللاعب الجديد يدخل عند أول توقّع له مجموعة تلعب، من أول جولة لم تبدأ: '
      'مقعدًا تركه غائب، وإلا آخر المجموعات، وإن امتلأت فُتحت مجموعة جديدة '
      'تلعب فورًا. ولا تُحسب عليه الجولات التي قبل دخوله.',
  // NK362C_late
  'المجموعة التي تبدأ وقد بقي لها أقل من 7 جولات تلعبها وتُحفظ نتائجها.',
];

/// NK428 (owner, 2026-12-18): the rules of January 2027 on, the December
/// list with its group numbers moved and its absence lines replaced
/// (NK452a) -- every player keeps his own points.
// NK440_06: what January 2027 changes in December's lines.
const List<(String, String)> _januaryChanges = <(String, String)>[
  // NK452a_vacant
  ('مقعدًا تركه غائب', 'مقعدًا شاغرًا'),
  ('المجموعات 1 إلى 8 تضم 160 لاعبًا', 'المجموعات 1 إلى 9 تضم 180 لاعبًا'),
  ('تبدأ بالمجموعة 9', 'تبدأ بالمجموعة 10'),
  (
    'أول اثنين من كل مجموعة من المجموعات 1 إلى 8',
    'أوائل المجموعات 1 إلى 9 وأفضل 7 من أصحاب المركز الثاني (بنقاط التوقع، ثم الإصابات الدقيقة، ثم نقاط الدوري)',
  ),
  (
    'أول المجموعة يلاقي ثاني مجموعة أخرى، فلا يلتقي',
    'سبعة من الأوائل يلاقون الثواني من مجموعات أخرى والأولان الباقيان يلتقيان، فلا يلتقي',
  ),
  (
    'ويُوزَّع أول 160 على المجموعات الثماني',
    'ويُوزَّع أول 180 على المجموعات التسع',
  ),
];

// NK452a_list: the absence rules the server runs from January 2027
// (`H2hJanuaryAbsencePolicy`, `H2hJanuaryPlanner`, the NK450 stand-in).
const String _januaryStandInRule =
    'في المجموعات 1 إلى 16 من الجولة 2: إذا كان غياب خصمك هو الأول (لعب '
    'جولته السابقة) فلا تُحسم لك تلقائيًا، بل تواجه نقاط لاعب حاضر '
    'بمستواه من مجموعتك، فتفوز أو تتعادل أو تخسر، والنتيجة لك وحدك.';

const List<String> _januaryAbsenceRules = <String>[
  'الغياب في المجموعات 1 إلى 16: من لم يتوقّع في الجولة 1 يهبط، ويلعب '
      'بديله من الجولة 1. ومن الجولة 2: غياب جولة يصلك بعده تنبيه، وإن '
      'غبت الجولة التالية مباشرة تهبط. الهابط ينتقل إلى المجموعة 17 فما '
      'بعدها، ويحتفظ كل لاعب بنقاطه.',
  'البديل لاعب من المجموعة 17 فما بعدها توقّع في الجولة 1، بترتيب الشهر '
      'السابق: الأقل غيابًا، ثم الأكثر توقّعات، ثم الأكثر إصابات دقيقة، '
      'ثم الأكثر نتائج صحيحة. وفي غياب الجولة 1 يُقدَّم الاحتياط. لا '
      'هبوط بالغياب بعد الجولة 19، ولا يهبط أحد أكثر من مرة في الشهر.',
];

List<String> _januaryLine(String line) {
  if (line.startsWith('إذا غاب خصمك وأنت توقّعت')) {
    return <String>[line, _januaryStandInRule];
  }
  if (line.startsWith('الغياب في كل المجموعات')) {
    return _januaryAbsenceRules;
  }
  // No group of the absent from January: nobody past group 16 moves.
  if (line.startsWith('في آخر مجموعة تلعب') ||
      line.startsWith('من انتقل إلى مجموعة الغائبين')) {
    return const <String>[];
  }
  return <String>[
    _januaryChanges.fold(line, (text, c) => text.replaceAll(c.$1, c.$2)),
  ];
}

final List<String> h2hJanuaryRules = List<String>.unmodifiable(<String>[
  for (final line in h2hDecemberRules) ..._januaryLine(line),
]);

// NK446: January 2027 alone, the bracket of thirty-two.
final List<String> h2hRound32Rules = List<String>.unmodifiable(<String>[
  for (final line in h2hJanuaryRules)
    if (line.startsWith('كأس النخبة بعد الجولة 19'))
      'كأس النخبة بعد الجولة 19 شجرة واحدة من 32 لاعبًا: أول اثنين من كل '
          'مجموعة من المجموعات 1 إلى 16، في 5 أيام مباريات ودور في كل يوم: '
          'دور الـ32 ثم دور الـ16 ثم ربع النهائي ثم نصف النهائي ثم النهائي، '
          'ويُتوَّج بطل كأس النخبة بلقب واحد.'
    else if (line.startsWith('يُسحب دور الـ16'))
      'يُسحب دور الـ32 بقرعة متباعدة: أول المجموعة يلاقي ثاني مجموعة أخرى، '
          'فلا يلتقي لاعبان من مجموعة واحدة في الدور الأول. ومن يبقى بلا '
          'خصم في دور يمرّ إلى الذي بعده.'
    else
      line,
]);

/// Rules of November 2026, the first month of the elite draw (NK182, NK183).
const List<String> h2hNovemberRules = <String>[
  'في أول الشهر يُختار 80 لاعباً: الأقل غياباً عن توقّع مباريات الشهر '
      'الماضي أولاً، ثم الأعلى نقاطاً، ثم الأكثر إصابات دقيقة. يُقسَّمون '
      'بالتساوي إلى 4 مجموعات من 20 هي المجموعات 1 إلى 4، والباقون في '
      'مجموعات إضافية من 20 تبدأ بالمجموعة 5.',
  'الجولة يوم مباريات يُعلن قبل يومه، وتواجه فيها لاعباً واحداً من '
      'مجموعتك. في الدوري 19 جولة، تلاقي فيها كل لاعب في مجموعتك مرة واحدة.',
  'خصمك في كل جولة سري، ويُكشف عند انطلاق آخر مباراة فيها.',
  'من يجمع نقاط توقّع أكثر في الجولة يفوز بـ3 نقاط، والتعادل نقطة.',
  // NK216_14
  'من لم يتوقّع في الجولة يخسرها. ومن الجولة 7: إذا غاب خصمك وأنت توقّعت '
      'تفوز بـ3 نقاط إن كان معك توقّع صحيح واحد على الأقل، وإلا تأخذ نقطة '
      'واحدة فقط، وإذا غاب الطرفان يخسران معًا.',
  'المباراة التي تُؤجَّل، أو لا تُسجَّل نتيجتها حتى نهاية اليوم التالي '
      'للجولة، لا تُحتسب لأحد، وتُحسم الجولة بما لُعب.',
  'الغياب في المجموعات 1 إلى 4: بعد جولتين متتاليتين بلا أي توقّع يصلك '
      'تنبيه، وبعد الثالثة يُبدَّل مقعدك قبل ساعة من الجولة التالية بأفضل '
      'بديل نشط من المجموعة 5 فما فوق. من الجولة 7 تبقى نقاط المقعد مع '
      'المقعد: يأخذ القادم نقاط من سبقه فيه، ويأخذ الهابط نقاط المقعد '
      'الذي ينتقل إليه؛ وقبلها يحتفظ كل لاعب بنقاطه. لا يُحتسب '
      'الغياب في يوم بلا مباريات أو عند تعطّل النظام، ولا هبوط بالغياب '
      'بعد الجولة 19.',
  'كأس النخبة بعد الجولة 19: أصحاب المركز الأول والثاني والثالث في '
      'المجموعات 1 إلى 4 يلعبون ثلاث كؤوس منفصلة، كأس للأوائل وكأس '
      'للثواني وكأس للثوالث، لكل كأس نصف نهائي بالقرعة ونهائي. لا تختلط '
      'الكؤوس، ولا هبوط بحسب المركز في هذا الشهر.',
];

/// Selects the rule set by the player's month, not by the device's current date.
bool h2hUsesDecemberRules(String monthStart) {
  final date = DateTime.tryParse(monthStart);
  return date != null &&
      (date.year > 2026 || (date.year == 2026 && date.month >= 12));
}

/// The rules displayed for [monthStart]: December 2026 on read the eight even
/// groups and the bracket cup (NK276, NK362C), November 2026 has the
/// elite draw's rules, earlier months the ladder's.
/// NK428: from January 2027 the own-record rules.
bool h2hUsesJanuaryRules(String monthStart) {
  final date = DateTime.tryParse(monthStart);
  return date != null &&
      (date.year > 2027 || (date.year == 2027 && date.month >= 1));
}

List<String> h2hRulesForMonth(String monthStart) {
  // NK446: January 2027 alone has its own cup lines.
  final date = DateTime.tryParse(monthStart);
  if (date != null && date.year == 2027 && date.month == 1) {
    return h2hRound32Rules;
  }
  // NK428: January 2027 on read their own list.
  if (h2hUsesJanuaryRules(monthStart)) return h2hJanuaryRules;
  if (h2hUsesDecemberRules(monthStart)) return h2hDecemberRules;
  if (h2hUsesEliteDraw(monthStart)) return h2hNovemberRules;
  return h2hRules;
}

// NK172_041
/// The state of a month without a seat for the caller: a title and a line.
({String title, String body}) h2hStateMessage(String state, String startsOn) =>
    switch (state) {
      'draw_pending' => (
        title: 'القرعة لم تُجرَ بعد',
        body:
            'تُجرى قرعة الشهر بعد اعتماد نتائج الشهر الماضي. '
            'عد بعد قليل لترى مجموعتك.',
      ),
      'waiting_list' => (
        title: 'أنت في مجموعة الغائبين',
        body:
            'تركت مقعدك بعد 3 جولات متتالية بلا توقّع. توقّع من جديد '
            'لتعود إلى مجموعة تلعب.',
      ),
      'not_in_draw' => (
        title: 'لست في قرعة هذا الشهر',
        body:
            'يدخل القرعة من توقّع في 5 أيام على الأقل خلال الشهر السابق. '
            'توقّع هذا الشهر لتلحق بقرعة الشهر القادم.',
      ),
      _ => (
        title: 'ينطلق ${h2hDayLabel(startsOn)}',
        body:
            'مواجهة جديدة في كل جولة أمام لاعب من مجموعتك، '
            'وصعود وهبوط في نهاية كل شهر.',
      ),
    };

/// A kickoff (ISO-8601 UTC) as `HH:MM` on the Riyadh clock, the clock the
/// league's days are counted in; an unreadable one is a dash.
String h2hKickoffTime(String? iso) {
  final DateTime? utc = iso == null ? null : DateTime.tryParse(iso)?.toUtc();
  if (utc == null) return '—';
  final DateTime riyadh = utc.add(const Duration(hours: 3));
  return '${riyadh.hour.toString().padLeft(2, '0')}:'
      '${riyadh.minute.toString().padLeft(2, '0')}';
}

/// A fixture's state as the server sent it: `not_started`, `live`,
/// `finished` or `void`.
String h2hFixtureStateLabel(String state) => switch (state) {
  'live' => 'جارية',
  'finished' => 'انتهت',
  'void' => 'لا تُحتسب',
  _ => 'لم تبدأ',
};

/// In place of the opponent's pick of a fixture that has not kicked off.
const String h2hHiddenPick = 'مخفي حتى الانطلاق';

/// A predicted scoreline, home first.
String h2hScoreline(int home, int away) => '$home - $away';
