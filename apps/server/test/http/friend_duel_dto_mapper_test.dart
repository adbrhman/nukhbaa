import 'dart:convert';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:test/test.dart';

// NKfdl16c
const _me = UserId('a0000000-0000-4000-8000-000000000001');
const _other = UserId('a0000000-0000-4000-8000-000000000002');

final _at = DateTime.utc(2026, 12, 12, 9);
final _kickoff = DateTime.utc(2026, 12, 13, 15);

final _profiles = <UserId, WeeklyLeagueMemberProfile>{
  _me: WeeklyLeagueMemberProfile(displayName: 'Me', avatarUpdatedAt: _at),
  _other: const WeeklyLeagueMemberProfile(displayName: 'Other'),
};

FriendDuel _room(FriendDuelStatus status, {DateTime? deletedAt}) =>
    FriendDuel.fromStored(
      id: const FriendDuelId('d0000000-0000-4000-8000-000000000001'),
      groupId: const GroupId('90000000-0000-4000-8000-000000000001'),
      creatorId: _me,
      name: 'Room',
      size: 10,
      status: status,
      approvedBy: const UserId('f0000000-0000-4000-8000-00000000000f'),
      approvedAt: _at,
      suspendedAt: null,
      deletedAt: deletedAt,
      createdAt: _at,
    );

/// My match of a round: I hold [points], the opponent none and no
/// prediction at all.
H2hMatch _match(int round, {required int points}) => H2hMatch(
  round: round,
  day: DateTime.utc(2026, 12, 12 + round),
  opponentId: _other,
  points: points,
  opponentPoints: 0,
  present: true,
  opponentPresent: false,
  result: points > 0 ? H2hMatchResult.win : H2hMatchResult.draw,
);

FriendDuelRoundView _view(
  int round,
  FriendDuelRoundStatus status, {
  H2hMatch? match,
  bool hidden = false,
}) => FriendDuelRoundView(
  round: round,
  day: DateTime.utc(2026, 12, 12 + round),
  status: status,
  fixtureCount: 6,
  firstKickoff: hidden ? null : _kickoff,
  opponentId: hidden ? null : _other,
  match: match,
  opponentHidden: hidden,
);

