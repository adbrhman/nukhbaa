/// The Leaderboards **view** state — an annotation-based Riverpod provider that
/// exposes a season's ranked standings as an async value the UI watches.
///
/// ## Scope (Flutter App phase, Core decision #1 — view-only)
/// This is a strictly read-only surface: it renders one season's leaderboard
/// (`GET /seasons/{id}/leaderboard`). It builds **no** points/ranking logic — a
/// leaderboard is a server-produced projection over the append-only ledger
/// (Axiom 5), so the client only displays the ranks/totals the server computed
/// and never submits or derives a point value (Axiom 2). Group/global
/// leaderboards are OUT of Core scope (Groups deferred to v1.1) and are not
/// wrapped here.
///
/// ## Wiring
/// All networking is the ratified `api_client` via [LeaderboardsApi] (obtained
/// from `core/providers.dart`'s `leaderboardsApiProvider`); `apps/mobile`
/// performs no HTTP itself. The provider calls exactly the one `LeaderboardsApi`
/// method and maps its typed `Result`:
///   * `Ok(SeasonLeaderboardDto)` → the provider's data value. An **empty**
///     `entries` list is a *legitimate* success (a season with no participants),
///     never an error — the UI shows an "empty" affordance, not a failure;
///   * `Err(error)` → the provider throws the typed [AppError], so the watching
///     widget receives it as `AsyncError` and renders it through
///     `ErrorPresenter` (network / `leaderboard.not_a_participant` / validation,
///     all uniformly, never branching on a raw code).
///
/// Throwing the `AppError` (rather than surfacing a sealed union) keeps this a
/// idiomatic `FutureProvider` while preserving the *typed* error: the UI catches
/// `AppError` off `AsyncValue.error`. A non-member is refused
/// `401 leaderboard.not_a_participant`, surfaced here as
/// `Err(authorization, code: leaderboard.not_a_participant)` and presented as a
/// tailored "not a member of this season" message by `ErrorPresenter` — the
/// board is not a season-existence oracle beyond membership (Security ADR §2).
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared/shared.dart';

import '../../core/providers.dart';
import '../../core/time/riyadh_day_turnover.dart';

part 'leaderboards_providers.g.dart';

/// Unwraps a typed [Result] into a plain value for a `FutureProvider`, throwing
/// the typed [AppError] on failure so the watching widget sees `AsyncError`
/// carrying an [AppError] (rendered via `ErrorPresenter`).
T _unwrap<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => throw error,
};

/// `GET /seasons/{id}/leaderboard` — a season's ranked standings.
///
/// A season with no participants resolves to a [SeasonLeaderboardDto] whose
/// `entries` list is empty — a *legitimate* success shown as an "empty"
/// affordance, never an error. A non-member is refused
/// `Err(authorization, code: leaderboard.not_a_participant)`, rethrown here so
/// the screen renders the tailored message via `ErrorPresenter`.
@riverpod
Future<SeasonLeaderboardDto> seasonLeaderboard(Ref ref, String seasonId) async {
  final api = ref.watch(leaderboardsApiProvider);
  return _unwrap(await api.seasonLeaderboard(seasonId));
}

/// `GET /seasons/{id}/fixture-leaderboard` — a season's live, per-fixture
/// standings (Axiom 4 Amendment sibling of [seasonLeaderboard]).
///
/// An **empty** `entries` list is a legitimate result (no fixture has been
/// scored yet) — the board is live/partial by construction, never gated on
/// "the season being finished". A non-member is refused
/// `Err(authorization, code: leaderboard.not_a_participant)`, rethrown here
/// so the screen renders the tailored message via `ErrorPresenter`.
@riverpod
Future<FixtureLeaderboardDto> fixtureLeaderboard(
  Ref ref,
  String seasonId,
) async {
  final api = ref.watch(leaderboardsApiProvider);
  return _unwrap(await api.fixtureLeaderboard(seasonId));
}

/// One Riyadh calendar day of one season: the key of the "today" board.
/// [day] is a day key ([RiyadhDayTurnover.dayKeyOf]), so two reads of the
/// same day share one cache entry however the time of day moved between
/// them.
typedef DayLeaderboardKey = ({String seasonId, DateTime day});

/// `GET /seasons/{id}/fixture-leaderboard?from=&to=` -- the season's
/// standings over the fixtures kicking off on one Riyadh day, most points
/// first. The window is 00:00 to 00:00 Riyadh, sent as UTC instants, the
/// same day the matches tab shows; the server selects the fixtures and sums
/// the points it already stored, so nothing is ranked or totalled here.
final dayFixtureLeaderboardProvider = FutureProvider.autoDispose
    .family<FixtureLeaderboardDto, DayLeaderboardKey>((ref, key) async {
      final api = ref.watch(leaderboardsApiProvider);
      final DateTime start = RiyadhDayTurnover.opensAt(key.day);
      final DateTime end = start.add(const Duration(days: 1));
      return _unwrap(
        await api.fixtureLeaderboard(
          key.seasonId,
          fromUtc: start.toUtc(),
          toUtc: end.toUtc(),
        ),
      );
    });

/// `GET /leaderboard/season` -- the sporting season's standings, the monthly
/// boards from September to August summed per user by the server.
final sportingSeasonLeaderboardProvider =
    FutureProvider.autoDispose<SportingSeasonLeaderboardDto>((ref) async {
      final api = ref.watch(leaderboardsApiProvider);
      return _unwrap(await api.sportingSeasonLeaderboard());
    });

// NK419a_01
/// `GET /weeks/{week}` -- one week's board, live and partial while the week
/// runs (script 418c1). [week] is the week's Monday (`YYYY-MM-DD`, see
/// `WeekKeys`) or `LeaderboardsApi.currentWeek`, which the server resolves to
/// the Riyadh week of the moment, so the app never has to guess it. The
/// server ranks and totals; nothing is derived here. An empty `entries` list
/// is a legitimate week nobody has scored in yet, never an error; a week the
/// server refuses (`week.not_started`, `week.not_monday`) is thrown as the
/// typed [AppError] like every other board.
final weekBoardProvider = FutureProvider.autoDispose
    .family<WeekBoardDto, String>((ref, week) async {
      final api = ref.watch(leaderboardsApiProvider);
      return _unwrap(await api.weekBoard(week));
    });
