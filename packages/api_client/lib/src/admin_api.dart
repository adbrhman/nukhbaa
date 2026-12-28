import 'dart:typed_data';

import 'package:api_client/src/api_error.dart';
import 'package:api_client/src/api_transport.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

/// Typed client for the Admin Panel surface of `apps/server`.
///
/// Wraps the ratified routes verbatim — no invented path:
///   * `GET  /admin/audit` -> [AuditLogDto] (`routes/admin/audit/index.dart`).
///   * `POST /admin/users/{id}/suspend` -> [UserSanctionResultDto]
///     (`routes/admin/users/[id]/suspend/index.dart`).
///   * `POST /admin/users/{id}/reinstate` -> [UserSanctionResultDto]
///     (`routes/admin/users/[id]/reinstate/index.dart`).
///   * `GET  /admin/participants/{id}/ledger` -> [ParticipantEntriesDto]
///     (`routes/admin/participants/[id]/ledger/index.dart`).
///
/// **Admin-only**, enforced entirely inside the server use-cases (Security ADR
/// §2.2/§2.3) — this client makes no authorization decision of its own; a
/// non-admin caller is refused `401 auth.insufficient_role` with no oracle.
///
/// The cross-user ledger read is deliberately narrow (Admin Panel decision
/// OPEN-A #3): a single participant by explicit id, read-only, and the read
/// is itself audited server-side before it is served.
///
/// The whole `/admin` subtree is already behind `bearerAuth`
/// (`routes/admin/_middleware.dart`); an unauthenticated call is refused there
/// with `401`. Every method returns a typed [Result] and never throws.
final class AdminApi {
  /// Creates the Admin client over the shared [ApiTransport].
  const AdminApi(this._transport);

  final ApiTransport _transport;

  /// `GET /admin/audit` — the append-only audit trail, newest first. [limit]
  /// is an optional page cap; the server clamps an untrusted value rather
  /// than rejecting it.
  Future<Result<AuditLogDto>> listAuditLog({int? limit}) {
    return _transport.getObject<AuditLogDto>(
      '/admin/audit',
      query: limit == null ? null : {'limit': '$limit'},
      parse: AuditLogDto.fromJson,
    );
  }

  /// `GET /admin/frame-stats` -- frame smoothness across every device over
  /// the last [days] days (server default 7, at most 30), overall and for
  /// the newest builds (migration 0070).
  Future<Result<AdminFrameStatsDto>> frameStats({int? days}) {
    return _transport.getObject<AdminFrameStatsDto>(
      '/admin/frame-stats',
      query: days == null ? null : {'days': '$days'},
      parse: AdminFrameStatsDto.fromJson,
    );
  }

  /// `GET /admin/retention` -- do players come back (migration 0069): play
  /// per week and players by the week of their first active day, over the
  /// last [weeks] weeks (server default 8, at most 26).
  Future<Result<AdminRetentionDto>> retention({int? weeks}) {
    return _transport.getObject<AdminRetentionDto>(
      '/admin/retention',
      query: weeks == null ? null : {'weeks': '$weeks'},
      parse: AdminRetentionDto.fromJson,
    );
  }

  /// `GET /admin/users` — browse users by an optional display-name or
  /// email-contains [search]; [limit] is an optional page cap, clamped
  /// server-side.
  Future<Result<UserListDto>> listUsers({String? search, int? limit}) {
    final query = <String, String>{
      if (search != null && search.isNotEmpty) 'search': search,
      if (limit != null) 'limit': '$limit',
    };
    return _transport.getObject<UserListDto>(
      '/admin/users',
      query: query.isEmpty ? null : query,
      parse: UserListDto.fromJson,
    );
  }

  /// `GET /admin/user-stats` — the platform-wide user counts: total
  /// registered users plus the active/suspended split, a single server-side
  /// aggregate over EVERY row (never [listUsers]'s bounded browse page).
  Future<Result<UserStatsDto>> userStats() {
    return _transport.getObject<UserStatsDto>(
      '/admin/user-stats',
      parse: UserStatsDto.fromJson,
    );
  }

  /// `POST /admin/users/{userId}/display-name` -- renames a player, with
  /// a mandatory [reason] for the audit trail. A name another player
  /// holds comes back as `identity.display_name_taken`.
  Future<Result<UserSummaryDto>> renameUser(
    String userId, {
    required String displayName,
    required String reason,
  }) {
    return _transport.postObject<UserSummaryDto>(
      '/admin/users/$userId/display-name',
      body: AdminRenameUserRequestDto(
        displayName: displayName,
        reason: reason,
      ).toJson(),
      parse: UserSummaryDto.fromJson,
    );
  }

  /// `POST /admin/fixture-visibility` -- hides [fixtureIds] from the
  /// players ([hidden] true) or shows them again (migration 0098); answers
  /// the fixtures whose state changed.
  Future<Result<FixtureVisibilityResultDto>> setFixturesHidden({
    required List<String> fixtureIds,
    required bool hidden,
  }) {
    return _transport.postObject<FixtureVisibilityResultDto>(
      '/admin/fixture-visibility',
      body: FixtureVisibilityRequestDto(
        fixtureIds: fixtureIds,
        hidden: hidden,
      ).toJson(),
      parse: FixtureVisibilityResultDto.fromJson,
    );
  }

  /// `GET /admin/fixtures/{id}/copies` -- fixture [fixtureId] first, then
  /// the other copies of its match not merged yet (script 95, migration
  /// 0176), each with its predictions, doubles, result and provider link.
  Future<Result<FixtureCopiesDto>> fixtureCopies(String fixtureId) {
    return _transport.getObject<FixtureCopiesDto>(
      '/admin/fixtures/${Uri.encodeComponent(fixtureId)}/copies',
      parse: FixtureCopiesDto.fromJson,
    );
  }

  /// `POST /admin/fixtures/{id}/merge` -- merges [duplicateId], a copy of a
  /// match, into [keptId] ([apply] true), or answers what that would do
  /// ([apply] false). A refusal comes back as
  /// `competition.fixture_merge_refused` with an Arabic message.
  Future<Result<FixtureMergeReportDto>> mergeFixture({
    required String duplicateId,
    required String keptId,
    required bool apply,
  }) {
    return _transport.postObject<FixtureMergeReportDto>(
      '/admin/fixtures/${Uri.encodeComponent(duplicateId)}/merge',
      body: FixtureMergeRequestDto(into: keptId, apply: apply).toJson(),
      parse: FixtureMergeReportDto.fromJson,
    );
  }

  /// `POST /admin/teams` -- adds a club to the team catalog (script 91,
  /// migration 0173): [name] as the admin wrote it, under [leagueId] (none
  /// when `null`). Answers the club added. A club whose name has the same
  /// spelling key is already on file: `football_data.team_exists`, its
  /// Arabic message naming that club.
  Future<Result<TeamDto>> addTeam({required String name, String? leagueId}) {
    return _transport.postObject<TeamDto>(
      '/admin/teams',
      body: <String, Object?>{'name': name, 'league_id': leagueId},
      parse: TeamDto.fromJson,
    );
  }

