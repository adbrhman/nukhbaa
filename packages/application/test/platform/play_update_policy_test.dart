import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// The oldest supported Google Play build (script 253, migration 0206): the
/// release check carries it beside the APK minimum, each from its own
/// store; an admin types it or clears it, and a player cannot.
final class _Builds implements BuildInfoRepository {
  @override
  Future<Result<LatestBuild>> fetchLatest() async => Result.ok(
    LatestBuild(
      publishedAt: DateTime.utc(2026, 11, 10),
      apkUrl: 'https://example.com/a.apk',
      buildNumber: 870,
    ),
  );
}

final class _Policy implements AppUpdatePolicyStore {
  _Policy([this.minimum]);

  int? minimum;
  bool failRead = false;
  final List<UserId> writers = <UserId>[];

  @override
  Future<Result<int?>> minSupportedBuild() async => failRead
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(minimum);

  @override
  Future<Result<int?>> setMinSupportedBuild({
    required int? buildNumber,
    required UserId by,
  }) async {
    writers.add(by);
    minimum = buildNumber;
    return Result.ok(buildNumber);
  }
}

const AuthenticatedUser _admin = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-000000000253'),
  role: PlatformRole.admin,
);

const AuthenticatedUser _player = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-000000000254'),
  role: PlatformRole.user,
);

/// The Play minimum change store: records each change it is asked for.
final class _Changes implements PlayMinBuildChangeStore {
  bool fail = false;
  final List<({int? build, UserId by, String reason})> calls =
      <({int? build, UserId by, String reason})>[];

  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) async {
    if (fail) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    calls.add((build: buildNumber, by: by, reason: reason));
    return Result.ok(buildNumber);
  }
}

/// The owner seats: [owners], or a failed lookup when [fail].
final class _Seats implements OwnerNotices {
  _Seats(this.owners);

  final Set<UserId> owners;
  bool fail = false;

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(owners.first);

  @override
  Future<Result<bool>> isOwner(UserId user) async => fail
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(owners.contains(user));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

const AuthenticatedUser _owner = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-000000000255'),
  role: PlatformRole.admin,
);

