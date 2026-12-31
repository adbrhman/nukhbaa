// NKimp01b
import 'package:dart_frog/dart_frog.dart';
import 'package:server/http/response_size_tally.dart';
import 'package:test/test.dart';

Map<String, String> _sized(int bytes) => <String, String>{
  'content-length': '$bytes',
};

void main() {
  group('declaredResponseBytes', () {
    test('a text body declares its bytes, not its characters', () {
      // Four Arabic letters, two UTF-8 bytes each.
      final Response response = Response(body: '\u0646\u062e\u0628\u0629');

      expect(declaredResponseBytes(response.headers), 8);
    });

    test('a JSON body and a bytes body declare their size', () {
      final Response json = Response.json(body: <String, int>{'a': 1});
      final Response bytes = Response.bytes(body: <int>[1, 2, 3]);

      expect(declaredResponseBytes(json.headers), '{"a":1}'.length);
      expect(declaredResponseBytes(bytes.headers), 3);
    });

    test('no header, or one that is not a size, is no size', () {
      expect(declaredResponseBytes(const <String, String>{}), isNull);
      expect(declaredResponseBytes(_sized(-1)), isNull);
      expect(
        declaredResponseBytes(const <String, String>{'content-length': 'x'}),
        isNull,
      );
    });
  });

  group('ResponseSizeTally', () {
    test('adds up per route, the most bytes first', () {
      final tally = ResponseSizeTally()
        ..note(key: 'GET /small', headers: _sized(10))
        ..note(key: 'GET /big', headers: _sized(100))
        ..note(key: 'GET /big', headers: _sized(300))
        ..note(key: 'GET /big', headers: const <String, String>{});

      final List<ResponseSizeEntry> entries = tally.drain();

      expect(entries.map((e) => e.key), ['GET /big', 'GET /small']);
      expect(entries.first.calls, 3);
      expect(entries.first.unsized, 1);
      expect(entries.first.bytes, 400);
      expect(entries.first.largest, 300);
      expect(tally.drain(), isEmpty);
    });

    test('routes past the limit share one key and lose no bytes', () {
      final tally = ResponseSizeTally(maxEntries: 1)
        ..note(key: 'GET /a', headers: _sized(1))
        ..note(key: 'GET /b', headers: _sized(2))
        ..note(key: 'GET /c', headers: _sized(3))
        ..note(key: 'GET /a', headers: _sized(4));

      final Map<String, int> bytes = <String, int>{
        for (final entry in tally.drain()) entry.key: entry.bytes,
      };

      expect(bytes, <String, int>{'GET /a': 5, ResponseSizeTally.overflow: 5});
    });
  });
}
