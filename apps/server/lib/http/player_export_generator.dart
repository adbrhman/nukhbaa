/// Builds the export file of one player (NK429): an `.xlsx` workbook or an
/// A4 portrait PDF, Arabic shaped and right-to-left, from
/// [PlayerExportData]. One function a format; no policy of its own here.
///
/// The PDF embeds **IBM Plex Sans Arabic** Regular and Bold, the app's own
/// font, read from `assets/fonts/` of the server image: the `pdf`
/// package shapes Arabic (its own `arabic.dart` presentation forms, in the
/// 3.12.0 sources) and lays it out RTL (`bidi`). Excel needs no font: the
/// workbook carries UTF-8 text and the reader's own font draws it.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:application/application.dart';

/// The Arabic words of the file, in one place (escaped for this file's
/// ASCII safety; they are the same words the app's ARB files use).
final class PlayerExportWords {
  const PlayerExportWords._();

  static const String summary = 'ملخص';
  static const String player = 'اللاعب';
  static const String id = 'المعرّف';
  static const String h2h = 'المواجهات';
  static const String monthly = 'الدوري الشهري';
  static const String friends = 'غرف التحدي';
  static const String month = 'الشهر';
  static const String group = 'المجموعة';
  static const String rank = 'المركز';
  static const String won = 'فوز';
  static const String drawn = 'تعادل';
  static const String lost = 'خسر';
  static const String points = 'النقاط';
  static const String exact = 'الإصابات الدقيقة';
  static const String round = 'الجولة';
  static const String day = 'اليوم';
  static const String opponent = 'الخصم';
  static const String present = 'لعب؟';
  static const String moves = 'حركات المقاعد';
  static const String fromRound = 'من الجولة';
  static const String kind = 'النوع';
  static const String reason = 'السبب';
  static const String room = 'الغرفة';
  static const String league = 'الشلة';
  static const String movement = 'الحركة';
  static const String match = 'المباراة';
  static const String amount = 'القيمة';
  static const String noData = 'لا بيانات في هذا النطاق.';
  static const String cut = 'الملف مقتطع: بلغ سقف 5000 صف.';
}

