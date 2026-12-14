import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

void main() {
  group('GroupSystem', () {
    test('closed set is exactly {monthly, weekly, daily, duels}', () {
      expect(GroupSystem.values, [
        GroupSystem.monthly,
        GroupSystem.weekly,
        GroupSystem.daily,
        GroupSystem.duels,
      ]);
    });

    test('wireValue tokens are stable and match groups_system_chk (0243)', () {
      expect(GroupSystem.monthly.wireValue, 'monthly');
      expect(GroupSystem.weekly.wireValue, 'weekly');
      expect(GroupSystem.daily.wireValue, 'daily');
      expect(GroupSystem.duels.wireValue, 'duels');
      expect(GroupSystem.values.map((s) => s.wireValue).toSet(), hasLength(4));
    });

    test('defaultSystem is monthly, the ranking a group had before 0243', () {
      expect(GroupSystem.defaultSystem, GroupSystem.monthly);
    });

    test('tryParse round-trips every value', () {
      for (final system in GroupSystem.values) {
        final parsed = GroupSystem.tryParse(system.wireValue);
        expect((parsed as Ok<GroupSystem>).value, system);
      }
    });

    test('tryParse rejects unknown, empty and null as validation', () {
      for (final raw in <String?>['yearly', '', null]) {
        final parsed = GroupSystem.tryParse(raw);
        expect((parsed as Err<GroupSystem>).error.kind, ErrorKind.validation);
        expect(parsed.error.code, 'group.system_unknown');
      }
    });

    test('tryParse is exact: no trimming and no case folding', () {
      for (final raw in <String>['Monthly', 'WEEKLY', ' daily', 'duels ']) {
        expect(GroupSystem.tryParse(raw), isA<Err<GroupSystem>>());
      }
    });
  });
}
