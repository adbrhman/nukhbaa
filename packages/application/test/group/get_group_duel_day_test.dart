import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fakes.dart' show userPrincipal;
import 'fakes.dart' show InMemoryGroupRepository;

// NKsqd08c3c
const String _group = '11111111-1111-1111-1111-111111111111';
const String _me = '41111111-1111-1111-1111-111111111111';
const String _friend = '42222222-1111-1111-1111-111111111111';
const String _third = '43333333-1111-1111-1111-111111111111';
const String _left = '44444444-1111-1111-1111-111111111111';
const String _stranger = '45555555-1111-1111-1111-111111111111';

/// Riyadh day 2026-12-10, as a UTC midnight carrying the date.
final DateTime _day = DateTime.utc(2026, 12, 10);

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

/// A settled day: me against the friend, the third member resting, and a
/// member who has since left the group against nobody listed here.
GroupDuelDayRead _settled() => GroupDuelDayRead(
  groupId: const GroupId(_group),
  cycleNo: 2,
  rosterSize: 5,
  day: _day,
  status: GroupDuelDayStatus.settled,
  dayNo: 3,
  resting: UserId(_third),
  pairs: <GroupDuelDayPair>[
    GroupDuelDayPair(
      first: UserId(_me),
      second: UserId(_friend),
      firstPoints: 9,
      secondPoints: 4,
      result: GroupDuelResult.firstWins,
    ),
    GroupDuelDayPair(
      first: UserId(_left),
      second: UserId(_stranger),
      firstPoints: 5,
      secondPoints: 5,
      result: GroupDuelResult.draw,
    ),
  ],
);

GroupDuelDayRead _cancelled() => GroupDuelDayRead(
  groupId: const GroupId(_group),
  cycleNo: 2,
  rosterSize: 5,
  day: _day,
  status: GroupDuelDayStatus.cancelled,
);

final class _Days implements GroupDuelDayReader {
  _Days({this.read, this.failure});

  final GroupDuelDayRead? read;
  final AppError? failure;
  final List<DateTime> asked = <DateTime>[];

  @override
  Future<Result<GroupDuelDayRead?>> dayOf({
    required GroupId groupId,
    required DateTime day,
  }) async {
    asked.add(day);
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(read);
  }
}

GetGroupDuelDay _useCase(
  _Days days, {
  InMemoryGroupRepository? groups,
  bool withRoster = true,
}) {
  final InMemoryGroupRepository repository = groups ?? _groups();
  return GetGroupDuelDay(
    groups: repository,
    days: days,
    roster: withRoster ? repository : null,
  );
}

Future<Result<GroupDuelDayView?>> _call(
  GetGroupDuelDay useCase, {
  String user = _me,
  String group = _group,
  String day = '2026-12-10',
}) => useCase(principal: userPrincipal(user), groupId: group, day: day);

AppError _errorOf(Result<GroupDuelDayView?> result) {
  expect(result, isA<Err<GroupDuelDayView?>>());
  return (result as Err<GroupDuelDayView?>).error;
}

GroupDuelDayView _viewOf(Result<GroupDuelDayView?> result) {
  expect(result, isA<Ok<GroupDuelDayView?>>());
  final GroupDuelDayView? view = (result as Ok<GroupDuelDayView?>).value;
  expect(view, isNotNull);
  return view!;
}

