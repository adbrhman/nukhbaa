import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fakes.dart' show userPrincipal;
import 'fakes.dart' show InMemoryGroupRepository;

const _group = '11111111-1111-1111-1111-111111111111';
const _weekFixture = '33333333-3333-3333-3333-333333333333';
const _priorFixture = '34444444-3333-3333-3333-333333333333';
const _me = '41111111-1111-1111-1111-111111111111';
const _friend = '42222222-1111-1111-1111-111111111111';
const _stranger = '43333333-1111-1111-1111-111111111111';
const _idle = '44444444-1111-1111-1111-111111111111';
const _pMe = '51111111-1111-1111-1111-111111111111';
const _pFriend = '52222222-1111-1111-1111-111111111111';
const _pStranger = '53333333-1111-1111-1111-111111111111';
const _pIdle = '54444444-1111-1111-1111-111111111111';

/// A Thursday of the week that starts on Monday 2026-12-07.
final DateTime _now = DateTime.utc(2026, 12, 10, 12);
const String _monday = '2026-12-07';

WeekPlayerTotals _line(
  String user,
  String participant,
  int points, {
  int exact = 0,
}) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: 5,
              exactCount: exact,
              decidedCount: 5,
            )
            as Ok<WeekPlayerTotals>)
        .value;

/// The week's fixture for the week's own span, another for any other span
/// (the tie-break span), or none at all.
final class _Fixtures implements WeekFixtureReader {
  _Fixtures({this.none = false});

  final bool none;

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    if (none) return const Result.ok(<FixtureRef>[]);
    final WeekWindow week =
        (WeekWindow.tryParse(_monday) as Ok<WeekWindow>).value;
    return Result.ok(<FixtureRef>[
      FixtureRef(fromAt == week.startAt ? _weekFixture : _priorFixture),
    ]);
  }
}

final class _Totals implements WeekTotalsReader {
  _Totals({List<WeekPlayerTotals>? week, List<WeekPlayerTotals>? prior})
    : week =
          week ??
          <WeekPlayerTotals>[
            _line(_stranger, _pStranger, 30, exact: 3),
            _line(_friend, _pFriend, 9, exact: 2),
            _line(_me, _pMe, 6, exact: 1),
          ],
      prior = prior ?? const <WeekPlayerTotals>[];

  final List<WeekPlayerTotals> week;
  final List<WeekPlayerTotals> prior;
  int calls = 0;

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    calls++;
    return Result.ok(fixtures.single.value == _weekFixture ? week : prior);
  }
}

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({
    for (final ParticipantId id in ids)
      id.value: switch (id.value) {
        _pMe => 'Me',
        _pFriend => 'Friend',
        _ => 'Other',
      },
  });

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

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
  ..seedMembership(_member('63333333-1111-1111-1111-111111111111', _idle));

GetGroupWeekBoard _useCase({_Fixtures? fixtures, _Totals? totals}) =>
    GetGroupWeekBoard(
      groups: _groups(),
      weekFixtureReader: fixtures ?? _Fixtures(),
      weekTotalsReader: totals ?? _Totals(),
      participantReader: _Participants(),
    );

List<(int, String, int)> _rows(WeekBoard board) => [
  for (final WeekBoardEntry e in board.entries)
    (e.rank, e.userId.value, e.points),
];

void main() {
  test('the members only, ranked among themselves', () async {
    final result = await _useCase()(
      principal: userPrincipal(_me),
      groupId: _group,
      now: _now,
      start: _monday,
    );

    final WeekBoard board = (result as Ok<WeekBoard>).value;
    expect(_rows(board), [(1, _friend, 9), (2, _me, 6)]);
    expect([for (final e in board.entries) e.displayName], ['Friend', 'Me']);
    expect(board.window.key, _monday);
  });

  test('a member nobody scored in the week is not on the board', () async {
    final result = await _useCase()(
      principal: userPrincipal(_idle),
      groupId: _group,
      now: _now,
      start: _monday,
    );

    final WeekBoard board = (result as Ok<WeekBoard>).value;
    expect(board.entries.any((e) => e.participantId.value == _pIdle), isFalse);
    expect(board.size, 2);
  });

  test('the order agrees with the week board of everyone', () async {
    final fixtures = _Fixtures();
    final totals = _Totals();
    final everyone = await WeekFinalBoard(
      weekFixtureReader: fixtures,
      weekTotalsReader: totals,
      participantReader: _Participants(),
    ).board((WeekWindow.tryParse(_monday) as Ok<WeekWindow>).value);
    final group = await _useCase(fixtures: fixtures, totals: totals)(
      principal: userPrincipal(_me),
      groupId: _group,
      now: _now,
      start: _monday,
    );

    final List<String> everyoneOrder = [
      for (final e in (everyone as Ok<WeekBoard>).value.entries)
        if (e.userId.value != _stranger) e.userId.value,
    ];
    expect([
      for (final e in (group as Ok<WeekBoard>).value.entries) e.userId.value,
    ], everyoneOrder);
  });

  test('level on the week, the points before it break the tie', () async {
    final totals = _Totals(
      week: [
        _line(_friend, _pFriend, 6, exact: 1),
        _line(_me, _pMe, 6, exact: 1),
      ],
      prior: [_line(_friend, _pFriend, 10), _line(_me, _pMe, 50)],
    );

    final result = await _useCase(totals: totals)(
      principal: userPrincipal(_me),
      groupId: _group,
      now: _now,
      start: _monday,
    );

    expect(_rows((result as Ok<WeekBoard>).value), [
      (1, _me, 6),
      (2, _friend, 6),
    ]);
  });

  test('without a start it is the week that holds now', () async {
    final result = await _useCase()(
      principal: userPrincipal(_me),
      groupId: _group,
      now: _now,
    );

    expect((result as Ok<WeekBoard>).value.window.key, _monday);
  });

  test('a week with no fixtures is an empty board, no sums read', () async {
    final totals = _Totals();
    final result = await _useCase(
      fixtures: _Fixtures(none: true),
      totals: totals,
    )(principal: userPrincipal(_me), groupId: _group, now: _now);

    expect((result as Ok<WeekBoard>).value.entries, isEmpty);
    expect(totals.calls, 0);
  });

  test('someone outside the group is refused, a missing group alike', () async {
    final stranger = await _useCase()(
      principal: userPrincipal(_stranger),
      groupId: _group,
      now: _now,
    );
    final missing = await _useCase()(
      principal: userPrincipal(_me),
      groupId: '99999999-9999-9999-9999-999999999999',
      now: _now,
    );

    expect((stranger as Err<WeekBoard>).error.code, 'group.not_a_member');
    expect((missing as Err<WeekBoard>).error.code, 'group.not_a_member');
  });

  test('a bad group id or a bad week is refused', () async {
    Future<String> codeOf(String group, String start) async {
      final result = await _useCase()(
        principal: userPrincipal(_me),
        groupId: group,
        now: _now,
        start: start,
      );
      return (result as Err<WeekBoard>).error.code;
    }

    expect(await codeOf('not-a-uuid', _monday), isNotEmpty);
    expect(await codeOf(_group, 'soon'), 'week.start_malformed');
    expect(await codeOf(_group, '2026-12-08'), 'week.not_monday');
    expect(await codeOf(_group, '2026-12-21'), 'week.not_started');
  });
}
