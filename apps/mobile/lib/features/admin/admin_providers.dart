/// The Admin Panel **view** state (audit log) plus the sanction commands
/// (suspend/reinstate) and the narrow cross-user ledger support-read.
///
/// Admin-only, enforced entirely server-side (Security ADR §2.2/§2.3) — this
/// file makes no authorization decision; `AdminApi` surfaces a non-admin
/// refusal as a typed `AppError` like any other failure.
///
/// **Scope (this pass):** audit trail, user suspend/reinstate, the
/// single-participant ledger support-read (all three over `AdminApi`),
/// fixture-identity register/correct (over `FixtureScheduleApi` —
/// `POST /fixtures` / `PUT /fixtures/{id}`, the fixture-IDENTITY seam, Axiom
/// 3), round administration — link a fixture into a round, and
/// results/scoring administration — record a fixture's actual result (all
/// over `CompetitionApi` — `POST /seasons/{id}/rounds` /
/// `POST /rounds/{id}/fixtures` / `PUT /fixtures/{id}/result`). Ledger-post
/// administration is a separate follow-up slice, mirroring how Groups was
/// phased in this project.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared/shared.dart';

import '../../core/providers.dart';
import 'fixture_report.dart';
import '../competition/competition_providers.dart';
import '../fixture_prediction/fixture_prediction_providers.dart';
import '../fixture_prediction/current_month_fixtures_providers.dart';
import '../history/prediction_history_providers.dart';
import '../leaderboards/leaderboards_providers.dart';

part 'admin_providers.g.dart';

T _unwrap<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => throw error,
};

/// `GET /admin/frame-stats` -- frame smoothness across every device over
/// the last week (migration 0070). A plain provider: no code generation.
final adminFrameStatsProvider = FutureProvider<AdminFrameStatsDto>((ref) async {
  return _unwrap(await ref.watch(adminApiProvider).frameStats());
});

/// `GET /admin/result-exceptions` -- why a late match has no result, by
/// fixture id. A failed read is an empty map: the waiting list still shows,
/// without reasons. A plain provider: no code generation.
final adminResultExceptionsProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) async {
      return switch (await ref.watch(adminApiProvider).resultExceptions()) {
        Ok<ResultExceptionListDto>(:final value) => <String, String>{
          for (final ResultExceptionDto e in value.items) e.fixtureId: e.reason,
        },
        Err<ResultExceptionListDto>() => const <String, String>{},
      };
    }, retry: (_, _) => null);

/// `GET /admin/retention` -- do players come back (migration 0069), the
/// last eight weeks. A plain provider: no code generation. A failed read
/// shows at once instead of spinning through automatic retries.
final adminRetentionProvider = FutureProvider<AdminRetentionDto>((ref) async {
  return _unwrap(await ref.watch(adminApiProvider).retention());
}, retry: (_, _) => null);

// NKadm04a_06
/// What the home page's «يحتاج تدخلك» counts for an owner seat: the open
/// critical errors (`GET /admin/errors`). The count is null when its read
/// failed, so the page says it could not check instead of showing a zero
/// that is not true.
final class AdminAttention {
  /// Creates the counts.
  const AdminAttention({required this.criticalErrors});

  /// The open critical errors; null when the read failed.
  final int? criticalErrors;
}

/// A failed read is null, never a throw, so one bad read leaves the rest of
/// the home page working. A plain provider: no code generation.
final adminAttentionProvider = FutureProvider<AdminAttention>((ref) async {
  final int? critical = switch (await ref.watch(adminApiProvider).errorLog()) {
    Ok<AdminErrorListDto>(:final value) => value.critical,
    Err<AdminErrorListDto>() => null,
  };
  return AdminAttention(criticalErrors: critical);
}, retry: (_, _) => null);

/// The admin home's month card and its crowning reminder (2026-10-08).
///
/// [current] is the month running now (null between months), [board] its
/// live board as `GET /admin/champions/{id}` builds it -- the same ranking
/// as the players' monthly board, top five, every tie for first kept --
/// and [uncrowned] the ended months, among the last
/// [adminUncrownedLookback], that have players and no champion.
final class AdminMonthPulse {
  /// Creates the pulse.
  const AdminMonthPulse({
    required this.current,
    required this.board,
    required this.uncrowned,
  });

  /// The month running now; null between months.
  final SeasonDto? current;

  /// [current]'s live board; null when there is no current month.
  final ChampionCandidatesDto? board;

  /// Ended months with players and no champion, newest first.
  final List<SeasonDto> uncrowned;
}

/// How many ended months the crowning reminder looks back over.
const int adminUncrownedLookback = 3;