void main() {
  group('GetGroupDuelDay', () {
    test(
      'gives a member the duels of the day with the stored points',
      () async {
        final _Days days = _Days(read: _settled());

        final GroupDuelDayView view = _viewOf(await _call(_useCase(days)));

        expect(view.status, GroupDuelDayStatus.settled);
        expect(view.cycleNo, 2);
        expect(view.rosterSize, 5);
        expect(view.dayNo, 3);
        expect(view.duels, hasLength(2));
        final GroupDuelDayDuelView first = view.duels.first;
        expect(first.first.value, _me);
        expect(first.second.value, _friend);
        expect(first.firstName, 'Me');
        expect(first.secondName, 'Friend');
        expect(first.firstPoints + first.secondPoints, 13);
        expect(first.result, GroupDuelResult.firstWins);
      },
    );

    test('returns the stored result of a draw as it was written', () async {
      final _Days days = _Days(read: _settled());

      final GroupDuelDayView view = _viewOf(await _call(_useCase(days)));

      expect(view.duels.last.firstPoints, view.duels.last.secondPoints);
      expect(view.duels.last.result, GroupDuelResult.draw);
    });

    test('names the resting member of an odd roster', () async {
      final _Days days = _Days(read: _settled());

      final GroupDuelDayView view = _viewOf(await _call(_useCase(days)));

      expect(view.resting?.value, _third);
      expect(view.restingName, 'Third');
    });

    test('keeps the duel of a member who left, without a name', () async {
      final _Days days = _Days(read: _settled());

      final GroupDuelDayView view = _viewOf(await _call(_useCase(days)));

      expect(view.duels.last.first.value, _left);
      expect(view.duels.last.firstName, isNull);
      expect(view.duels.last.secondName, isNull);
    });

    test('shows a cancelled day with no duels and no number', () async {
      final _Days days = _Days(read: _cancelled());

      final GroupDuelDayView view = _viewOf(await _call(_useCase(days)));

      expect(view.status, GroupDuelDayStatus.cancelled);
      expect(view.dayNo, isNull);
      expect(view.resting, isNull);
      expect(view.duels, isEmpty);
    });

    test('is Ok(null) for a day that was not written', () async {
      final Result<GroupDuelDayView?> result = await _call(_useCase(_Days()));

      expect(result, isA<Ok<GroupDuelDayView?>>());
      expect((result as Ok<GroupDuelDayView?>).value, isNull);
    });

    test('asks the reader for the Riyadh day as a UTC midnight', () async {
      final _Days days = _Days(read: _settled());

      await _call(_useCase(days));

      expect(days.asked, <DateTime>[_day]);
    });

    test('refuses a non-member as not_a_member', () async {
      final _Days days = _Days(read: _settled());

      final AppError error = _errorOf(
        await _call(_useCase(days), user: _stranger),
      );

      expect(error.kind, ErrorKind.authorization);
      expect(error.code, 'group.not_a_member');
      expect(days.asked, isEmpty);
    });

    test('gives the same answer for a group that does not exist', () async {
      final _Days days = _Days(read: _settled());

      final AppError error = _errorOf(
        await _call(
          _useCase(days),
          group: '99999999-9999-9999-9999-999999999999',
        ),
      );

      expect(error.kind, ErrorKind.authorization);
      expect(error.code, 'group.not_a_member');
      expect(days.asked, isEmpty);
    });

    test('refuses a malformed group id', () async {
      final _Days days = _Days(read: _settled());

      final AppError error = _errorOf(
        await _call(_useCase(days), group: 'not-a-group'),
      );

      expect(error.kind, ErrorKind.validation);
      expect(error.code, 'group.group_id_malformed');
      expect(days.asked, isEmpty);
    });

    test('refuses a day that is not a real YYYY-MM-DD date', () async {
      final _Days days = _Days(read: _settled());

      for (final String bad in <String>[
        '',
        '2026-12-1',
        '10-12-2026',
        '2026-13-01',
        '2026-02-30',
        '2026-12-10T00:00:00Z',
      ]) {
        final AppError error = _errorOf(await _call(_useCase(days), day: bad));
        expect(error.kind, ErrorKind.validation, reason: bad);
        expect(error.code, 'group_duel.day_malformed', reason: bad);
      }
      expect(days.asked, isEmpty);
    });

    test('passes a failed day read on as transient', () async {
      final _Days days = _Days(
        failure: const AppError.transient(
          'group_duel.day_unreadable',
          'The group duel day could not be read',
        ),
      );

      final AppError error = _errorOf(await _call(_useCase(days)));

      expect(error.kind, ErrorKind.transient);
      expect(error.code, 'group_duel.day_unreadable');
    });

    test('passes a failed membership read on', () async {
      final InMemoryGroupRepository groups = _groups()
        ..failNextWith(
          const AppError.transient(
            'group.read_failed',
            'The membership could not be read',
          ),
        );
      final _Days days = _Days(read: _settled());

      final AppError error = _errorOf(
        await _call(_useCase(days, groups: groups)),
      );

      expect(error.kind, ErrorKind.transient);
      expect(days.asked, isEmpty);
    });

    test('still shows the day when the names cannot be read', () async {
      final _Days days = _Days(read: _settled());
      final InMemoryGroupRepository groups = _groups();
      final GetGroupDuelDay useCase = GetGroupDuelDay(
        groups: groups,
        days: days,
        roster: _FailingNames(groups),
      );

      final GroupDuelDayView view = _viewOf(await _call(useCase));

      expect(view.duels, hasLength(2));
      expect(view.duels.first.firstName, isNull);
      expect(view.duels.first.firstPoints, 9);
    });

    test('shows the day without names when no roster is wired', () async {
      final _Days days = _Days(read: _settled());

      final GroupDuelDayView view = _viewOf(
        await _call(_useCase(days, withRoster: false)),
      );

      expect(view.duels.first.firstName, isNull);
      expect(view.restingName, isNull);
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
