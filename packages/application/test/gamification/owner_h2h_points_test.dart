// NK451b
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _id = UserId('88888888-8888-8888-8888-888888888888');
const _admin = AuthenticatedUser(userId: _id, role: PlatformRole.admin);

final class _Owners implements OwnerNotices {
  _Owners({required this.seated});

  final bool seated;

  @override
  Future<Result<bool>> isOwner(UserId user) async => Result.ok(seated);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final class _Store implements H2hOwnerPointsStore {
  final List<(int, String)> added = [];

  @override
  Future<Result<void>> add({
    required String id,
    required String logId,
    required DateTime monthStart,
    required UserId userId,
    required int points,
    required String reason,
    required UserId by,
  }) async {
    added.add((points, reason));
    return const Result.ok(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final class _Ids implements IdGenerator {
  @override
  String newUuid() => _id.value;
}

void main() {
  late _Store store;

  setUp(() => store = _Store());

  Future<Result<void>> add({
    bool seated = true,
    int? points = 3,
    String reason = ' why ',
  }) =>
      OwnerH2hPoints(
        store: store,
        owner: _Owners(seated: seated),
        idGenerator: _Ids(),
      ).add(
        principal: _admin,
        month: '2027-01-01',
        userId: _id.value,
        points: points,
        reason: reason,
      );

  String code(Result<void> result) => (result as Err<void>).error.code;

  test('the owner adds with a trimmed reason', () async {
    expect(await add(), isA<Ok<void>>());
    expect(store.added, [(3, 'why')]);
  });

  test('refusals write nothing', () async {
    expect(code(await add(seated: false)), 'admin.owner_only');
    expect(code(await add(points: 0)), 'h2h.points_invalid');
    expect(code(await add(points: null)), 'h2h.points_invalid');
    expect(code(await add(reason: '  ')), 'h2h.reason_required');
    expect(store.added, isEmpty);
  });
}
