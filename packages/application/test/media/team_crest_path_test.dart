import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:test/test.dart';

/// Script 397a: the path of a team crest, as migration 0230 demands it.

const String _id = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA';

void main() {
  test('the suffix is FNV-1a over the bytes (standard vectors)', () {
    expect(TeamCrestPath.suffixOf(Uint8List(0)), '811c9dc5');
    expect(TeamCrestPath.suffixOf(Uint8List.fromList(<int>[0x61])), 'e40c292c');
    expect(
      TeamCrestPath.suffixOf(Uint8List.fromList('foobar'.codeUnits)),
      'bf9cf968',
    );
  });

  test('the path has the id in lower case and matches the 0230 check', () {
    final Uint8List bytes = Uint8List.fromList(<int>[0x89, 0x50, 0x4e, 0x47]);
    final String path = TeamCrestPath.of(const TeamRef(_id), bytes);
    expect(path, 'teams/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa.4e4a5c83.png');
    expect(
      RegExp(
        r'^teams/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa\.[0-9a-f]{8}\.png$',
      ).hasMatch(path),
      isTrue,
    );
  });

  test('same bytes give the same path; other bytes give another', () {
    final Uint8List one = Uint8List.fromList(<int>[1, 2, 3]);
    final Uint8List two = Uint8List.fromList(<int>[1, 2, 4]);
    const TeamRef team = TeamRef(_id);
    expect(TeamCrestPath.of(team, one), TeamCrestPath.of(team, one));
    expect(TeamCrestPath.of(team, one), isNot(TeamCrestPath.of(team, two)));
  });
}
