import 'package:api_client/src/api_transport.dart';
import 'package:api_client/src/window_query.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

/// Typed client for the Groups (Community) surface of `apps/server`.
///
/// Wraps the ratified routes verbatim — no invented path:
///   * `POST /groups` -> [GroupDto] (`routes/groups/index.dart`).
///   * `GET  /groups/{id}` -> [GroupDto] (`routes/groups/[id]/index.dart`).
///   * `POST /groups/join` -> [GroupMembershipDto] (the join response is a
///     membership, not a group — `routes/groups/join/index.dart`).
///   * `GET  /groups/{id}/members` -> [GroupMembersDto]
///     (`routes/groups/[id]/members/index.dart`).
///   * `GET  /groups/{id}/seasons/{seasonId}/leaderboard` ->
///     [GroupLeaderboardDto]
///     (`routes/groups/[id]/seasons/[seasonId]/leaderboard/index.dart`).
///   * `GET  /groups/{id}/feed` -> [GroupActivityFeedDto]
///   * `PATCH /groups/{id}/system` -> [GroupDto] (sqd10e).
///     (`routes/groups/[id]/feed/index.dart`).
///
/// Every visibility gate (member-only, owner-only for a future rename) lives
/// entirely inside the server use-cases (Security ADR §2) — this client makes
/// no authorization decision; a non-member call is refused identically as
/// `401 group.not_a_member` (no existence oracle, Groups decision #3).
///
/// The whole `/groups` subtree is already behind `bearerAuth`
/// (`routes/groups/_middleware.dart`); an unauthenticated call is refused
/// there with `401`. Every method returns a typed [Result] and never throws.
final class GroupsApi {
  /// Creates the Groups client over the shared [ApiTransport].
  const GroupsApi(this._transport);

  final ApiTransport _transport;

  /// `POST /groups` — creates a new private group owned by the caller.
  ///
  /// [system] is the ranking the group competes in (a `GroupSystem` wire
  /// token): the server reads an absent one as `monthly` and refuses an
  /// unknown one with `group.system_unknown`.
  Future<Result<GroupDto>> createGroup(
    String name, {
    String system = GroupDto.defaultSystem,
  }) {
    return _transport.postObject<GroupDto>(
      '/groups',
      body: {'name': name, 'system': system},
      parse: GroupDto.fromJson,
    );
  }

  /// `GET /me/groups` — lists every group the caller belongs to.
  Future<Result<MyGroupsDto>> myGroups() {
    return _transport.getObject<MyGroupsDto>(
      '/me/groups',
      parse: MyGroupsDto.fromJson,
    );
  }

  /// `GET /groups/{groupId}` — reads the group, visible only to a member.
  Future<Result<GroupDto>> getGroup(String groupId) {
    return _transport.getObject<GroupDto>(
      '/groups/$groupId',
      parse: GroupDto.fromJson,
    );
  }

  /// `POST /groups/join` — joins a private group via its shareable invite
  /// code (the capability). Idempotent: an existing member gets their current
  /// membership back rather than a duplicate or an error.
  Future<Result<GroupMembershipDto>> joinByInvite(String inviteCode) {
    return _transport.postObject<GroupMembershipDto>(
      '/groups/join',
      body: {'invite_code': inviteCode},
      parse: GroupMembershipDto.fromJson,
    );
  }

  /// `GET /groups/{groupId}/members` — the group's roster, joinedAt ascending
  /// (the owner first). Member-only visibility.
  Future<Result<GroupMembersDto>> listMembers(String groupId) {
    return _transport.getObject<GroupMembersDto>(
      '/groups/$groupId/members',
      parse: GroupMembersDto.fromJson,
    );
  }

  /// `GET /groups/{groupId}/seasons/{seasonId}/leaderboard` — the group's
  /// ranked standings for a season, filtered from the same season-standings
  /// projection (no new points source).
  Future<Result<GroupLeaderboardDto>> leaderboard(
    String groupId,
    String seasonId,
  ) {
    return _transport.getObject<GroupLeaderboardDto>(
      '/groups/$groupId/seasons/$seasonId/leaderboard',
      parse: GroupLeaderboardDto.fromJson,
    );
  }

