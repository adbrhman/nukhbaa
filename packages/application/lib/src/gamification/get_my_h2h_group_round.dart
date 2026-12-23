/// Use-case: every match of one round in the caller's head-to-head group
/// (migration 0100) -- who meets whom, each side's points, and who the
/// round shows ahead.
library;

import 'package:application/src/gamification/get_my_h2h_league.dart';
import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/h2h_round_phase.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Who a round shows ahead in one match.
enum H2hPairWinner {
  /// The first member.
  home('home'),

  /// The second member, or the group average.
  away('away'),

  /// Level.
  draw('draw'),

  /// Neither: a settled round both members lost (neither predicted).
  none('none'),

  // NK216_8
  /// A walkover the first member took only one point of: the second did not
  /// play and the first had no correct prediction.
  homePoint('home_point'),

  /// A walkover the second member took only one point of: the first did not
  /// play and the second had no correct prediction.
  awayPoint('away_point');

  const H2hPairWinner(this.wireName);

  /// The value sent to clients.
  final String wireName;
}

/// One match of the round.
final class H2hGroupPair {
  /// Creates a pair.
  const H2hGroupPair({
    required this.home,
    required this.away,
    required this.homePoints,
    required this.awayPoints,
    required this.winner,
    this.awayAbsent = false,
  });
  // NK172_014

  /// The first member: the caller, when the caller plays this match.
  final UserId home;

  /// The second member, or null when [home] plays the group average.
  final UserId? away;

  /// The first member's stored points in the round; null before it starts
  /// and when it is void.
  final int? homePoints;

  /// The second member's stored points, or the group average.
  final double? awayPoints;

  /// Who the round shows ahead; null before it starts and when void.
  final H2hPairWinner? winner;

  /// True when [away] is a named member who missed this round.
  final bool awayAbsent;
  // NK172_015
}

/// Every match of one round of the caller's group.
final class MyH2hGroupRound {
  /// Creates a reading.
  const MyH2hGroupRound({
    required this.round,
    required this.phase,
    required this.readerId,
    required this.pairs,
    required this.profiles,
    this.pairsHidden = false,
    this.revealsAt,
  });

  /// The round.
  final H2hRound round;

  /// Its phase in the month.
  final H2hRoundPhase phase;

  /// True while the round's opponents are secret (`h2hOpponentSecret`):
  /// [pairs] is then empty.
  final bool pairsHidden;

  /// When the secret opponents are named (a live round's last kickoff), or
  /// null.
  final DateTime? revealsAt;

  /// The user this reading was made for.
  final UserId readerId;

  /// The matches, the caller's first, then by seat.
  final List<H2hGroupPair> pairs;

  /// The name and picture version of each member.
  final Map<UserId, WeeklyLeagueMemberProfile> profiles;
}

/// Reads every match of round [round] of the caller's group.
///
/// **It reads; it does not score.** Points are the stored scores the table
/// is built from (`H2hSheetReader`), and the pairs are
/// `H2hLeaguePolicy.opponentSlot`'s.
///
/// **Nobody's opponent before the round's last kickoff**
/// (`h2hOpponentSecret`): until then the round has no pairs at all. The
/// pairs come from the group's secret order of the turns (migration 0184).
///
/// **Nobody's predictions, and nobody's absence, before it is over.** No
/// pick is read here at all. A live round shows who is ahead by points
/// alone: the policy's live result also weighs whether a member predicted,
/// which would tell about picks on fixtures not kicked off. A settled
/// round shows the policy's result, the one the table counts.
///
/// Only the caller's own group is read. Never throws; a caller with no seat
/// gets `h2h.not_seated`, a round the month does not have
/// `h2h.round_unknown`.
final class GetMyH2hGroupRound {
  /// Creates the use-case over its collaborators.
  const GetMyH2hGroupRound({
    required GetMyH2hLeague league,
    required H2hSheetReader sheets,
  }) : _league = league,
       _sheets = sheets;

  final GetMyH2hLeague _league;
  final H2hSheetReader _sheets;