/// The month running at [now] and the [adminUncrownedLookback] most recent
/// ended months, newest first. A month runs from its `startAt` (included)
/// to its `endAt` (excluded), the months' own bounds from `GET /months`.
({SeasonDto? current, List<SeasonDto> recentEnded}) adminMonthsAt(
  List<SeasonDto> months,
  DateTime now,
) {
  final DateTime at = now.toUtc();
  SeasonDto? current;
  final List<SeasonDto> ended = <SeasonDto>[];
  for (final SeasonDto month in months) {
    if (!at.isBefore(month.endAt.toUtc())) {
      ended.add(month);
    } else if (!at.isBefore(month.startAt.toUtc())) {
      current ??= month;
    }
  }
  ended.sort((SeasonDto a, SeasonDto b) => b.endAt.compareTo(a.endAt));
  return (
    current: current,
    recentEnded: ended.take(adminUncrownedLookback).toList(),
  );
}

/// The months of [recentEnded] whose board has players and no champion. A
/// month with nobody on its board has no one to crown and is left out.
List<SeasonDto> uncrownedMonths(
  List<SeasonDto> recentEnded,
  Map<String, ChampionCandidatesDto> boards,
) {
  bool waiting(ChampionCandidatesDto? board) =>
      board != null && board.crowned.isEmpty && board.candidates.isNotEmpty;
  return <SeasonDto>[
    for (final SeasonDto month in recentEnded)
      if (waiting(boards[month.id])) month,
  ];
}

/// Reads the months, then every board needed, in parallel. Any failed read
/// fails the whole pulse: the card says it could not load and the reminder
/// says it could not check, rather than showing half a picture. A plain
/// provider: no code generation.
final adminMonthPulseProvider = FutureProvider<AdminMonthPulse>((ref) async {
  final api = ref.watch(adminApiProvider);
  final competitions = ref.watch(competitionApiProvider);
  final List<SeasonDto> months = _unwrap(
    await competitions.listMonthlySeasons(),
  );
  final picked = adminMonthsAt(months, DateTime.now());
  final SeasonDto? current = picked.current;
  final List<SeasonDto> wanted = <SeasonDto>[?current, ...picked.recentEnded];
  Future<ChampionCandidatesDto> boardOf(String seasonId) async =>
      _unwrap(await api.championCandidates(seasonId));
  final List<ChampionCandidatesDto> read = await Future.wait(
    <Future<ChampionCandidatesDto>>[
      for (final SeasonDto month in wanted) boardOf(month.id),
    ],
  );
  final Map<String, ChampionCandidatesDto> boards =
      <String, ChampionCandidatesDto>{
        for (int i = 0; i < wanted.length; i++) wanted[i].id: read[i],
      };
  return AdminMonthPulse(
    current: current,
    board: current == null ? null : boards[current.id],
    uncrowned: uncrownedMonths(picked.recentEnded, boards),
  );
}, retry: (_, _) => null);

/// Every fixture of month [seasonId] as the admin panel needs it: hidden
/// ones too, each flagged (`GET /seasons/{id}/fixtures?include_hidden=true`,
/// migration 0098). The players' read, [seasonFixturesProvider], never
/// carries a hidden fixture. A plain provider: no code generation.
final adminSeasonFixturesProvider =
    FutureProvider.family<List<SeasonFixtureCardDto>, String>((
      ref,
      seasonId,
    ) async {
      return _unwrap(
        await ref
            .watch(competitionApiProvider)
            .browseSeasonFixtures(seasonId, includeHidden: true),
      );
    });

/// Hides fixtures from the players or shows them again
/// (`POST /admin/fixture-visibility`, migration 0098): one fixture from its
/// row, or a whole selection at once. Hand-written (no code generation).
/// The state is the last answer: which fixtures changed and to what.
class FixtureVisibilityController
    extends Notifier<AsyncValue<FixtureVisibilityResultDto>?> {
  @override
  AsyncValue<FixtureVisibilityResultDto>? build() => null;

  /// Hides ([hidden] true) or shows [fixtureIds], all filed under month
  /// [seasonId], then refreshes every read that lists them.
  Future<void> setHidden({
    required String seasonId,
    required List<String> fixtureIds,
    required bool hidden,
  }) async {
    state = const AsyncValue.loading();
    final result = await ref
        .read(adminApiProvider)
        .setFixturesHidden(fixtureIds: fixtureIds, hidden: hidden);
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<FixtureVisibilityResultDto>(:final value) => AsyncValue.data(value),
      Err<FixtureVisibilityResultDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (result is Ok<FixtureVisibilityResultDto>) {
      ref.invalidate(adminSeasonFixturesProvider(seasonId));
      ref.invalidate(seasonFixturesProvider(seasonId));
      ref.invalidate(currentMonthFixturesProvider);
    }
  }
}

