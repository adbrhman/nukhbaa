import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fakes.dart' show userPrincipal;
import 'fakes.dart' show InMemoryGroupRepository;

// NKsqd08c4b
const String _group = '11111111-1111-1111-1111-111111111111';
const String _me = '41111111-1111-1111-1111-111111111111';
const String _friend = '42222222-1111-1111-1111-111111111111';
const String _third = '43333333-1111-1111-1111-111111111111';
const String _left = '44444444-1111-1111-1111-111111111111';
const String _stranger = '45555555-1111-1111-1111-111111111111';

GroupMembership _member(String id, String user) => GroupMembership.fromStored(
  id: GroupMembershipId(id),
  groupId: const GroupId(_group),
  userId: UserId(user),
  role: GroupRole.member,
  joinedAt: DateTime.utc(2026, 10),
);

InMemoryGroupRepository _groups() => InMemoryGroupRepository()
  ..seedMembership(_member('61111111-1111-1111-1111-111111111111', _me))
  ..seedMembership(_member('62222222-1111-1111-1111-111111111111', _friend))
  ..seedMembership(_member('63333333-1111-1111-1111-111111111111', _third))
  ..seedName(_me, 'Me')
  ..seedName(_friend, 'Friend')
  ..seedName(_third, 'Third');

/// A cycle of four: I beat the friend, and the third member drew with a
/// member who has since left the group.
GroupDuelCycleRead _cycle({
  int settledDays = 1,
  List<GroupDuelMeeting>? meetings,
}) => GroupDuelCycleRead(
  groupId: const GroupId(_group),
  cycleNo: 2,
  startsOn: DateTime.utc(2026, 12, 8),
  roster: <UserId>[
    const UserId(_me),
    const UserId(_friend),
    const UserId(_third),
    const UserId(_left),
  ],
  settledDays: settledDays,
  meetings:
      meetings ??
      <GroupDuelMeeting>[
        const GroupDuelMeeting(
          first: UserId(_me),
          second: UserId(_friend),
          firstPoints: 9,
          secondPoints: 4,
          result: GroupDuelResult.firstWins,
        ),
        const GroupDuelMeeting(
          first: UserId(_third),
          second: UserId(_left),
          firstPoints: 5,
          secondPoints: 5,
          result: GroupDuelResult.draw,
        ),
      ],
);

final class _Cycles implements GroupDuelCycleReader {
  _Cycles({this.read, this.failure});

  final GroupDuelCycleRead? read;
  final AppError? failure;
  final List<int?> asked = <int?>[];

  @override
  Future<Result<GroupDuelCycleRead?>> cycleOf({
    required GroupId groupId,
    int? cycleNo,
  }) async {
    asked.add(cycleNo);
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(read);
  }
}

GetGroupDuelStandings _useCase(
  _Cycles cycles, {
  InMemoryGroupRepository? groups,
  bool withRoster = true,
}) {
  final InMemoryGroupRepository repository = groups ?? _groups();
  return GetGroupDuelStandings(
    groups: repository,
    cycles: cycles,
    roster: withRoster ? repository : null,
  );
}

Future<Result<GroupDuelStandingsView?>> _call(
  GetGroupDuelStandings useCase, {
  String user = _me,
  String group = _group,
  int? cycleNo,
}) => useCase(principal: userPrincipal(user), groupId: group, cycleNo: cycleNo);

AppError _errorOf(Result<GroupDuelStandingsView?> result) {
  expect(result, isA<Err<GroupDuelStandingsView?>>());
  return (result as Err<GroupDuelStandingsView?>).error;
}

GroupDuelStandingsView _viewOf(Result<GroupDuelStandingsView?> result) {
  expect(result, isA<Ok<GroupDuelStandingsView?>>());
  final GroupDuelStandingsView? view =
      (result as Ok<GroupDuelStandingsView?>).value;
  expect(view, isNotNull);
  return view!;
}