void main() {
  group('GetLatestBuild with a Play policy', () {
    test('carries each minimum from its own store', () async {
      final result = await GetLatestBuild(
        _Builds(),
        policy: _Policy(870),
        playPolicy: _Policy(845),
      )();

      final LatestBuild build = (result as Ok<LatestBuild>).value;
      expect(build.buildNumber, 870);
      expect(build.minSupportedBuild, 870);
      expect(build.minSupportedPlayBuild, 845);
    });

    test('a Play minimum that cannot be read leaves the rest', () async {
      final result = await GetLatestBuild(
        _Builds(),
        policy: _Policy(870),
        playPolicy: _Policy(845)..failRead = true,
      )();

      final LatestBuild build = (result as Ok<LatestBuild>).value;
      expect(build.minSupportedBuild, 870);
      expect(build.minSupportedPlayBuild, isNull);
    });

    test('without a Play policy nothing changes for the APK', () async {
      final result = await GetLatestBuild(_Builds(), policy: _Policy(870))();

      final LatestBuild build = (result as Ok<LatestBuild>).value;
      expect(build.minSupportedBuild, 870);
      expect(build.minSupportedPlayBuild, isNull);
    });

    test('the APK minimum keeps the Play one', () {
      final LatestBuild build = LatestBuild(
        publishedAt: DateTime.utc(2026, 11, 10),
        apkUrl: 'https://example.com/a.apk',
      ).withMinSupportedPlayBuild(845).withMinSupportedBuild(870);

      expect(build.minSupportedPlayBuild, 845);
      expect(build.minSupportedBuild, 870);
    });
  });

  group('SetMinSupportedPlayBuild', () {
    // NKSEC02D2_02
    SetMinSupportedPlayBuild useCase(_Changes changes, [_Seats? seats]) =>
        SetMinSupportedPlayBuild(
          changes: changes,
          owners: seats ?? _Seats(<UserId>{_owner.userId}),
        );

    Future<Result<int?>> run(
      SetMinSupportedPlayBuild setter, {
      AuthenticatedUser principal = _owner,
      int? number = 845,
      String? reason = 'a bad release',
    }) => setter(principal: principal, buildNumber: number, reason: reason);

    test('an owner stores the number he typed, with the reason', () async {
      final _Changes changes = _Changes();
      final result = await run(useCase(changes), reason: '  a bad release  ');

      expect((result as Ok<int?>).value, 845);
      expect(changes.calls, hasLength(1));
      expect(changes.calls.single.build, 845);
      expect(changes.calls.single.by, _owner.userId);
      expect(changes.calls.single.reason, 'a bad release');
    });

    test('and clears it', () async {
      final _Changes changes = _Changes();
      final result = await run(useCase(changes), number: null);

      expect((result as Ok<int?>).value, isNull);
      expect(changes.calls.single.build, isNull);
    });

    test('an admin without an owner seat is refused, nothing stored', () async {
      final _Changes changes = _Changes();
      final result = await run(useCase(changes), principal: _admin);

      final AppError error = (result as Err<int?>).error;
      expect(error.code, 'admin.owner_only');
      expect(error.kind, ErrorKind.invariant);
      expect(changes.calls, isEmpty);
    });

    test('the seat is checked before the number', () async {
      final _Changes changes = _Changes();
      final result = await run(useCase(changes), principal: _admin, number: 0);

      expect((result as Err<int?>).error.code, 'admin.owner_only');
      expect(changes.calls, isEmpty);
    });

    test('a failed seat lookup refuses, nothing stored', () async {
      final _Changes changes = _Changes();
      final _Seats seats = _Seats(<UserId>{_owner.userId})..fail = true;
      final result = await run(useCase(changes, seats));

      expect((result as Err<int?>).error.code, 'admin.owner_only');
      expect(changes.calls, isEmpty);
    });

    test('a player is refused, nothing stored', () async {
      final _Changes changes = _Changes();
      final result = await run(useCase(changes), principal: _player);

      expect((result as Err<int?>).error.kind, ErrorKind.authorization);
      expect(changes.calls, isEmpty);
    });

    test('a number below 1 or above Play ceiling is refused, nothing '
        'stored', () async {
      for (final int number in <int>[
        0,
        -3,
        SetMinSupportedPlayBuild.maxVersionCode + 1,
      ]) {
        final _Changes changes = _Changes();
        final result = await run(useCase(changes), number: number);

        expect(
          (result as Err<int?>).error.code,
          'app.play_build_invalid',
          reason: '$number',
        );
        expect(changes.calls, isEmpty);
      }
    });

    test('a missing, blank or over-long reason is refused, nothing '
        'stored', () async {
      final List<String?> reasons = <String?>[
        null,
        '',
        '   ',
        'x' * (SetMinSupportedPlayBuild.maxReason + 1),
      ];
      for (final String? reason in reasons) {
        final _Changes changes = _Changes();
        final result = await run(useCase(changes), reason: reason);

        expect(
          (result as Err<int?>).error.code,
          'app.play_reason_invalid',
          reason: '$reason',
        );
        expect(changes.calls, isEmpty);
      }
    });

    test('a reason of exactly the longest length is kept', () async {
      final _Changes changes = _Changes();
      final String reason = 'x' * SetMinSupportedPlayBuild.maxReason;
      final result = await run(useCase(changes), reason: reason);

      expect(result, isA<Ok<int?>>());
      expect(changes.calls.single.reason, reason);
    });

    test('a store that cannot record answers its error', () async {
      final _Changes changes = _Changes()..fail = true;
      final result = await run(useCase(changes));

      expect((result as Err<int?>).error.code, 'db.down');
      expect(changes.calls, isEmpty);
    });
  });
}