/// Drops every read that lists month [seasonId]'s fixtures, the admin's
/// and the players', after a copy of a match was merged away (script 95).
void invalidateMonthFixtures(WidgetRef ref, String seasonId) {
  ref.invalidate(adminSeasonFixturesProvider(seasonId));
  ref.invalidate(seasonFixturesProvider(seasonId));
  ref.invalidate(currentMonthFixturesProvider);
}

/// The admin's hide/show command; see [FixtureVisibilityController].
final fixtureVisibilityControllerProvider =
    NotifierProvider.autoDispose<
      FixtureVisibilityController,
      AsyncValue<FixtureVisibilityResultDto>?
    >(FixtureVisibilityController.new);

/// Current-month fixtures whose server-side per-fixture score projection is
/// non-empty. This is intentionally lazy: it runs only when the admin opens
/// the "المباريات المحتسبة" section, keeping the main dashboard fast.
final class AdminCountedFixture {
  const AdminCountedFixture({
    required this.item,
    required this.predictionsCount,
  });

  final CurrentMonthFixtureItemDto item;
  final int predictionsCount;
}

final adminCountedFixturesProvider = FutureProvider<List<AdminCountedFixture>>((
  ref,
) async {
  final fixtures = await ref.watch(currentMonthFixturesProvider.future);
  final adminApi = ref.watch(adminApiProvider);
  final now = DateTime.now().toUtc();
  final candidates = fixtures
      .where((item) {
        final raw = item.fixture.kickoffAt;
        final kickoff = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
        return kickoff != null && kickoff.isBefore(now);
      })
      .toList(growable: false);

  // How many players were scored on each played fixture, in one request
  // per hundred fixtures (batch 156). It used to be one request per
  // fixture, six at a time: late in the month that held most of the
  // server's database connections for minutes, and every other screen
  // waited. A failed read fails the section, which then offers a retry.
  const int chunk = 100;
  final counted = <AdminCountedFixture>[];
  for (var start = 0; start < candidates.length; start += chunk) {
    final List<CurrentMonthFixtureItemDto> part = candidates
        .skip(start)
        .take(chunk)
        .toList(growable: false);
    final Result<FixtureScoreCountsDto> result = await adminApi
        .fixtureScoreCounts(<String>[
          for (final CurrentMonthFixtureItemDto item in part)
            item.fixture.fixtureId,
        ]);
    final Map<String, int> counts = _unwrap(result).counts;
    for (final CurrentMonthFixtureItemDto item in part) {
      final int scored = counts[item.fixture.fixtureId] ?? 0;
      if (scored > 0) {
        counted.add(AdminCountedFixture(item: item, predictionsCount: scored));
      }
    }
  }
  counted.sort((a, b) {
    final aDate = DateTime.tryParse(a.item.fixture.kickoffAt ?? '');
    final bDate = DateTime.tryParse(b.item.fixture.kickoffAt ?? '');
    if (aDate == null && bDate == null) return 0;
    if (aDate == null) return 1;
    if (bDate == null) return -1;
    return bDate.compareTo(aDate);
  });
  return counted;
}, retry: (_, _) => null);

/// The live data used by the Admin Control Center.
///
/// This is deliberately composed from the existing typed APIs. The dashboard
/// never owns a second repository, cache, or database, and it never invents
/// a total: [stats] is `GET /admin/user-stats`, a genuine `COUNT(*)`
/// aggregate over EVERY row of `identity.users` — independent of any
/// bounded browse page.
final class AdminDashboardSnapshot {
  const AdminDashboardSnapshot({
    required this.stats,
    required this.auditLog,
    required this.competitions,
    required this.currentMonthFixtures,
  });

  final UserStatsDto stats;
  final AuditLogDto auditLog;
  final List<CompetitionDto> competitions;
  final List<CurrentMonthFixtureItemDto> currentMonthFixtures;

  /// Every registered user, regardless of status — the platform-wide total.
  int get totalUsers => stats.total;

  int get suspendedUsers => stats.suspended;

  // The old dashboard's activeUsers, todayFixtures (the device's local day,
  // not Riyadh's) and upcomingFixtures were removed with it (2026-10-08):
  // the home page computes its days on the Riyadh day.
}

/// Reads the real sources needed by the overview in parallel.
///
/// `userStats` (`GET /admin/user-stats`) is a single server-side aggregate
/// over the WHOLE `identity.users` table, so the dashboard's user counts are
/// never bounded by a page size — unlike `GET /admin/users`, which exists
/// only to find one user to sanction and is capped server-side.
@riverpod
Future<AdminDashboardSnapshot> adminDashboard(Ref ref) async {
  final adminApi = ref.watch(adminApiProvider);
  final competitionApi = ref.watch(competitionApiProvider);
  final results = await (
    adminApi.userStats(),
    adminApi.listAuditLog(limit: 10),
    competitionApi.listCompetitions(),
    competitionApi.getCurrentMonthFixtures(),
  ).wait;

  return AdminDashboardSnapshot(
    stats: _unwrap(results.$1),
    auditLog: _unwrap(results.$2),
    competitions: _unwrap(results.$3),
    currentMonthFixtures: _unwrap(results.$4),
  );
}

