/// Admin use-cases that read the head-to-head league as a whole (migration
/// 0100): every group of a month with its table, every match of a round in
/// any group, and the month as one player sees it. They read; they change
/// nothing, and no prediction of anybody is read.
library;

import 'package:application/src/common/clock.dart';
import 'package:application/src/football_data/provider_sync_rules.dart'
    show riyadhDayOf;
import 'package:application/src/gamification/get_my_h2h_group_round.dart';
import 'package:application/src/gamification/get_my_h2h_league.dart';
import 'package:application/src/gamification/get_my_h2h_month.dart';
import 'package:application/src/gamification/h2h_cycle.dart';
import 'package:application/src/gamification/h2h_group_pairs.dart';
import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/h2h_round_phase.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One group of the month as an admin sees it.
final class H2hAdminGroup {
  /// Creates a group reading.
  const H2hAdminGroup({
    required this.ref,
    required this.members,
    required this.placings,
    required this.promotionZone,
    required this.relegationZone,
  });

  /// The group.
  final H2hGroupRef ref;

  /// Its seats, suspended members left out (their seat plays the average).
  final List<H2hMember> members;

  /// The table over the settled rounds, best first.
  final List<H2hPlacing> placings;

  /// How many places from the top go up if the month ended now.
  final int promotionZone;

  /// How many places from the bottom go down if the month ended now.
  final int relegationZone;
}

/// Every group of a month.
final class H2hAdminMonth {
  /// Creates the reading.
  const H2hAdminMonth({
    required this.monthStart,
    required this.info,
    required this.rounds,
    required this.groups,
    required this.profiles,
  });

  /// The first day of the month, as a UTC midnight.
  final DateTime monthStart;

  /// The month row, or null when it was not drawn.
  final H2hMonthInfo? info;

  /// The approved rounds of the month, in order.
  final List<H2hRound> rounds;

  /// The groups, by division then index.
  final List<H2hAdminGroup> groups;

  /// The name and picture version of every member.
  final Map<UserId, WeeklyLeagueMemberProfile> profiles;
}

/// Every match of one round in one group, as an admin sees it.
final class H2hAdminGroupRound {
  /// Creates the reading.
  const H2hAdminGroupRound({
    required this.round,
    required this.phase,
    required this.pairs,
    required this.profiles,
    this.pairsHidden = false,
    this.revealsAt,
    this.secretToPlayers = false, // NK221_8
  });

  /// The round.
  final H2hRound round;

  /// Its phase in the month.
  final H2hRoundPhase phase;

  /// The matches, by seat; empty while [pairsHidden].
  final List<H2hGroupPair> pairs;

  /// True while the round's opponents are secret to the admins too
  /// (`h2hOpponentSecret`): admins play the league as well.
  final bool pairsHidden;

  /// When the secret opponents are named (a live round's last kickoff), or
  /// null.
  final DateTime? revealsAt;

  /// True when the opponents are still secret to the players but shown here
  /// because the reader is the owner admin: [pairs] is then set though the
  /// round has not reached its last kickoff.
  // NK221_9
  final bool secretToPlayers;

  /// The name and picture version of each member.
  final Map<UserId, WeeklyLeagueMemberProfile> profiles;
}

/// The month behind an admin read: the month of [day], or when null the
/// league playing today (NK279: one still playing past its month's end).
Future<Result<DateTime>> _monthOf(
  DateTime? day,
  Clock clock,
  H2hLeagueStore leagues,
  H2hRoundStore rounds,
) async {
  if (day != null) {
    return Result.ok(H2hLeaguePolicy.monthStartOf(day));
  }
  return h2hCycleOf(
    leagues: leagues,
    rounds: rounds,
    day: riyadhDayOf(clock.nowUtc()),
  );
}

/// Where a locked or unlocked round stands, from a group's sheet.
H2hRoundStatus _statusOf(H2hRound round, H2hGroupSheet sheet) {
  if (!round.locked) {
    return H2hRoundStatus.upcoming;
  }
  if (sheet.voidRounds.contains(round.number)) {
    return H2hRoundStatus.voided;
  }
  if (sheet.settledRounds.contains(round.number)) {
    return H2hRoundStatus.settled;
  }
  return H2hRoundStatus.live;
}

