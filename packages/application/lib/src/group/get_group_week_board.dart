import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/leaderboard/ports/week_readers.dart';
import 'package:application/src/ledger/ports/participant_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Query use-case: a private group's week board -- the points of the
/// group's members for one Riyadh week (Monday 00:00 to the next Monday
/// 00:00), ranked among themselves (sqd06, owner decision 2026-12-14).
///
/// It is not a second ranking. The points are the ones the week board
/// already holds, the stored fixture scores of every fixture that kicked off
/// in the week (`WeekTotalsReader`), and the order is `WeekBoard.rank`'s, tie
/// breaks included, so a friend's place here can never disagree with their
/// points on the week board. It only reads: nothing is written, and no other
/// board is touched.
///
/// The readers are the same ones, and the same cached instances, the week
/// board uses (egr10): the group reads the week's sums and keeps its
/// members' lines in memory, instead of a new query per group.
///
/// Only a member of the group sees it, refused otherwise as
/// [ErrorKind.authorization] `group.not_a_member`, the same answer whether
/// or not the group exists. A member nobody scored in the week is not on it,
/// as on the week board; a week with no scored member is an empty board.
/// Like the week board it refuses a week that has not opened
/// (`week.not_started`), a start that is not `YYYY-MM-DD` or not a real day
/// (`week.start_malformed`) and a start that is not a Monday
/// (`week.not_monday`).
///
/// Never throws; returns a typed [Result].
final class GetGroupWeekBoard {
  /// Creates the use-case over its collaborators.
  const GetGroupWeekBoard({
    required GroupRepository groups,
    required WeekFixtureReader weekFixtureReader,
    required WeekTotalsReader weekTotalsReader,
    required ParticipantReader participantReader,
  }) : _groups = groups,
       _fixtures = weekFixtureReader,
       _totals = weekTotalsReader,
       _participants = participantReader;

  final GroupRepository _groups;
  final WeekFixtureReader _fixtures;
  final WeekTotalsReader _totals;
  final ParticipantReader _participants;

  /// [groupId]'s board for the week starting on [start] (`YYYY-MM-DD`, a
  /// Monday), or for the week containing [now] when [start] is absent.
  Future<Result<WeekBoard>> call({
    required AuthenticatedUser principal,
    required String groupId,
    required DateTime now,
    String? start,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final groupResult = GroupId.tryParse(groupId);
    if (groupResult is Err<GroupId>) {
      return Result.err(groupResult.error);
    }
    final GroupId group = (groupResult as Ok<GroupId>).value;

    final WeekWindow window;
    if (start == null) {
      window = WeekWindow.containing(now);
    } else {
      final parsed = WeekWindow.tryParse(start);
      if (parsed is Err<WeekWindow>) {
        return Result.err(parsed.error);
      }
      window = (parsed as Ok<WeekWindow>).value;
    }
    if (!window.hasStartedAt(now)) {
      return const Result.err(
        AppError.validation(
          'week.not_started',
          'That week has not started yet',
        ),
      );
    }

    // One read gives both the gate and the roster.
    final members = await _groups.listMemberships(group);
    if (members is Err<List<GroupMembership>>) {
      return Result.err(members.error);
    }
    final Set<String> memberIds = <String>{
      for (final GroupMembership m
          in (members as Ok<List<GroupMembership>>).value)
        m.userId.value,
    };
    if (!memberIds.contains(principal.userId.value)) {
      return const Result.err(
        AppError.authorization(
          'group.not_a_member',
          'Only a member of the group may view its leaderboard',
        ),
      );
    }

    final weekTotals = await _memberTotals(
      window.startAt,
      window.endAt,
      memberIds,
    );
    if (weekTotals is Err<List<WeekPlayerTotals>>) {
      return Result.err(weekTotals.error);
    }
    final List<WeekPlayerTotals> totals =
        (weekTotals as Ok<List<WeekPlayerTotals>>).value;
    if (totals.isEmpty) {
      return WeekBoard.rank(
        window: window,
        totals: const <WeekPlayerTotals>[],
        displayNames: const <String, String>{},
      );
    }

    final span = window.tieBreakSpan;
    final priorTotals = await _memberTotals(span.fromAt, span.toAt, memberIds);
    if (priorTotals is Err<List<WeekPlayerTotals>>) {
      return Result.err(priorTotals.error);
    }

    final List<ParticipantId> ids = <ParticipantId>[
      for (final WeekPlayerTotals line in totals) line.participantId,
    ];
    final names = await _participants.findDisplayNames(ids);
    if (names is Err<Map<String, String>>) {
      return Result.err(names.error);
    }
    // A picture is decoration: a failed read shows the board without them.
    final avatars = switch (await _participants.findAvatarRefs(ids)) {
      Ok<Map<String, ParticipantAvatarRef>>(:final value) => value,
      Err<Map<String, ParticipantAvatarRef>>() =>
        const <String, ParticipantAvatarRef>{},
    };

    return WeekBoard.rank(
      window: window,
      totals: totals,
      displayNames: (names as Ok<Map<String, String>>).value,
      priorPoints: {
        for (final WeekPlayerTotals line
            in (priorTotals as Ok<List<WeekPlayerTotals>>).value)
          line.userId.value: line.totalPoints,
      },
      avatarUserIds: {
        for (final entry in avatars.entries) entry.key: entry.value.userId,
      },
      avatarUpdatedAt: {
        for (final entry in avatars.entries) entry.key: entry.value.updatedAt,
      },
    );
  }

  /// The totals of the members only, over the fixtures that kicked off in
  /// [fromAt] (inclusive) to [toAt] (exclusive).
  Future<Result<List<WeekPlayerTotals>>> _memberTotals(
    DateTime fromAt,
    DateTime toAt,
    Set<String> memberIds,
  ) async {
    final fixtures = await _fixtures.fixturesBetween(
      fromAt: fromAt,
      toAt: toAt,
    );
    if (fixtures is Err<List<FixtureRef>>) {
      return Result.err(fixtures.error);
    }
    final List<FixtureRef> refs = (fixtures as Ok<List<FixtureRef>>).value;
    if (refs.isEmpty) {
      return const Result.ok(<WeekPlayerTotals>[]);
    }
    final totals = await _totals.totalsByUser(refs);
    if (totals is Err<List<WeekPlayerTotals>>) {
      return Result.err(totals.error);
    }
    return Result.ok(<WeekPlayerTotals>[
      for (final WeekPlayerTotals line
          in (totals as Ok<List<WeekPlayerTotals>>).value)
        if (memberIds.contains(line.userId.value)) line,
    ]);
  }
}
