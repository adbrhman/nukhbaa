import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_group_invitation_repository.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// Hermetic tests for the invitation adapter's read side: the SQL shape and
// the row mapping, with the `system` of the league (migration 0243) carried
// from the stored row into the invitation. The SQL itself runs against
// Postgres in production.

const _invitationId = '55555555-5555-5555-5555-555555555555';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _inviterId = '33333333-3333-3333-3333-333333333333';
const _inviteeId = '44444444-4444-4444-4444-444444444444';

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._response);

  final Result<List<Map<String, dynamic>>> _response;
  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    this.parameters.add(parameters);
    return _response;
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

_FakeConnection _rows(List<Map<String, dynamic>> rows) =>
    _FakeConnection(Result.ok(rows));

Map<String, dynamic> _row({
  String id = _invitationId,
  Object? system = 'monthly',
}) => {
  'id': id,
  'group_id': _groupId,
  'group_name': 'The Lads',
  'inviter_user_id': _inviterId,
  'inviter_name': 'Badr',
  'invitee_user_id': _inviteeId,
  'status': 'pending',
  'created_at': DateTime.utc(2026, 7, 1),
  'system': system,
};

void main() {
  const invitee = UserId(_inviteeId);

  group('PostgresGroupInvitationRepository.findForInvitee', () {
    test('maps the system of the league and selects it', () async {
      final conn = _rows([_row(system: 'weekly')]);
      final repo = PostgresGroupInvitationRepository(conn);

      final result = await repo.findForInvitee(
        id: _invitationId,
        invitee: invitee,
      );

      final invitation = (result as Ok<GroupInvitation?>).value!;
      expect(invitation.system, GroupSystem.weekly);
      expect(invitation.groupName, 'The Lads');
      expect(invitation.status, GroupInvitationStatus.pending);
      expect(conn.sqls.single, contains('g.system AS system,'));
      expect(conn.parameters.single, {
        'id': _invitationId,
        'invitee': _inviteeId,
      });
    });

    test('returns Ok(null) when there is no such invitation', () async {
      final repo = PostgresGroupInvitationRepository(_rows(const []));

      final result = await repo.findForInvitee(
        id: _invitationId,
        invitee: invitee,
      );

      expect((result as Ok<GroupInvitation?>).value, isNull);
    });

    test('an unknown system is a transient row_corrupt', () async {
      final repo = PostgresGroupInvitationRepository(
        _rows([_row(system: 'yearly')]),
      );

      final result = await repo.findForInvitee(
        id: _invitationId,
        invitee: invitee,
      );

      final error = (result as Err<GroupInvitation?>).error;
      expect(error.kind, ErrorKind.transient);
      expect(error.code, 'group.row_corrupt');
    });

    test('an absent system is a transient row_corrupt', () async {
      final repo = PostgresGroupInvitationRepository(
        _rows([_row(system: null)]),
      );

      final result = await repo.findForInvitee(
        id: _invitationId,
        invitee: invitee,
      );

      expect((result as Err<GroupInvitation?>).error.code, 'group.row_corrupt');
    });
  });

  group('PostgresGroupInvitationRepository.listForInvitee', () {
    test('maps the system of each invitation in row order', () async {
      final conn = _rows([
        _row(system: 'duels'),
        _row(id: '66666666-6666-6666-6666-666666666666', system: 'daily'),
      ]);
      final repo = PostgresGroupInvitationRepository(conn);

      final result = await repo.listForInvitee(invitee, limit: 20);

      final list = (result as Ok<List<GroupInvitation>>).value;
      expect(list.map((i) => i.system), [GroupSystem.duels, GroupSystem.daily]);
      expect(conn.sqls.single, contains('g.system AS system,'));
      expect(conn.parameters.single, {'invitee': _inviteeId, 'limit': 20});
    });

    test('one unknown system fails the whole list with row_corrupt', () async {
      final repo = PostgresGroupInvitationRepository(
        _rows([_row(), _row(system: 'yearly')]),
      );

      final result = await repo.listForInvitee(invitee, limit: 20);

      expect(
        (result as Err<List<GroupInvitation>>).error.code,
        'group.row_corrupt',
      );
    });
  });
}
