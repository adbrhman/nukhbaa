/// Write port for what the owner was told about a week's automatic crowning,
/// so a check every two minutes tells him each thing once (migration 0231,
/// script 415).
///
/// The adapter stores; when something is worth telling is the use-case's
/// (`AutoCrownWeeks`, script 416).
///
/// General contract: MUST NOT throw; infrastructure failures are
/// [ErrorKind.transient].
library;

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The store behind the "tell the owner once" rule of the week's crowning.
abstract interface class WeekCrownNoticeStore {
  /// The kinds the database accepts, those of the month's notices after
  /// 0218: the crowning, a tie the oldest account cannot settle, a week
  /// crowned before a later result changed its first three, an empty week,
  /// and a week held because the `week_crowning` switch is off.
  static const List<String> kinds = <String>[
    'crowned',
    'tie',
    'changed',
    'empty',
    'held',
  ];

  /// Records that the owner is told [kind] / [signature] about [week]:
  /// `Ok(true)` the first time, `Ok(false)` when he already was. A [kind]
  /// outside [kinds], or a [signature] that is empty or longer than 400
  /// characters, is refused by the database and comes back as an error.
  Future<Result<bool>> noteOnce({
    required WeekWindow week,
    required String kind,
    required String signature,
  });
}