/// The month label of [month]: `2027-01` style, short and unambiguous.
String _monthLabel(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';

/// The file's name, the owner's decided shape (decision 7):
/// `nukhbaa-player-<8>-<scope>-<yyyymmdd>.<ext>`, with the month picked
/// (435) before the date: `...-<scope>-<yyyy-mm>-<yyyymmdd>.<ext>`.
String playerExportFileName(
  String shortId,
  String scope,
  String format,
  DateTime now, {
  DateTime? month,
}) {
  final stamp =
      '${now.year}${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}';
  final picked = month == null ? '' : '${_monthLabel(month)}-';
  return 'nukhbaa-player-$shortId-$scope-$picked$stamp.$format';
}

/// The response content type of [format].
String playerExportContentType(String format) => format == 'pdf'
    ? 'application/pdf'
    : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// The `.xlsx` workbook of [data]: a summary sheet, then one sheet a
/// scope, right-to-left. [truncated] writes the cap's note INSIDE the
/// file (decision 9).
Uint8List buildPlayerExcel(PlayerExportData data, bool truncated) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  if (defaultSheet != null) {
    excel.delete(defaultSheet);
  }
  void add(String name, List<List<CellValue?>> rows) {
    final sheet = excel[name];
    sheet.isRTL = true;
    for (final row in rows) {
      sheet.appendRow(row);
    }
  }

  final summary = <List<CellValue?>>[
    <CellValue?>[
      TextCellValue(PlayerExportWords.player),
      TextCellValue(data.displayName),
    ],
    <CellValue?>[
      TextCellValue(PlayerExportWords.id),
      TextCellValue(data.shortId),
    ],
    if (truncated) <CellValue?>[TextCellValue(PlayerExportWords.cut)],
  ];
  add(PlayerExportWords.summary, summary);

  if (data.h2hMonths.isNotEmpty) {
    final rows = <List<CellValue?>>[
      <CellValue?>[
        TextCellValue(PlayerExportWords.month),
        TextCellValue(PlayerExportWords.group),
        TextCellValue(PlayerExportWords.rank),
        TextCellValue(PlayerExportWords.won),
        TextCellValue(PlayerExportWords.drawn),
        TextCellValue(PlayerExportWords.lost),
        TextCellValue(PlayerExportWords.points),
        TextCellValue(PlayerExportWords.exact),
        TextCellValue(PlayerExportWords.round),
        TextCellValue(PlayerExportWords.day),
        TextCellValue(PlayerExportWords.opponent),
        TextCellValue(PlayerExportWords.present),
      ],
    ];
    for (final m in data.h2hMonths) {
      for (final r in m.rounds) {
        rows.add(<CellValue?>[
          TextCellValue(_monthLabel(m.monthStart)),
          TextCellValue(m.group),
          IntCellValue(m.rank),
          IntCellValue(m.won),
          IntCellValue(m.drawn),
          IntCellValue(m.lost),
          IntCellValue(r.points),
          IntCellValue(r.exactCount),
          IntCellValue(r.round),
          TextCellValue(_monthLabel(r.day)),
          TextCellValue(r.opponent),
          TextCellValue(r.present ? 'نعم' : 'لا'),
        ]);
      }
      for (final mv in m.moves) {
        rows.add(<CellValue?>[
          TextCellValue(_monthLabel(m.monthStart)),
          TextCellValue(m.group),
          IntCellValue(0),
          IntCellValue(0),
          IntCellValue(0),
          IntCellValue(0),
          IntCellValue(0),
          IntCellValue(0),
          IntCellValue(mv.fromRound),
          TextCellValue(''),
          TextCellValue('${PlayerExportWords.moves}: ${mv.kind}'),
          TextCellValue(mv.reason),
        ]);
      }
    }
    if (truncated) {
      rows.add(<CellValue?>[TextCellValue(PlayerExportWords.cut)]);
    }
    add(PlayerExportWords.h2h, rows);
  }

  if (data.monthlyMonths.isNotEmpty) {
    final rows = <List<CellValue?>>[
      <CellValue?>[
        TextCellValue(PlayerExportWords.month),
        TextCellValue(PlayerExportWords.points),
        TextCellValue(PlayerExportWords.match),
        TextCellValue(PlayerExportWords.amount),
      ],
    ];
    for (final m in data.monthlyMonths) {
      for (final e in m.entries) {
        final match = [e.homeTeam, e.awayTeam].whereType<String>().join(' - ');
        rows.add(<CellValue?>[
          TextCellValue(m.label),
          IntCellValue(e.amount),
          TextCellValue(match.isEmpty ? e.fixtureId : match),
          TextCellValue(e.kind),
        ]);
      }
    }
    if (truncated) {
      rows.add(<CellValue?>[TextCellValue(PlayerExportWords.cut)]);
    }
    add(PlayerExportWords.monthly, rows);
  }

  if (data.rooms.isNotEmpty) {
    final rows = <List<CellValue?>>[
      <CellValue?>[
        TextCellValue(PlayerExportWords.room),
        TextCellValue(PlayerExportWords.league),
        TextCellValue(PlayerExportWords.round),
        TextCellValue(PlayerExportWords.points),
        TextCellValue(PlayerExportWords.exact),
      ],
    ];
    for (final room in data.rooms) {
      for (final r in room.rounds) {
        rows.add(<CellValue?>[
          TextCellValue(room.room),
          TextCellValue(room.groupName),
          IntCellValue(r.round),
          IntCellValue(r.points),
          IntCellValue(r.exactCount),
        ]);
      }
    }
    if (truncated) {
      rows.add(<CellValue?>[TextCellValue(PlayerExportWords.cut)]);
    }
    add(PlayerExportWords.friends, rows);
  }

  final bytes = excel.save();
  return Uint8List.fromList(bytes ?? <int>[]);
}

/// The fonts of the PDF: Regular and Bold IBM Plex Sans Arabic, empty
/// when the files are absent (the PDF is then disabled, never broken
/// Arabic -- decision 2-ج).
final class PlayerExportFonts {
  const PlayerExportFonts({this.regular, this.bold});

