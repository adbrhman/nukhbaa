import 'package:infrastructure/infrastructure.dart';
import 'package:test/test.dart';

/// NKtg09c: from January 2027 the report counts the cup groups and the rest,
/// not the two divisions.
void main() {
  const sql = PostgresH2hMonthReportReader.reportSql;

  test('a month before the plan is counted by division', () {
    expect(
      sql,
      contains("WHEN @month::date < DATE '2027-01-01' THEN l.division"),
    );
  });

  test('a plan month puts groups 1 to 16 under key 1', () {
    expect(sql, contains('OR l.group_index < 7 THEN 1'));
  });
}