/// `GET /admin/audit` — the append-only audit trail, newest first.
@riverpod
Future<AuditLogDto> auditLog(Ref ref) async {
  final api = ref.watch(adminApiProvider);
  return _unwrap(await api.listAuditLog());
}

/// Owns the suspend/reinstate sanction commands. On success it invalidates
/// [auditLogProvider] so the trail reflects the new entry.
@riverpod
class UserSanctionController extends _$UserSanctionController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<UserSanctionResultDto>? build() => null;

  /// Suspends [userId] with the mandatory [reason].
  Future<void> suspend(String userId, String reason) async {
    state = const AsyncValue.loading();
    final result = await _api.suspendUser(userId, reason);
    if (!ref.mounted) return;
    _applyAndRefresh(result);
  }

  /// Reinstates [userId] with the mandatory [reason].
  Future<void> reinstate(String userId, String reason) async {
    state = const AsyncValue.loading();
    final result = await _api.reinstateUser(userId, reason);
    if (!ref.mounted) return;
    _applyAndRefresh(result);
  }

  void _applyAndRefresh(Result<UserSanctionResultDto> result) {
    state = switch (result) {
      Ok<UserSanctionResultDto>(:final value) => AsyncValue.data(value),
      Err<UserSanctionResultDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<UserSanctionResultDto>) {
      ref.invalidate(auditLogProvider);
    }
  }
}

/// Owns the users browse/search read (`GET /admin/users`), used to find a
/// target user id for the sanction fields. Modelled as a controller (rather
/// than a `FutureProvider`) since a search is an explicit admin action, not a
/// passive view a screen loads on entry.
@riverpod
class UsersLookupController extends _$UsersLookupController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<UserListDto>? build() => null;

  /// Searches users by an optional display-name or email-contains [search].
  Future<void> search(String search) async {
    state = const AsyncValue.loading();
    final result = await _api.listUsers(search: search);
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<UserListDto>(:final value) => AsyncValue.data(value),
      Err<UserListDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
  }
}

/// A non-generated provider for the selected admin user's prediction history.
/// The query key includes only the selected user id and the date boundaries,
/// so it never fan-outs to all users.
@immutable
final class AdminUserPredictionQuery {
  const AdminUserPredictionQuery({
    required this.userId,
    this.fromUtc,
    this.toUtc,
  });

  final String userId;
  final DateTime? fromUtc;
  final DateTime? toUtc;

  @override
  bool operator ==(Object other) =>
      other is AdminUserPredictionQuery &&
      other.userId == userId &&
      other.fromUtc == fromUtc &&
      other.toUtc == toUtc;

  @override
  int get hashCode => Object.hash(userId, fromUtc, toUtc);
}

final adminUserPredictionHistoryProvider = FutureProvider.autoDispose
    .family<AdminUserPredictionHistoryDto, AdminUserPredictionQuery>((
      ref,
      query,
    ) async {
      final api = ref.watch(adminApiProvider);
      final result = await api.adminGetUserPredictionHistory(
        query.userId,
        fromUtc: query.fromUtc,
        toUtc: query.toUtc,
      );
      return _unwrap(result);
    });

/// Owns the narrow cross-user ledger support-read
/// (`GET /admin/participants/{id}/ledger`). Modelled as a controller (rather
/// than a `FutureProvider`) because the read is itself an audited *action*
/// (Admin Panel decision OPEN-A #3) an admin explicitly triggers, not a
/// passive view an admin screen loads on entry.
@riverpod
class AdminLedgerLookupController extends _$AdminLedgerLookupController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<ParticipantEntriesDto>? build() => null;

  /// Looks up [participantId]'s ledger, optionally recording [reason] on the
  /// mandatory audit entry.
  Future<void> lookup(String participantId, {String? reason}) async {
    state = const AsyncValue.loading();
    final result = await _api.viewParticipantLedger(
      participantId,
      reason: reason,
    );
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<ParticipantEntriesDto>(:final value) => AsyncValue.data(value),
      Err<ParticipantEntriesDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
  }
}