  const PlayerExportFonts.empty() : regular = null, bold = null;

  final Uint8List? regular;
  final Uint8List? bold;

  bool get available => regular != null && bold != null;

  /// Reads the two faces from [dir]; a missing file leaves that face
  /// null, never an exception.
  static PlayerExportFonts load(String dir) {
    Uint8List? read(String name) {
      try {
        return Uint8List.fromList(File('$dir/$name').readAsBytesSync());
      } on Object {
        return null;
      }
    }

    return PlayerExportFonts(
      regular: read('IBMPlexSansArabic-Regular.ttf'),
      bold: read('IBMPlexSansArabic-Bold.ttf'),
    );
  }
}

/// The Arabic month names of the PDF's choice line (Gregorian, as the
/// boards write them).
const List<String> _arabicMonthNames = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String _pdfMonthTitle(DateTime? month) => month == null
    ? 'كل الأشهر'
    : '${_arabicMonthNames[month.month - 1]} ${month.year}';

String _pdfScopeTitle(String scope) => switch (scope) {
  'h2h' => PlayerExportWords.h2h,
  'monthly' => PlayerExportWords.monthly,
  'friends' => PlayerExportWords.friends,
  _ => 'الكل',
};

/// One right-to-left line of the PDF (435). The plain `Header` and
/// `Paragraph` widgets draw left-to-right, which turned the Arabic title
/// and the player's name back to front; this line sets the direction and
/// sits at the right edge.
pw.Widget _rtlLine(
  String text, {
  double size = 12,
  bool bold = false,
  double top = 0,
  double bottom = 4,
}) => pw.Padding(
  padding: pw.EdgeInsets.only(top: top, bottom: bottom),
  child: pw.Align(
    alignment: pw.Alignment.centerRight,
    child: pw.Text(
      text,
      textDirection: pw.TextDirection.rtl,
      style: pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  ),
);

/// The A4 portrait PDF of [data], Arabic shaped and RTL. Never throws;
/// the route refuses a PDF without fonts BEFORE calling this. [scope] and
/// [month] only name the choice on the first lines (435): the reader has
/// already cut [data] to them.
Future<Uint8List> buildPlayerPdf(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts, {
  String scope = 'all',
  DateTime? month,
}) async => (await buildPlayerPdfTimed(
  data,
  truncated,
  fonts,
  scope: scope,
  month: month,
)).$1;

/// [buildPlayerPdf] with the time of each stage (tmo10b), in milliseconds:
/// `font_ms` (parsing the two font files), `build_ms` (the widgets and
/// the tables' strings), `save_ms` (layout, Arabic shaping, drawing and
/// the file's bytes: the `pdf` package does all of it inside `save`) and
/// `kb` (the size of the file). The bytes are the ones [buildPlayerPdf]
/// returns; only the clock is new.
Future<(Uint8List, Map<String, int>)> buildPlayerPdfTimed(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts, {
  String scope = 'all',
  DateTime? month,
}) async {
  final watch = Stopwatch()..start();
  final regular = pw.Font.ttf(ByteData.sublistView(fonts.regular!));
  final bold = pw.Font.ttf(ByteData.sublistView(fonts.bold!));
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final fontMs = watch.elapsedMilliseconds;
  watch.reset();
  final doc = pw.Document(theme: theme, title: 'تفاصيل ${data.displayName}');
  final body = <pw.Widget>[
    _rtlLine('تفاصيل اللاعب', size: 20, bold: true, bottom: 6),
    _rtlLine('${PlayerExportWords.player}: ${data.displayName}', size: 14),
    _rtlLine('${PlayerExportWords.id}: ${data.shortId}', size: 11),
    _rtlLine(
      'الاختيار: ${_pdfScopeTitle(scope)} — ${_pdfMonthTitle(month)}',
      size: 12,
      bold: true,
      top: 4,
    ),
    if (month != null && (scope == 'friends' || scope == 'all'))
      _rtlLine('غرف التحدي تُنسب إلى شهر إنشاء الغرفة', size: 10),
    if (truncated) _rtlLine(PlayerExportWords.cut, size: 11),
  ];
  var sections = 0;
  void section(String title, List<List<String>> table) {
    sections++;
    body.add(_rtlLine(title, size: 15, bold: true, top: 14, bottom: 6));
    if (table.length <= 1) {
      body.add(_rtlLine(PlayerExportWords.noData, size: 11));
      return;
    }
    body.add(
      pw.TableHelper.fromTextArray(
        headers: table.first,
        data: table.skip(1).toList(),
        headerDirection: pw.TextDirection.rtl,
        tableDirection: pw.TextDirection.rtl,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        border: const pw.TableBorder(),
      ),
    );
  }

  if (data.h2hMonths.isNotEmpty || scope == 'h2h') {
    final table = <List<String>>[
      <String>[
        PlayerExportWords.month,
        PlayerExportWords.group,
        PlayerExportWords.rank,
        PlayerExportWords.round,
        PlayerExportWords.opponent,
        PlayerExportWords.points,
      ],
      for (final m in data.h2hMonths)
        for (final r in m.rounds)
          <String>[
            _monthLabel(m.monthStart),
            m.group,
            '${m.rank}',
            '${r.round}',
            r.opponent,
            '${r.points}',
          ],
    ];
    section(PlayerExportWords.h2h, table);
  }
  if (data.monthlyMonths.isNotEmpty || scope == 'monthly') {
    final table = <List<String>>[
      <String>[
        PlayerExportWords.month,
        PlayerExportWords.match,
        PlayerExportWords.amount,
      ],
      for (final m in data.monthlyMonths)
        for (final e in m.entries)
          <String>[
            m.label,
            [e.homeTeam, e.awayTeam].whereType<String>().join(' - '),
            '${e.amount}',
          ],
    ];
    section(PlayerExportWords.monthly, table);
  }
  if (data.rooms.isNotEmpty || scope == 'friends') {
    final table = <List<String>>[
      <String>[
        PlayerExportWords.room,
        PlayerExportWords.league,
        PlayerExportWords.round,
        PlayerExportWords.points,
      ],
      for (final room in data.rooms)
        for (final r in room.rounds)
          <String>[room.room, room.groupName, '${r.round}', '${r.points}'],
    ];
    section(PlayerExportWords.friends, table);
  }
  if (sections == 0) {
    body.add(_rtlLine(PlayerExportWords.noData, size: 12, top: 14));
  }
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      maxPages: 200,
      build: (context) => body,
    ),
  );
  final buildMs = watch.elapsedMilliseconds;
  watch.reset();
  final bytes = await doc.save();
  final saveMs = watch.elapsedMilliseconds;
  return (
    bytes,
    <String, int>{
      'font_ms': fontMs,
      'build_ms': buildMs,
      'save_ms': saveMs,
      'kb': bytes.length ~/ 1024,
    },
  );
}