/// Whether [principal] is the owner admin -- the one account the
/// head-to-head league's secret opponents are shown to before the round's
/// last kickoff (decided by the owner on 2026-11-08). Any other admin reads
/// what the players read. It fails closed: no [owner], a failed lookup or
/// another account is `false`.
// NK221_10
Future<bool> _isOwnerAdmin(
  OwnerNotices? owner,
  AuthenticatedUser principal,
) async {
  if (owner == null) {
    return false;
  }
  // NK285_06
  final found = await owner.isOwner(principal.userId);
  return switch (found) {
    Ok<bool>(:final value) => value,
    Err<bool>() => false,
  };
}

/// Reads every group of the month containing `day` (the current Riyadh
/// month when null): members, tables over the settled rounds, zones.
/// Admin only. Never throws.
final class AdminGetH2hGroups {
  /// Creates the use-case over its collaborators.
  const AdminGetH2hGroups({
    required H2hLeagueStore leagues,
    required H2hRoundStore rounds,
    required H2hSheetReader sheets,
    required WeeklyLeagueProfileReader profiles,
    required Clock clock,
  }) : _leagues = leagues,
       _rounds = rounds,
       _sheets = sheets,
       _profiles = profiles,
       _clock = clock;

  final H2hLeagueStore _leagues;
  final H2hRoundStore _rounds;
  final H2hSheetReader _sheets;
  final WeeklyLeagueProfileReader _profiles;
  final Clock _clock;