/// Owns the admin raw-predictions browse read
/// (`GET /admin/fixtures/{fixtureId}/predictions`) — every participant's
/// predicted scoreline for one fixture, regardless of the admin's own season
/// membership and independent of whether the fixture has been scored yet
/// (unlike [FixtureReportController], which additionally requires
/// `adminGetFixtureScores` to have succeeded). Modelled as a controller
/// (rather than a `FutureProvider`) for the same reason as
/// [AdminLedgerLookupController]: the read is itself an audited action an
/// admin explicitly triggers, not a passive view a screen loads on entry.
@riverpod
class AdminFixturePredictionsController
    extends _$AdminFixturePredictionsController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<List<FixturePredictionDto>>? build() => null;

  /// Loads every raw prediction recorded for [fixtureId]. [reason] is an
  /// optional justification recorded on the mandatory audit entry.
  Future<void> load(String fixtureId, {String? reason}) async {
    state = const AsyncValue.loading();
    final result = await _api.adminListFixturePredictions(
      fixtureId,
      reason: reason,
    );
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<List<FixturePredictionDto>>(:final value) => AsyncValue.data(value),
      Err<List<FixturePredictionDto>>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
  }
}

/// Owns the fixture-identity register/correct commands
/// (`POST /fixtures` / `PUT /fixtures/{id}`) — the fixture-IDENTITY seam
/// (Axiom 3; Next-Task decision 2026-07-11, option (a)). Modelled as a
/// controller, not a `FutureProvider`, for the same reason as
/// [UserSanctionController]: a one-shot admin command, not a passive view an
/// admin screen loads on entry.
@riverpod
class FixtureScheduleController extends _$FixtureScheduleController {
  FixtureScheduleApi get _api => ref.read(fixtureScheduleApiProvider);

  @override
  AsyncValue<FixtureScheduleDto>? build() => null;

  /// Registers a brand-new fixture's identity. The server generates the
  /// fixture id; it comes back on [FixtureScheduleDto.fixtureId] for the
  /// admin to note down (e.g. for a later [correct] call or to link it into
  /// a round).
  Future<void> register({
    required String homeTeam,
    required String awayTeam,
    required String kickoffAt,
    String? homeTeamId,
    String? awayTeamId,
    String? leagueId,
  }) async {
    state = const AsyncValue.loading();
    final result = await _api.registerFixtureSchedule(
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      kickoffAt: kickoffAt,
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      leagueId: leagueId,
    );
    if (!ref.mounted) return;
    _apply(result);
  }

  /// Corrects an already-registered fixture's identity by [fixtureId] (a
  /// mistyped team name or kickoff time, before the round is linked/locked).
  /// [seasonId] is the season it's currently linked into, so every screen
  /// browsing that season's fixtures (and the current-month list) refreshes
  /// with the corrected identity immediately.
  Future<void> correct({
    required String fixtureId,
    required String seasonId,
    required String homeTeam,
    required String awayTeam,
    required String kickoffAt,
    String? homeTeamId,
    String? awayTeamId,
    String? leagueId,
  }) async {
    state = const AsyncValue.loading();
    final result = await _api.correctFixtureSchedule(
      fixtureId: fixtureId,
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      kickoffAt: kickoffAt,
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      leagueId: leagueId,
    );
    if (!ref.mounted) return;
    _apply(result);
    if (state is AsyncData<FixtureScheduleDto>) {
      ref.invalidate(seasonFixturesProvider(seasonId));
      ref.invalidate(adminSeasonFixturesProvider(seasonId));
      ref.invalidate(currentMonthFixturesProvider);
    }
  }

  void _apply(Result<FixtureScheduleDto> result) {
    state = switch (result) {
      Ok<FixtureScheduleDto>(:final value) => AsyncValue.data(value),
      Err<FixtureScheduleDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
  }
}

/// Owns the record-fixture-result command (`PUT /fixtures/{id}/result`,
/// command intent `RecordFixtureResult`; Axiom 3) over `CompetitionApi`.
/// Modelled as a controller rather than a `FutureProvider` because it is an
/// admin-triggered write, not a passive view a screen loads on entry.
@riverpod
class RecordFixtureResultController extends _$RecordFixtureResultController {
  CompetitionApi get _api => ref.read(competitionApiProvider);

  @override
  AsyncValue<FixtureResultDto>? build() => null;

  /// Records fixture [fixtureId]'s actual final score, under [seasonId] so
  /// every screen showing that season's fixtures (current-month list, home
  /// summary, in-season fixture list) refreshes with the new score.
  Future<void> record({
    required String fixtureId,
    required String seasonId,
    required int homeGoals,
    required int awayGoals,
  }) async {
    state = const AsyncValue.loading();
    final result = await _api.recordFixtureResult(
      fixtureId: fixtureId,
      homeGoals: homeGoals,
      awayGoals: awayGoals,
    );
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<FixtureResultDto>(:final value) => AsyncValue.data(value),
      Err<FixtureResultDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<FixtureResultDto>) {
      ref.invalidate(currentMonthFixturesProvider);
      ref.invalidate(seasonFixturesProvider(seasonId));
      // NK299_01 «بانتظار النتيجة» reads the dashboard's own copy of the
      // month: without this a settled match stayed on that list.
      ref.invalidate(adminDashboardProvider);
    }
  }
}