/// The tail of the PDF queue (tmo09a): each build starts when the one
/// before it has ended.
Future<void> _pdfQueueTail = Future<void>.value();

/// Runs [job] in a second isolate, one job at a time (tmo09a, 2026-12-20).
///
/// The PDF build is pure CPU (Arabic shaping and a table of up to 5000
/// rows) and the server has 0.2 vCPU: on the main isolate one export held
/// the event loop for 22 s on 2026-12-19 (`[loop-lag]` 22261 ms at the
/// instant its `[slow-request]` line ended, 8208 ms of its 30593 ms in the
/// database), so every other request waited. A second isolate has its own
/// event loop; the queue keeps two exports from running at once. A failed
/// job reaches its own caller and does not stop the next one. [job] and
/// everything it captures must be sendable between isolates.
Future<R> runPdfJobOffLoop<R>(Future<R> Function() job) {
  final run = _pdfQueueTail.then((_) => Isolate.run<R>(job));
  _pdfQueueTail = run.then<void>((_) {}, onError: (Object _) {});
  return run;
}

/// [buildPlayerPdf] in a second isolate (tmo09a), through the queue above.
/// Same arguments, same bytes; [data] and [fonts] are copied to the isolate.
Future<Uint8List> buildPlayerPdfOffLoop(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts, {
  String scope = 'all',
  DateTime? month,
}) async => (await buildPlayerPdfOffLoopTimed(
  data,
  truncated,
  fonts,
  scope: scope,
  month: month,
)).$1;

