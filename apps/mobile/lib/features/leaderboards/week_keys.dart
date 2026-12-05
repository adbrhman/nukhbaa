// NK419a_02
/// The weeks of the weekly contest as the app names them (script 419a).
///
/// A week is named by its Monday, `YYYY-MM-DD`, in Riyadh time: the key the
/// server takes (`GET /weeks/{week}`, script 418c1) and the one the boards,
/// the champions' record and the owner's pages carry. The server owns every
/// rule about weeks -- who ranks, who is crowned, which week has started --
/// so this only walks from one Monday to the next, letting the board be paged
/// back and forth. It never ranks, counts or decides anything.
library;

import 'package:intl/intl.dart' as intl;

import '../../core/time/riyadh_day_turnover.dart';

/// Monday keys: reading them, and moving between them.
abstract final class WeekKeys {
  static final RegExp _shape = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// The Monday key of the Riyadh week holding [instant].
  ///
  /// Riyadh has no daylight saving, so the week turns over at 21:00 UTC on
  /// Sunday whatever zone the device is in: the Sunday-night match of a player
  /// west of Riyadh still belongs to the week the server counts it in.
  static String mondayKeyOf(DateTime instant) {
    final DateTime day = RiyadhDayTurnover.riyadhDayOf(instant);
    return _keyOf(day.subtract(Duration(days: day.weekday - DateTime.monday)));
  }

  /// [key] read as a UTC date, or null when it is not a real calendar date
  /// written `YYYY-MM-DD` that falls on a Monday -- the shapes the server
  /// refuses (`week.start_malformed`, `week.not_monday`).
  static DateTime? tryParse(String key) {
    final RegExpMatch? match = _shape.firstMatch(key);
    if (match == null) return null;
    final int year = int.parse(match.group(1)!);
    final int month = int.parse(match.group(2)!);
    final int day = int.parse(match.group(3)!);
    final DateTime date = DateTime.utc(year, month, day);
    // 2026-02-30 would quietly become March 2nd: reject it instead.
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    if (date.weekday != DateTime.monday) return null;
    return date;
  }

  /// The Monday key [weeks] weeks from [key] (negative goes back), or null
  /// when [key] is not a Monday key.
  static String? shifted(String key, int weeks) {
    final DateTime? date = tryParse(key);
    if (date == null) return null;
    return _keyOf(date.add(Duration(days: DateTime.daysPerWeek * weeks)));
  }

  /// The range of the week [week] in [locale]: its Monday, an en dash, and
  /// the Sunday that ends it ("30 November - 6 December"). [week] itself comes
  /// back when it is not a Monday key. The one reading of that range, shared
  /// by the week bar and the champion's celebration (script 420c1).
  static String rangeLabel(String week, String locale) {
    final DateTime? start = tryParse(week);
    if (start == null) return week;
    final intl.DateFormat day = intl.DateFormat('d MMMM', locale);
    final DateTime end = start.add(const Duration(days: 6));
    return '${day.format(start)} \u2013 ${day.format(end)}';
  }

  static String _keyOf(DateTime date) {
    final String year = date.year.toString().padLeft(4, '0');
    final String month = date.month.toString().padLeft(2, '0');
    final String day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
