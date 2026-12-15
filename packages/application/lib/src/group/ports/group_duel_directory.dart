import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c3a
/// Read port: which groups play the daily duels
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// `SettleGroupDuels` walks these groups once per run and settles each with
/// `SettleGroupDuel`. The port only lists them: it decides nothing about the
/// groups (their roster, their days and their cycles are `GroupDuelStore`'s
/// and the schedule policy's), and it writes nothing.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class GroupDuelDirectory {
  /// The id of every group whose system is `duels`, in a stable order (the
  /// same groups in the same order while none is made or deleted), so a run
  /// that stops part-way meets the same groups on the next one. An empty list
  /// is legitimate: no group plays duels yet.
  Future<Result<List<GroupId>>> duelsGroups();
}
