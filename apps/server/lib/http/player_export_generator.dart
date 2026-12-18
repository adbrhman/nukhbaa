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
/// `nukhbaa-player-<8>-<scope>-<yyyymmdd>.<ext>`.
String playerExportFileName(
  String shortId,
  String scope,
  String format,
  DateTime now,
) {
  final stamp =
      '${now.year}${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}';
  return 'nukhbaa-player-$shortId-$scope-$stamp.$format';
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

/// The A4 portrait PDF of [data], Arabic shaped and RTL. Never throws;
/// the route refuses a PDF without fonts BEFORE calling this.
Future<Uint8List> buildPlayerPdf(
  PlayerExportData data,
  bool truncated,
  PlayerExportFonts fonts,
) async {
  final regular = pw.Font.ttf(ByteData.sublistView(fonts.regular!));
  final bold = pw.Font.ttf(ByteData.sublistView(fonts.bold!));
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final doc = pw.Document(theme: theme, title: 'تفاصيل ${data.displayName}');
  final body = <pw.Widget>[
    pw.Header(
      level: 0,
      text: 'تفاصيل اللاعب: ${data.displayName} (${data.shortId})',
    ),
    if (truncated) pw.Paragraph(text: PlayerExportWords.cut),
  ];
  void section(String title, List<List<String>> table) {
    body.add(pw.Header(level: 1, text: title));
    if (table.isEmpty) {
      body.add(pw.Paragraph(text: PlayerExportWords.noData));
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

  if (data.h2hMonths.isNotEmpty) {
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
  if (data.monthlyMonths.isNotEmpty) {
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
  if (data.rooms.isNotEmpty) {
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
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      maxPages: 200,
      build: (context) => body,
    ),
  );
  return doc.save();
}