  /// `GET /groups/{id}/seasons/{seasonId}/month-board` -- the friends'
  /// league: the month's board of the group's members, ranked among them,
  /// in the month board's own shape. `Err(authorization, code:
  /// group.not_a_member)` for anyone outside the group.
  ///
  /// With [fromUtc] (inclusive) and [toUtc] (exclusive) it is the group's day
  /// board (sqd07): only the matches kicking off between them are summed. One
  /// bound alone, or an end not after the start, is refused
  /// `leaderboard.invalid_window`.
  Future<Result<FixtureLeaderboardDto>> monthBoard(
    String groupId,
    String seasonId, {
    DateTime? fromUtc,
    DateTime? toUtc,
  }) {
    return _transport.getObject<FixtureLeaderboardDto>(
      '/groups/$groupId/seasons/$seasonId/month-board',
      query: kickoffWindowParams(fromUtc, toUtc),
      parse: FixtureLeaderboardDto.fromJson,
    );
  }

  /// `GET /groups/{id}/week-board/{week}` -- the friends' league of a week:
  /// the week board of the group's members, ranked among them, in the week
  /// board's own shape. [week] is the week's Monday (`YYYY-MM-DD`) or
  /// [LeaderboardsApi.currentWeek]. `Err(authorization, code:
  /// group.not_a_member)` for anyone outside the group; a malformed, a
  /// non-Monday and a not-yet-started week are refused with
  /// `week.start_malformed`, `week.not_monday` and `week.not_started`.
  Future<Result<WeekBoardDto>> weekBoard(String groupId, String week) {
    return _transport.getObject<WeekBoardDto>(
      '/groups/$groupId/week-board/${Uri.encodeComponent(week)}',
      parse: WeekBoardDto.fromJson,
    );
  }

  /// `POST /groups/{groupId}/invitations` -- invites [userId], a player
  /// found by name, to the friends' league: `Ok(true)` when invited now,
  /// `Ok(false)` when invited before. `Err(invariant, code:
  /// group.already_member)` for a player already in it.
  Future<Result<bool>> invite(String groupId, String userId) {
    return _transport.postObject<bool>(
      '/groups/$groupId/invitations',
      body: {'user_id': userId},
      parse: (json) => json['invited'] == true,
    );
  }

  /// `GET /groups/invitees?q=NAME` -- players to invite to a league by
  /// name. The server answers nothing for fewer than two characters and
  /// never lists the caller.
  Future<Result<GroupInviteesDto>> searchInvitees(String query) {
    return _transport.getObject<GroupInviteesDto>(
      '/groups/invitees',
      query: {'q': query.trim()},
      parse: GroupInviteesDto.fromJson,
    );
  }

  /// `GET /groups/invitations` -- the caller's own invitations to friends'
  /// leagues, newest first.
  Future<Result<GroupInvitationsDto>> myInvitations() {
    return _transport.getObject<GroupInvitationsDto>(
      '/groups/invitations',
      parse: GroupInvitationsDto.fromJson,
    );
  }

  /// `POST /groups/invitations/{id}/accept` -- joins the league; answers
  /// the invitation's status.
  Future<Result<String>> acceptInvitation(String invitationId) {
    return _transport.postObject<String>(
      '/groups/invitations/$invitationId/accept',
      body: const <String, Object?>{},
      parse: (json) => (json['status'] as String?) ?? '',
    );
  }

  /// `POST /groups/invitations/{id}/decline` -- says no; answers the
  /// invitation's status.
  Future<Result<String>> declineInvitation(String invitationId) {
    return _transport.postObject<String>(
      '/groups/invitations/$invitationId/decline',
      body: const <String, Object?>{},
      parse: (json) => (json['status'] as String?) ?? '',
    );
  }

  /// `DELETE /groups/{groupId}/members/me` — the caller leaves the league
  /// (audit M-26). The owner is refused `group.owner_cannot_leave`.
  Future<Result<bool>> leaveGroup(String groupId) {
    return _transport.deleteObject<bool>(
      '/groups/${Uri.encodeComponent(groupId)}/members/me',
      parse: (json) => json['left'] == true,
    );
  }

