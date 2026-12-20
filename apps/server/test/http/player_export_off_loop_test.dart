import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:test/test.dart';

/// The export PDF is built off the main isolate, one at a time (tmo09a):
/// the job runs in another isolate, two jobs started together run in
/// order, a failed job does not stop the next one, and the real PDF of a
/// small export still comes out with its Arabic font.
Future<SendPort> _where() async => Isolate.current.controlPort;

Future<(int, int)> _busy() async {
  final start = DateTime.now().microsecondsSinceEpoch;
  sleep(const Duration(milliseconds: 150));
  return (start, DateTime.now().microsecondsSinceEpoch);
}

Future<int> _boom() async => throw StateError('boom');

Future<int> _seven() async => 7;

void main() {
  final fonts = PlayerExportFonts.load('assets/fonts');

  final data = PlayerExportData(
    shortId: '88888888',
    displayName: '\u0639\u0644\u064a',
    h2hMonths: <H2hExportMonth>[
      H2hExportMonth(
        monthStart: DateTime.utc(2026, 12),
        group: '1',
        rank: 2,
        won: 1,
        drawn: 0,
        lost: 0,
        pointsFor: 5,
        exactCount: 1,
        rounds: <H2hExportRound>[
          H2hExportRound(
            round: 1,
            day: DateTime.utc(2026, 12, 3),
            opponent: '\u0645\u062d\u0645\u062f',
            points: 3,
            exactCount: 1,
            present: true,
          ),
        ],
        moves: const <H2hExportMove>[],
      ),
    ],
    monthlyMonths: const <MonthlyExportMonth>[],
    rooms: const <FriendsExportRoom>[],
  );

  test('the job runs in another isolate', () async {
    final there = await runPdfJobOffLoop<SendPort>(_where);

    expect(there, isNot(equals(Isolate.current.controlPort)));
  });

  test('two jobs started together run one after the other', () async {
    final first = runPdfJobOffLoop<(int, int)>(_busy);
    final second = runPdfJobOffLoop<(int, int)>(_busy);

    final (firstStart, firstEnd) = await first;
    final (secondStart, secondEnd) = await second;

    expect(firstEnd, greaterThan(firstStart));
    expect(secondEnd, greaterThan(secondStart));
    expect(secondStart, greaterThanOrEqualTo(firstEnd));
  });

  test('a failed job reaches its caller and the next one still runs', () async {
    await expectLater(runPdfJobOffLoop<int>(_boom), throwsA(anything));

    expect(await runPdfJobOffLoop<int>(_seven), 7);
  });

  test(
    'the PDF of a small export comes out of the second isolate',
    () async {
      final Uint8List bytes = await buildPlayerPdfOffLoop(
        data,
        false,
        fonts,
        scope: 'h2h',
        month: DateTime.utc(2026, 12),
      );

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    },
    skip: fonts.available
        ? false
        : 'the Arabic font files are not under the working directory',
  );

  test('the row count adds every round, entry and room round', () {
    expect(playerExportRowCount(data), 1);
  });

  test('the timing line is one line of fixed words and numbers', () {
    final line = playerExportTimingLine(
      requestId: 'ab12cd',
      format: 'pdf',
      scope: 'all',
      rows: 3309,
      readMs: 21000,
      totalMs: 53000,
      parts: <String, int>{
        'ahead': 0,
        'isolate_ms': 31000,
        'overhead_ms': 900,
        'font_ms': 120,
        'build_ms': 800,
        'save_ms': 29000,
        'kb': 398,
      },
    );

    expect(
      line,
      '[export-timing] id=ab12cd format=pdf scope=all rows=3309 '
      'read_ms=21000 total_ms=53000 ahead=0 isolate_ms=31000 '
      'overhead_ms=900 font_ms=120 build_ms=800 save_ms=29000 kb=398',
    );
  });

  test('the timing line hides what is not a request id, format or scope', () {
    final line = playerExportTimingLine(
      requestId: 'x\n[slow-request] y',
      format: 'evil',
      scope: 'evil',
      rows: 0,
      readMs: 1,
      totalMs: 2,
    );

    expect(line.contains('\n'), isFalse);
    expect(line, contains('id=- format=xlsx scope=?'));
  });

  test(
    'the timed PDF carries the stage times and the same kind of bytes',
    () async {
      final (bytes, parts) = await buildPlayerPdfOffLoopTimed(
        data,
        false,
        fonts,
        scope: 'h2h',
        month: DateTime.utc(2026, 12),
      );

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      for (final key in <String>[
        'font_ms',
        'build_ms',
        'save_ms',
        'kb',
        'ahead',
        'isolate_ms',
        'overhead_ms',
      ]) {
        expect(parts.containsKey(key), isTrue, reason: key);
      }
      expect(parts['ahead'], 0);
    },
    skip: fonts.available
        ? false
        : 'the Arabic font files are not under the working directory',
  );
}
