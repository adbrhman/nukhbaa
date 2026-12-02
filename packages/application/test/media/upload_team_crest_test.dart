import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// Script 397b: the owner uploads a team's crest.

const String _owner = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const String _team = 'DDDDDDDD-DDDD-4DDD-8DDD-DDDDDDDDDDDD';

const AuthenticatedUser _ownerUser = AuthenticatedUser(
  userId: UserId(_owner),
  role: PlatformRole.admin,
);
const AuthenticatedUser _otherAdmin = AuthenticatedUser(
  userId: UserId('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  role: PlatformRole.admin,
);
const AuthenticatedUser _player = AuthenticatedUser(
  userId: UserId('cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  role: PlatformRole.user,
);

final class _Owner implements OwnerNotices {
  const _Owner({this.unreadable = false});

  final bool unreadable;

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(_owner));

  @override
  Future<Result<bool>> isOwner(UserId user) async => unreadable
      ? const Result.err(AppError.transient('db.down', 'x'))
      : Result.ok(user == const UserId(_owner));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

final class _Files implements CrestFileUploader {
  _Files({this.fails = false});

  final bool fails;
  final Map<String, Uint8List> stored = <String, Uint8List>{};

  @override
  Future<Result<void>> put(String objectPath, Uint8List bytes) async {
    if (fails) return const Result.err(AppError.transient('storage.down', 'x'));
    stored[objectPath] = bytes;
    return const Result.ok(null);
  }
}

final class _Links implements TeamCrestLinks {
  _Links({this.teamExists = true, this.fails = false});

  final bool teamExists;
  final bool fails;
  final List<String> calls = <String>[];
  String? lastReason;
  int? lastSize;
  UserId? lastBy;

  @override
  Future<Result<List<TeamCrestLink>>> links() async =>
      const Result.ok(<TeamCrestLink>[]);

  @override
  Future<Result<bool>> upload({
    required TeamRef team,
    required String objectPath,
    required int byteSize,
    required String reason,
    required UserId by,
  }) async {
    calls.add(objectPath);
    lastReason = reason;
    lastSize = byteSize;
    lastBy = by;
    if (fails) return const Result.err(AppError.transient('db.down', 'x'));
    return Result.ok(teamExists);
  }
}

Uint8List _png([int extra = 4]) => Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  for (int i = 0; i < extra; i++) i,
]);

UploadTeamCrest _use(_Files files, _Links links, {_Owner? owner}) =>
    UploadTeamCrest(owner: owner ?? const _Owner(), files: files, links: links);

void main() {
  group('UploadTeamCrest', () {
    test('stores the file, links it, and returns its path', () async {
      final _Files files = _Files();
      final _Links links = _Links();
      final Uint8List bytes = _png();

      final result = await _use(files, links)(
        principal: _ownerUser,
        teamId: _team,
        bytes: bytes,
      );

      final String path = (result as Ok<String>).value;
      expect(path, TeamCrestPath.of(const TeamRef(_team), bytes));
      expect(
        RegExp(
          r'^teams/dddddddd-dddd-4ddd-8ddd-dddddddddddd\.[0-9a-f]{8}\.png$',
        ).hasMatch(path),
        isTrue,
      );
      expect(files.stored.keys, <String>[path]);
      expect(links.calls, <String>[path]);
      expect(links.lastSize, bytes.length);
      expect(links.lastReason, UploadTeamCrest.eventReason);
      expect(links.lastBy, const UserId(_owner));
    });

    test('a new file gets a new path; the same file the same one', () async {
      final _Files files = _Files();
      final UploadTeamCrest use = _use(files, _Links());

      final first = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(),
      );
      final same = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(),
      );
      final other = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(9),
      );

      expect((same as Ok<String>).value, (first as Ok<String>).value);
      expect((other as Ok<String>).value, isNot(first.value));
    });

    test('only the owner: another admin and a player are refused', () async {
      final _Files files = _Files();
      final _Links links = _Links();
      final UploadTeamCrest use = _use(files, links);

      final other = await use(
        principal: _otherAdmin,
        teamId: _team,
        bytes: _png(),
      );
      final player = await use(
        principal: _player,
        teamId: _team,
        bytes: _png(),
      );

      expect((other as Err<String>).error.code, 'admin.owner_only');
      expect((player as Err<String>).error.code, 'auth.insufficient_role');
      expect(files.stored, isEmpty);
      expect(links.calls, isEmpty);
    });

    test('an unreadable owner seat refuses', () async {
      final _Files files = _Files();
      final result = await _use(
        files,
        _Links(),
        owner: const _Owner(unreadable: true),
      )(principal: _ownerUser, teamId: _team, bytes: _png());

      expect((result as Err<String>).error.code, 'admin.owner_only');
      expect(files.stored, isEmpty);
    });

    test('a missing or malformed team id is refused', () async {
      final UploadTeamCrest use = _use(_Files(), _Links());

      final missing = await use(
        principal: _ownerUser,
        teamId: null,
        bytes: _png(),
      );
      final bad = await use(
        principal: _ownerUser,
        teamId: 'not-a-uuid',
        bytes: _png(),
      );

      expect(
        (missing as Err<String>).error.code,
        'football_data.team_ref_empty',
      );
      expect(
        (bad as Err<String>).error.code,
        'football_data.team_ref_malformed',
      );
    });

    test('anything but a PNG is refused, the empty file too', () async {
      final _Files files = _Files();
      final UploadTeamCrest use = _use(files, _Links());

      final jpeg = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0]),
      );
      final empty = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: Uint8List(0),
      );
      final short = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: Uint8List.fromList(<int>[0x89, 0x50, 0x4e, 0x47]),
      );

      expect((jpeg as Err<String>).error.code, 'crest.not_png');
      expect((empty as Err<String>).error.code, 'crest.not_png');
      expect((short as Err<String>).error.code, 'crest.not_png');
      expect(files.stored, isEmpty);
    });

    test('262144 bytes pass, one more is refused', () async {
      final _Files files = _Files();
      final UploadTeamCrest use = _use(files, _Links());

      final exact = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(UploadTeamCrest.maxBytes - 8),
      );
      final over = await use(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(UploadTeamCrest.maxBytes - 7),
      );

      expect(exact, isA<Ok<String>>());
      expect((over as Err<String>).error.code, 'crest.too_large');
      expect(files.stored, hasLength(1));
    });

    test('a failed store links nothing', () async {
      final _Links links = _Links();
      final result = await _use(_Files(fails: true), links)(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(),
      );

      expect((result as Err<String>).error.code, 'storage.down');
      expect(links.calls, isEmpty);
    });

    test('an unknown team: not found; a failed link: the failure', () async {
      final unknown = await _use(_Files(), _Links(teamExists: false))(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(),
      );
      final broken = await _use(_Files(), _Links(fails: true))(
        principal: _ownerUser,
        teamId: _team,
        bytes: _png(),
      );

      expect((unknown as Err<String>).error.code, 'crest.team_not_found');
      expect((broken as Err<String>).error.code, 'db.down');
    });
  });
}