  /// `POST /admin/leagues` -- adds a league to the league catalog (script
  /// 139, migration 0183): [name] as the admin wrote it. Answers the league
  /// added, continental. A league whose name has the same spelling key is
  /// already on file: `football_data.league_exists`, its Arabic message
  /// naming that league.
  Future<Result<LeagueDto>> addLeague({required String name}) {
    return _transport.postObject<LeagueDto>(
      '/admin/leagues',
      body: <String, Object?>{'name': name},
      parse: LeagueDto.fromJson,
    );
  }

  /// `GET /admin/duplicate-names` -- every display name more than one
  /// account carries, each with those accounts.
  Future<Result<DuplicateNamesDto>> duplicateNames() {
    return _transport.getObject<DuplicateNamesDto>(
      '/admin/duplicate-names',
      parse: DuplicateNamesDto.fromJson,
    );
  }

  /// `GET /admin/shared-devices` -- every phone more than one account was
  /// seen on, with its accounts (script 200).
  Future<Result<SharedDevicesDto>> sharedDevices() {
    return _transport.getObject<SharedDevicesDto>(
      '/admin/shared-devices',
      parse: SharedDevicesDto.fromJson,
    );
  }

  /// `GET /admin/new-players?days=` -- the players who joined in the last
  /// [days] days, newest first (script 202).
  Future<Result<NewPlayersDto>> newPlayers({int days = 7}) {
    return _transport.getObject<NewPlayersDto>(
      '/admin/new-players',
      query: {'days': '$days'},
      parse: NewPlayersDto.fromJson,
    );
  }

  /// `GET /owner/hidden-accounts` -- the accounts the owner admin hid from
  /// every board, the most recently hidden first (script 258). The owner
  /// admin alone: any other admin is refused (`admin.owner_only`).
  Future<Result<HiddenAccountsDto>> hiddenAccounts() {
    return _transport.getObject<HiddenAccountsDto>(
      '/owner/hidden-accounts',
      parse: HiddenAccountsDto.fromJson,
    );
  }

  /// `POST` (hide) or `DELETE` (show again) `/owner/hidden-accounts/{id}`
  /// (script 258): answers whether the account [userId] is now hidden.
  Future<Result<bool>> setAccountHidden(String userId, {required bool hidden}) {
    final String path = '/owner/hidden-accounts/${Uri.encodeComponent(userId)}';
    bool parse(Map<String, Object?> json) => json['hidden'] == true;
    return hidden
        ? _transport.postObject<bool>(
            path,
            body: const <String, Object?>{},
            parse: parse,
          )
        : _transport.deleteObject<bool>(path, parse: parse);
  }

  /// `POST /owner/password-resets/{id}` (script 439): sets a fresh temporary
  /// password for the account [userId] and answers it, once. The owner admin
  /// alone; an owner seat's account is refused (`admin.cannot_reset_owner`).
  Future<Result<OwnerPasswordResetDto>> resetAccountPassword(String userId) {
    return _transport.postObject<OwnerPasswordResetDto>(
      '/owner/password-resets/${Uri.encodeComponent(userId)}',
      body: const <String, Object?>{},
      parse: OwnerPasswordResetDto.fromJson,
    );
  }

  /// `GET /owner/crests` -- every club crest, the switch and the latest
  /// changes (script 265). The owner admin alone.
  Future<Result<AdminCrestsDto>> adminCrests() {
    return _transport.getObject<AdminCrestsDto>(
      '/owner/crests',
      parse: AdminCrestsDto.fromJson,
    );
  }

  /// `POST /owner/crests/{slug}` -- [action] `hide`, `show` or `delete`
  /// on club crest [slug], for [reason]; a delete needs [confirm], the slug
  /// typed. Answers the crest's new status.
  Future<Result<String>> actOnCrest(
    String slug,
    String action, {
    String? reason,
    String? complainant,
    String? confirm,
  }) {
    return _transport.postObject<String>(
      '/owner/crests/${Uri.encodeComponent(slug)}',
      body: <String, Object?>{
        'action': action,
        'reason': ?reason,
        'complainant': ?complainant,
        'confirm': ?confirm,
      },
      parse: (json) => (json['status'] as String?) ?? '',
    );
  }

  /// `PUT /owner/crests` -- turns every club crest on or off, for
  /// [reason] (script 265).
  Future<Result<bool>> setClubCrestsEnabled(
    bool enabled, {
    required String reason,
  }) {
    return _transport.putObject<bool>(
      '/owner/crests',
      body: <String, Object?>{'clubs_enabled': enabled, 'reason': reason},
      parse: (json) => json['clubs_enabled'] == true,
    );
  }

  /// `POST /owner/crests/teams/{teamId}` -- gives team [teamId] a crest
  /// (script 400, route 399b): the raw PNG [bytes], not JSON, which the
  /// server checks again (PNG signature, at most 256 KB). Answers the stored
  /// file's path, `teams/<id>.<8 hex>.png`; the file's address is in
  /// `GET /crests` (`teams`). The owner seat alone.
  Future<Result<String>> uploadTeamCrest(String teamId, List<int> bytes) {
    return _transport.postBytes<String>(
      '/owner/crests/teams/${Uri.encodeComponent(teamId)}',
      bytes: bytes,
      contentType: 'image/png',
      parse: (json) => (json['path'] as String?) ?? '',
    );
  }

  /// `GET /owner/h2h-cup` -- the whole Elite Cup of a month for the owners'
  /// page (script 304): the month's rounds and the three paths with their
  /// qualifiers, stages, pairs, results and titles. [month] (`YYYY-MM-DD`)
  /// picks the month; the latest one holding a cup without it. An owner
  /// seat alone.
  Future<Result<OwnerH2hCupDto>> ownerH2hCup({String? month}) {
    return _transport.getObject<OwnerH2hCupDto>(
      '/owner/h2h-cup',
      query: month == null ? null : <String, String>{'month': month},
      parse: OwnerH2hCupDto.fromJson,
    );
  }

  // NK314_02
  /// `GET /owner/h2h-cup/picks` -- the whole Elite Cup of a month with
  /// EVERY player's picks on every fixture, before it kicks off too
  /// (script 313). Read only; the same shape as the players' board, with
  /// every side revealed. [month] (`YYYY-MM-DD`) picks the month; the
  /// latest one holding a cup without it. An owner seat alone: anyone
  /// else gets the 404 of a path with no route.
  Future<Result<H2hCupBoardDto>> ownerH2hCupPicks({String? month}) {
    return _transport.getObject<H2hCupBoardDto>(
      '/owner/h2h-cup/picks',
      query: month == null ? null : <String, String>{'month': month},
      parse: H2hCupBoardDto.fromJson,
    );
  }

  // NK289_09
  /// `GET /owner/switches` -- the owners' switches, each with its state and
  /// its last change (script 289). An owner seat alone.
  Future<Result<OwnerSwitchesDto>> ownerSwitches() {
    return _transport.getObject<OwnerSwitchesDto>(
      '/owner/switches',
      parse: OwnerSwitchesDto.fromJson,
    );
  }

