import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres backing for [ReadPlayerExport]'s three reads of one player
/// (NK429): his display name, the head-to-head months he sat in, and his
/// challenge rooms. Three small selects over the tables 0100/0235 own;
/// every other fact comes through the application's own ports.
///
/// Never throws; every failure is a typed transient [Result.err].
final class PostgresPlayerExportReader {
  const PostgresPlayerExportReader(this._connection);

  final PostgresConnection _connection;

  static const String _playerSql = '''
select display_name
from identity.users
where id = @user_id::uuid
''';

  static const String _monthsSql = '''
select m.month_start
from gamification.h2h_league_members m
where m.user_id = @user_id::uuid
group by m.month_start
order by m.month_start
''';

  static const String _roomsSql = '''
select d.id as duel_id,
       d.name as room,
       g.name as group_name,
       d.created_at as created_at
from gamification.friend_duel_members m
join gamification.friend_duels d on d.id = m.duel_id
join "group".groups g on g.id = d.group_id
where m.user_id = @user_id::uuid
order by d.created_at, d.id
''';

  /// The player's display name, or null when no such account exists.
  Future<Result<String?>> playerOf(UserId user) async {
    try {
      final rows = await _connection.query(
        _playerSql,
        parameters: {'user_id': user.value},
      );
      if (rows is Err<List<Map<String, dynamic>>>) {
        return Result.err(rows.error);
      }
      final list = (rows as Ok<List<Map<String, dynamic>>>).value;
      if (list.isEmpty) {
        return const Result.ok(null);
      }
      final row = list.first;
      return Result.ok(row['display_name'] as String?);
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'admin.export_unavailable',
          'The read failed',
          cause,
        ),
      );
    }
  }

  static const String _participantSql = '''
select user_id
from competition.participants
where id = @participant_id::uuid
''';

  /// NK430: the account behind one season-participant id (the id the
  /// boards carry), or null when no such participant exists. One select.
  Future<Result<UserId?>> userOfParticipant(String participantId) async {
    try {
      final rows = await _connection.query(
        _participantSql,
        parameters: {'participant_id': participantId},
      );
      if (rows is Err<List<Map<String, dynamic>>>) {
        return Result.err(rows.error);
      }
      final list = (rows as Ok<List<Map<String, dynamic>>>).value;
      if (list.isEmpty) {
        return const Result.ok(null);
      }
      final parsed = UserId.tryParse(list.first['user_id'] as String);
      if (parsed is Err<UserId>) {
        return Result.err(parsed.error);
      }
      return Result.ok((parsed as Ok<UserId>).value);
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'admin.export_unavailable',
          'The read failed',
          cause,
        ),
      );
    }
  }

  /// The head-to-head months he sat in, first days, oldest first.
  Future<Result<List<DateTime>>> monthsOf(UserId user) async {
    try {
      final rows = await _connection.query(
        _monthsSql,
        parameters: {'user_id': user.value},
      );
      if (rows is Err<List<Map<String, dynamic>>>) {
        return Result.err(rows.error);
      }
      final list = (rows as Ok<List<Map<String, dynamic>>>).value;
      return Result.ok(<DateTime>[
        for (final row in list)
          DateTime.utc(
            (row['month_start'] as DateTime).year,
            (row['month_start'] as DateTime).month,
          ),
      ]);
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'admin.export_unavailable',
          'The read failed',
          cause,
        ),
      );
    }
  }

  /// His challenge rooms: (duel id, room name, group name, creation
  /// instant), oldest first.
  Future<Result<List<PlayerExportRoomRef>>> roomsOf(UserId user) async {
    try {
      final rows = await _connection.query(
        _roomsSql,
        parameters: {'user_id': user.value},
      );
      if (rows is Err<List<Map<String, dynamic>>>) {
        return Result.err(rows.error);
      }
      final list = (rows as Ok<List<Map<String, dynamic>>>).value;
      return Result.ok(<PlayerExportRoomRef>[
        for (final row in list)
          (
            duelId: row['duel_id'] as String,
            room: row['room'] as String? ?? '',
            group: row['group_name'] as String? ?? '',
            createdAt: row['created_at'] is DateTime
                ? (row['created_at'] as DateTime).toUtc()
                : DateTime.utc(1970),
          ),
      ]);
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'admin.export_unavailable',
          'The read failed',
          cause,
        ),
      );
    }
  }
}
