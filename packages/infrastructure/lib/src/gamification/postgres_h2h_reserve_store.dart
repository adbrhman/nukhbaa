import 'dart:convert';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres adapter for [H2hReserveStore] (migrations 0251 to 0253).
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresH2hReserveStore implements H2hReserveStore {
  /// Creates the store over [_connection].
  const PostgresH2hReserveStore(this._connection);

  final PostgresConnection _connection;

  /// The month's reserves, in the owner's order.
  static const String reservesSql = '''
SELECT user_id::text AS user_id
FROM gamification.h2h_reserves
WHERE month_start = @month::date
ORDER BY created_at, user_id
''';

  /// The month's reserve moves, oldest first.
  static const String movesSql = '''
SELECT id::text                              AS id,
       to_char(month_start, 'YYYY-MM-DD')    AS month,
       from_round                            AS from_round,
       out_user::text                        AS out_user,
       in_user::text                         AS in_user,
       league_id::text                       AS league_id,
       slot                                  AS slot,
       landing_league_id::text               AS landing_league_id,
       landing_slot                          AS landing_slot,
       absent_rounds::text                   AS absent_rounds,
       created_at                            AS created_at
FROM gamification.h2h_reserve_moves
WHERE month_start = @month::date
ORDER BY from_round, created_at, id
''';

  /// One reserve move.
  static const String insertMoveSql = '''
INSERT INTO gamification.h2h_reserve_moves
  (id, month_start, from_round, out_user, in_user, league_id, slot,
   landing_league_id, landing_slot, absent_rounds)
VALUES (@id::uuid, @month::date, @from_round::smallint, @out_user::uuid,
        @in_user::uuid, @league_id::uuid, @slot::smallint,
        @landing_league_id::uuid, @landing_slot::smallint,
        @absent_rounds::jsonb)
''';

  /// The admin log of 0101; no actor: the system moved.
  static const String logSql = '''
INSERT INTO gamification.h2h_admin_actions (id, action, actor, detail)
VALUES (@id::uuid, @action::text, @actor::uuid, @detail::jsonb)
''';

  @override
  Future<Result<List<UserId>>> reservesOf(DateTime monthStart) async {
    final result = await _connection.query(
      reservesSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final users = <UserId>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      if (user is Err<UserId>) {
        return Result.err(_corrupt('reserve'));
      }
      users.add((user as Ok<UserId>).value);
    }
    return Result.ok(List<UserId>.unmodifiable(users));
  }

  @override
  Future<Result<List<H2hReserveMove>>> movesOf(DateTime monthStart) async {
    final result = await _connection.query(
      movesSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final moves = <H2hReserveMove>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final move = _mapMove(row);
      if (move == null) {
        return Result.err(_corrupt('reserve move'));
      }
      moves.add(move);
    }
    return Result.ok(List<H2hReserveMove>.unmodifiable(moves));
  }

  @override
  Future<Result<void>> recordMove({
    required H2hReserveMove move,
    required String logId,
  }) async {
    final absent = [
      for (final r in move.absentRounds)
        {'month': _isoDay(r.month), 'round': r.round},
    ];
    final result = await _connection.runInTransaction<void>((tx) async {
      final inserted = await tx.query(
        insertMoveSql,
        parameters: {
          'id': move.id,
          'month': _isoDay(move.monthStart),
          'from_round': move.fromRound,
          'out_user': move.outUser.value,
          'in_user': move.inUser.value,
          'league_id': move.leagueId.value,
          'slot': move.slot,
          'landing_league_id': move.landing?.leagueId.value,
          'landing_slot': move.landing?.slot,
          'absent_rounds': jsonEncode(absent),
        },
      );
      if (inserted is Err<List<Map<String, dynamic>>>) {
        return Result.err(inserted.error);
      }
      final logged = await tx.query(
        logSql,
        parameters: {
          'id': logId,
          'action': H2hAdminActionKind.seatMoved.wireName,
          'actor': null,
          'detail': jsonEncode({
            'move_id': move.id,
            'kind': 'reserve',
            'from_round': move.fromRound,
            'out_user': move.outUser.value,
            'in_user': move.inUser.value,
            'absent_rounds': absent,
          }),
        },
      );
      if (logged is Err<List<Map<String, dynamic>>>) {
        return Result.err(logged.error);
      }
      return const Result.ok(null);
    });
    return switch (result) {
      Err<void>(:final error) => Result.err(_refusal(error)),
      Ok<void>() => result,
    };
  }

  static H2hReserveMove? _mapMove(Map<String, dynamic> row) {
    final month = DateTime.tryParse(row['month']?.toString() ?? '');
    final fromRound = _int(row['from_round']);
    final out = UserId.tryParse(row['out_user']?.toString());
    final inUser = UserId.tryParse(row['in_user']?.toString());
    final league = H2hLeagueId.tryParse(row['league_id']?.toString());
    final slot = _int(row['slot']);
    final createdAt = _timestamp(row['created_at']);
    final id = row['id']?.toString();
    if (month == null ||
        fromRound == null ||
        out is Err<UserId> ||
        inUser is Err<UserId> ||
        league is Err<H2hLeagueId> ||
        slot == null ||
        createdAt == null ||
        id == null) {
      return null;
    }
    ({H2hLeagueId leagueId, int slot})? landing;
    final landingRaw = row['landing_league_id']?.toString();
    if (landingRaw != null) {
      final parsed = H2hLeagueId.tryParse(landingRaw);
      final landingSlot = _int(row['landing_slot']);
      if (parsed is Err<H2hLeagueId> || landingSlot == null) {
        return null;
      }
      landing = (
        leagueId: (parsed as Ok<H2hLeagueId>).value,
        slot: landingSlot,
      );
    }
    final absent = _absent(row['absent_rounds']?.toString());
    if (absent == null) {
      return null;
    }
    return H2hReserveMove(
      id: id,
      monthStart: DateTime.utc(month.year, month.month, month.day),
      fromRound: fromRound,
      outUser: (out as Ok<UserId>).value,
      inUser: (inUser as Ok<UserId>).value,
      leagueId: (league as Ok<H2hLeagueId>).value,
      slot: slot,
      landing: landing,
      absentRounds: absent,
      createdAt: createdAt,
    );
  }

  static List<({DateTime month, int round})>? _absent(String? raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw ?? '[]');
    } on FormatException {
      return null;
    }
    if (decoded is! List) {
      return null;
    }
    final out = <({DateTime month, int round})>[];
    for (final entry in decoded) {
      if (entry is! Map) {
        return null;
      }
      final month = DateTime.tryParse(entry['month']?.toString() ?? '');
      final round = _int(entry['round']);
      if (month == null || round == null) {
        return null;
      }
      out.add((
        month: DateTime.utc(month.year, month.month, month.day),
        round: round,
      ));
    }
    return out;
  }

  /// The guards of 0251 to 0253: one invariant code, as for a seat swap.
  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    final name = cause.constraintName ?? '';
    if (name.startsWith('h2h_reserve_moves_') ||
        name == 'h2h_one_move_per_round' ||
        name == 'h2h_one_relegation_a_month' ||
        name == 'h2h_no_return_in_month') {
      return AppError.invariant(
        'h2h.move_refused',
        'The reserve move was refused: $name',
      );
    }
    return error;
  }

  static int? _int(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is BigInt && raw.isValidInt) {
      return raw.toInt();
    }
    if (raw is String) {
      return int.tryParse(raw);
    }
    return null;
  }

  static DateTime? _timestamp(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is DateTime) {
      return raw.toUtc();
    }
    return DateTime.tryParse(raw.toString())?.toUtc();
  }

  static String _isoDay(DateTime day) {
    final d = DateTime.utc(day.year, day.month, day.day);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static AppError _corrupt(String what) => AppError.transient(
    'gamification.h2h_row_corrupt',
    'A stored head-to-head $what row could not be read',
  );
}
