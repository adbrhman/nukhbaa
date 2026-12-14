import 'package:shared/shared.dart';

/// The system a friends group competes in: which ranking its members are
/// measured by (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// The set is closed and mirrors the `groups_system_chk` constraint of
/// migration 0243 token for token. An unknown token from storage or the wire is
/// a validation failure, never silently coerced to [defaultSystem].
enum GroupSystem {
  /// The points of the month - the one ranking a group had before 0243.
  monthly,

  /// The points of the week.
  weekly,

  /// The points of the day.
  daily,

  /// A new opponent each day.
  duels;

  /// The system of a group that never chose one: the column default of 0243 and
  /// the ranking every group had until then.
  static const GroupSystem defaultSystem = GroupSystem.monthly;

  /// The stable wire/storage token for this system.
  String get wireValue => switch (this) {
    GroupSystem.monthly => 'monthly',
    GroupSystem.weekly => 'weekly',
    GroupSystem.daily => 'daily',
    GroupSystem.duels => 'duels',
  };

  /// Parses a [GroupSystem] from an untrusted [raw] token, returning a
  /// validation [AppError] when it is absent or unrecognized.
  static Result<GroupSystem> tryParse(String? raw) {
    for (final value in GroupSystem.values) {
      if (value.wireValue == raw) {
        return Result.ok(value);
      }
    }
    return Result.err(
      AppError.validation(
        'group.system_unknown',
        'Unknown group system: ${raw ?? '<null>'}',
      ),
    );
  }
}
