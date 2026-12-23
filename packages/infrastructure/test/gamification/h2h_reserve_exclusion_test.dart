import 'package:infrastructure/src/gamification/postgres_h2h_draw_source.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_group_extension.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_newcomer_store.dart';
import 'package:test/test.dart';

/// NK448a: every query that picks players to seat leaves the reserves out.
void main() {
  const table = 'FROM gamification.h2h_reserves r';

  test('the draw reads the reserves of the month it draws', () {
    const sql = PostgresH2hDrawSource.activeOrderSql;
    expect(sql, contains(table));
    expect(sql, contains("(@month::date + interval '1 month')::date AND r."));
  });

  test('newcomers leave the reserves out', () {
    const sql = PostgresH2hNewcomerStore.newcomersSql;
    expect(sql, contains(table));
    expect(sql, contains('r.month_start = mo.month_start'));
  });

  test('added groups leave the reserves out', () {
    const sql = PostgresH2hGroupExtension.waitingSql;
    expect(sql, contains(table));
    expect(sql, contains('r.month_start = @month::date'));
  });
}
