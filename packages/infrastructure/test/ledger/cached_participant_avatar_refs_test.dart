// NKegr15
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/ledger/cached_participant_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _with = ParticipantId('c8150000-0000-4000-8000-0000000000a1');
const _without = ParticipantId('c8150000-0000-4000-8000-0000000000a2');
const _user = UserId('00000000-0000-4000-8150-000000000001');

final class _Inner implements ParticipantReader {
  final List<List<ParticipantId>> asked = <List<ParticipantId>>[];
  bool down = false;

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async {
    asked.add(ids);
    if (down) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    return Result.ok(<String, ParticipantAvatarRef>{
      if (ids.contains(_with))
        _with.value: ParticipantAvatarRef(
          userId: _user,
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
    });
  }

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => const Result.ok(<String, String>{});

  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);
}

void main() {
  test('a picture ref, or none, is read once until forgotten', () async {
    final inner = _Inner();
    final reader = CachedParticipantReader(inner);

    for (var i = 0; i < 2; i++) {
      final result = await reader.findAvatarRefs([_with, _without]);
      final refs = (result as Ok<Map<String, ParticipantAvatarRef>>).value;
      expect(refs.keys, [_with.value]);
    }
    expect(inner.asked, hasLength(1));

    reader.forgetNames();
    await reader.findAvatarRefs([_with]);
    expect(inner.asked, hasLength(2));
  });

  test('a failed read is not held', () async {
    final inner = _Inner()..down = true;
    final reader = CachedParticipantReader(inner);

    final failed = await reader.findAvatarRefs([_with]);
    expect(failed, isA<Err<Map<String, ParticipantAvatarRef>>>());

    inner.down = false;
    final read = await reader.findAvatarRefs([_with]);
    expect(
      (read as Ok<Map<String, ParticipantAvatarRef>>).value,
      contains(_with.value),
    );
  });
}