  /// `DELETE /groups/{groupId}/members/{userId}` — the owner removes a
  /// member (audit M-26).
  Future<Result<bool>> removeMember(String groupId, String userId) {
    return _transport.deleteObject<bool>(
      '/groups/${Uri.encodeComponent(groupId)}/members/'
      '${Uri.encodeComponent(userId)}',
      parse: (json) => json['removed'] == true,
    );
  }

  /// `DELETE /groups/{groupId}` — the owner deletes the league (audit M-26).
  Future<Result<bool>> deleteGroup(String groupId) {
    return _transport.deleteObject<bool>(
      '/groups/${Uri.encodeComponent(groupId)}',
      parse: (json) => json['deleted'] == true,
    );
  }

  /// `GET /groups/{groupId}/feed` — the group's activity feed, newest first.
  /// [limit] is an optional cap; the server clamps an untrusted value rather
  /// than rejecting it.
  Future<Result<GroupActivityFeedDto>> feed(String groupId, {int? limit}) {
    return _transport.getObject<GroupActivityFeedDto>(
      '/groups/$groupId/feed',
      query: limit == null ? null : {'limit': '$limit'},
      parse: GroupActivityFeedDto.fromJson,
    );
  }

  // NKsqd08e
  /// `GET /groups/{groupId}/duels-day/{day}` -- the duels of one written day
  /// of a `duels` group, exactly as stored when the day was decided. [day] is
  /// a Riyadh day written `YYYY-MM-DD`.
  ///
  /// A day not written yet, or a group that does not play duels, is a
  /// legitimate `Ok(null)`, never an error. `Err(authorization, code:
  /// group.not_a_member)` for anyone outside the group; a malformed day is
  /// refused `group_duel.day_malformed`.
  Future<Result<GroupDuelDayDto?>> duelsDay(
    String groupId,
    String day, {
    bool upcoming = false, // NKsqd10n5
  }) {
    return _transport.getNullableObject<GroupDuelDayDto>(
      '/groups/$groupId/duels-day/${Uri.encodeComponent(day)}',
      query: upcoming ? const <String, String>{'upcoming': '1'} : null,
      parse: GroupDuelDayDto.fromJson,
    );
  }

  // NKsqd08e
  /// `GET /groups/{groupId}/duels-standings` -- the standings of one cycle of
  /// a `duels` group: league points (3 for a win, 1 for a draw), then wins,
  /// then daily points, counted by the server from the stored results.
  /// [cycleNo] names a cycle; null means the newest.
  ///
  /// A cycle that does not exist is a legitimate `Ok(null)`, never an error.
  /// `Err(authorization, code: group.not_a_member)` for anyone outside the
  /// group; a [cycleNo] below 1 is refused `group_duel.cycle_malformed`.
  Future<Result<GroupDuelStandingsDto?>> duelsStandings(
    String groupId, {
    int? cycleNo,
  }) {
    return _transport.getNullableObject<GroupDuelStandingsDto>(
      '/groups/$groupId/duels-standings',
      query: cycleNo == null ? null : <String, String>{'cycle': '$cycleNo'},
      parse: GroupDuelStandingsDto.fromJson,
    );
  }

  // NKsqd10f
  /// `PATCH /groups/{id}/system` -- change the system a group competes in
  /// (sqd10, docs/handoff/group-system-change-plan.md). **Owner-only** on
  /// the server; this client makes no authorization decision. [system] is
  /// a `GroupSystem` wire token (`monthly`, `weekly`, `daily`, `duels`);
  /// the server refuses an unknown one with `group.system_unknown`, a
  /// duels group leaving duels with `group.system_locked`, and a move to
  /// duels with fewer than six members with `group.duels_needs_six`.
  /// Returns the updated [GroupDto].
  Future<Result<GroupDto>> changeSystem(String groupId, String system) {
    return _transport.patchObject<GroupDto>(
      '/groups/${Uri.encodeComponent(groupId)}/system',
      body: {'system': system},
      parse: GroupDto.fromJson,
    );
  }
}
