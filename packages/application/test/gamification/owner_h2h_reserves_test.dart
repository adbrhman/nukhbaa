import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _id = UserId('88888888-8888-8888-8888-888888888888');
const _admin = AuthenticatedUser(userId: _id, role: PlatformRole.admin);

// NK451a
final class _Owners implements OwnerNotices {
  _Owners({required this.seated});

  final bool seated;

  @override
  Future<Result<bool>> isOwner(UserId user) async => Result.ok(seated);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final class _Roster implements H2hReserveRoster {
  final List<(DateTime, String)> added = [];

  @override
  Future<Result<bool>> add({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  }) async {
    added.add((monthStart, email));
    return const Result.ok(true);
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
  late _Roster roster;

  setUp(() => roster = _Roster());

  Future<Result<bool>> add({
    bool seated = true,
    String month = '2027-01-01',
    String email = ' a@b.co ',
  }) => OwnerH2hReserves(
    roster: roster,
    owner: _Owners(seated: seated),
    idGenerator: _Ids(),
  ).add(principal: _admin, month: month, email: email);

  String code(Result<bool> result) => (result as Err<bool>).error.code;

  test('the owner adds by a trimmed email', () async {
    expect(await add(), isA<Ok<bool>>());
    expect(roster.added, [(DateTime.utc(2027), 'a@b.co')]);
  });

  test('an admin without an owner seat is refused', () async {
    expect(code(await add(seated: false)), 'admin.owner_only');
    expect(roster.added, isEmpty);
  });

  test('a month before January 2027 or not a first day is refused', () async {
    expect(code(await add(month: '2026-12-01')), 'h2h.month_invalid');
    expect(code(await add(month: '2027-01-02')), 'h2h.month_invalid');
    expect(code(await add(month: '2027-02-01')), 'h2h.month_invalid');
    expect(roster.added, isEmpty);
  });

  test('a text that is not an email is refused', () async {
    expect(code(await add(email: 'name')), 'h2h.email_invalid');
    expect(roster.added, isEmpty);
  });
}
