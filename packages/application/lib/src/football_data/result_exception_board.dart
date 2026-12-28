/// Why a match that should be over still has no result (additions plan R04a).
library;

/// What stops the automatic settlement of one fixture.
enum ResultExceptionReason {
  /// The provider has given no final score long after kickoff.
  overdue,

  /// The provider calls the match postponed.
  postponed,

  /// The provider calls the match cancelled.
  cancelled,

  /// The provider's score disagrees with an admin's correction.
  correctionUnsettled,
}

/// One fixture the results sync left for an admin.
final class ResultException {
  /// Creates the entry.
  const ResultException({
    required this.fixtureId,
    required this.reason,
    required this.kickoffAt,
  });

  /// The app's fixture id.
  final String fixtureId;

  /// Why it is not settled.
  final ResultExceptionReason reason;

  /// Kickoff, UTC.
  final DateTime kickoffAt;
}

/// The exceptions the results sync found, in the server's memory. A restart
/// empties it, and the next runs fill it again for the fixtures they still ask
/// about. An entry can outlive a result an admin enters late, so a reader
/// keeps only the fixtures that still have none.
final class ResultExceptionBoard {
  /// Creates the board.
  ResultExceptionBoard({this.keepFor = const Duration(days: 31)});

  /// How long after kickoff an entry is kept.
  final Duration keepFor;

  final Map<String, ResultException> _byFixture = <String, ResultException>{};

  /// Stores [entry], replacing the fixture's earlier one.
  void put(ResultException entry) => _byFixture[entry.fixtureId] = entry;

  /// Forgets [fixtureId].
  void remove(String fixtureId) => _byFixture.remove(fixtureId);

  /// Every entry, earliest kickoff first.
  List<ResultException> all() =>
      _byFixture.values.toList()
        ..sort((a, b) => a.kickoffAt.compareTo(b.kickoffAt));

  /// Drops the entries older than [keepFor], and those kicked off since
  /// [windowStart] that are no longer [waiting] for a result.
  void prune({
    required DateTime now,
    required DateTime windowStart,
    required Set<String> waiting,
  }) {
    _byFixture.removeWhere(
      (fixtureId, entry) =>
          now.difference(entry.kickoffAt) > keepFor ||
          (!entry.kickoffAt.isBefore(windowStart) &&
              !waiting.contains(fixtureId)),
    );
  }
}