  /// Reads the month for [principal], who must be an admin.
  Future<Result<H2hAdminMonth>> call({
    required AuthenticatedUser principal,
    DateTime? day,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return readMonth(day: day);
  }

  /// Reads the month containing [day] (the current Riyadh month when null)
  /// with no role check: the caller decides who may see it
  /// (`GetH2hEliteTables` lets every player read the elite groups).
  Future<Result<H2hAdminMonth>> readMonth({DateTime? day}) async {
    final monthResult = await _monthOf(day, _clock, _leagues, _rounds);
    if (monthResult is Err<DateTime>) {
      return Result.err(monthResult.error);
    }
    final month = (monthResult as Ok<DateTime>).value;

    final infoResult = await _leagues.monthOf(month);
    if (infoResult is Err<H2hMonthInfo?>) {
      return Result.err(infoResult.error);
    }
    final roundsResult = await _rounds.roundsOf(month);
    if (roundsResult is Err<List<H2hRound>>) {
      return Result.err(roundsResult.error);
    }
    final rounds = (roundsResult as Ok<List<H2hRound>>).value;
    final refsResult = await _leagues.groupsOf(month);
    if (refsResult is Err<List<H2hGroupRef>>) {
      return Result.err(refsResult.error);
    }
    final refs =
        List<H2hGroupRef>.of((refsResult as Ok<List<H2hGroupRef>>).value)..sort(
          (a, b) => a.division.level != b.division.level
              ? a.division.level.compareTo(b.division.level)
              : a.groupIndex.compareTo(b.groupIndex),
        );

    final groupsPerDivision = <H2hDivision, int>{};
    for (final ref in refs) {
      groupsPerDivision[ref.division] =
          (groupsPerDivision[ref.division] ?? 0) + 1;
    }

    final sheets = <H2hLeagueId, H2hGroupSheet>{};
    for (final ref in refs) {
      final sheetResult = await _sheets.sheetOf(
        leagueId: ref.leagueId,
        rounds: rounds,
      );
      if (sheetResult is Err<H2hGroupSheet>) {
        return Result.err(sheetResult.error);
      }
      sheets[ref.leagueId] = (sheetResult as Ok<H2hGroupSheet>).value;
    }
    // NK183: with a seat swap anywhere in the month, every group is read
    // with the whole month (a player who moved keeps his own month).
    final book = sheets.values.any(h2hSheetHasSwaps)
        ? H2hMonthBook.of(groups: refs, sheets: sheets, monthStart: month)
        : null;
    Map<UserId, H2hStanding>? merged;

    final groups = <H2hAdminGroup>[];
    final everyone = <UserId>[];
    for (final ref in refs) {
      final sheet = sheets[ref.leagueId]!;
      final settled = <H2hRoundRef>[
        for (final round in rounds)
          if (_statusOf(round, sheet) == H2hRoundStatus.settled) round.ref,
      ];
      final size = h2hCurrentMembers(sheet).length;
      final single = H2hLeaguePolicy.promotionCount(ref.division, size);
      final divisionGroups = groupsPerDivision[ref.division] ?? 1;
      final certain = H2hLeaguePolicy.maxMovement ~/ divisionGroups;
      groups.add(
        H2hAdminGroup(
          ref: ref,
          members: h2hCurrentMembers(sheet),
          placings: book != null
              ? book.placingsOf(
                  ref.leagueId,
                  settled,
                  merged: merged ??= book.standings(settled),
                )
              : H2hLeaguePolicy.order(
                  H2hLeaguePolicy.table(
                    standIns: H2hLeaguePolicy.usesStandIns(
                      monthStart: month,
                      division: ref.division,
                      groupIndex: ref.groupIndex,
                    ),
                    capacity: ref.capacity,
                    members: sheet.members,
                    rounds: settled,
                    scores: sheet.scores,
                    turns: sheet.turns,
                  ),
                ),
          // NK182: the elite draw shows the cup's places, no relegation.
          promotionZone: H2hLeaguePolicy.usesEliteDraw(month)
              ? H2hLeaguePolicy.cupZoneOf(
                  ref.division,
                  size,
                  // NK362D_01
                  qualifiers: H2hCupPolicy.qualifiersOf(month),
                  // NK446
                  inCup: H2hCupPolicy.isCupGroup(
                    month,
                    division: ref.division,
                    groupIndex: ref.groupIndex,
                  ),
                )
              : (divisionGroups <= 1
                    ? single
                    : (certain < single ? certain : single)),
          relegationZone: H2hLeaguePolicy.usesEliteDraw(month)
              ? 0
              : H2hLeaguePolicy.relegationCount(ref.division, size),
        ),
      );
      everyone.addAll([for (final m in h2hCurrentMembers(sheet)) m.userId]);
    }

    final profilesResult = await _profiles.profilesOf(everyone);
    if (profilesResult is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(profilesResult.error);
    }
    return Result.ok(
      H2hAdminMonth(
        monthStart: month,
        info: (infoResult as Ok<H2hMonthInfo?>).value,
        rounds: rounds,
        groups: List<H2hAdminGroup>.unmodifiable(groups),
        profiles: (profilesResult as Ok<Map<UserId, WeeklyLeagueMemberProfile>>)
            .value,
      ),
    );
  }
}

/// Reads every match of round `round` in group `leagueId` of the month
/// containing `day`. Admin only. Never throws; a group or round the month
/// does not have is `h2h.group_unknown` / `h2h.round_unknown`. Until the
/// round's last kickoff the pairs are secret here too (`h2hOpponentSecret`):
/// the admins play the league, and the suspicious matches are read after.
/// Only the owner admin (`owner`) reads them before then, and the reading
/// says so (`secretToPlayers`).
// NK221_12
final class AdminGetH2hGroupRound {
  /// Creates the use-case over its collaborators.
  const AdminGetH2hGroupRound({
    required H2hLeagueStore leagues,
    required H2hRoundStore rounds,
    required H2hSheetReader sheets,
    required WeeklyLeagueProfileReader profiles,
    required Clock clock,
    OwnerNotices? owner,
  }) : _leagues = leagues,
       _rounds = rounds,
       _sheets = sheets,
       _profiles = profiles,
       _clock = clock,
       _owner = owner;

  final H2hLeagueStore _leagues;
  final H2hRoundStore _rounds;
  final H2hSheetReader _sheets;
  final WeeklyLeagueProfileReader _profiles;
  final Clock _clock;

  /// Tells who the owner admin is; null, and nobody reads the secret pairs.
  // NK221_11
  final OwnerNotices? _owner;

