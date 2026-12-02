import 'dart:io';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:mocktail/mocktail.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/crests/index.dart' as manifest_route;
// ignore: always_use_package_imports
import '../../routes/owner/crests/teams/[teamId]/index.dart' as team_route;
import 'competition_route_harness.dart';

const _base = 'https://ref.supabase.co/storage/v1/object/public/crests/';
const _team = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const _otherTeam = '6ba7b810-9dad-41d1-80b4-00c04fd430c8';

final class _Owner implements OwnerNotices {
  const _Owner();

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(kAdminId));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

final class _Files implements CrestFileUploader {
  final Map<String, Uint8List> stored = <String, Uint8List>{};

  @override
  Future<Result<void>> put(String objectPath, Uint8List bytes) async {
    stored[objectPath] = bytes;
    return const Result.ok(null);
  }
}

/// The links, kept in memory: only [known] teams exist.
final class _Links implements TeamCrestLinks {
  final Set<String> known = <String>{_team, _otherTeam};
  final Map<String, TeamCrestLink> rows = <String, TeamCrestLink>{};
  final List<(String, int, String, String)> uploads =
      <(String, int, String, String)>[];

  @override
  Future<Result<List<TeamCrestLink>>> links() async =>
      Result.ok(rows.values.toList());

  @override
  Future<Result<bool>> upload({
    required TeamRef team,
    required String objectPath,
    required int byteSize,
    required String reason,
    required UserId by,
  }) async {
    if (!known.contains(team.value)) return const Result.ok(false);
    rows[team.value] = TeamCrestLink(
      team: team,
      objectPath: objectPath,
      byteSize: byteSize,
      uploadedAt: DateTime.utc(2026, 12, 2),
    );
    uploads.add((team.value, byteSize, reason, by.value));
    return const Result.ok(true);
  }
}

final class _Catalog implements CrestCatalog {
  @override
  Future<Result<CrestList>> crests() async =>
      const Result.ok(CrestList(clubsEnabled: true, crests: <ClubCrest>[]));

  @override
  Future<Result<List<CrestEvent>>> events({int limit = 50}) async =>
      const Result.ok(<CrestEvent>[]);

  @override
  Future<Result<bool>> setStatus({
    required String slug,
    required Set<CrestStatus> from,
    required CrestStatus to,
    required String action,
    required String reason,
    required String? complainant,
    required UserId by,
  }) async => const Result.ok(false);

  @override
  Future<Result<void>> setClubsEnabled({
    required bool enabled,
    required String reason,
    required UserId by,
  }) async => const Result.ok(null);
}

Uint8List _png(int extra, {int length = 40}) => Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  for (int i = 0; i < length - 8; i++) (i * 7 + extra) & 0xff,
]);

