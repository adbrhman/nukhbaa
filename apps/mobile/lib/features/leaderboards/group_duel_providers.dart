/// The providers of the daily duels of a `duels` group (sqd08e): a day's
/// duels and a cycle's standings, both reads only. The server decides who
/// sees them; a failed read shows its error on the board rather than
/// retrying behind it.
///
/// A day not written yet and a cycle that does not exist are legitimate
/// `null`s, never errors: the boards say so in words of their own.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/providers.dart';

/// A group's duels for one Riyadh day; [GroupDuelDayKey.day] is a day key
/// (`YYYY-MM-DD`).
typedef GroupDuelDayKey = ({String groupId, String day});

/// `GET /groups/{groupId}/duels-day/{day}`: the duels of one written day,
/// exactly as the server settled them. `Ok(null)` -- a day not written yet,
/// or a group that plays none -- is a value like any other, shown in words
/// by the board.
final groupDuelDayProvider = FutureProvider.autoDispose
    .family<GroupDuelDayDto?, GroupDuelDayKey>((ref, key) async {
      final api = ref.watch(groupsApiProvider);
      // NKsqd10n6
      final result = await api.duelsDay(key.groupId, key.day, upcoming: true);
      // NKsqd10q8: an undecided day is read again while it is on screen.
      if (result case Ok<GroupDuelDayDto?>(:final value)) {
        if (value != null && value.isUpcoming) {
          final Timer timer = Timer(
            const Duration(seconds: 45),
            ref.invalidateSelf,
          );
          ref.onDispose(timer.cancel);
        }
      }
      return switch (result) {
        Ok<GroupDuelDayDto?>(:final value) => value,
        Err<GroupDuelDayDto?>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// A group's duels standings of one cycle; a null [GroupDuelStandingsKey
/// .cycleNo] is the newest cycle.
typedef GroupDuelStandingsKey = ({String groupId, int? cycleNo});

/// `GET /groups/{groupId}/duels-standings`: the standings of one cycle,
/// counted by the server from the stored results. `Ok(null)` -- a cycle
/// that does not exist -- is a value like any other, shown in words by the
/// board.
final groupDuelStandingsProvider = FutureProvider.autoDispose
    .family<GroupDuelStandingsDto?, GroupDuelStandingsKey>((ref, key) async {
      final api = ref.watch(groupsApiProvider);
      final result = await api.duelsStandings(
        key.groupId,
        cycleNo: key.cycleNo,
      );
      return switch (result) {
        Ok<GroupDuelStandingsDto?>(:final value) => value,
        Err<GroupDuelStandingsDto?>(:final error) => throw error,
      };
    }, retry: (_, _) => null);
