import 'dart:convert';
import 'dart:typed_data';

import 'package:infrastructure/infrastructure.dart';
import 'package:test/test.dart';

void main() {
  group('estimateDbValueBytes', () {
    test('text counts its UTF-8 bytes', () {
      for (final text in <String>[
        '',
        'exact_scoreline',
        '\u0646\u062e\u0628\u0629',
        'a\u00e9\u20ac\u{1F3C6}',
      ]) {
        expect(estimateDbValueBytes(text), utf8.encode(text).length);
      }
    });

    test('numbers, instants, flags and nulls have a fixed size', () {
      expect(estimateDbValueBytes(7), 8);
      expect(estimateDbValueBytes(7.5), 8);
      expect(estimateDbValueBytes(DateTime.utc(2026, 12, 14)), 8);
      expect(estimateDbValueBytes(true), 1);
      expect(estimateDbValueBytes(null), 0);
    });

    test('bytes, arrays and json count what they hold', () {
      expect(estimateDbValueBytes(Uint8List(300)), 300);
      expect(estimateDbValueBytes(<int>[1, 2, 3]), 24);
      expect(
        estimateDbValueBytes(<String, Object?>{
          'ab': 'cde',
          'n': <Object?>[1, null],
        }),
        2 + 3 + 1 + 8,
      );
    });

    test('rows add their values, not their column names', () {
      expect(
        estimateDbRowsBytes(<Map<String, Object?>>[
          <String, Object?>{'participant_id': 'abc', 'total_points': 12},
          <String, Object?>{'participant_id': 'de', 'total_points': null},
        ]),
        3 + 8 + 2,
      );
    });
  });

  group('DbEgressTally', () {
    test('adds per key and statement, the largest first', () {
      final tally = DbEgressTally()
        ..note(key: '/a', statement: 'SELECT 1', rows: 1, bytes: 10)
        ..note(key: '/b', statement: 'SELECT 1', rows: 5, bytes: 900)
        ..note(key: '/a', statement: 'SELECT 1', rows: 2, bytes: 30);

      final report = tally.drain();

      expect(report.entries.map((e) => e.key), <String>['/b', '/a']);
      final a = report.entries.last;
      expect((a.statement, a.calls, a.rows, a.bytes), ('SELECT 1', 2, 3, 40));
      expect((report.calls, report.rows, report.bytes), (3, 8, 940));
    });

    test('drain starts again from nothing', () {
      final tally = DbEgressTally()
        ..note(key: '/a', statement: 's', rows: 1, bytes: 1)
        ..drain();

      expect(tally.drain().entries, isEmpty);
    });

    test('past the bound, the rest is summed under one entry', () {
      final tally = DbEgressTally(maxEntries: 2);
      for (var i = 0; i < 5; i++) {
        tally.note(key: '/$i', statement: 's', rows: 1, bytes: 10);
      }
      tally.note(key: '/0', statement: 's', rows: 1, bytes: 10);

      final report = tally.drain();

      expect(report.entries, hasLength(3));
      expect(report.entries.first.key, DbEgressTally.overflow);
      expect(report.entries.first.calls, 3);
      expect((report.calls, report.bytes), (6, 60));
    });
  });
}
