import 'package:shared/shared.dart';

// NKsqd08c1
/// The identity of one cycle of a duels group -- a row of
/// `group.group_duel_cycles` (migration 0245).
///
/// A value object (Coding Standards ADR, Section 2) so a cycle id can never be
/// mixed with a `GroupId` or a [GroupDuelDayId].
final class GroupDuelCycleId extends EntityId {
  /// Creates a [GroupDuelCycleId] from its canonical UUID string.
  const GroupDuelCycleId(super.value);

  /// Parses a [GroupDuelCycleId] from an untrusted [raw] string, returning a
  /// validation [AppError] when it is absent or not a canonical UUID.
  static Result<GroupDuelCycleId> tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const Result.err(
        AppError.validation(
          'group.group_duel_cycle_id_empty',
          'Group duel cycle id is required',
        ),
      );
    }
    if (!_uuid.hasMatch(raw)) {
      return const Result.err(
        AppError.validation(
          'group.group_duel_cycle_id_malformed',
          'Group duel cycle id must be a UUID',
        ),
      );
    }
    return Result.ok(GroupDuelCycleId(raw));
  }

  /// Canonical UUID form: 8-4-4-4-12 hexadecimal, case-insensitive.
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
}
