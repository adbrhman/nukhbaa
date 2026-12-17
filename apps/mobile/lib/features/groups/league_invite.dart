/// The friends' league (phase 2 of the plan): its month board and the link
/// that invites a friend in one tap.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/config/web_links.dart';
import '../../core/providers.dart';
import '../../core/time/riyadh_day_turnover.dart';
import 'group_system_options.dart';

/// A group's board for a month contest.
typedef GroupMonthBoardKey = ({String groupId, String seasonId});

/// `GET /groups/{id}/seasons/{seasonId}/month-board`: the month's board of
/// the group's members, ranked among them by the server. A failed read
/// shows its error on the board rather than retrying behind it.
final groupMonthBoardProvider = FutureProvider.autoDispose
    .family<FixtureLeaderboardDto, GroupMonthBoardKey>((ref, key) async {
      final api = ref.watch(groupsApiProvider);
      final result = await api.monthBoard(key.groupId, key.seasonId);
      return switch (result) {
        Ok<FixtureLeaderboardDto>(:final value) => value,
        Err<FixtureLeaderboardDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// A group's board for one Riyadh day of a month contest; [GroupDayBoardKey.day]
/// is a day key (`RiyadhDayTurnover.dayKeyOf`).
typedef GroupDayBoardKey = ({String groupId, String seasonId, DateTime day});

/// `GET /groups/{id}/seasons/{seasonId}/month-board?from=&to=`: the members'
/// standings over the matches kicking off on one Riyadh day (sqd07), 00:00 to
/// 00:00 sent as UTC instants, the same day the "today" tab reads. The server
/// sums and ranks. A failed read shows its error on the board rather than
/// retrying behind it.
final groupDayBoardProvider = FutureProvider.autoDispose
    .family<FixtureLeaderboardDto, GroupDayBoardKey>((ref, key) async {
      final api = ref.watch(groupsApiProvider);
      final DateTime start = RiyadhDayTurnover.opensAt(key.day);
      final result = await api.monthBoard(
        key.groupId,
        key.seasonId,
        fromUtc: start,
        toUtc: start.add(const Duration(days: 1)),
      );
      return switch (result) {
        Ok<FixtureLeaderboardDto>(:final value) => value,
        Err<FixtureLeaderboardDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// A group's board for one week.
typedef GroupWeekBoardKey = ({String groupId, String week});

/// `GET /groups/{id}/week-board/{week}`: the week's board of the group's
/// members, ranked among them by the server (sqd06). [GroupWeekBoardKey.week]
/// is the week's Monday (`YYYY-MM-DD`). A failed read shows its error on the
/// board rather than retrying behind it.
final groupWeekBoardProvider = FutureProvider.autoDispose
    .family<WeekBoardDto, GroupWeekBoardKey>((ref, key) async {
      final api = ref.watch(groupsApiProvider);
      final result = await api.weekBoard(key.groupId, key.week);
      return switch (result) {
        Ok<WeekBoardDto>(:final value) => value,
        Err<WeekBoardDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// The link that opens the app on the invitation to [inviteCode]'s league.
String leagueLinkFor(String inviteCode) => '$inviteWebBase?league=$inviteCode';

/// What the invitation says the league competes on, by its system (NKwag04a):
/// the month's ranking, the week's, the day's, or a duel each day. A system
/// this app does not know gets the plain ranking.
String _leagueGoal(String system) => switch (system) {
  weeklyGroupSystem => 'ونتنافس على ترتيب الأسبوع.',
  dailyGroupSystem => 'ونتنافس على ترتيب اليوم.',
  duelsGroupSystem =>
    'ونتنافس في مواجهة يومية: كل يوم تلاقي عضواً، والأكثر نقاطاً يفوز.',
  GroupDto.defaultSystem => 'ونتنافس على ترتيب الشهر.',
  _ => 'ونتنافس على الترتيب.',
};

/// What a player sends to invite a friend into [group].
String leagueShareText(GroupDto group) =>
    'انضم إلى شلة «${group.name}» في نُخبة، ${_leagueGoal(group.system)}\n'
    '${leagueLinkFor(group.inviteCode)}\n'
    'أو أدخل الرمز: ${group.inviteCode}';