void main() {
  test('the sheet names its players, table, rounds and final', () {
    final settled = _match(1, points: 5);
    final sheet = friendDuelSheetToDto(
      FriendDuelReading(
        duel: _room(FriendDuelStatus.finished),
        readerId: _me,
        members: const [_me, _other],
        isMember: true,
        profiles: _profiles,
        placings: [
          H2hPlacing(
            rank: 1,
            standing: H2hStanding(
              userId: _me,
              slot: 0,
              joinedAt: _at,
              won: 1,
              drawn: 0,
              lost: 0,
              pointsFor: 5,
              exactCount: 1,
              presentRounds: 1,
              matches: [settled],
            ),
          ),
        ],
        rounds: [
          _view(1, FriendDuelRoundStatus.settled, match: settled),
          _view(2, FriendDuelRoundStatus.live, match: _match(2, points: 0)),
          _view(3, FriendDuelRoundStatus.upcoming, hidden: true),
        ],
        finalMatch: const FriendDuelFinalView(
          round: 10,
          first: _me,
          second: _other,
          status: FriendDuelRoundStatus.settled,
          decision: FriendDuelFinalDecision(
            winner: _other,
            outcome: FriendDuelFinalOutcome.points,
            bothAbsent: false,
          ),
        ),
        championId: _other,
      ),
    );

    expect(sheet.duel.status, 'finished');
    expect(sheet.duel.memberCount, 2);
    expect(sheet.duel.creatorName, 'Me');
    expect(sheet.duel.championUserId, _other.value);
    expect(sheet.duel.championName, 'Other');
    expect(sheet.members.map((m) => m.isCreator), [true, false]);
    expect(
      sheet.members.first.avatarUrl,
      avatarUrlOf(userId: _me, updatedAt: _at),
    );
    expect(sheet.members.last.avatarUrl, isNull);

    final line = sheet.standings.single;
    expect(line.leaguePoints, 3);
    expect(line.form, ['win']);
    expect(line.isMe, isTrue);

    final [first, live, hidden] = sheet.rounds;
    expect(first.day, '2026-12-13');
    expect(first.fixtureCount, 6);
    expect(first.firstKickoff, _kickoff.toIso8601String());
    expect(first.myPoints, 5);
    expect(first.result, 'win');
    expect(first.opponentAbsent, isTrue);
    // A live round compares points only and says nothing of an absence.
    expect(live.result, 'draw');
    expect(live.opponentAbsent, isFalse);
    expect(hidden.opponentHidden, isTrue);
    expect(hidden.opponentUserId, isNull);
    expect(hidden.opponentName, isNull);
    expect(hidden.result, isNull);

    expect(sheet.finalMatch!.winnerUserId, _other.value);
    expect(sheet.finalMatch!.outcome, 'points');

    final wire = jsonDecode(jsonEncode(sheet.toJson())) as Map<String, Object?>;
    expect(FriendDuelSheetDto.fromJson(wire), sheet);
  });

  test('the sheet names the stored champion, not the final it decides', () {
    final sheet = friendDuelSheetToDto(
      FriendDuelReading(
        duel: _room(FriendDuelStatus.finished),
        readerId: _me,
        members: const [_me, _other],
        isMember: true,
        profiles: _profiles,
        finalMatch: const FriendDuelFinalView(
          round: 10,
          first: _me,
          second: _other,
          status: FriendDuelRoundStatus.settled,
          decision: FriendDuelFinalDecision(
            winner: _other,
            outcome: FriendDuelFinalOutcome.points,
            bothAbsent: false,
          ),
        ),
        championId: _me,
      ),
    );

    expect(sheet.duel.championUserId, _me.value);
    expect(sheet.duel.championName, 'Me');
    expect(sheet.finalMatch!.winnerUserId, _other.value);
  });

  test('a finished room with no stored champion names none', () {
    final sheet = friendDuelSheetToDto(
      FriendDuelReading(
        duel: _room(FriendDuelStatus.finished),
        readerId: _me,
        members: const [_me, _other],
        isMember: true,
        profiles: _profiles,
        finalMatch: const FriendDuelFinalView(
          round: 10,
          first: _me,
          second: _other,
          status: FriendDuelRoundStatus.settled,
          decision: FriendDuelFinalDecision(
            winner: _other,
            outcome: FriendDuelFinalOutcome.points,
            bothAbsent: false,
          ),
        ),
      ),
    );

    expect(sheet.duel.championUserId, isNull);
    expect(sheet.duel.championName, isNull);
  });

  test("a member's list row carries the seat and the stored champion", () {
    final dto = friendDuelListingToDto(
      FriendDuelListing(
        duel: _room(FriendDuelStatus.finished),
        memberCount: 10,
        viewerSeated: true,
        championId: _other,
      ),
      _profiles,
    );

    expect(dto.isMember, isTrue);
    expect(dto.memberCount, 10);
    expect(dto.championName, 'Other');
    expect(dto.approvedAt, _at.toIso8601String());
  });

  // NKtmd09a
  test('a room is sent with its mode and team size', () {
    final dto = friendDuelToDto(
      FriendDuel.fromStored(
        id: const FriendDuelId('d0000000-0000-4000-8000-000000000002'),
        groupId: const GroupId('90000000-0000-4000-8000-000000000001'),
        creatorId: _me,
        name: 'Teams',
        size: 12,
        status: FriendDuelStatus.gathering,
        approvedBy: null,
        approvedAt: null,
        suspendedAt: null,
        deletedAt: null,
        createdAt: _at,
        mode: FriendDuelMode.teams,
        teamSize: 6,
      ),
      memberCount: 0,
      isMember: false,
      profiles: _profiles,
    );

    expect(dto.mode, FriendDuelDto.modeTeams);
    expect(dto.teamSize, 6);

    final single = friendDuelToDto(
      _room(FriendDuelStatus.gathering),
      memberCount: 1,
      isMember: true,
      profiles: _profiles,
    );
    expect(single.mode, FriendDuelDto.modeIndividual);
    expect(single.teamSize, isNull);
  });

  test("an owner's row carries the group and the deletion", () {
    final dto = ownerFriendDuelToDto(
      FriendDuelOverview(
        duel: _room(FriendDuelStatus.running, deletedAt: _kickoff),
        groupName: 'Friends',
        memberCount: 10,
      ),
      const <UserId, WeeklyLeagueMemberProfile>{},
    );

    expect(dto.groupName, 'Friends');
    expect(dto.deletedAt, _kickoff.toIso8601String());
    expect(dto.duel.creatorName, '');
    expect(dto.duel.championUserId, isNull);
    expect(dto.duel.championName, isNull);
  });
}