  /// `PUT /owner/switches/{key}` -- turns the owners' switch [key] on or
  /// off ([on]) for [reason] (script 289). Answers the switch as it now
  /// stands.
  Future<Result<OwnerSwitchDto>> setOwnerSwitch(
    String key, {
    required bool on,
    required String reason,
  }) {
    return _transport.putObject<OwnerSwitchDto>(
      '/owner/switches/${Uri.encodeComponent(key)}',
      body: <String, Object?>{'is_on': on, 'reason': reason},
      parse: OwnerSwitchDto.fromJson,
    );
  }

  // NKrdm08b
  /// The same `PUT` with a share: opens the switch [key] to [percent] of
  /// the players for [reason].
  Future<Result<OwnerSwitchDto>> setOwnerRollout(
    String key, {
    required int percent,
    required String reason,
  }) {
    return _transport.putObject<OwnerSwitchDto>(
      '/owner/switches/${Uri.encodeComponent(key)}',
      body: <String, Object?>{'rollout_percent': percent, 'reason': reason},
      parse: OwnerSwitchDto.fromJson,
    );
  }

  // NK292_09
  /// `GET /owner/mode` -- the app's mode and its last change (script 292).
  /// An owner seat alone.
  Future<Result<AppModeDto>> ownerAppMode() {
    return _transport.getObject<AppModeDto>(
      '/owner/mode',
      parse: AppModeDto.fromJson,
    );
  }

  /// `PUT /owner/mode` -- sets the app's [mode] (`normal`, `read_only` or
  /// `closed`) for [reason] (script 292).
  Future<Result<AppModeDto>> setOwnerAppMode(
    String mode, {
    required String reason,
  }) {
    return _transport.putObject<AppModeDto>(
      '/owner/mode',
      body: <String, Object?>{'mode': mode, 'reason': reason},
      parse: AppModeDto.fromJson,
    );
  }

  // NK300_08
  /// `GET /owner/admin-activity` -- every change an admin made, the newest
  /// first, with his name (script 300). An owner seat alone.
  Future<Result<AdminActivityLogDto>> ownerAdminActivity() {
    return _transport.getObject<AdminActivityLogDto>(
      '/owner/admin-activity',
      parse: AdminActivityLogDto.fromJson,
    );
  }

  // NK346_01
  /// `GET /owner/audit` -- the owners' own log, the newest first: what an
  /// owner seat did on `/owner` and inside the admin tools (script 346).
  /// An owner seat alone: anyone else, and any failure, comes back as an
  /// [Err], never as an empty log.
  Future<Result<OwnerAuditLogDto>> ownerAudit() {
    return _transport.getObject<OwnerAuditLogDto>(
      '/owner/audit',
      parse: OwnerAuditLogDto.fromJson,
    );
  }

  // NK417d_01
  /// `GET /owner/weeks` -- the owners' list of the weekly contest: the
  /// latest twelve weeks, the current one first, each with its standing
  /// champion and podium (script 417d). An owner seat alone: anyone else,
  /// and any failure, comes back as an [Err], never as an empty list.
  Future<Result<OwnerWeeksDto>> ownerWeeks() {
    return _transport.getObject<OwnerWeeksDto>(
      '/owner/weeks',
      parse: OwnerWeeksDto.fromJson,
    );
  }

  /// `GET /owner/weeks/{week}` -- one week as the owner reads it before he
  /// crowns it: its state, its champion and every crowning, its podium and
  /// the top of its board. [week] is the week's Monday, `YYYY-MM-DD`.
  Future<Result<OwnerWeekDetailDto>> ownerWeek(String week) {
    return _transport.getObject<OwnerWeekDetailDto>(
      '/owner/weeks/${Uri.encodeComponent(week)}',
      parse: OwnerWeekDetailDto.fromJson,
    );
  }

  /// `POST /owner/weeks/{week}/crown` -- crowns [userId] champion of the week
  /// that is over and has none yet, for [reason] (1 to 500 characters).
  /// Like the month's, a crowned week is final, and only a player level with
  /// the first of the board may be crowned. Answers the week as it now
  /// stands.
  Future<Result<OwnerWeekDetailDto>> crownOwnerWeek({
    required String week,
    required String userId,
    required String reason,
  }) {
    return _transport.postObject<OwnerWeekDetailDto>(
      '/owner/weeks/${Uri.encodeComponent(week)}/crown',
      body: OwnerWeekCrownDto(userId: userId, reason: reason).toJson(),
      parse: OwnerWeekDetailDto.fromJson,
    );
  }

  /// `POST /owner/weeks/{week}/photos/{userId}` -- sets or replaces the
  /// celebration picture of the champion or of a podium place of [week]
  /// (the image bytes, named by [contentType]). Answers the week as it now
  /// stands.
  Future<Result<OwnerWeekDetailDto>> setOwnerWeekPhoto({
    required String week,
    required String userId,
    required List<int> bytes,
    required String contentType,
  }) {
    final String w = Uri.encodeComponent(week);
    final String u = Uri.encodeComponent(userId);
    return _transport.postBytes<OwnerWeekDetailDto>(
      '/owner/weeks/$w/photos/$u',
      bytes: bytes,
      contentType: contentType,
      parse: OwnerWeekDetailDto.fromJson,
    );
  }

  // NK294_08
  /// `GET /owner/admins` -- every admin, whether each holds an owner seat,
  /// and the latest changes (script 294). An owner seat alone.
  Future<Result<OwnerAdminsDto>> ownerAdmins() {
    return _transport.getObject<OwnerAdminsDto>(
      '/owner/admins',
      parse: OwnerAdminsDto.fromJson,
    );
  }

  /// `POST /owner/admins/{userId}` -- [action] `promote`, `revoke` or
  /// `end_sessions` on the account [userId], for [reason] (script 294).
  /// Answers how many sessions ended.
  Future<Result<int>> actOnAdmin(
    String userId,
    String action, {
    required String reason,
  }) {
    return _transport.postObject<int>(
      '/owner/admins/${Uri.encodeComponent(userId)}',
      body: <String, Object?>{'action': action, 'reason': reason},
      parse: (json) => (json['sessions_ended'] as int?) ?? 0,
    );
  }

  /// `GET /owner/person-links` -- every person the owner admin linked,
  /// each with its accounts, the main one first (script 263). The owner
  /// admin alone; another admin is `admin.owner_only`.
  Future<Result<PersonLinksDto>> personLinks() {
    return _transport.getObject<PersonLinksDto>(
      '/owner/person-links',
      parse: PersonLinksDto.fromJson,
    );
  }

  /// `PUT /owner/person-links/{mainId}` -- [mainId] and [secondId] (none
  /// when null) count, [otherIds] are hidden from every board (script 263).
  Future<Result<bool>> setPerson(
    String mainId, {
    String? secondId,
    required List<String> otherIds,
  }) {
    return _transport.putObject<bool>(
      '/owner/person-links/${Uri.encodeComponent(mainId)}',
      body: SetPersonRequestDto(
        secondId: secondId,
        otherIds: otherIds,
      ).toJson(),
      parse: (json) => json['set'] == true,
    );
  }

