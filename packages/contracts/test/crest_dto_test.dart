import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

/// Script 265: the crests survive the wire.
void main() {
  test('the manifest round-trips; a missing list is empty', () {
    const CrestManifestDto dto = CrestManifestDto(
      version: '0a1b2c3d',
      clubsEnabled: true,
      crests: <String, String>{'arsenal': 'https://x/clubs/arsenal.1.png'},
    );

    final CrestManifestDto back = CrestManifestDto.fromJson(dto.toJson());

    expect(back.version, '0a1b2c3d');
    expect(back.clubsEnabled, isTrue);
    expect(back.crests, dto.crests);
    expect(CrestManifestDto.fromJson(const {}).crests, isEmpty);
    expect(CrestManifestDto.fromJson(const {}).clubsEnabled, isFalse);
  });

  test("the owner's page round-trips", () {
    const AdminCrestsDto dto = AdminCrestsDto(
      clubsEnabled: false,
      crests: <AdminCrestDto>[
        AdminCrestDto(slug: 'arsenal', status: 'active', url: 'https://x/a'),
        AdminCrestDto(
          slug: 'milan',
          status: 'deleted',
          reason: 'شكوى',
          complainant: 'club@x',
          changedAt: '2026-11-12T10:00:00.000Z',
        ),
      ],
      events: <CrestEventDto>[
        CrestEventDto(
          action: 'deleted',
          reason: 'شكوى',
          at: '2026-11-12T10:00:00.000Z',
          slug: 'milan',
          complainant: 'club@x',
        ),
      ],
    );

    final AdminCrestsDto back = AdminCrestsDto.fromJson(dto.toJson());

    expect(back.clubsEnabled, isFalse);
    expect(back.crests.last.url, isNull);
    expect(back.crests.last.complainant, 'club@x');
    expect(back.events.single.slug, 'milan');
    expect(back.toJson(), dto.toJson());
  });

  test('the manifest carries the owner-uploaded team crests by team id', () {
    const String id = '11111111-1111-4111-8111-111111111111';
    const CrestManifestDto dto = CrestManifestDto(
      version: '0a1b2c3d',
      clubsEnabled: true,
      crests: <String, String>{'arsenal': 'https://x/clubs/arsenal.1.png'},
      teams: <String, String>{id: 'https://x/teams/$id.1a2b3c4d.png'},
    );

    final Map<String, Object?> json = dto.toJson();
    final CrestManifestDto back = CrestManifestDto.fromJson(json);

    expect(json['teams'], dto.teams);
    expect(back.teams, dto.teams);
    expect(back.crests, dto.crests);
  });

  test('an older payload has no teams, and none is written back', () {
    final CrestManifestDto old = CrestManifestDto.fromJson(
      const <String, Object?>{
        'schema_version': 1,
        'version': 'v',
        'clubs_enabled': true,
        'crests': <String, Object?>{'arsenal': 'https://x/a'},
      },
    );

    expect(old.teams, isEmpty);
    expect(old.toJson().containsKey('teams'), isFalse);
    expect(CrestManifestDto.fromJson(const {}).teams, isEmpty);
  });

  test('a non-text team entry or a non-object teams value is dropped', () {
    final CrestManifestDto odd = CrestManifestDto.fromJson(
      const <String, Object?>{
        'teams': <String, Object?>{'a': 'https://x/a', 'b': 7, 'c': null},
      },
    );

    expect(odd.teams, const <String, String>{'a': 'https://x/a'});
    expect(
      CrestManifestDto.fromJson(const <String, Object?>{'teams': 'x'}).teams,
      isEmpty,
    );
  });
}