/// Owns the score-fixture command (`POST /fixtures/{id}/score`, command
/// intent `ScoreFixture`) over [CompetitionApi]. The per-fixture sibling of
/// the retired round-level `ScoreRoundController`.
@riverpod
class ScoreFixtureController extends _$ScoreFixtureController {
  CompetitionApi get _api => ref.read(competitionApiProvider);

  @override
  AsyncValue<FixtureScoresDto>? build() => null;

  /// Scores every prediction recorded for [fixtureId], under [seasonId] so
  /// prediction history (per-user grades/points) and both the season and
  /// live fixture leaderboards refresh with the new scores immediately.
  Future<void> score(String fixtureId, String seasonId) async {
    state = const AsyncValue.loading();
    final result = await _api.scoreFixture(fixtureId);
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<FixtureScoresDto>(:final value) => AsyncValue.data(value),
      Err<FixtureScoresDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<FixtureScoresDto>) {
      ref.invalidate(myFixturePredictionsProvider);
      ref.invalidate(seasonLeaderboardProvider(seasonId));
      ref.invalidate(fixtureLeaderboardProvider(seasonId));
    }
  }
}

/// Owns the post-fixture-to-ledger command (`POST /fixtures/{id}/ledger`,
/// command intent `PostFixtureToLedger`) over [CompetitionApi].
@riverpod
class PostFixtureToLedgerController extends _$PostFixtureToLedgerController {
  CompetitionApi get _api => ref.read(competitionApiProvider);

  @override
  AsyncValue<PostFixtureToLedgerResponseDto>? build() => null;

  /// Posts fixture [fixtureId]'s already-computed scores to the ledger,
  /// under [seasonId] so the season/fixture leaderboards and the hall of
  /// fame reflect the posted points immediately.
  Future<void> post(String fixtureId, String seasonId) async {
    state = const AsyncValue.loading();
    final result = await _api.postFixtureToLedger(fixtureId);
    if (!ref.mounted) return;
    if (result is Err<PostFixtureToLedgerResponseDto>) {
      final AppError e = result.error;
      debugPrint(
        '[ledger] kind=${e.kind} code=${e.code} '
        'msg=${e.message} cause=${e.cause}',
      );
    }
    state = switch (result) {
      Ok<PostFixtureToLedgerResponseDto>(:final value) => AsyncValue.data(
        value,
      ),
      Err<PostFixtureToLedgerResponseDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<PostFixtureToLedgerResponseDto>) {
      ref.invalidate(seasonLeaderboardProvider(seasonId));
      ref.invalidate(fixtureLeaderboardProvider(seasonId));
    }
  }
}

/// Owns the fixture-report bulk read: fetches `GET /admin/fixtures/{id}/scores`
/// and `GET /admin/fixtures/{id}/predictions` (both `AdminApi`, the second
/// itself audited) concurrently — admin-only, no season-participation gate
/// (the per-fixture sibling of the retired round-level
/// `RoundReportController`, added so an admin can review any fixture's
/// predictions/scores regardless of the admin's own season membership, for
/// investigating user complaints). Modelled as a controller rather than a
/// `FutureProvider` because an admin explicitly triggers the report, it is
/// not a passive view a screen loads on entry.
@riverpod
class FixtureReportController extends _$FixtureReportController {
  AdminApi get _adminApi => ref.read(adminApiProvider);

  @override
  AsyncValue<List<FixtureReportRow>>? build() => null;

  /// Loads the report for [fixtureId]. [reason] is an optional justification
  /// recorded on the raw-predictions audit entry.
  ///
  /// Both calls run concurrently; either failing surfaces its error and skips
  /// the merge (same all-or-nothing rationale as the retired
  /// `RoundReportController`).
  Future<void> load(String fixtureId, {String? reason}) async {
    state = const AsyncValue.loading();
    final results = await (
      _adminApi.adminGetFixtureScores(fixtureId),
      _adminApi.adminListFixturePredictions(fixtureId, reason: reason),
    ).wait;
    if (!ref.mounted) return;
    final scoresResult = results.$1;
    final predictionsResult = results.$2;

    if (scoresResult is Err<FixtureScoresDto>) {
      state = AsyncValue.error(scoresResult.error, StackTrace.current);
      return;
    }
    if (predictionsResult is Err<List<FixturePredictionDto>>) {
      state = AsyncValue.error(predictionsResult.error, StackTrace.current);
      return;
    }

    final scores = (scoresResult as Ok<FixtureScoresDto>).value;
    final predictions =
        (predictionsResult as Ok<List<FixturePredictionDto>>).value;
    state = AsyncValue.data(
      buildFixtureReport(scores: scores, rawPredictions: predictions),
    );
  }
}