  /// `DELETE /owner/person-links/{mainId}` -- unlinks the person, showing
  /// again what the link hid; answers how many accounts were linked.
  Future<Result<int>> unlinkPerson(String mainId) {
    return _transport.deleteObject<int>(
      '/owner/person-links/${Uri.encodeComponent(mainId)}',
      parse: (json) => (json['unlinked'] as int?) ?? 0,
    );
  }

  /// `POST /admin/support/players/{id}/messages` -- support writes first
  /// to the player [playerId], opening his conversation when he never
  /// wrote (script 202).
  Future<Result<SupportMessageDto>> messagePlayer(
    String playerId,
    String body,
  ) {
    return _transport.postObject<SupportMessageDto>(
      '/admin/support/players/${Uri.encodeComponent(playerId)}/messages',
      body: SupportSendDto(body: body).toJson(),
      parse: SupportMessageDto.fromJson,
    );
  }

  /// `GET /admin/errors` -- the error log (migration 0087): the counts of
  /// every list, the errors of [list] (`all`, `new`, `recurring`,
  /// `critical`), and the admins an error can be assigned to. A [code] a
  /// player sent finds its error in every list.
  Future<Result<AdminErrorListDto>> errorLog({
    String list = 'all',
    String? source,
    String? build,
    String? code,
  }) {
    return _transport.getObject<AdminErrorListDto>(
      '/admin/errors',
      query: {
        'list': list,
        if (source != null && source.isNotEmpty) 'source': source,
        if (build != null && build.isNotEmpty) 'build': build,
        if (code != null && code.isNotEmpty) 'code': code,
      },
      parse: AdminErrorListDto.fromJson,
    );
  }

  /// `GET /admin/error-releases` -- how many errors each recent build hit,
  /// and the files most occurrences come from.
  Future<Result<AdminErrorReleasesDto>> errorReleases() {
    return _transport.getObject<AdminErrorReleasesDto>(
      '/admin/error-releases',
      parse: AdminErrorReleasesDto.fromJson,
    );
  }

  /// `GET /admin/result-exceptions` -- the matches the results sync left for
  /// an admin, with why.
  Future<Result<ResultExceptionListDto>> resultExceptions() {
    return _transport.getObject<ResultExceptionListDto>(
      '/admin/result-exceptions',
      parse: ResultExceptionListDto.fromJson,
    );
  }

  /// `GET /admin/errors/{id}` -- one error with its last samples and builds.
  Future<Result<AdminErrorDetailDto>> errorDetail(int id) {
    return _transport.getObject<AdminErrorDetailDto>(
      '/admin/errors/$id',
      parse: AdminErrorDetailDto.fromJson,
    );
  }

  /// `POST /admin/errors/{id}` -- changes the error's status, severity,
  /// assignee or notes (only what [change] carries); recorded in the audit
  /// trail. Answers the error as it now stands.
  Future<Result<AdminErrorDetailDto>> updateError(
    int id,
    AdminErrorUpdateDto change,
  ) {
    return _transport.postObject<AdminErrorDetailDto>(
      '/admin/errors/$id',
      body: change.toJson(),
      parse: AdminErrorDetailDto.fromJson,
    );
  }

  /// `POST /admin/announcements` -- publish one instruction to every active
  /// user. The audience is resolved server-side; the client supplies only the
  /// [title] and [body]. Returns how many inboxes gained the announcement.
  Future<Result<AnnouncementPublishedDto>> publishAnnouncement({
    required String title,
    required String body,
    String? requestId,
  }) {
    return _transport.postObject<AnnouncementPublishedDto>(
      '/admin/announcements',
      body: PublishAnnouncementRequestDto(
        title: title,
        body: body,
        requestId: requestId,
      ).toJson(),
      parse: AnnouncementPublishedDto.fromJson,
    );
  }

  // NK290_12
  /// `GET /admin/announcements/mine` -- the signed-in admin's latest
  /// announcements held for review, and where each stands (script 290).
  Future<Result<AnnouncementRequestsDto>> myAnnouncements() {
    return _transport.getObject<AnnouncementRequestsDto>(
      '/admin/announcements/mine',
      parse: AnnouncementRequestsDto.fromJson,
    );
  }

  /// `GET /owner/announcements` -- the admins' announcements held for an
  /// owner seat, the pending first (script 290). An owner seat alone.
  Future<Result<AnnouncementRequestsDto>> ownerAnnouncements() {
    return _transport.getObject<AnnouncementRequestsDto>(
      '/owner/announcements',
      parse: AnnouncementRequestsDto.fromJson,
    );
  }

  /// `POST /owner/announcements/{id}` -- [publish] the held announcement
  /// [id] to every active player, or reject it (script 290). Answers its
  /// new status.
  Future<Result<String>> decideAnnouncement(
    String id, {
    required bool publish,
  }) {
    return _transport.postObject<String>(
      '/owner/announcements/${Uri.encodeComponent(id)}',
      body: <String, Object?>{'action': publish ? 'publish' : 'reject'},
      parse: (json) => (json['status'] as String?) ?? '',
    );
  }

  /// `POST /admin/users/{userId}/suspend` — suspends a user, with a
  /// mandatory [reason] recorded on the audit trail. Idempotent: re-suspending
  /// an already-suspended user converges and echoes `suspended`.
  Future<Result<UserSanctionResultDto>> suspendUser(
    String userId,
    String reason,
  ) {
    return _transport.postObject<UserSanctionResultDto>(
      '/admin/users/$userId/suspend',
      body: SuspendUserRequestDto(reason: reason).toJson(),
      parse: UserSanctionResultDto.fromJson,
    );
  }

  /// `POST /admin/users/{userId}/reinstate` — reverses a suspension, with a
  /// mandatory [reason] recorded on the audit trail (equally attributable as
  /// the sanction itself).
  Future<Result<UserSanctionResultDto>> reinstateUser(
    String userId,
    String reason,
  ) {
    return _transport.postObject<UserSanctionResultDto>(
      '/admin/users/$userId/reinstate',
      body: SuspendUserRequestDto(reason: reason).toJson(),
      parse: UserSanctionResultDto.fromJson,
    );
  }

  /// `GET /admin/participants/{participantId}/ledger` — a support-read of a
  /// SINGLE participant's ledger by explicit id. [reason] is an optional
  /// justification recorded on the (mandatory) audit entry for this read; the
  /// read itself is always audited server-side regardless of whether one is
  /// supplied.
  Future<Result<ParticipantEntriesDto>> viewParticipantLedger(
    String participantId, {
    String? reason,
  }) {
    return _transport.getObject<ParticipantEntriesDto>(
      '/admin/participants/$participantId/ledger',
      query: reason == null ? null : {'reason': reason},
      parse: ParticipantEntriesDto.fromJson,
    );
  }

  /// `GET /admin/users/{userId}/points?season=` -- one player's points in
  /// one month, every movement with its match named (batch 146b). The read
  /// is audited on the server.
  Future<Result<PlayerMonthPointsDto>> playerPoints(
    String userId, {
    required String seasonId,
  }) {
    return _transport.getObject<PlayerMonthPointsDto>(
      '/admin/users/$userId/points',
      query: {'season': seasonId},
      parse: PlayerMonthPointsDto.fromJson,
    );
  }

