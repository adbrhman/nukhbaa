import 'package:shared/shared.dart';

// NKsqd08c1
/// The identity of one decided day of a duels group -- a row of
/// `group.group_duel_days` (migration 0245).
///
/// A value object (Coding Standards ADR, Section 2) so a day id can never be
/// mixed with a `GroupId` or a [GroupDuelCycleId].
final class GroupDuelDayId extends EntityId {
  /// Creates a [GroupDuelDayId] from its canonical UUID string.
  const GroupDuelDayId(super.value);

  /// Parses a [GroupDuelDayId] from an untrusted [raw] string, returning a
  /// validation [AppError] when it is absent or not a canonical UUID.
  static Result<GroupDuelDayId> tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const Result.err(
        AppError.validation(
          'group.group_duel_day_id_empty',
          'Group duel day id is required',
        ),
      );
    }
    if (!_uuid.hasMatch(raw)) {
      return const Result.err(
        AppError.validation(
          'group.group_duel_day_id_malformed',
          'Group duel day id must be a UUID',
        ),
      );
    }
    return Result.ok(GroupDuelDayId(raw));
  }

  /// Canonical UUID form: 8-4-4-4-12 hexadecimal, case-insensitive.
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
}
