import 'dart:typed_data';

// How much the server's statements read from the database, by estimated
// size (egr02a).
//
// The Supabase quota is counted in bytes and `pg_stat_statements` counts
// rows only. The estimate is the length of the values the driver hands over,
// not the bytes of the protocol, so it ranks statements against each other;
// the owner calibrates its total against the Usage page.

/// The estimated size of one value of a result row.
int estimateDbValueBytes(Object? value) => switch (value) {
  null => 0,
  bool() => 1,
  num() || DateTime() => 8,
  final String text => _utf8Length(text),
  final TypedData bytes => bytes.lengthInBytes,
  final Iterable<Object?> items => items.fold<int>(
    0,
    (int sum, Object? item) => sum + estimateDbValueBytes(item),
  ),
  final Map<Object?, Object?> map => map.entries.fold<int>(
    0,
    (int sum, MapEntry<Object?, Object?> entry) =>
        sum +
        estimateDbValueBytes(entry.key) +
        estimateDbValueBytes(entry.value),
  ),
  _ => _utf8Length(value.toString()),
};

/// The estimated size of [rows]: their values, without the column names.
int estimateDbRowsBytes(List<Map<String, Object?>> rows) {
  var bytes = 0;
  for (final Map<String, Object?> row in rows) {
    for (final Object? value in row.values) {
      bytes += estimateDbValueBytes(value);
    }
  }
  return bytes;
}

// Counted in place: encoding a second copy of every value read would cost
// more than the estimate is worth.
int _utf8Length(String text) {
  var length = 0;
  for (final int rune in text.runes) {
    length += rune < 0x80
        ? 1
        : rune < 0x800
        ? 2
        : rune < 0x10000
        ? 3
        : 4;
  }
  return length;
}

/// What one statement read under one request key.
final class DbEgressEntry {
  /// Creates the entry.
  const DbEgressEntry({
    required this.key,
    required this.statement,
    required this.calls,
    required this.rows,
    required this.bytes,
  });

  /// Who asked: a route, or a job.
  final String key;

  /// The statement's text, without its parameters.
  final String statement;

  /// Times it ran.
  final int calls;

  /// Rows it returned.
  final int rows;

  /// Their estimated size.
  final int bytes;
}

/// Everything noted since the last [DbEgressTally.drain].
final class DbEgressReport {
  /// Creates a report over [entries], already sorted.
  const DbEgressReport(this.entries);

  /// The entries, the largest [DbEgressEntry.bytes] first.
  final List<DbEgressEntry> entries;

  /// Statements run.
  int get calls => entries.fold(0, (int sum, entry) => sum + entry.calls);

  /// Rows returned.
  int get rows => entries.fold(0, (int sum, entry) => sum + entry.rows);

  /// Estimated bytes read.
  int get bytes => entries.fold(0, (int sum, entry) => sum + entry.bytes);
}

/// Adds up reads per (request key, statement), in this process only.
final class DbEgressTally {
  /// Creates an empty tally that names at most [maxEntries] pairs.
  DbEgressTally({this.maxEntries = 1000})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  /// The key and statement of what arrives once [maxEntries] pairs are
  /// named, so the totals stay whole and the memory stays bounded.
  static const String overflow = '(other)';

  /// The most pairs named between two drains.
  final int maxEntries;

  final Map<(String, String), _Sum> _sums = <(String, String), _Sum>{};

  /// Notes one run of [statement] under [key] that returned [rows] rows of
  /// [bytes] estimated bytes ([estimateDbRowsBytes]).
  void note({
    required String key,
    required String statement,
    required int rows,
    required int bytes,
  }) {
    var id = (key, statement);
    if (!_sums.containsKey(id) && _sums.length >= maxEntries) {
      id = (overflow, overflow);
    }
    final _Sum sum = _sums[id] ??= _Sum();
    sum.calls++;
    sum.rows += rows;
    sum.bytes += bytes;
  }

  /// Returns what was noted, largest first, and starts again from nothing.
  DbEgressReport drain() {
    final List<DbEgressEntry> entries = <DbEgressEntry>[
      for (final MapEntry<(String, String), _Sum> held in _sums.entries)
        DbEgressEntry(
          key: held.key.$1,
          statement: held.key.$2,
          calls: held.value.calls,
          rows: held.value.rows,
          bytes: held.value.bytes,
        ),
    ];
    _sums.clear();
    entries.sort((DbEgressEntry a, DbEgressEntry b) {
      var order = b.bytes.compareTo(a.bytes);
      if (order == 0) order = b.rows.compareTo(a.rows);
      if (order == 0) order = b.calls.compareTo(a.calls);
      if (order == 0) order = a.key.compareTo(b.key);
      if (order == 0) order = a.statement.compareTo(b.statement);
      return order;
    });
    return DbEgressReport(List<DbEgressEntry>.unmodifiable(entries));
  }
}

final class _Sum {
  int calls = 0;
  int rows = 0;
  int bytes = 0;
}