  /// `GET /admin/participants/{id}/export?scope=&format=` -- the owner's
  /// one-player export (NK429): the file's bytes. The query rides the
  /// path because [ApiTransport.getBytes] takes no query map.
  Future<Result<Uint8List?>> exportPlayerDetails(
    String userId, {
    required String scope,
    required String format,
    bool byParticipant = false,
    String? month,
  }) => _transport.getBytes(
    '/admin/participants/${Uri.encodeComponent(userId)}'
    '/export?scope=${Uri.encodeQueryComponent(scope)}'
    '&format=${Uri.encodeQueryComponent(format)}'
    '${byParticipant ? '&id_kind=participant' : ''}'
    '${month == null ? '' : '&month=${Uri.encodeQueryComponent(month)}'}',
    // The PDF takes about 35 s to build on the server's 0.2 vCPU, and a
    // second export waits behind the first (tmo10a), so the default 35 s
    // cuts a heavy export off while the server is still working on it.
    timeout: const Duration(seconds: 120),
  );

  /// `POST /admin/participants/{id}/export/jobs?scope=&format=` (tmo10c):
  /// starts the export as a job on the server and answers at once with the
  /// job's id. The query is the one of [exportPlayerDetails].
  Future<Result<String>> startPlayerExport(
    String userId, {
    required String scope,
    required String format,
    bool byParticipant = false,
    String? month,
  }) => _transport.postObject<String>(
    '/admin/participants/${Uri.encodeComponent(userId)}'
    '/export/jobs?scope=${Uri.encodeQueryComponent(scope)}'
    '&format=${Uri.encodeQueryComponent(format)}'
    '${byParticipant ? '&id_kind=participant' : ''}'
    '${month == null ? '' : '&month=${Uri.encodeQueryComponent(month)}'}',
    body: const <String, Object?>{},
    parse: (json) => (json['job_id'] ?? '').toString(),
  );

  /// `GET /admin/participants/{id}/export/jobs/{jobId}` (tmo10c): where the
  /// job stands, in a few bytes.
  Future<Result<PlayerExportJobStatus>> playerExportStatus(
    String userId,
    String jobId,
  ) => _transport.getObject<PlayerExportJobStatus>(
    '/admin/participants/${Uri.encodeComponent(userId)}'
    '/export/jobs/${Uri.encodeComponent(jobId)}',
    parse: PlayerExportJobStatus.fromJson,
  );

  /// `GET /admin/participants/{id}/export/jobs/{jobId}/file` (tmo10c): the
  /// finished file; `Ok(null)` when the server no longer has the job.
  Future<Result<Uint8List?>> playerExportFile(String userId, String jobId) =>
      _transport.getBytes(
        '/admin/participants/${Uri.encodeComponent(userId)}'
        '/export/jobs/${Uri.encodeComponent(jobId)}/file',
        timeout: const Duration(seconds: 60),
      );

  /// The one-player export as a job (tmo10c): starts it, asks every
  /// [pollEvery] whether it is ready, then fetches the file. Same result as
  /// [exportPlayerDetails] (the file's bytes), but no request stays silent
  /// longer than one short answer, so a phone on mobile data no longer
  /// loses the one long request while the server builds the PDF.
  ///
  /// A network failure of the start or of the file fetch is tried again
  /// (the start is safe to repeat: the same ask is the same job on the
  /// server), and so is one of the status questions (up to five in a row).
  /// A job the server reports failed or gone, or one still running after
  /// [giveUpAfter], ends as an error. Never throws.
  Future<Result<Uint8List?>> exportPlayerFile(
    String userId, {
    required String scope,
    required String format,
    bool byParticipant = false,
    String? month,
    Duration pollEvery = const Duration(seconds: 3),
    Duration giveUpAfter = const Duration(minutes: 5),
  }) async {
    final started = await _retrying<String>(
      () => startPlayerExport(
        userId,
        scope: scope,
        format: format,
        byParticipant: byParticipant,
        month: month,
      ),
      pollEvery,
    );
    if (started is Err<String>) return Result.err(started.error);
    final jobId = (started as Ok<String>).value;
    if (jobId.isEmpty) {
      return const Result.err(
        AppError.transient('admin.export_job_missing', 'No export job'),
      );
    }
    final clock = Stopwatch()..start();
    var failedAsks = 0;
    while (clock.elapsed < giveUpAfter) {
      final status = await playerExportStatus(userId, jobId);
      if (status is Err<PlayerExportJobStatus>) {
        failedAsks++;
        if (failedAsks >= 5 || !_isNetworkFailure(status.error)) {
          return Result.err(status.error);
        }
      } else {
        failedAsks = 0;
        final job = (status as Ok<PlayerExportJobStatus>).value;
        switch (job.state) {
          case 'ready':
            return _retrying<Uint8List?>(
              () => playerExportFile(userId, jobId),
              pollEvery,
            );
          case 'failed':
            return Result.err(
              AppError.transient(
                job.code ?? 'admin.export_failed',
                job.message ?? 'The export failed',
              ),
            );
          case 'gone':
            return const Result.err(
              AppError.transient(
                'admin.export_job_gone',
                'The export is no longer on the server',
              ),
            );
        }
      }
      await Future<void>.delayed(pollEvery);
    }
    return const Result.err(
      AppError.transient(
        'admin.export_job_slow',
        'The export is taking too long',
      ),
    );
  }

  static bool _isNetworkFailure(AppError error) =>
      error.code == apiErrorNetworkUnreachable || error.code == apiErrorTimeout;

  // [call] again (up to [attempts] in all, [pause] apart) while it fails on
  // the network; any other answer, good or bad, is final.
  static Future<Result<T>> _retrying<T>(
    Future<Result<T>> Function() call,
    Duration pause, {
    int attempts = 3,
  }) async {
    var result = await call();
    for (var i = 1; i < attempts; i++) {
      if (result is! Err<T> || !_isNetworkFailure(result.error)) return result;
      await Future<void>.delayed(pause);
      result = await call();
    }
    return result;
  }

  /// `GET /admin/fixture-score-counts?fixtures=` -- how many players were
  /// scored on each of [fixtureIds] (at most 200), in one query (batch
  /// 156).
  Future<Result<FixtureScoreCountsDto>> fixtureScoreCounts(
    List<String> fixtureIds,
  ) {
    return _transport.getObject<FixtureScoreCountsDto>(
      '/admin/fixture-score-counts',
      query: {'fixtures': fixtureIds.join(',')},
      parse: FixtureScoreCountsDto.fromJson,
    );
  }

  /// `GET /admin/fixtures/{fixtureId}/scores` — the admin fixture-scores
  /// read: every participant's computed score for a single fixture,
  /// regardless of the admin's own season membership (the per-fixture
  /// sibling of the retired round-level `adminGetRoundScores`, added for
  /// admin investigation of a user's complaint on any fixture).
  Future<Result<FixtureScoresDto>> adminGetFixtureScores(String fixtureId) {
    return _transport.getObject<FixtureScoresDto>(
      '/admin/fixtures/$fixtureId/scores',
      parse: FixtureScoresDto.fromJson,
    );
  }

