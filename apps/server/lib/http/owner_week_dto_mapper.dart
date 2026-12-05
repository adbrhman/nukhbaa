/// Maps the owners' page of the weekly contest (script 417) to its wire
/// shapes. The picture URLs are built here, at the HTTP edge, the one layer
/// that owns the route shapes.
library;

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';

// NK417b_02
/// The server-relative URL of a celebration picture of a week, the month's
/// shape (`/champions/{season}/photos/{user}`) with the week's Monday. The
/// `v` parameter is the picture's time in epoch milliseconds: a replaced
/// picture is a new URL, so no device keeps the old one from its cache.
String weekPhotoUrlOf({
  required WeekWindow week,
  required UserId userId,
  required DateTime updatedAt,
}) =>
    '/weeks/${week.key}/photos/${userId.value}'
    '?v=${updatedAt.toUtc().millisecondsSinceEpoch}';

String _iso(DateTime at) => at.toUtc().toIso8601String();

/// One crowning of a week on the wire.
OwnerWeekChampionDto ownerWeekChampionToDto(WeekChampion champion) {
  final DateTime? photoAt = champion.photoUpdatedAt;
  final DateTime? avatarAt = champion.avatarUpdatedAt;
  final DateTime? supersededAt = champion.supersededAt;
  return OwnerWeekChampionDto(
    userId: champion.userId.value,
    displayName: champion.displayName,
    points: champion.points,
    exactCount: champion.exactCount,
    decidedCount: champion.decidedCount,
    source: champion.source.name,
    crownedAt: _iso(champion.crownedAt),
    crownedBy: champion.crownedBy.value,
    reason: champion.reason,
    supersededAt: supersededAt == null ? null : _iso(supersededAt),
    photoUrl: photoAt == null
        ? null
        : weekPhotoUrlOf(
            week: champion.week,
            userId: champion.userId,
            updatedAt: photoAt,
          ),
    avatarUrl: avatarAt == null
        ? null
        : avatarUrlOf(userId: champion.userId, updatedAt: avatarAt),
  );
}

/// One standing podium place of a week on the wire.
OwnerWeekPodiumDto ownerWeekPodiumToDto(WeekPodiumPlace place) {
  final DateTime? photoAt = place.photoUpdatedAt;
  final DateTime? avatarAt = place.avatarUpdatedAt;
  return OwnerWeekPodiumDto(
    place: place.place,
    userId: place.userId.value,
    displayName: place.displayName,
    points: place.points,
    exactCount: place.exactCount,
    decidedCount: place.decidedCount,
    photoUrl: photoAt == null
        ? null
        : weekPhotoUrlOf(
            week: place.week,
            userId: place.userId,
            updatedAt: photoAt,
          ),
    avatarUrl: avatarAt == null
        ? null
        : avatarUrlOf(userId: place.userId, updatedAt: avatarAt),
  );
}

OwnerWeekBoardLineDto _boardLine(WeekBoardEntry entry) {
  final UserId? avatarUser = entry.avatarUserId;
  final DateTime? avatarAt = entry.avatarUpdatedAt;
  return OwnerWeekBoardLineDto(
    rank: entry.rank,
    userId: entry.userId.value,
    displayName: entry.displayName,
    points: entry.points,
    exactCount: entry.exactCount,
    outcomeCount: entry.outcomeCount,
    decidedCount: entry.decidedCount,
    fixturesScored: entry.fixturesScored,
    priorPoints: entry.priorPoints,
    avatarUrl: avatarUser == null || avatarAt == null
        ? null
        : avatarUrlOf(userId: avatarUser, updatedAt: avatarAt),
  );
}

OwnerWeekStateDto _state(WeekCrownState state) {
  final DateTime? lastResultAt = state.lastResultAt;
  return OwnerWeekStateDto(
    fixtures: state.fixtures,
    waiting: state.waiting,
    skipped: state.skipped,
    rescore: state.rescore,
    waitingNames: state.waitingNames,
    skippedNames: state.skippedNames,
    lastResultAt: lastResultAt == null ? null : _iso(lastResultAt),
  );
}

OwnerWeekSummaryDto _summary(OwnerWeekSummary line) {
  final WeekChampion? champion = line.champion;
  return OwnerWeekSummaryDto(
    week: line.week.key,
    startsAt: _iso(line.week.startAt),
    endsAt: _iso(line.week.endAt),
    isOver: line.isOver,
    champion: champion == null ? null : ownerWeekChampionToDto(champion),
    podium: [for (final place in line.podium) ownerWeekPodiumToDto(place)],
  );
}

/// The owners' list of weeks on the wire, in the order given.
OwnerWeeksDto ownerWeeksToDto(List<OwnerWeekSummary> weeks) => OwnerWeeksDto(
  weeks: [for (final OwnerWeekSummary line in weeks) _summary(line)],
);

/// One week as the owner reads it, on the wire.
OwnerWeekDetailDto ownerWeekDetailToDto(OwnerWeekDetail detail) {
  final WeekChampion? champion = detail.champion;
  return OwnerWeekDetailDto(
    week: detail.week.key,
    startsAt: _iso(detail.week.startAt),
    endsAt: _iso(detail.week.endAt),
    isOver: detail.isOver,
    state: _state(detail.state),
    champion: champion == null ? null : ownerWeekChampionToDto(champion),
    history: [
      for (final WeekChampion row in detail.history)
        ownerWeekChampionToDto(row),
    ],
    podium: [
      for (final WeekPodiumPlace place in detail.podium)
        ownerWeekPodiumToDto(place),
    ],
    board: [for (final WeekBoardEntry entry in detail.board) _boardLine(entry)],
    leaderCount: detail.leaderCount,
  );
}
