import 'package:application/src/admin/ports/owner_switches.dart';
import 'package:application/src/group/ports/group_duel_directory.dart';
import 'package:application/src/group/settle_group_duel.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c3b
/// What one run of [SettleGroupDuels] did.
final class GroupDuelSettleRun {
  /// Creates the report.
  const GroupDuelSettleRun({
    this.groups = 0,
    this.daysWritten = 0,
    this.failures = const <GroupId, AppError>{},
  });

  /// How many groups the run visited: every group the directory listed,
  /// whether or not it could be settled.
  final int groups;

  /// The days written across the groups that were settled. A group that fails
  /// is reported in [failures] and adds nothing here, even if it had written a
  /// day before it failed (the next run reads the store again and goes on).
  final int daysWritten;

  /// The groups that could not be settled, each with its error. Read-only.
  final Map<GroupId, AppError> failures;
}

/// Server job (sqd08, docs/handoff/two-leg-duels-plan.md, section 6b): settles
/// the ready days of every duels group, once per run.
///
/// The directory lists the groups and [SettleGroupDuel] settles each of them,
/// one after the other, in the directory's order and as of the same moment.
/// One group's failure (its store cannot be read, or it was deleted since the
/// list was made) never stops the groups after it: it is returned in the
/// run's `failures` and met again by the next run, like `AdvanceFriendDuels`
/// does for rooms. A directory that cannot be read fails the whole run, since
/// there is nothing to walk.
///
/// It takes no principal and is safe to run as often as the scheduler likes:
/// `SettleGroupDuel` writes a day once.
///
/// While the owners' [OwnerSwitch.groupDuels] switch is off (it starts off,
/// and reads as off while it has no row) a run reads nothing, writes nothing
/// and reports an empty run; a switch that cannot be read fails the run. It
/// is read on every run, never once at boot, so turning it takes effect on
/// the next look. It stops this job only: the day and the standings a group
/// reads are served as before.
///
/// Never throws; returns a typed [Result].
final class SettleGroupDuels {
  /// Creates the job over the directory and the per-group use-case.
  const SettleGroupDuels({
    required GroupDuelDirectory directory,
    required SettleGroupDuel settle,
    required OwnerSwitches switches,
  }) : _directory = directory,
       _settle = settle,
       _switches = switches;

  final GroupDuelDirectory _directory;
  final SettleGroupDuel _settle;
  final OwnerSwitches _switches;

  /// Settles every duels group as of [now].
  Future<Result<GroupDuelSettleRun>> call({required DateTime now}) async {
    final on = await _switches.isOn(OwnerSwitch.groupDuels);
    if (on is Err<bool>) {
      return Result.err(on.error);
    }
    if (!(on as Ok<bool>).value) {
      return const Result.ok(GroupDuelSettleRun());
    }
    final listed = await _directory.duelsGroups();
    if (listed is Err<List<GroupId>>) {
      return Result.err(listed.error);
    }
    final List<GroupId> groups = (listed as Ok<List<GroupId>>).value;

    var daysWritten = 0;
    final failures = <GroupId, AppError>{};
    for (final GroupId group in groups) {
      final settled = await _settle(group: group, now: now);
      if (settled is Err<int>) {
        failures[group] = settled.error;
        continue;
      }
      daysWritten += (settled as Ok<int>).value;
    }
    return Result.ok(
      GroupDuelSettleRun(
        groups: groups.length,
        daysWritten: daysWritten,
        failures: Map<GroupId, AppError>.unmodifiable(failures),
      ),
    );
  }
}