  /// `GET /admin/fixtures/{fixtureId}/predictions` — every participant's raw
  /// predicted scoreline for a fixture, regardless of season membership
  /// (the per-fixture sibling of the retired round-level
  /// `adminListRoundPredictions`).
  /// [reason] is an optional justification recorded on the (mandatory)
  /// audit entry for this read; the read itself is always audited
  /// server-side regardless of whether one is supplied.
  Future<Result<List<FixturePredictionDto>>> adminListFixturePredictions(
    String fixtureId, {
    String? reason,
  }) {
    return _transport.getList<FixturePredictionDto>(
      '/admin/fixtures/$fixtureId/predictions',
      query: reason == null ? null : {'reason': reason},
      parseElement: FixturePredictionDto.fromJson,
    );
  }

  /// `GET /admin/users/{userId}/fixture-predictions` — read ONLY the selected
  /// user's fixture predictions. Optional [fromUtc]/[toUtc] boundaries are
  /// inclusive/exclusive and are passed as UTC ISO-8601 query parameters.
  Future<Result<AdminUserPredictionHistoryDto>> adminGetUserPredictionHistory(
    String userId, {
    DateTime? fromUtc,
    DateTime? toUtc,
  }) {
    final query = <String, String>{
      if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
      if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
    };
    return _transport.getObject<AdminUserPredictionHistoryDto>(
      '/admin/users/$userId/fixture-predictions',
      query: query.isEmpty ? null : query,
      parse: AdminUserPredictionHistoryDto.fromJson,
    );
  }

  /// `POST /competitions` — creates a competition (command intent
  /// `CreateCompetition`). The route sits outside `/admin/*` (Next-Task
  /// brief), but is admin-authorized entirely inside the use-case, so it is
  /// exposed here alongside every other admin-only client method for
  /// discoverability (Monthly Competitions transition, project-context.md
  /// §9).
  Future<Result<CompetitionDto>> createCompetition({
    required String name,
    required String format,
    required String visibility,
  }) {
    return _transport.postObject<CompetitionDto>(
      '/competitions',
      body: {'name': name, 'format': format, 'visibility': visibility},
      parse: CompetitionDto.fromJson,
    );
  }

  /// `POST /competitions/{competitionId}/seasons` — starts the
  /// calendar-month season under [competitionId] (command intent
  /// `StartSeason`, Phase 7.2). [year]/[month] name the target calendar
  /// month (month is 1-12); the server computes `start_at`/`end_at` and the
  /// `MM/YYYY` label itself — this client never supplies them directly.
  /// Admin-authorized inside the use-case, same placement rationale as
  /// [createCompetition].
  Future<Result<SeasonDto>> startSeason({
    required String competitionId,
    required int year,
    required int month,
  }) {
    return _transport.postObject<SeasonDto>(
      '/competitions/$competitionId/seasons',
      body: {'year': year, 'month': month},
      parse: SeasonDto.fromJson,
    );
  }

  /// `PUT /admin/app/min-build` -- makes the newest published release the
  /// oldest supported Android build ([toLatest]) or clears that (batch
  /// 147); answers the newest build number and the stored minimum.
  Future<Result<AppUpdatePolicyDto>> setMinSupportedBuild({
    required bool toLatest,
  }) {
    return _transport.putObject<AppUpdatePolicyDto>(
      '/admin/app/min-build',
      body: AppUpdatePolicyDto.request(toLatest: toLatest),
      parse: AppUpdatePolicyDto.fromJson,
    );
  }

  /// `PUT /admin/app/min-play-build` -- stores [buildNumber] as the oldest
  /// supported Google Play build, or clears it with null (script 253,
  /// migration 0206), for [reason], which the server keeps with the figure
  /// it replaced; answers the stored minimum. Owner seats only (sec02).
  /// The APK minimum is not touched.
  // NKSEC02E_03
  Future<Result<PlayUpdatePolicyDto>> setMinSupportedPlayBuild(
    int? buildNumber, {
    required String reason,
  }) {
    return _transport.putObject<PlayUpdatePolicyDto>(
      '/admin/app/min-play-build',
      body: PlayUpdatePolicyDto.request(
        buildNumber: buildNumber,
        reason: reason,
      ),
      parse: PlayUpdatePolicyDto.fromJson,
    );
  }

  /// `GET /admin/champions/{seasonId}` -- the crowning preview of a month
  /// (migration 0077): whether it is over, its fixtures without a result,
  /// who is already crowned and the top of its final board.
  Future<Result<ChampionCandidatesDto>> championCandidates(String seasonId) {
    return _transport.getObject<ChampionCandidatesDto>(
      '/admin/champions/$seasonId',
      parse: ChampionCandidatesDto.fromJson,
    );
  }

  /// `POST /admin/champions/{seasonId}` -- crowns one player, or two level
  /// on every tie-break; [force] confirms crowning while some fixture has no
  /// result; [prize] is what the champion wins (migration 0078). Answers the
  /// month's champions.
  Future<Result<MonthChampionsDto>> crownChampions({
    required String seasonId,
    required List<String> userIds,
    bool force = false,
    String? prize,
  }) {
    return _transport.postObject<MonthChampionsDto>(
      '/admin/champions/$seasonId',
      body: CrownChampionsDto(
        userIds: userIds,
        force: force,
        prize: prize,
      ).toJson(),
      parse: MonthChampionsDto.fromJson,
    );
  }

  /// `POST /admin/champions/{seasonId}/photos/{userId}` -- sets or replaces a
  /// champion's celebration picture (the image bytes, named by
  /// [contentType]). Answers the month's champions.
  Future<Result<MonthChampionsDto>> setChampionPhoto({
    required String seasonId,
    required String userId,
    required List<int> bytes,
    required String contentType,
  }) {
    return _transport.postBytes<MonthChampionsDto>(
      '/admin/champions/$seasonId/photos/$userId',
      bytes: bytes,
      contentType: contentType,
      parse: MonthChampionsDto.fromJson,
    );
  }

  /// `POST /admin/cup-champions/{monthStart}/{place}/photo` -- sets or
  /// replaces the picture of the champion of one path of the Elite Cup (the
  /// image bytes, named by [contentType]). Answers the champions of the cup.
  Future<Result<CupChampionsDto>> setCupChampionPhoto({
    required String monthStart,
    required int place,
    required List<int> bytes,
    required String contentType,
  }) {
    return _transport.postBytes<CupChampionsDto>(
      '/admin/cup-champions/$monthStart/$place/photo',
      bytes: bytes,
      contentType: contentType,
      parse: CupChampionsDto.fromJson,
    );
  }

  /// `DELETE /admin/cup-champions/{monthStart}/{place}/photo` -- removes the
  /// picture of that champion. Answers the champions of the cup.
  Future<Result<CupChampionsDto>> removeCupChampionPhoto({
    required String monthStart,
    required int place,
  }) {
    return _transport.deleteObject<CupChampionsDto>(
      '/admin/cup-champions/$monthStart/$place/photo',
      parse: CupChampionsDto.fromJson,
    );
  }

