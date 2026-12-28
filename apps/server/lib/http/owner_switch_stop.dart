import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// What a player reads while the owners hold [which] off (script 291).
AppError ownerSwitchPaused(OwnerSwitch which) => switch (which) {
  OwnerSwitch.predictions => const AppError.invariant(
    'prediction.paused',
    'حفظ التوقعات متوقف مؤقتاً. توقعاتك المحفوظة باقية، ونعود قريباً.',
  ),
  OwnerSwitch.chat => const AppError.invariant(
    'h2h.chat_paused',
    'الدردشة متوقفة مؤقتاً. نعود قريباً.',
  ),
  OwnerSwitch.crowning => const AppError.invariant(
    'champion.crowning_paused',
    'تتويج الشهر موقوف مؤقتاً.',
  ),
  OwnerSwitch.h2hRounds => const AppError.invariant(
    'h2h.rounds_paused',
    'اعتماد جولات المواجهات موقوف مؤقتاً.',
  ),
  OwnerSwitch.h2hCup => const AppError.invariant(
    'h2h.cup_paused',
    'كأس المواجهات موقوف مؤقتاً.',
  ),
  OwnerSwitch.h2hCupCrowning => const AppError.invariant(
    'h2h.cup_crowning_paused',
    'تتويج كأس المواجهات موقوف مؤقتاً.',
  ),
  OwnerSwitch.weekCrowning => const AppError.invariant(
    'week.crowning_paused',
    'تتويج الأسبوع موقوف مؤقتاً.',
  ),
  OwnerSwitch.friendDuels => const AppError.invariant(
    'friend_duels.paused',
    'غرف التحدّي مغلقة حالياً.',
  ),
  // NKsqd08g2
  OwnerSwitch.groupDuels => const AppError.invariant(
    'group_duels.paused',
    'المواجهات اليومية مغلقة حالياً.',
  ),
};

// NK291_02
/// The refusal of a write the owners' switch [which] stops, or null to
/// serve it (script 291, migration 0221). Read now, on every request:
/// turning it takes effect on the next one. While off, everyone is
/// refused, admins included. A switch that cannot be read refuses with
/// the failure (`503`): the write would have failed on the same database.
/// No switches wired (a test that provides none) serves it.
///
/// With [player], an open switch also refuses a player outside its share
/// (rdm07b, migration 0255), with the same answer as a closed one.
Future<Response?> ownerSwitchStop(
  CompositionRoot root,
  OwnerSwitch which, {
  UserId? player,
}) async {
  final OwnerSwitches? switches = root.ownerSwitches;
  if (switches == null) return null;
  switch (await switches.isOn(which)) {
    case Ok<bool>(value: true):
      break;
    case Ok<bool>():
      return errorResponse(ownerSwitchPaused(which));
    case Err<bool>(:final error):
      return errorResponse(error);
  }
  // NKrdm07b
  final Object source = switches;
  if (player == null || source is! OwnerRollouts) return null;
  return switch (await source.rolloutPercent(which)) {
    Ok<int>(:final value)
        when ownerRolloutIncludes(
          key: which.key,
          user: player,
          percent: value,
        ) =>
      null,
    Ok<int>() => errorResponse(ownerSwitchPaused(which)),
    Err<int>(:final error) => errorResponse(error),
  };
}