// How many PDF builds were waiting or running when a new one came in.
int _pdfAhead = 0;

// The job, made here so that the closure carries only its own arguments to
// the second isolate (not the clock and counters of the caller).
Future<(Uint8List, Map<String, int>)> Function() _pdfJob(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts,
  String scope,
  DateTime? month,
) =>
    () =>
        buildPlayerPdfTimed(data, truncated, fonts, scope: scope, month: month);

/// [buildPlayerPdfOffLoop] with the clock (tmo10b): the stage times of
/// [buildPlayerPdfTimed] plus `ahead` (builds in front of this one),
/// `isolate_ms` (the whole call, queue included) and `overhead_ms`
/// (`isolate_ms` minus the stages: the wait in the queue, starting the
/// isolate and copying the data and the bytes between isolates).
Future<(Uint8List, Map<String, int>)> buildPlayerPdfOffLoopTimed(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts, {
  String scope = 'all',
  DateTime? month,
}) async {
  final ahead = _pdfAhead;
  _pdfAhead++;
  final wall = Stopwatch()..start();
  try {
    final (
      bytes,
      parts,
    ) = await runPdfJobOffLoop<(Uint8List, Map<String, int>)>(
      _pdfJob(data, truncated, fonts, scope, month),
    );
    final wallMs = wall.elapsedMilliseconds;
    final inside =
        (parts['font_ms'] ?? 0) +
        (parts['build_ms'] ?? 0) +
        (parts['save_ms'] ?? 0);
    return (
      bytes,
      <String, int>{
        ...parts,
        'ahead': ahead,
        'isolate_ms': wallMs,
        'overhead_ms': wallMs - inside,
      },
    );
  } finally {
    _pdfAhead--;
  }
}

/// The rows the file will carry: every round, entry and room round of
/// [data] (tmo10b).
int playerExportRowCount(PlayerExportData data) {
  var rows = 0;
  for (final m in data.h2hMonths) {
    rows += m.rounds.length;
  }
  for (final m in data.monthlyMonths) {
    rows += m.entries.length;
  }
  for (final room in data.rooms) {
    rows += room.rounds.length;
  }
  return rows;
}

/// The one log line of an export (tmo10b), beside `[slow-request]`:
///
/// `[export-timing] id=REQUEST_ID format=pdf scope=all rows=3309
/// read_ms=21000 total_ms=53000 ahead=0 isolate_ms=31000 overhead_ms=900
/// font_ms=120 build_ms=800 save_ms=29000 kb=398`
///
/// Numbers and fixed words only: no name, no id of a player, no row.
String playerExportTimingLine({
  required String requestId,
  required String format,
  required String scope,
  required int rows,
  required int readMs,
  required int totalMs,
  Map<String, int> parts = const <String, int>{},
}) {
  final safeId = RegExp(r'^[0-9a-f]{1,64}$').hasMatch(requestId)
      ? requestId
      : '-';
  final safeFormat = format == 'pdf' ? 'pdf' : 'xlsx';
  final safeScope =
      const <String>{'h2h', 'monthly', 'friends', 'all'}.contains(scope)
      ? scope
      : '?';
  const order = <String>[
    'ahead',
    'isolate_ms',
    'overhead_ms',
    'font_ms',
    'build_ms',
    'save_ms',
    'kb',
  ];
  final tail = <String>[
    for (final key in order)
      if (parts.containsKey(key)) '$key=${parts[key]}',
  ];
  return '[export-timing] id=$safeId format=$safeFormat scope=$safeScope '
      'rows=$rows read_ms=$readMs total_ms=$totalMs'
      '${tail.isEmpty ? '' : ' ${tail.join(' ')}'}';
}
