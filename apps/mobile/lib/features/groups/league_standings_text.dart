// NKwag01
/// The text a player pastes into WhatsApp to show a league's standings
/// (wag01): one line per player, as the board on screen ranks them, and the
/// league's invitation link at the end. Nothing is ranked or summed here: the
/// places and the scores arrive as the server gave them.
library;

/// One line of the shared standings.
final class LeagueStandingLine {
  /// Creates a line: the [rank] the server gave, the player's [name] and the
  /// [score] as the board prints it.
  const LeagueStandingLine({
    required this.rank,
    required this.name,
    required this.score,
  });

  /// The place; players level on points share one.
  final int rank;

  /// The player's name; a blank one is written as a plain «لاعب».
  final String name;

  /// What follows the dash: the points, or the points and the record.
  final String score;
}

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

const String _unnamed = 'لاعب';

/// The period of a monthly league: «شهر ديسمبر».
String leagueMonthLabel(DateTime day) => 'شهر ${_months[day.month - 1]}';

/// The period of a daily league: «اليوم 17 ديسمبر», or «يوم 16 ديسمبر» for
/// a day that is not [isToday].
String leagueDayLabel(DateTime day, {required bool isToday}) {
  final String month = _months[day.month - 1];
  return isToday ? 'اليوم ${day.day} $month' : 'يوم ${day.day} $month';
}

/// The period of a weekly league: «الأسبوع من 14 ديسمبر». [mondayKey] is the
/// week's Monday, `YYYY-MM-DD`; anything else reads as plain «الأسبوع».
String leagueWeekLabel(String mondayKey) {
  final DateTime? monday = DateTime.tryParse(mondayKey);
  if (monday == null) return 'الأسبوع';
  return 'الأسبوع من ${monday.day} ${_months[monday.month - 1]}';
}

/// The period of a duels league: «الدورة 3».
String leagueCycleLabel(int cycleNo) => 'الدورة $cycleNo';

/// The standings as WhatsApp text, or null when [lines] is empty (nothing is
/// ranked, so there is nothing to show):
///
/// ```text
/// ترتيب شلة «الأصدقاء» · اليوم 17 ديسمبر
/// 1. لاعب أ — 9
/// 2. لاعب ب — 6
///
/// انضم: <رابط الدعوة>
/// ```
String? leagueStandingsText({
  required String groupName,
  required String periodLabel,
  required List<LeagueStandingLine> lines,
  required String inviteLink,
}) {
  if (lines.isEmpty) return null;
  final StringBuffer text = StringBuffer()
    ..writeln('ترتيب شلة «$groupName» · $periodLabel');
  for (final LeagueStandingLine line in lines) {
    final String name = line.name.trim().isEmpty ? _unnamed : line.name.trim();
    text.writeln('${line.rank}. $name — ${line.score}');
  }
  text
    ..writeln()
    ..write('انضم: $inviteLink');
  return text.toString();
}
