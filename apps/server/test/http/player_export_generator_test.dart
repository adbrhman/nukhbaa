import 'package:application/application.dart';
import 'package:excel/excel.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:test/test.dart';

/// The export file generators (NK429): the workbook opens with the
/// Arabic summary sheet, the cut note rides inside when a cap was
/// reached, and the file name follows the owner's decided shape. The
/// PDF itself needs the real font, proved on the device; the route test
/// proves its disabled fallback.
void main() {
  const data = PlayerExportData(
    shortId: '88888888',
    displayName: 'علي',
    h2hMonths: <H2hExportMonth>[],
    monthlyMonths: <MonthlyExportMonth>[],
    rooms: <FriendsExportRoom>[],
  );

  test('the workbook opens with the summary sheet', () {
    final bytes = buildPlayerExcel(data, false);

    final excel = Excel.decodeBytes(bytes);
    expect(excel.tables.keys, contains('ملخص'));
    expect(excel.tables['ملخص']!.rows, isNotEmpty);
  });

  test('a cut file says so inside itself', () {
    final bytes = buildPlayerExcel(data, true);

    final excel = Excel.decodeBytes(bytes);
    final all = excel.tables.values
        .expand((sheet) => sheet.rows)
        .expand((row) => row)
        .whereType<Data>()
        .map((cell) => cell.value.toString())
        .join(' ');
    expect(all, contains('مقتطع'));
  });

  test('the file name follows the decided shape', () {
    expect(
      playerExportFileName(
        '88888888',
        'all',
        'xlsx',
        DateTime.utc(2026, 12, 18),
      ),
      'nukhbaa-player-88888888-all-20261218.xlsx',
    );
  });

  test('a picked month is named in the file name', () {
    expect(
      playerExportFileName(
        '88888888',
        'h2h',
        'pdf',
        DateTime.utc(2026, 12, 19),
        month: DateTime.utc(2026, 11),
      ),
      'nukhbaa-player-88888888-h2h-2026-11-20261219.pdf',
    );
  });

  test('a January 2027 pick and a December 2026 pick keep their year', () {
    expect(
      playerExportFileName(
        '88888888',
        'h2h',
        'pdf',
        DateTime.utc(2027, 1, 1),
        month: DateTime.utc(2027, 1),
      ),
      'nukhbaa-player-88888888-h2h-2027-01-20270101.pdf',
    );
    expect(
      playerExportFileName(
        '88888888',
        'all',
        'pdf',
        DateTime.utc(2027, 1, 2),
        month: DateTime.utc(2026, 12),
      ),
      'nukhbaa-player-88888888-all-2026-12-20270102.pdf',
    );
  });

  test('the content types are the standards', () {
    expect(playerExportContentType('pdf'), 'application/pdf');
    expect(
      playerExportContentType('xlsx'),
      'application/vnd.openxmlformats-officedocument.spreadsheetml'
      '.sheet',
    );
  });
}
