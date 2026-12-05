/// Maps the weekly contest as the players read it (script 418b) to its wire
/// shapes: the champions of the weeks with their podium, and a week's board.
/// The picture URLs are built here, at the HTTP edge, the one layer that owns
/// the route shapes; the week's picture URL is the one the owners' page
/// already uses ([weekPhotoUrlOf]).
library;

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';
import 'package:server/http/owner_week_dto_mapper.dart' show weekPhotoUrlOf;

// NK418b_03
String _iso(DateTime at) => at.toUtc().toIso8601String();

/// One crowned champion of a week on the wire. The celebration runs for
/// [ListWeekChampions.celebrationWindow] from the week's end.
WeekChampionDto weekChampionToDto(WeekChampion champion) {
  final DateTime? photoAt = champion.photoUpdatedAt;
  final DateTime? avatarAt = champion.avatarUpdatedAt;
  return WeekChampionDto(
    week: champion.week.key,
    userId: champion.userId.value,
    displayName: champion.displayName,
    points: champion.points,
    exactCount: champion.exactCount,
    decidedCount: champion.decidedCount,
    crownedAt: _iso(champion.crownedAt),
    celebrateUntil: _iso(ListWeekChampions.celebrateUntil(champion)),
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

/// One podium place of a week on the wire. Its celebration picture is served
/// by the week's picture route, which covers the podium.
WeekPodiumDto weekPodiumToDto(WeekPodiumPlace place) {
  final DateTime? photoAt = place.photoUpdatedAt;
  final DateTime? avatarAt = place.avatarUpdatedAt;
  return WeekPodiumDto(
    week: place.week.key,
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

/// The champions of the weeks on the wire, in the order given, with the
/// podium when it is given.
WeekChampionsDto weekChampionsToDto(
  List<WeekChampion> champions, {
  List<WeekPodiumPlace> podium = const <WeekPodiumPlace>[],
}) => WeekChampionsDto(
  champions: [
    for (final WeekChampion champion in champions) weekChampionToDto(champion),
  ],
  podium: [for (final WeekPodiumPlace place in podium) weekPodiumToDto(place)],
);

WeekBoardEntryDto _entry(WeekBoardEntry entry) {
  final UserId? avatarUser = entry.avatarUserId;
  final DateTime? avatarAt = entry.avatarUpdatedAt;
  return WeekBoardEntryDto(
    rank: entry.rank,
    userId: entry.userId.value,
    displayName: entry.displayName,
    points: entry.points,
    exactCount: entry.exactCount,
    outcomeCount: entry.outcomeCount,
    decidedCount: entry.decidedCount,
    fixturesScored: entry.fixturesScored,
    avatarUrl: avatarUser == null || avatarAt == null
        ? null
        : avatarUrlOf(userId: avatarUser, updatedAt: avatarAt),
  );
}

/// A week's board on the wire, as [now] sees it. The points held before the
/// week (the owners' tie-break figure) are not part of it.
WeekBoardDto weekBoardToDto(WeekBoard board, {required DateTime now}) =>
    WeekBoardDto(
      week: board.window.key,
      startsAt: _iso(board.window.startAt),
      endsAt: _iso(board.window.endAt),
      isOver: board.window.isOverAt(now),
      entries: [
        for (final WeekBoardEntry entry in board.entries) _entry(entry),
      ],
    );
