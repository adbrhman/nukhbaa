import 'package:shared/shared.dart';

/// Keeps the rooms' own round days (0258).
abstract interface class FriendDuelDayStore {
  /// Freezes the fixtures of every round day whose first fixture kicked off
  /// and is not kept yet; returns how many days it kept. Safe to repeat.
  Future<Result<int>> lockDue();
}