/// يفكّ ربط مباراة بموسمها (`RemoveFixtureFromSeason`). الخادم يرفض الحذف
/// إن كانت المباراة قد تلقّت أي توقّع أو سُجّلت لها نتيجة، فلا يحتاج هذا
/// المتحكّم إلى فحص مسبق: رسالة الرفض تصل عبر `AppError` وتُعرض كما هي.
///
/// الحالة `true` تعني أن رابطاً حُذف فعلاً، و`false` أنه لم يكن موجودًا —
/// وكلاهما نجاح (العملية عديمة الأثر عند التكرار).
@riverpod
class RemoveFixtureController extends _$RemoveFixtureController {
  CompetitionApi get _competitionApi => ref.read(competitionApiProvider);

  @override
  AsyncValue<bool>? build() => null;

  /// يفكّ ربط [fixtureId] بـ[seasonId].
  Future<void> remove({
    required String seasonId,
    required String fixtureId,
  }) async {
    state = const AsyncValue.loading();

    final result = await _competitionApi.removeFixtureFromSeason(
      seasonId: seasonId,
      fixtureId: fixtureId,
    );
    if (!ref.mounted) return;
    if (result is Err<bool>) {
      state = AsyncValue.error(result.error, StackTrace.current);
      return;
    }
    state = AsyncValue.data((result as Ok<bool>).value);

    // نفس الإبطالين اللذين يجريهما AddMatchController، بالاتجاه المعاكس.
    ref.invalidate(seasonFixturesProvider(seasonId));
    ref.invalidate(adminSeasonFixturesProvider(seasonId));
    ref.invalidate(currentMonthFixturesProvider);
  }
}

/// نتيجة دمج تسجيل المباراة وربطها بالجولة — نجاح فقط إذا نجحت العمليتان معاً.
class AddMatchResult {
  const AddMatchResult({required this.fixture, required this.link});

  final FixtureScheduleDto fixture;
  final SeasonFixtureDto link;
}

/// يدمج `registerFixtureSchedule` ثم `linkFixtureToSeason` في أمر واحد ذرّي من
/// منظور المستخدم: لا يُعلن النجاح إلا بعد نجاح العمليتين معاً. إذا نجح التسجيل
/// وفشل الربط، تظهر رسالة خطأ الربط ولا تُعتبر العملية ناجحة.
///
/// يبقى تسلسل الأمرين لأن العقود تفصل `POST /fixtures` عن
/// `POST /seasons/{id}/fixtures` (Axiom 3) — لا يوجد endpoint واحد يفعل
/// الاثنين.
///
/// إن سُجّلت المباراة وفشل ربطها (L-12) بقيت في [unlinked]: إعادة الإرسال
/// بالفريقين والموعد أنفسهم تربطها ولا تسجّل نسخة ثانية — وكانت تُرفض
/// أصلاً، فحارس الهجرة 0110 يمنع نسخة ثانية من المباراة نفسها، فيعلق
/// المشرف أمام مباراة يتيمة لا تظهر في أي شهر.
@riverpod
class AddMatchController extends _$AddMatchController {
  FixtureScheduleApi get _fixtureApi => ref.read(fixtureScheduleApiProvider);
  CompetitionApi get _competitionApi => ref.read(competitionApiProvider);

  FixtureScheduleDto? _unlinked;

  /// The match registered by the last submit whose link to the month
  /// failed, or null.
  FixtureScheduleDto? get unlinked => _unlinked;

  /// Whether [fixture] is the match these fields describe.
  static bool _same(
    FixtureScheduleDto fixture, {
    required String homeTeam,
    required String awayTeam,
    required String kickoffAt,
  }) {
    final DateTime? a = DateTime.tryParse(fixture.kickoffAt);
    final DateTime? b = DateTime.tryParse(kickoffAt);
    return fixture.homeTeam.trim() == homeTeam.trim() &&
        fixture.awayTeam.trim() == awayTeam.trim() &&
        a != null &&
        b != null &&
        a.isAtSameMomentAs(b);
  }

  @override
  AsyncValue<AddMatchResult>? build() => null;

