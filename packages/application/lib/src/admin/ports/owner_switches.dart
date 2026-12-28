import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One of the owners' switches (script 286, migration 0218).
enum OwnerSwitch {
  /// The month's crowning, by itself or by an admin's hand (decision Q04).
  crowning('crowning'),

  // NK291_01
  /// Every new or changed prediction (script 291, migration 0221).
  predictions('predictions'),

  /// Every new message in the head-to-head chat (script 291).
  chat('chat'),

  /// Approving new head-to-head rounds, by the scheduler or an admin
  /// (script 304, migration 0225). Rounds already approved still lock and
  /// settle.
  h2hRounds('h2h_rounds'),

  /// The Elite Cup's keeping: its entries, stages, results and titles
  /// (script 304, migration 0225). What is stored stays.
  h2hCup('h2h_cup'),

  /// The Elite Cup's titles only (script 304, migration 0225): the cup
  /// still runs, and no path is crowned.
  h2hCupCrowning('h2h_cup_crowning'),

  // NK416_05
  /// The week's crowning, by itself or by an owner's hand (script 416,
  /// migration 0231). A week not crowned yet is held while it is off.
  weekCrowning('week_crowning'),

  // NKfdl15
  /// The friend duel rooms (migration 0241). Starts off.
  friendDuels('friend_duels', onWhenMissing: false),

  // NKsqd08g2
  /// The server job that writes the daily duels of the `duels` groups
  /// (migration 0246). Starts off. The groups' own reads stay open.
  groupDuels('group_duels', onWhenMissing: false);

  const OwnerSwitch(this.key, {this.onWhenMissing = true});

  /// Its key in `ops.owner_switches`.
  final String key;

  /// What the switch reads as while it has no row, that is before the
  /// migration that adds it is applied.
  final bool onWhenMissing;

  // NK289_01
  // NKrdm08a
  /// Whether the switch can be narrowed to a share of players: only where
  /// the server asks it per player.
  bool get hasRollout => this == OwnerSwitch.friendDuels;

  /// The switch whose key is [key], or null for a key this server does not
  /// know.
  static OwnerSwitch? byKey(String key) {
    for (final OwnerSwitch which in values) {
      if (which.key == key) return which;
    }
    return null;
  }
}

/// Port for the owners' switches (script 286, migration 0218): on by
/// default, read on every run, never once at boot.
///
/// MUST NOT throw; an infrastructure failure is transient, and the callers
/// treat it as the switch being off.
abstract interface class OwnerSwitches {
  /// Whether [which] is on. A switch without its row reads as
  /// [OwnerSwitch.onWhenMissing]: the row is written by the migration that
  /// adds the switch.
  Future<Result<bool>> isOn(OwnerSwitch which);
}

// NKrdm07a
/// Port for the share of players a switch is open to (migration 0255). The
/// switch itself still stops everyone while it is off.
///
/// MUST NOT throw; an infrastructure failure is transient.
abstract interface class OwnerRollouts {
  /// The share of [which], from 0 to 100; 100 while it has no row.
  Future<Result<int>> rolloutPercent(OwnerSwitch which);

  /// Opens [which] to [percent] of the players for [reason], by the owner
  /// seat [by]. The switch's state is left as it is.
  Future<Result<void>> setRolloutPercent({
    required OwnerSwitch which,
    required int percent,
    required String reason,
    required UserId by,
  });
}

/// One owner switch as it stands (script 289): whether it is on, and the
/// last change made to it.
final class OwnerSwitchState {
  /// Creates the state.
  const OwnerSwitchState({
    required this.which,
    required this.isOn,
    required this.changedAt,
    this.reason,
    this.changedBy,
    this.rolloutPercent = 100,
  });

  /// The share of players it is open to, from 0 to 100.
  final int rolloutPercent;

  /// The switch.
  final OwnerSwitch which;

  /// Whether it is on.
  final bool isOn;

  /// Why it was last changed; null before any change.
  final String? reason;

  /// The owner seat who last changed it; null before any change, or when
  /// it was changed from the SQL editor.
  final UserId? changedBy;

  /// When it was last changed (UTC); the migration's time before any
  /// change.
  final DateTime changedAt;
}

/// Port for the owners' hands on their switches (script 289, migration
/// 0218): read them all, and turn one on or off for a reason. Kept apart
/// from [OwnerSwitches], which the guards read.
///
/// MUST NOT throw; an infrastructure failure is transient.
abstract interface class OwnerSwitchSettings {
  /// Every switch this server knows, in [OwnerSwitch] order.
  Future<Result<List<OwnerSwitchState>>> all();

  /// Turns [which] on or off ([on]) for [reason], by the owner seat [by].
  Future<Result<void>> set({
    required OwnerSwitch which,
    required bool on,
    required String reason,
    required UserId by,
  });
}