  /// Reads round [round] of [principal]'s group.
  Future<Result<MyH2hGroupRound>> call({
    required AuthenticatedUser principal,
    required int round,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final leagueResult = await _league(principal: principal);
    if (leagueResult is Err<MyH2hLeague>) {
      return Result.err(leagueResult.error);
    }
    final league = (leagueResult as Ok<MyH2hLeague>).value;
    final seat = league.seat;
    if (league.state != H2hLeagueState.open || seat == null) {
      return const Result.err(
        AppError.invariant(
          'h2h.not_seated',
          'The caller holds no seat this month',
        ),
      );
    }
    MyH2hRound? view;
    for (final candidate in league.rounds) {
      if (candidate.round.number == round) {
        view = candidate;
        break;
      }
    }
    if (view == null) {
      return const Result.err(
        AppError.invariant(
          'h2h.round_unknown',
          'The month has no round with this number',
        ),
      );
    }
    if (view.opponentHidden) {
      return Result.ok(
        MyH2hGroupRound(
          round: view.round,
          phase: h2hRoundPhasesOf(league.rounds)[view.round.number]!,
          readerId: league.readerId,
          pairs: const <H2hGroupPair>[],
          profiles: league.profiles,
          pairsHidden: true,
          revealsAt: view.revealsAt,
        ),
      );
    }

    final sheetResult = await _sheets.sheetOf(
      leagueId: seat.leagueId,
      rounds: [for (final r in league.rounds) r.round],
    );
    if (sheetResult is Err<H2hGroupSheet>) {
      return Result.err(sheetResult.error);
    }
    final sheet = (sheetResult as Ok<H2hGroupSheet>).value;

    // NK183: the seats' holders in that round (a seat swap of 0189 changes
    // the holder from its round on).
    final members = List<H2hMember>.of(h2hMembersIn(sheet, round))
      ..sort((a, b) => a.slot.compareTo(b.slot));
    final bySlot = <int, H2hMember>{for (final m in members) m.slot: m};

    final started =
        view.status == H2hRoundStatus.live ||
        view.status == H2hRoundStatus.settled;
    final matchOf = <UserId, H2hMatch>{};
    if (started) {
      for (final standing in H2hLeaguePolicy.table(
        capacity: seat.capacity,
        members: sheet.members,
        standIns: H2hLeaguePolicy.usesStandIns(
          monthStart: seat.monthStart,
          division: seat.division,
          groupIndex: seat.groupIndex,
        ),
        rounds: [view.round.ref],
        scores: sheet.scores,
        turns: sheet.turns,
      )) {
        if (standing.matches.isNotEmpty) {
          matchOf[standing.userId] = standing.matches.single;
        }
      }
    }

    final reader = league.readerId;
    final paired = <UserId>{};
    final mine = <H2hGroupPair>[];
    final others = <H2hGroupPair>[];
    for (final member in members) {
      if (paired.contains(member.userId)) {
        continue;
      }
      final candidate =
          bySlot[H2hLeaguePolicy.opponentSlot(
            slot: member.slot,
            round: H2hLeaguePolicy.turnOf(round: round, turns: sheet.turns),
            capacity: seat.capacity,
          )];
      final opponent =
          candidate != null &&
              candidate.userId != member.userId &&
              !paired.contains(candidate.userId)
          ? candidate
          : null;
      paired.add(member.userId);
      if (opponent != null) {
        paired.add(opponent.userId);
      }
      // The caller is first in their own match. In other pairs, the
      // present member is first when the new average rule applies.
      final memberMatch = matchOf[member.userId];
      final opponentMatch = opponent == null ? null : matchOf[opponent.userId];
      final flipForAverage =
          opponent != null &&
          H2hLeaguePolicy.usesWalkoverRule(
            day: view.round.day,
            round: view.round.number,
          ) &&
          memberMatch != null &&
          opponentMatch != null &&
          !memberMatch.present &&
          opponentMatch.present &&
          member.userId != reader;
      final flip =
          (opponent != null && opponent.userId == reader) || flipForAverage;
      final home = flip ? opponent.userId : member.userId;
      // NK172_016
      final away = opponent == null
          ? null
          : (flip ? member.userId : opponent.userId);
      final pair = _pair(
        home: home,
        away: away,
        settled: view.status == H2hRoundStatus.settled,
        matchOf: matchOf,
      );
      if (home == reader || away == reader) {
        mine.add(pair);
      } else {
        others.add(pair);
      }
    }

    return Result.ok(
      MyH2hGroupRound(
        round: view.round,
        phase: h2hRoundPhasesOf(league.rounds)[view.round.number]!,
        readerId: reader,
        pairs: List<H2hGroupPair>.unmodifiable([...mine, ...others]),
        profiles: league.profiles,
      ),
    );
  }

  static H2hGroupPair _pair({
    required UserId home,
    required UserId? away,
    required bool settled,
    required Map<UserId, H2hMatch> matchOf,
  }) {
    final homeMatch = matchOf[home];
    if (homeMatch == null) {
      return H2hGroupPair(
        home: home,
        away: away,
        homePoints: null,
        awayPoints: null,
        winner: null,
      );
    }
    final awayMatch = away == null ? null : matchOf[away];
    // NK216_9: a walkover (an absent side) from round 7 of November 2026.
    final awayAbsent =
        awayMatch != null &&
        homeMatch.present &&
        !awayMatch.present &&
        H2hLeaguePolicy.usesWalkoverRule(
          day: homeMatch.day,
          round: homeMatch.round,
        );
    final homeAbsent =
        awayMatch != null &&
        !homeMatch.present &&
        awayMatch.present &&
        H2hLeaguePolicy.usesWalkoverRule(
          day: homeMatch.day,
          round: homeMatch.round,
        );
    final homePoints = homeMatch.points;
    final awayPoints = awayAbsent
        ? homeMatch.opponentPoints
        : awayMatch?.points.toDouble() ?? homeMatch.opponentPoints;

    final H2hPairWinner winner;
    if (!settled) {
      // NK172_017
      winner = _byPoints(homePoints.toDouble(), awayPoints);
    } else if (awayMatch == null || awayAbsent) {
      winner = switch (homeMatch.result) {
        // NK172_018
        H2hMatchResult.win => H2hPairWinner.home,
        H2hMatchResult.loss => H2hPairWinner.away,
        // NK278: from December 2026 a vacant seat is an absent opponent.
        H2hMatchResult.draw =>
          awayAbsent || (away == null && !homeMatch.opponentPresent)
              ? H2hPairWinner.homePoint
              : H2hPairWinner.draw,
      };
    } else if (homeAbsent) {
      winner = switch (awayMatch.result) {
        H2hMatchResult.win => H2hPairWinner.away,
        H2hMatchResult.draw => H2hPairWinner.awayPoint,
        H2hMatchResult.loss => H2hPairWinner.none,
      };
    } else if (homeMatch.result == H2hMatchResult.win) {
      winner = H2hPairWinner.home;
    } else if (awayMatch.result == H2hMatchResult.win) {
      winner = H2hPairWinner.away;
    } else if (homeMatch.result == H2hMatchResult.draw) {
      winner = H2hPairWinner.draw;
    } else {
      winner = H2hPairWinner.none;
    }
    // NK450: beating no stand-in gives the absent side nothing.
    final lostToStandIn =
        settled &&
        ((homeMatch.standInId != null && winner == H2hPairWinner.away) ||
            (awayMatch?.standInId != null && winner == H2hPairWinner.home));
    return H2hGroupPair(
      home: home,
      away: away,
      homePoints: homePoints,
      awayPoints: awayPoints,
      winner: lostToStandIn ? H2hPairWinner.none : winner,
      awayAbsent: awayAbsent,
    );
    // NK172_019
  }

  static H2hPairWinner _byPoints(double home, double away) {
    if (home > away) {
      return H2hPairWinner.home;
    }
    if (home < away) {
      return H2hPairWinner.away;
    }
    return H2hPairWinner.draw;
  }
}