  /// يسجّل مباراة جديدة ثم يربطها بـ [seasonId] عند [displayOrder]
  /// (Phase 7.4 — Competition → Season → Fixture، بلا Round، Axiom 4
  /// Amendment).
  Future<void> submit({
    required String seasonId,
    required String homeTeam,
    required String awayTeam,
    required String kickoffAt,
    required int displayOrder,
    String? homeTeamId,
    String? awayTeamId,
    String? leagueId,
    bool isTest = false,
  }) async {
    state = const AsyncValue.loading();

    // (1) تسجيل هوية المباراة — الخادم يولّد fixtureId. مباراة سُجّلت ولم
    // تُربط بعد تُربط كما هي.
    final FixtureScheduleDto? pending = _unlinked;
    final FixtureScheduleDto fixture;
    if (pending != null &&
        _same(
          pending,
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          kickoffAt: kickoffAt,
        )) {
      fixture = pending;
    } else {
      final registerResult = await _fixtureApi.registerFixtureSchedule(
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        kickoffAt: kickoffAt,
        homeTeamId: homeTeamId,
        awayTeamId: awayTeamId,
        leagueId: leagueId,
        isTest: isTest,
      );
      if (!ref.mounted) return;
      if (registerResult is Err<FixtureScheduleDto>) {
        state = AsyncValue.error(registerResult.error, StackTrace.current);
        return;
      }
      fixture = (registerResult as Ok<FixtureScheduleDto>).value;
    }

    // (2) ربط المباراة بالموسم — لا نعلن النجاح إلا بعد نجاح هذه الخطوة.
    final linkResult = await _competitionApi.linkFixtureToSeason(
      seasonId: seasonId,
      fixtureId: fixture.fixtureId,
      displayOrder: displayOrder,
    );
    if (!ref.mounted) return;
    if (linkResult is Err<SeasonFixtureDto>) {
      _unlinked = fixture;
      state = AsyncValue.error(linkResult.error, StackTrace.current);
      return;
    }
    final link = (linkResult as Ok<SeasonFixtureDto>).value;
    _unlinked = null;

    state = AsyncValue.data(AddMatchResult(fixture: fixture, link: link));

    // حدّث قائمة مباريات الموسم حتى يُحسب displayOrder التالي تلقائياً.
    ref.invalidate(seasonFixturesProvider(seasonId));
    ref.invalidate(adminSeasonFixturesProvider(seasonId));
    ref.invalidate(currentMonthFixturesProvider);
  }
}

/// Owns the create-competition command (`POST /competitions`, command
/// intent `CreateCompetition`; Section 9 -- Monthly Competitions) over
/// [AdminApi]. Modelled as a controller for the same reason as
/// [UserSanctionController]: a one-shot admin command, not a passive view
/// an admin screen loads on entry. On success it invalidates
/// [competitionListProvider] so the new competition appears in every
/// picker/catalogue read immediately.
@riverpod
class CreateCompetitionController extends _$CreateCompetitionController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<CompetitionDto>? build() => null;

  /// Creates a competition named [name] with [format]/[visibility].
  Future<void> create({
    required String name,
    required String format,
    required String visibility,
  }) async {
    state = const AsyncValue.loading();
    final result = await _api.createCompetition(
      name: name,
      format: format,
      visibility: visibility,
    );
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<CompetitionDto>(:final value) => AsyncValue.data(value),
      Err<CompetitionDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<CompetitionDto>) {
      ref.invalidate(competitionListProvider);
    }
  }
}

/// Owns the start-season command (`POST /competitions/{id}/seasons`,
/// command intent `StartSeason`; Section 9 -- Monthly Competitions) over
/// [AdminApi]. Family-scoped by [competitionId] (Section 9 UI wiring,
/// 2026-08-29): the monthly-competitions admin screen shows one "Start
/// Season" action per competition row, so each competition needs its own
/// independent loading/success/error state. A single shared instance (as
/// used by [CreateCompetitionController], which backs exactly one
/// on-screen form) would let one row's in-flight/result state leak into
/// another row's. On success it invalidates [competitionSeasonsProvider]
/// and [currentSeasonProvider] for the same competition so both "previous
/// months" and "current month" reflect the new season immediately.
@riverpod
class StartSeasonController extends _$StartSeasonController {
  AdminApi get _api => ref.read(adminApiProvider);

  @override
  AsyncValue<SeasonDto>? build(String competitionId) => null;

  /// Starts the calendar-month season for [year]/[month] (1-12) under
  /// this controller's [competitionId].
  Future<void> start({required int year, required int month}) async {
    state = const AsyncValue.loading();
    final result = await _api.startSeason(
      competitionId: competitionId,
      year: year,
      month: month,
    );
    if (!ref.mounted) return;
    state = switch (result) {
      Ok<SeasonDto>(:final value) => AsyncValue.data(value),
      Err<SeasonDto>(:final error) => AsyncValue.error(
        error,
        StackTrace.current,
      ),
    };
    if (state is AsyncData<SeasonDto>) {
      ref.invalidate(competitionSeasonsProvider(competitionId));
      ref.invalidate(currentSeasonProvider(competitionId));
    }
  }
}
