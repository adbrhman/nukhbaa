// NKimp01b: the size of what the server answers, added up per route.
//
// The size is the one the response declares in `content-length`. This file is
// handed the headers only, so it can never read a body. A string, JSON or
// bytes body declares its size; one that does not is counted apart. It is the
// size before any compression on the way to the phone.

/// The bytes [headers] declare for a response's body, or null when they
/// declare none, or nothing that is a size.
int? declaredResponseBytes(Map<String, String> headers) {
  final int? bytes = int.tryParse(headers['content-length'] ?? '');
  return bytes == null || bytes < 0 ? null : bytes;
}

/// What one route answered since the last [ResponseSizeTally.drain].
final class ResponseSizeEntry {
  /// Creates the entry.
  const ResponseSizeEntry({
    required this.key,
    required this.calls,
    required this.unsized,
    required this.bytes,
    required this.largest,
  });

  /// The route: a method and a path without ids.
  final String key;

  /// Every response, with a declared size or not.
  final int calls;

  /// The responses that declared no size; they add nothing to [bytes].
  final int unsized;

  /// The sum of the declared sizes.
  final int bytes;

  /// The largest single declared size.
  final int largest;
}

/// Adds up response sizes per route, in this process only.
final class ResponseSizeTally {
  /// Creates an empty tally that names at most [maxEntries] routes.
  ResponseSizeTally({this.maxEntries = 500})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  /// The key of what arrives once [maxEntries] routes are named. A caller
  /// chooses the path it asks for, so the map must not grow without end.
  static const String overflow = '(other)';

  // NKimp01c_1
  /// The tally of this process, or null while nothing is counted. The egress
  /// report sets it, and the request log notes each response into it.
  static ResponseSizeTally? active;

  /// The most routes named between two drains.
  final int maxEntries;

  final Map<String, _Sum> _sums = <String, _Sum>{};

  /// Notes one response of [key] with these [headers].
  void note({required String key, required Map<String, String> headers}) {
    final bool named = _sums.containsKey(key) || _sums.length < maxEntries;
    final _Sum sum = _sums[named ? key : overflow] ??= _Sum();
    sum.calls++;
    final int? bytes = declaredResponseBytes(headers);
    if (bytes == null) {
      sum.unsized++;
      return;
    }
    sum.bytes += bytes;
    if (bytes > sum.largest) sum.largest = bytes;
  }

  /// Returns what was noted, the most bytes first, and starts again from
  /// nothing.
  List<ResponseSizeEntry> drain() {
    final List<ResponseSizeEntry> entries = <ResponseSizeEntry>[
      for (final MapEntry<String, _Sum> held in _sums.entries)
        ResponseSizeEntry(
          key: held.key,
          calls: held.value.calls,
          unsized: held.value.unsized,
          bytes: held.value.bytes,
          largest: held.value.largest,
        ),
    ];
    _sums.clear();
    entries.sort((ResponseSizeEntry a, ResponseSizeEntry b) {
      var order = b.bytes.compareTo(a.bytes);
      if (order == 0) order = b.calls.compareTo(a.calls);
      if (order == 0) order = a.key.compareTo(b.key);
      return order;
    });
    return List<ResponseSizeEntry>.unmodifiable(entries);
  }
}

final class _Sum {
  int calls = 0;
  int unsized = 0;
  int bytes = 0;
  int largest = 0;
}