void main() {
  group('GetGroupDuelStandings', () {
    test('ranks the cycle from the stored duels, with names', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      expect(view.cycleNo, 2);
      final List<String> order = <String>[
        for (final GroupDuelStandingRowView r in view.rows) r.userId.value,
      ];
      expect(order, <String>[_me, _third, _left, _friend]);
      final GroupDuelStandingRowView winner = view.rows.first;
      expect(winner.name, 'Me');
      expect(winner.rank, 1);
      expect(winner.played, 1);
      expect(winner.wins, 1);
      expect(winner.pointsFor, 9);
      expect(winner.leaguePoints, 3);
      final GroupDuelStandingRowView loser = view.rows.last;
      expect(loser.name, 'Friend');
      expect(loser.losses, 1);
      expect(loser.pointsFor, 4);
      expect(loser.leaguePoints, 0);
    });

    test('lets members level on every key share a place', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      expect(
        view.rows.map((GroupDuelStandingRowView r) => r.rank).toList(),
        <int>[1, 2, 2, 4],
      );
      expect(view.rows[1].draws, 1);
      expect(view.rows[1].leaguePoints, 1);
    });

    test('keeps the line of a member who left, without a name', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      final GroupDuelStandingRowView gone = view.rows.firstWhere(
        (GroupDuelStandingRowView r) => r.userId.value == _left,
      );
      expect(gone.name, isNull);
      expect(gone.leaguePoints, 1);
    });

    test('gives each member the latest duel from their own side', () async {
      final _Cycles cycles = _Cycles(
        read: _cycle(
          settledDays: 2,
          meetings: <GroupDuelMeeting>[
            const GroupDuelMeeting(
              first: UserId(_me),
              second: UserId(_friend),
              firstPoints: 9,
              secondPoints: 4,
              result: GroupDuelResult.firstWins,
            ),
            const GroupDuelMeeting(
              first: UserId(_third),
              second: UserId(_me),
              firstPoints: 6,
              secondPoints: 3,
              result: GroupDuelResult.firstWins,
            ),
          ],
        ),
      );

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      GroupDuelStandingRowView rowOf(String id) => view.rows.firstWhere(
        (GroupDuelStandingRowView r) => r.userId.value == id,
      );
      final GroupDuelLastDuelView mine = rowOf(_me).lastDuel!;
      expect(mine.opponentId.value, _third);
      expect(mine.opponentName, 'Third');
      expect(mine.outcome, GroupDuelLastOutcome.loss);
      expect(mine.ownPoints, 3);
      expect(mine.opponentPoints, 6);
      final GroupDuelLastDuelView theirs = rowOf(_third).lastDuel!;
      expect(theirs.opponentId.value, _me);
      expect(theirs.outcome, GroupDuelLastOutcome.win);
      expect(theirs.ownPoints, 6);
      expect(theirs.opponentPoints, 3);
      final GroupDuelLastDuelView beaten = rowOf(_friend).lastDuel!;
      expect(beaten.opponentId.value, _me);
      expect(beaten.outcome, GroupDuelLastOutcome.loss);
      expect(beaten.ownPoints, 4);
      expect(beaten.opponentPoints, 9);
      expect(rowOf(_left).lastDuel, isNull);
    });

    test(
      'reports a level duel as a draw, and a left opponent unnamed',
      () async {
        final _Cycles cycles = _Cycles(read: _cycle());

        final GroupDuelStandingsView view = _viewOf(
          await _call(_useCase(cycles)),
        );

        final GroupDuelLastDuelView third = view.rows
            .firstWhere(
              (GroupDuelStandingRowView r) => r.userId.value == _third,
            )
            .lastDuel!;
        expect(third.outcome, GroupDuelLastOutcome.draw);
        expect(third.opponentId.value, _left);
        expect(third.opponentName, isNull);
        expect(third.ownPoints, 5);
        expect(third.opponentPoints, 5);
      },
    );

    test('gives nobody a latest duel before any duel is played', () async {
      final _Cycles cycles = _Cycles(
        read: _cycle(settledDays: 0, meetings: <GroupDuelMeeting>[]),
      );

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      for (final GroupDuelStandingRowView row in view.rows) {
        expect(row.lastDuel, isNull);
      }
    });

    test('gives a member who has not played a line of zeros', () async {
      final _Cycles cycles = _Cycles(
        read: _cycle(settledDays: 0, meetings: <GroupDuelMeeting>[]),
      );

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles)),
      );

      expect(view.rows, hasLength(4));
      for (final GroupDuelStandingRowView row in view.rows) {
        expect(row.rank, 1);
        expect(row.played, 0);
        expect(row.leaguePoints, 0);
        expect(row.pointsFor, 0);
      }
    });

    test('says how many days the cycle lasts and whether it is done', () async {
      final GroupDuelStandingsView open = _viewOf(
        await _call(_useCase(_Cycles(read: _cycle(settledDays: 2)))),
      );
      final GroupDuelStandingsView done = _viewOf(
        await _call(_useCase(_Cycles(read: _cycle(settledDays: 3)))),
      );

      expect(open.daysInCycle, 3);
      expect(open.settledDays, 2);
      expect(open.isComplete, isFalse);
      expect(done.daysInCycle, 3);
      expect(done.isComplete, isTrue);
    });

    test('is Ok(null) for a cycle that does not exist', () async {
      final Result<GroupDuelStandingsView?> result = await _call(
        _useCase(_Cycles()),
      );

      expect(result, isA<Ok<GroupDuelStandingsView?>>());
      expect((result as Ok<GroupDuelStandingsView?>).value, isNull);
    });

    test('asks for the newest cycle, or for the one named', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      await _call(_useCase(cycles));
      await _call(_useCase(cycles), cycleNo: 2);

      expect(cycles.asked, <int?>[null, 2]);
    });

    test('refuses a cycle number below 1', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      for (final int bad in <int>[0, -1]) {
        final AppError error = _errorOf(
          await _call(_useCase(cycles), cycleNo: bad),
        );
        expect(error.kind, ErrorKind.validation, reason: '$bad');
        expect(error.code, 'group_duel.cycle_malformed', reason: '$bad');
      }
      expect(cycles.asked, isEmpty);
    });

    test('refuses a non-member as not_a_member', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final AppError error = _errorOf(
        await _call(_useCase(cycles), user: _stranger),
      );

      expect(error.kind, ErrorKind.authorization);
      expect(error.code, 'group.not_a_member');
      expect(cycles.asked, isEmpty);
    });

    test('gives the same answer for a group that does not exist', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final AppError error = _errorOf(
        await _call(
          _useCase(cycles),
          group: '99999999-9999-9999-9999-999999999999',
        ),
      );

      expect(error.kind, ErrorKind.authorization);
      expect(error.code, 'group.not_a_member');
      expect(cycles.asked, isEmpty);
    });

    test('refuses a malformed group id', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final AppError error = _errorOf(
        await _call(_useCase(cycles), group: 'not-a-group'),
      );

      expect(error.kind, ErrorKind.validation);
      expect(error.code, 'group.group_id_malformed');
      expect(cycles.asked, isEmpty);
    });

    test('passes a failed cycle read on as transient', () async {
      final _Cycles cycles = _Cycles(
        failure: const AppError.transient(
          'group_duel.cycle_unreadable',
          'The group duel cycle could not be read',
        ),
      );

      final AppError error = _errorOf(await _call(_useCase(cycles)));

      expect(error.kind, ErrorKind.transient);
      expect(error.code, 'group_duel.cycle_unreadable');
    });

    test('passes a failed membership read on', () async {
      final InMemoryGroupRepository groups = _groups()
        ..failNextWith(
          const AppError.transient(
            'group.read_failed',
            'The membership could not be read',
          ),
        );
      final _Cycles cycles = _Cycles(read: _cycle());

      final AppError error = _errorOf(
        await _call(_useCase(cycles, groups: groups)),
      );

      expect(error.kind, ErrorKind.transient);
      expect(cycles.asked, isEmpty);
    });

    test(
      'refuses stored duels whose result disagrees with the points',
      () async {
        final _Cycles cycles = _Cycles(
          read: _cycle(
            meetings: <GroupDuelMeeting>[
              const GroupDuelMeeting(
                first: UserId(_me),
                second: UserId(_friend),
                firstPoints: 9,
                secondPoints: 4,
                result: GroupDuelResult.secondWins,
              ),
            ],
          ),
        );

        final AppError error = _errorOf(await _call(_useCase(cycles)));

        expect(error.kind, ErrorKind.invariant);
        expect(error.code, 'group_duel.result_mismatch');
      },
    );

    test('refuses a duel that names someone outside the roster', () async {
      final _Cycles cycles = _Cycles(
        read: _cycle(
          meetings: <GroupDuelMeeting>[
            const GroupDuelMeeting(
              first: UserId(_me),
              second: UserId(_stranger),
              firstPoints: 3,
              secondPoints: 1,
              result: GroupDuelResult.firstWins,
            ),
          ],
        ),
      );

      final AppError error = _errorOf(await _call(_useCase(cycles)));

      expect(error.kind, ErrorKind.invariant);
      expect(error.code, 'group_duel.not_in_roster');
    });

    test('still shows the standings when the names cannot be read', () async {
      final _Cycles cycles = _Cycles(read: _cycle());
      final InMemoryGroupRepository groups = _groups();
      final GetGroupDuelStandings useCase = GetGroupDuelStandings(
        groups: groups,
        cycles: cycles,
        roster: _FailingNames(groups),
      );

      final GroupDuelStandingsView view = _viewOf(await _call(useCase));

      expect(view.rows, hasLength(4));
      expect(view.rows.first.name, isNull);
      expect(view.rows.first.leaguePoints, 3);
    });

    test('shows the standings without names when no roster is wired', () async {
      final _Cycles cycles = _Cycles(read: _cycle());

      final GroupDuelStandingsView view = _viewOf(
        await _call(_useCase(cycles, withRoster: false)),
      );

      for (final GroupDuelStandingRowView row in view.rows) {
        expect(row.name, isNull);
      }
    });
  });
}

/// A roster whose names cannot be read; every other call goes to [_inner].
final class _FailingNames implements GroupRosterStore {
  _FailingNames(this._inner);

  final GroupRosterStore _inner;

  @override
  Future<Result<Map<String, String>>> memberDisplayNames(
    GroupId groupId,
  ) async => const Result.err(
    AppError.transient('group.names_failed', 'The names could not be read'),
  );

  @override
  Future<Result<bool>> removeMembership(GroupId groupId, UserId userId) =>
      _inner.removeMembership(groupId, userId);

  @override
  Future<Result<bool>> deleteGroup(GroupId groupId) =>
      _inner.deleteGroup(groupId);

  @override
  Future<Result<Set<String>>> memberParticipantIds(
    GroupId groupId,
    SeasonId seasonId,
  ) => _inner.memberParticipantIds(groupId, seasonId);
}