  /// `POST /admin/champions/{seasonId}/podium` -- fixes the podium of a
  /// crowned month (migration 0191): the first two players of its final
  /// board after the champion(s) become the second and third places.
  /// Answers the podium, by place; asked again, the podium already set.
  Future<Result<List<MonthPodiumDto>>> setMonthPodium(String seasonId) {
    return _transport.postObject<List<MonthPodiumDto>>(
      '/admin/champions/$seasonId/podium',
      body: const <String, Object?>{},
      parse: (json) => [
        for (final Object? p in (json['podium'] as List<Object?>?) ?? [])
          if (p is Map<String, Object?>) MonthPodiumDto.fromJson(p),
      ],
    );
  }

  /// `GET /admin/h2h/rounds` -- a month of the head-to-head league
  /// (migration 0100): its draw, its approved rounds and the days that may
  /// be approved next. [day] (`YYYY-MM-DD`) picks the month containing it;
  /// the server's current month without it.
  Future<Result<H2hRoundsOverviewDto>> h2hRounds({String? day}) {
    return _transport.getObject<H2hRoundsOverviewDto>(
      '/admin/h2h/rounds',
      query: day == null ? null : <String, String>{'day': day},
      parse: H2hRoundsOverviewDto.fromJson,
    );
  }

  /// `POST /admin/h2h/rounds` -- approves [day] (`YYYY-MM-DD`) as the next
  /// round of its month. Every rule (the order, the matches of the day,
  /// the nineteen rounds, a day already started) is the server's; a refusal
  /// arrives as an `Err` with its `h2h.*` code.
  Future<Result<H2hRoundDto>> approveH2hRound(String day) {
    return _transport.postObject<H2hRoundDto>(
      '/admin/h2h/rounds',
      body: H2hApproveRoundRequestDto(day: day).toJson(),
      parse: H2hRoundDto.fromJson,
    );
  }

  /// `DELETE /admin/h2h/rounds/{roundId}` -- withdraws the last round of a
  /// month before it starts.
  Future<Result<bool>> withdrawH2hRound(String roundId) {
    return _transport.deleteObject<bool>(
      '/admin/h2h/rounds/${Uri.encodeComponent(roundId)}',
      parse: (json) => json['withdrawn'] == true,
    );
  }

  /// `POST /admin/h2h/pilot` -- draws the hidden pilot month from the users
  /// assigned to the `h2h_pilot` flag. Answers the seats handed out.
  Future<Result<int>> startH2hPilot() {
    return _transport.postObject<int>(
      '/admin/h2h/pilot',
      body: const <String, Object?>{},
      parse: (json) => H2hPilotStartedDto.fromJson(json).seated,
    );
  }

  /// `GET /admin/h2h/groups` -- every group of a head-to-head month with its
  /// table, zones and empty seats. [day] (`YYYY-MM-DD`) picks the month
  /// containing it; the server's current month without it.
  Future<Result<H2hAdminGroupsDto>> h2hGroups({String? day}) {
    return _transport.getObject<H2hAdminGroupsDto>(
      '/admin/h2h/groups',
      query: day == null ? null : <String, String>{'day': day},
      parse: H2hAdminGroupsDto.fromJson,
    );
  }

  /// `GET /admin/h2h/groups/{leagueId}/rounds/{round}` -- every match of a
  /// round in one group: names and stored points only.
  Future<Result<H2hGroupRoundDto>> h2hGroupRound({
    required String leagueId,
    required int round,
    String? day,
  }) {
    return _transport.getObject<H2hGroupRoundDto>(
      '/admin/h2h/groups/${Uri.encodeComponent(leagueId)}/rounds/$round',
      query: day == null ? null : <String, String>{'day': day},
      parse: H2hGroupRoundDto.fromJson,
    );
  }

  /// `GET /admin/h2h/players/{userId}` -- a player's head-to-head month as
  /// they see it; their own table line is the one marked `is_me`.
  Future<Result<MyH2hLeagueDto>> h2hPlayer(String userId) {
    return _transport.getObject<MyH2hLeagueDto>(
      '/admin/h2h/players/${Uri.encodeComponent(userId)}',
      parse: MyH2hLeagueDto.fromJson,
    );
  }

  /// `GET /admin/h2h/controls` -- the settings, the month's days from today
  /// on and the latest lines of the admin log.
  Future<Result<H2hControlsDto>> h2hControls({String? day}) {
    return _transport.getObject<H2hControlsDto>(
      '/admin/h2h/controls',
      query: day == null ? null : <String, String>{'day': day},
      parse: H2hControlsDto.fromJson,
    );
  }

  /// `PUT /admin/h2h/settings` -- replaces the settings; the server checks
  /// every bound and answers the settings as stored.
  Future<Result<H2hSettingsDto>> saveH2hSettings(
    H2hSettingsRequestDto request,
  ) {
    return _transport.putObject<H2hSettingsDto>(
      '/admin/h2h/settings',
      body: request.toJson(),
      parse: H2hSettingsDto.fromJson,
    );
  }

  /// `POST /admin/h2h/exclusions` -- keeps [day] (`YYYY-MM-DD`) from
  /// automatic approval, or lifts that. Answers whether anything changed.
  Future<Result<bool>> setH2hDayExcluded({
    required String day,
    required bool excluded,
  }) {
    return _transport.postObject<bool>(
      '/admin/h2h/exclusions',
      body: H2hDayExclusionRequestDto(day: day, excluded: excluded).toJson(),
      parse: (json) => json['changed'] == true,
    );
  }

  /// `POST /admin/h2h/seats` -- seats a player late in an empty seat of a
  /// group. Every check (the month, the group, the seat, the player) is
  /// the server's; a refusal arrives as an `Err` with its `h2h.*` code.
  Future<Result<bool>> addH2hSeat(H2hSeatRequestDto request) {
    return _transport.postObject<bool>(
      '/admin/h2h/seats',
      body: request.toJson(),
      parse: (json) => json['seated'] == true,
    );
  }

  /// `GET /admin/h2h/report` -- how a month went: its draw, seats, groups
  /// and closing.
  Future<Result<H2hMonthReportDto>> h2hReport({String? day}) {
    return _transport.getObject<H2hMonthReportDto>(
      '/admin/h2h/report',
      query: day == null ? null : <String, String>{'day': day},
      parse: H2hMonthReportDto.fromJson,
    );
  }

  /// `POST /admin/h2h/jobs` -- runs the league's jobs now, as the scheduler
  /// does every five minutes. Answers what they did.
  Future<Result<H2hJobsRunDto>> runH2hJobs() {
    return _transport.postObject<H2hJobsRunDto>(
      '/admin/h2h/jobs',
      body: const <String, Object?>{},
      parse: H2hJobsRunDto.fromJson,
    );
  }

