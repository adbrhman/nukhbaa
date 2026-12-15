/// The systems a friends group can compete in, as the app offers them
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// The tokens are the wire tokens of the domain `GroupSystem` (`monthly`,
/// `weekly`, `daily`, `duels`), which the mobile app cannot import
/// (`mobile -> {api_client, contracts, shared}`), so they are kept in step with
/// it by hand; the server refuses an unknown one with `group.system_unknown`.
/// A system is [GroupSystemOption.available] once its ranking exists: the
/// monthly, weekly and daily ones do; the duels one arrives with sqd08, and
/// that script flips its flag.
library;

/// The wire token of the weekly system.
const String weeklyGroupSystem = 'weekly';

/// The wire token of the daily system.
const String dailyGroupSystem = 'daily';

/// The wire token of the daily duels system (sqd08e).
const String duelsGroupSystem = 'duels';

/// One system as the creation form and the incoming invitation show it.
final class GroupSystemOption {
  /// Creates the option.
  const GroupSystemOption({
    required this.token,
    required this.label,
    required this.hint,
    required this.available,
  });

  /// The wire token sent to and read from the server.
  final String token;

  /// The short name shown on the chip and in the invitation.
  final String label;

  /// One line saying how the ranking works.
  final String hint;

  /// Whether a group may be created with it today.
  final bool available;
}

/// Every system, in the order the chooser lists them.
const List<GroupSystemOption> groupSystemOptions = <GroupSystemOption>[
  GroupSystemOption(
    token: 'monthly',
    label: 'شهري',
    hint: 'الترتيب بنقاط الشهر.',
    available: true,
  ),
  GroupSystemOption(
    token: weeklyGroupSystem,
    label: 'أسبوعي',
    hint: 'الترتيب بنقاط الأسبوع، من الاثنين إلى الأحد.',
    available: true,
  ),
  GroupSystemOption(
    token: dailyGroupSystem,
    label: 'يومي',
    hint: 'الترتيب بنقاط اليوم.',
    available: true,
  ),
  GroupSystemOption(
    token: 'duels',
    label: 'مواجهات',
    hint: 'مواجهة جديدة كل يوم بين أعضاء الشلة.',
    available: true,
  ),
];

/// The option for [token], or null when the app does not know it (a newer
/// server's system).
GroupSystemOption? groupSystemOption(String token) {
  for (final GroupSystemOption option in groupSystemOptions) {
    if (option.token == token) return option;
  }
  return null;
}

/// The label for [token], or null when the app does not know it: the screens
/// then leave the line out rather than show a raw token.
String? groupSystemLabel(String token) => groupSystemOption(token)?.label;
