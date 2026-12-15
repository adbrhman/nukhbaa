import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08c1
const _uuid = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

void main() {
  group('GroupDuelCycleId.tryParse', () {
    test('accepts a canonical UUID', () {
      final result = GroupDuelCycleId.tryParse(_uuid);
      expect(result, isA<Ok<GroupDuelCycleId>>());
      expect((result as Ok<GroupDuelCycleId>).value.value, _uuid);
    });

    test('rejects null and empty as validation', () {
      for (final raw in <String?>[null, '']) {
        final err =
            (GroupDuelCycleId.tryParse(raw) as Err<GroupDuelCycleId>).error;
        expect(err.kind, ErrorKind.validation);
        expect(err.code, 'group.group_duel_cycle_id_empty');
      }
    });

    test('rejects a non-UUID as validation', () {
      final err =
          (GroupDuelCycleId.tryParse('nope') as Err<GroupDuelCycleId>).error;
      expect(err.kind, ErrorKind.validation);
      expect(err.code, 'group.group_duel_cycle_id_malformed');
    });
  });

  group('GroupDuelDayId.tryParse', () {
    test('accepts a canonical UUID', () {
      final result = GroupDuelDayId.tryParse(_uuid);
      expect(result, isA<Ok<GroupDuelDayId>>());
      expect((result as Ok<GroupDuelDayId>).value.value, _uuid);
    });

    test('rejects null and empty as validation', () {
      for (final raw in <String?>[null, '']) {
        final err = (GroupDuelDayId.tryParse(raw) as Err<GroupDuelDayId>).error;
        expect(err.kind, ErrorKind.validation);
        expect(err.code, 'group.group_duel_day_id_empty');
      }
    });

    test('rejects a non-UUID as validation', () {
      final err =
          (GroupDuelDayId.tryParse('nope') as Err<GroupDuelDayId>).error;
      expect(err.kind, ErrorKind.validation);
      expect(err.code, 'group.group_duel_day_id_malformed');
    });
  });

  test('the id types are never equal even with the same value', () {
    expect(
      const GroupDuelCycleId(_uuid) == const GroupDuelDayId(_uuid),
      isFalse,
    );
    expect(const GroupDuelCycleId(_uuid), const GroupDuelCycleId(_uuid));
    expect(const GroupDuelDayId(_uuid), const GroupDuelDayId(_uuid));
  });
}