  /// `GET /admin/support/conversations` -- the support inbox (migration
  /// 0187, script 167): conversations by their last message, newest first.
  /// [filter] is `all`, `unread`, `open` or `closed`; [search] part of the
  /// player's name.
  Future<Result<SupportInboxDto>> supportInbox({
    String filter = 'all',
    String search = '',
  }) {
    return _transport.getObject<SupportInboxDto>(
      '/admin/support/conversations',
      query: <String, String>{
        'filter': filter,
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
      parse: SupportInboxDto.fromJson,
    );
  }

  /// `GET /admin/support/conversations/{id}` -- one conversation's line and
  /// its newest page, or the page before the message id [before].
  Future<Result<SupportConversationPageDto>> supportConversation(
    String id, {
    int? before,
  }) {
    return _transport.getObject<SupportConversationPageDto>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}',
      query: before == null ? null : <String, String>{'before': '$before'},
      parse: SupportConversationPageDto.fromJson,
    );
  }

  /// `POST /admin/support/conversations/{id}/messages` -- answers the
  /// player as "دعم نُخبة"; answers the message as stored.
  Future<Result<SupportMessageDto>> replySupport(String id, String body) {
    return _transport.postObject<SupportMessageDto>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}/messages',
      body: SupportSendDto(body: body).toJson(),
      parse: SupportMessageDto.fromJson,
    );
  }

  /// `POST /admin/support/conversations/{id}/predictions` -- reads the
  /// conversation's player's predictions of the matches not yet started,
  /// for [reason] (script 261): the one reading of a prediction before its
  /// kickoff. Audited, and the player is told in the conversation by the
  /// answer's `notice`. A blank reason is `support.peek_reason_invalid`.
  Future<Result<SupportPredictionsPeekDto>> peekSupportPredictions(
    String id, {
    required String reason,
  }) {
    return _transport.postObject<SupportPredictionsPeekDto>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}/predictions',
      body: <String, Object?>{'reason': reason},
      parse: SupportPredictionsPeekDto.fromJson,
    );
  }

  /// `POST /admin/support/conversations/{id}/images` -- answers with a
  /// picture (migration 0188): the raw [bytes] under [contentType].
  Future<Result<SupportMessageDto>> replySupportImage(
    String id,
    List<int> bytes, {
    required String contentType,
  }) {
    return _transport.postBytes<SupportMessageDto>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}/images',
      bytes: bytes,
      contentType: contentType,
      parse: SupportMessageDto.fromJson,
    );
  }

  /// `GET /admin/support/conversations/{id}/messages/{messageId}/image` --
  /// a picture of that conversation; `Ok(null)` when there is none.
  Future<Result<Uint8List?>> supportImage(String id, int messageId) =>
      _transport.getBytes(
        '/admin/support/conversations/${Uri.encodeComponent(id)}'
        '/messages/$messageId/image',
      );

  /// `POST /admin/support/conversations/{id}/read` -- the player's messages
  /// were read; answers how many were marked.
  Future<Result<int>> markSupportRead(String id) {
    return _transport.postObject<int>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}/read',
      body: const <String, Object?>{},
      parse: (json) => SupportCountDto.fromJson(json).count,
    );
  }

  /// `PATCH /admin/support/conversations/{id}` -- [status] `open`,
  /// `closed` or `archived`.
  Future<Result<String>> setSupportStatus(String id, String status) {
    return _transport.patchObject<String>(
      '/admin/support/conversations/${Uri.encodeComponent(id)}',
      body: SupportStatusDto(status: status).toJson(),
      parse: (json) => SupportStatusDto.fromJson(json).status,
    );
  }

  // NK452b
  /// `GET /owner/h2h-points` -- the moved players of [month] (`YYYY-MM-01`)
  /// and the points the owner added to them. Owner only.
  Future<Result<H2hOwnerPointsDto>> ownerH2hPoints({required String month}) {
    return _transport.getObject<H2hOwnerPointsDto>(
      '/owner/h2h-points',
      query: <String, String>{'month': month},
      parse: H2hOwnerPointsDto.fromJson,
    );
  }

  /// `POST /owner/h2h-points` -- adds [points] league points to [userId] in
  /// [month] for [reason]. Owner only.
  Future<Result<bool>> addOwnerH2hPoints({
    required String month,
    required String userId,
    required int points,
    required String reason,
  }) {
    return _transport.postObject<bool>(
      '/owner/h2h-points',
      body: H2hOwnerPointsRequestDto(
        month: month,
        userId: userId,
        points: points,
        reason: reason,
      ).toJson(),
      parse: (json) => json['added'] == true,
    );
  }

  /// `POST /admin/h2h/extra-groups` -- adds [groups] groups (1..10) to
  /// the month open now, from the players waiting for a seat, most
  /// days of predictions first, twenty to a group.
  Future<Result<H2hGroupsAddedDto>> addH2hGroups({required int groups}) {
    return _transport.postObject<H2hGroupsAddedDto>(
      '/admin/h2h/extra-groups',
      body: H2hAddGroupsRequestDto(groups: groups).toJson(),
      parse: H2hGroupsAddedDto.fromJson,
    );
  }

  /// `GET /admin/h2h/absence` -- relegation for absence this month (NK183,
  /// migration 0189): the rounds and which count, the elite players absent
  /// from the latest counted rounds, the next substitutes, and every swap.
  Future<Result<H2hAbsenceViewDto>> h2hAbsence() {
    return _transport.getObject<H2hAbsenceViewDto>(
      '/admin/h2h/absence',
      parse: H2hAbsenceViewDto.fromJson,
    );
  }

  /// `GET /admin/h2h/inactive` -- NK388: the group of the absent and the
  /// registered who never predicted, the absent first, each with its days.
  Future<Result<H2hInactiveListDto>> h2hInactive() {
    return _transport.getObject<H2hInactiveListDto>(
      '/admin/h2h/inactive',
      parse: H2hInactiveListDto.fromJson,
    );
  }

  /// `POST /admin/h2h/relegations` -- relegates the elite player [userId]
  /// by hand for [reason], from the next round not started, with the
  /// substitute the rules take. Answers the round the swap starts from.
  Future<Result<int>> relegateH2hPlayer({
    required String userId,
    required String reason,
  }) {
    return _transport.postObject<int>(
      '/admin/h2h/relegations',
      body: H2hRelegationRequestDto(userId: userId, reason: reason).toJson(),
      parse: (json) => (json['from_round'] as int?) ?? 0,
    );
  }

  /// `POST /admin/h2h/excusals` -- takes the round [roundId] out of the
  /// absence count for [reason]. Answers whether anything changed.
  Future<Result<bool>> excuseH2hRound({
    required String roundId,
    required String reason,
  }) {
    return _transport.postObject<bool>(
      '/admin/h2h/excusals',
      body: H2hExcusalRequestDto(roundId: roundId, reason: reason).toJson(),
      parse: (json) => json['changed'] == true,
    );
  }
}

/// Where an export job stands (tmo10c): [state] is `running`, `ready`,
/// `failed` or `gone`; a failed job carries the server's [code] and
/// [message].
final class PlayerExportJobStatus {
  const PlayerExportJobStatus({required this.state, this.code, this.message});

  factory PlayerExportJobStatus.fromJson(Map<String, Object?> json) =>
      PlayerExportJobStatus(
        state: (json['status'] ?? 'running').toString(),
        code: json['code']?.toString(),
        message: json['message']?.toString(),
      );

  final String state;
  final String? code;
  final String? message;
}