/// Script 399b: the owner gives a team a crest, through the real route and
/// the real `UploadTeamCrest`; the manifest the app reads shows it.
void main() {
  late _Files files;
  late _Links links;

  CompositionRoot root({bool wired = true}) {
    files = _Files();
    links = _Links();
    return CompositionRoot.forTesting(
      getCrestManifest: GetCrestManifest(
        catalog: _Catalog(),
        baseUrl: _base,
        teamLinks: links,
      ),
      uploadTeamCrest: wired
          ? UploadTeamCrest(owner: const _Owner(), files: files, links: links)
          : null,
    );
  }

  Future<Response> upload(
    CompositionRoot r,
    Uint8List bytes, {
    String team = _team,
    AuthenticatedUser? principal,
    HttpMethod method = HttpMethod.post,
  }) {
    final context = wireContext(
      root: r,
      principal: principal ?? adminPrincipal(),
      method: method,
    );
    final Request request = context.request;
    when(request.bytes).thenAnswer((_) => Stream<List<int>>.value(bytes));
    return team_route.onRequest(context, team);
  }

  Future<Map<String, Object?>> manifest(CompositionRoot r) async => decodeBody(
    await manifest_route.onRequest(
      wireContext(root: r, principal: userPrincipal(), method: HttpMethod.get),
    ),
  );

  group('POST /owner/crests/teams/{teamId}', () {
    test('the owner uploads a crest and the manifest shows it', () async {
      final r = root();
      final bytes = _png(1);

      final response = await upload(r, bytes);

      expect(response.statusCode, HttpStatus.ok);
      final String path = TeamCrestPath.of(const TeamRef(_team), bytes);
      expect((await decodeBody(response))['path'], path);
      expect(path, matches(RegExp('^teams/$_team\\.[0-9a-f]{8}\\.png\$')));
      expect(files.stored[path], bytes);
      expect(links.uploads.single.$1, _team);
      expect(links.uploads.single.$2, bytes.length);
      expect(links.uploads.single.$3, UploadTeamCrest.eventReason);
      expect(links.uploads.single.$4, kAdminId);
      expect((await manifest(r))['teams'], {_team: '$_base$path'});
    });

    test('a second upload replaces the first', () async {
      final r = root();
      await upload(r, _png(1));
      final Map<String, Object?> first = await manifest(r);

      final response = await upload(r, _png(2));

      final String path = TeamCrestPath.of(const TeamRef(_team), _png(2));
      expect((await decodeBody(response))['path'], path);
      expect(links.rows, hasLength(1));
      final Map<String, Object?> second = await manifest(r);
      expect(second['teams'], {_team: '$_base$path'});
      expect(second['version'], isNot(first['version']));
    });

    test('an admin without a seat and a player are refused', () async {
      final r = root();
      final admin = await upload(
        r,
        _png(1),
        principal: const AuthenticatedUser(
          userId: UserId('0b0b0b0b-0b0b-4b0b-8b0b-0b0b0b0b0b0b'),
          role: PlatformRole.admin,
        ),
      );
      final player = await upload(r, _png(1), principal: userPrincipal());

      expect(admin.statusCode, HttpStatus.conflict);
      expect((await decodeBody(admin))['code'], 'admin.owner_only');
      expect(player.statusCode, HttpStatus.unauthorized);
      expect(files.stored, isEmpty);
      expect(links.rows, isEmpty);
    });

    test('a file that is not a PNG, or is empty, is refused', () async {
      final r = root();
      final jpeg = Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);

      final notPng = await upload(r, jpeg);
      final empty = await upload(r, Uint8List(0));

      expect(notPng.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(notPng))['code'], 'crest.not_png');
      expect(empty.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(empty))['code'], 'crest.not_png');
      expect(files.stored, isEmpty);
    });

    test('a file over 256 KB is refused, a file of 256 KB is kept', () async {
      final r = root();

      final over = await upload(r, _png(1, length: 262145));
      expect(over.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(over))['code'], 'crest.too_large');
      expect(files.stored, isEmpty);

      final exact = await upload(r, _png(1, length: 262144));
      expect(exact.statusCode, HttpStatus.ok);
      expect(files.stored, hasLength(1));
      expect(links.uploads.single.$2, 262144);
    });

    test('an id that is not a UUID is 400, an unknown team 409', () async {
      final r = root();

      final malformed = await upload(r, _png(1), team: 'arsenal');
      final unknown = await upload(
        r,
        _png(1),
        team: '9f8b4a52-0c1d-4e3f-a6b7-123456789abc',
      );

      expect(malformed.statusCode, HttpStatus.badRequest);
      expect(unknown.statusCode, HttpStatus.conflict);
      expect((await decodeBody(unknown))['code'], 'crest.team_not_found');
      expect(links.rows, isEmpty);
    });

    test('another method is 405, an unwired root 503', () async {
      final get = await upload(root(), _png(1), method: HttpMethod.get);
      final unwired = await upload(root(wired: false), _png(1));

      expect(get.statusCode, HttpStatus.methodNotAllowed);
      expect(unwired.statusCode, HttpStatus.serviceUnavailable);
    });
  });
}