  /// Reads the round for [principal], who must be an admin.
  Future<Result<H2hAdminGroupRound>> call({
    required AuthenticatedUser principal,
    required H2hLeagueId leagueId,
    required int round,
    DateTime? day,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final roundMonth = await _monthOf(day, _clock, _leagues, _rounds);
    if (roundMonth is Err<DateTime>) {
      return Result.err(roundMonth.error);
    }
    final month = (roundMonth as Ok<DateTime>).value;

    final refsResult = await _leagues.groupsOf(month);
    if (refsResult is Err<List<H2hGroupRef>>) {
      return Result.err(refsResult.error);
    }
    H2hGroupRef? ref;
    for (final candidate in (refsResult as Ok<List<H2hGroupRef>>).value) {
      if (candidate.leagueId == leagueId) {
        ref = candidate;
        break;
      }
    }
    if (ref == null) {
      return const Result.err(
        AppError.invariant('h2h.group_unknown', 'The month has no such group'),
      );
    }

    final roundsResult = await _rounds.roundsOf(month);
    if (roundsResult is Err<List<H2hRound>>) {
      return Result.err(roundsResult.error);
    }
    final rounds = (roundsResult as Ok<List<H2hRound>>).value;
    H2hRound? target;
    for (final candidate in rounds) {
      if (candidate.number == round) {
        target = candidate;
        break;
      }
    }
    if (target == null) {
      return const Result.err(
        AppError.invariant(
          'h2h.round_unknown',
          'The month has no round with this number',
        ),
      );
    }

    final sheetResult = await _sheets.sheetOf(
      leagueId: ref.leagueId,
      rounds: rounds,
    );
    if (sheetResult is Err<H2hGroupSheet>) {
      return Result.err(sheetResult.error);
    }
    final sheet = (sheetResult as Ok<H2hGroupSheet>).value;

    final profilesResult = await _profiles.profilesOf([
      for (final m in sheet.members) m.userId,
    ]);
    if (profilesResult is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(profilesResult.error);
    }

    // The phase the players see: the server's state, `open` for the first
    // round not started.
    final views = <MyH2hRound>[
      for (final r in rounds)
        MyH2hRound(
          round: r,
          status: _statusOf(r, sheet),
          opponentId: null,
          match: null,
        ),
    ];
    final status = _statusOf(target, sheet);
    final lastKickoff = sheet.lastKickoffs[target.number];
    final secretNow = h2hOpponentSecret(
      status: status,
      lastKickoff: lastKickoff,
      now: _clock.nowUtc(),
    );
    // NK221_13: the owner admin alone reads the pairs while they are secret.
    final ownerSees = secretNow && await _isOwnerAdmin(_owner, principal);
    final secret = secretNow && !ownerSees;
    return Result.ok(
      H2hAdminGroupRound(
        round: target,
        phase: h2hRoundPhasesOf(views)[target.number]!,
        pairs: secret
            ? const <H2hGroupPair>[]
            : h2hGroupPairs(
                // NK183: the seats' holders in that round.
                members: h2hMembersIn(sheet, target.number),
                history: sheet.members,
                standIns: H2hLeaguePolicy.usesStandIns(
                  monthStart: month,
                  division: ref.division,
                  groupIndex: ref.groupIndex,
                ),
                capacity: ref.capacity,
                round: target.ref,
                status: status,
                scores: sheet.scores,
                turns: sheet.turns,
              ),
        pairsHidden: secret,
        revealsAt: secretNow && status == H2hRoundStatus.live
            ? lastKickoff
            : null,
        secretToPlayers: ownerSees, // NK221_14
        profiles: (profilesResult as Ok<Map<UserId, WeeklyLeagueMemberProfile>>)
            .value,
      ),
    );
  }
}

/// Reads the current month exactly as player `userId` sees it -- the same
/// reading [GetMyH2hMonth] makes for them: their seat, table, rounds,
/// opponents and points. Admin only. Never throws.
final class AdminGetH2hPlayer {
  /// Creates the use-case over the players' own reading. With [owner] the
  /// owner admin's reading names the secret opponents too.
  const AdminGetH2hPlayer({required GetMyH2hMonth month, OwnerNotices? owner})
    : _month = month,
      _owner = owner;

  final GetMyH2hMonth _month;

  /// Tells who the owner admin is; null, and nobody reads the secret
  /// opponents.
  // NK221_15
  final OwnerNotices? _owner;

  /// Reads [userId]'s month for [principal], who must be an admin.
  Future<Result<MyH2hMonth>> call({
    required AuthenticatedUser principal,
    required UserId userId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return _month(
      principal: AuthenticatedUser(userId: userId, role: PlatformRole.user),
      // NK221_16: only the owner admin reads the secret opponents.
      revealSecrets: await _isOwnerAdmin(_owner, principal),
    );
  }
}
