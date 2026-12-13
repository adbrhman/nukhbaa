import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/index.dart' as page_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _teamA = '51515151-5151-5151-5151-515151515151';
const _teamB = '52525252-5252-5252-5252-525252525252';
const _third = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee';

/// The two reads of a room that is not approved.
final class _Store implements FriendDuelStore {
  _Store(this.room, this.players);

  final FriendDuel room;
  final List<UserId> players;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(List<UserId>.of(players));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// The two reads of a team room's page.
final class _Teams implements FriendDuelTeamStore {
  final List<FriendDuelTeam> teams = <FriendDuelTeam>[];
  final Map<FriendDuelTeamId, List<UserId>> rosters =
      <FriendDuelTeamId, List<UserId>>{};

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(teams);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// A room that is not approved never reaches the sheet.
final class _NoSheets implements FriendDuelSheetReader {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async =>
      // Not const: a UserId overrides ==, so it cannot key a const map.
      Result.ok(<UserId, WeeklyLeagueMemberProfile>{
        const UserId(kOwnerUserId): const WeeklyLeagueMemberProfile(
          displayName: 'Owner',
        ),
        const UserId(kMemberUserId): const WeeklyLeagueMemberProfile(
          displayName: 'Member',
        ),
      });
}

FriendDuel _room({required bool teams}) => FriendDuel.fromStored(
  id: const FriendDuelId(_duelId),
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room',
  size: teams ? 12 : 10,
  status: FriendDuelStatus.gathering,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: null,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
  mode: teams ? FriendDuelMode.teams : FriendDuelMode.individual,
  teamSize: teams ? 6 : null,
);

FriendDuelTeam _team(String id, String leader, String name) =>
    FriendDuelTeam.fromStored(
      id: FriendDuelTeamId(id),
      duelId: const FriendDuelId(_duelId),
      leaderId: UserId(leader),
      name: name,
      slot: null,
      createdAt: DateTime.utc(2026, 12, 11),
    );

/// Falcons (the owner leads, the member plays) and Wolves ([_third] leads).
_Teams _twoTeams({required bool thirdListed}) => _Teams()
  ..teams.add(_team(_teamA, kOwnerUserId, 'Falcons'))
  ..teams.add(_team(_teamB, _third, 'Wolves'))
  ..rosters[const FriendDuelTeamId(_teamA)] = <UserId>[
    const UserId(kOwnerUserId),
    const UserId(kMemberUserId),
  ]
  ..rosters[const FriendDuelTeamId(_teamB)] = <UserId>[
    if (thirdListed) const UserId(_third),
  ];

List<Map<String, Object?>> _maps(Object? raw) => <Map<String, Object?>>[
  for (final Object? item in raw! as List<Object?>)
    item! as Map<String, Object?>,
];

// NKtmd09d2
/// GET `/groups/{id}/duels/{duelId}` over a room the owner has not approved:
/// the owner, the member and [_third] sit in it.
void main() {
  late InMemoryGroupRepository groups;

  setUp(() {
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  Future<Map<String, Object?>> readPage({
    required FriendDuel room,
    FriendDuelTeamStore? teams,
  }) async {
    final root = CompositionRoot.forTesting(
      getFriendDuel: GetFriendDuel(
        store: _Store(room, <UserId>[
          const UserId(kOwnerUserId),
          const UserId(kMemberUserId),
          const UserId(_third),
        ]),
        teams: teams,
        sheets: _NoSheets(),
        groups: groups,
        profiles: _Profiles(),
        clock: FixedClock(DateTime.utc(2026, 12, 13)),
      ),
    );
    final response = await page_route.onRequest(
      wireContext(
        root: root,
        principal: memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
      _duelId,
    );
    expect(response.statusCode, HttpStatus.ok);
    return decodeBody(response);
  }

  group('a team room', () {
    test('sends its teams and the team of each player', () async {
      final page = await readPage(
        room: _room(teams: true),
        teams: _twoTeams(thirdListed: true),
      );

      final duel = page['duel']! as Map<String, Object?>;
      expect(duel['mode'], 'teams');
      expect(duel['team_size'], 6);

      expect(_maps(page['teams']), <Map<String, Object?>>[
        <String, Object?>{
          'schema_version': 1,
          'id': _teamA,
          'name': 'Falcons',
          'leader_id': kOwnerUserId,
        },
        <String, Object?>{
          'schema_version': 1,
          'id': _teamB,
          'name': 'Wolves',
          'leader_id': _third,
        },
      ]);
      final byPlayer = <Object?, Object?>{
        for (final member in _maps(page['members']))
          member['user_id']: member['team_id'],
      };
      expect(byPlayer, <Object?, Object?>{
        kOwnerUserId: _teamA,
        kMemberUserId: _teamA,
        _third: _teamB,
      });
    });

    test('a seated player on no roster is sent without team_id', () async {
      final page = await readPage(
        room: _room(teams: true),
        teams: _twoTeams(thirdListed: false),
      );

      final members = _maps(page['members']);
      final third = members.singleWhere((m) => m['user_id'] == _third);
      expect(third.containsKey('team_id'), isFalse);
      final owner = members.singleWhere((m) => m['user_id'] == kOwnerUserId);
      expect(owner['team_id'], _teamA);
    });
  });

  test('an individual room sends no teams and no team_id', () async {
    final page = await readPage(room: _room(teams: false));

    expect(page['teams'], isEmpty);
    final members = _maps(page['members']);
    expect(members, hasLength(3));
    for (final member in members) {
      expect(member.containsKey('team_id'), isFalse);
    }
  });
}
