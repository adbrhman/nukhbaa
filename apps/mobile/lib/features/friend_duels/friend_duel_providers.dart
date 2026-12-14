/// Providers of the friend duel rooms (docs/handoff/friends-duels-plan.md,
/// fdl24). Reads only: a screen sends a command through
/// [friendDuelsApiProvider] and invalidates what it changed. The server
/// decides who sees a room and what it shows.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/providers.dart';

// NKfdl24
/// The typed client of the players' friend duel routes.
final Provider<FriendDuelsApi> friendDuelsApiProvider =
    Provider<FriendDuelsApi>(
      (ref) => FriendDuelsApi(ref.watch(apiTransportProvider)),
    );

/// One room, named by its group and its own id.
typedef FriendDuelKey = ({String groupId, String duelId});

/// `GET /groups/{groupId}/duels` -- the group's rooms, newest first. A
/// refusal (the switch is off) is shown at once, not retried behind.
final friendDuelsProvider = FutureProvider.autoDispose
    .family<FriendDuelListDto, String>((ref, groupId) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.list(groupId)) {
        Ok<FriendDuelListDto>(:final value) => value,
        Err<FriendDuelListDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// `GET /groups/{groupId}/duels/{duelId}` -- one room's page.
final friendDuelProvider = FutureProvider.autoDispose
    .family<FriendDuelSheetDto, FriendDuelKey>((ref, key) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.sheet(key.groupId, key.duelId)) {
        Ok<FriendDuelSheetDto>(:final value) => value,
        Err<FriendDuelSheetDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

// NKfdl27a
/// One round of a room, named by its room and its number. The final's
/// number is the room's size.
typedef FriendDuelRoundKey = ({String groupId, String duelId, int round});

/// `GET /groups/{groupId}/duels/{duelId}/rounds/{n}` -- one round of a room
/// as its player reads it, the opponent's pick included once its fixture
/// has kicked off. A refusal is shown at once, not retried behind.
final friendDuelRoundProvider = FutureProvider.autoDispose
    .family<FriendDuelRoundDto, FriendDuelRoundKey>((ref, key) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.round(key.groupId, key.duelId, key.round)) {
        Ok<FriendDuelRoundDto>(:final value) => value,
        Err<FriendDuelRoundDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

// NKtlg10g
/// `GET .../duels/{duelId}/balance` -- how even the teams are, or null.
final friendDuelBalanceProvider = FutureProvider.autoDispose
    .family<FriendDuelBalanceDto?, FriendDuelKey>((ref, key) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.balance(key.groupId, key.duelId)) {
        Ok<FriendDuelBalanceDto?>(:final value) => value,
        Err<FriendDuelBalanceDto?>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

// NKtlg11
/// `GET .../duels/{duelId}/ties` -- the room's two-leg knockout.
final friendDuelTiesProvider = FutureProvider.autoDispose
    .family<FriendDuelTiesDto, FriendDuelKey>((ref, key) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.ties(key.groupId, key.duelId)) {
        Ok<FriendDuelTiesDto>(:final value) => value,
        Err<FriendDuelTiesDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

// NKtmd11d
/// One round of a **team** room, as its player reads it (`teamRound`).
final friendDuelTeamRoundProvider = FutureProvider.autoDispose
    .family<FriendDuelTeamRoundDto, FriendDuelRoundKey>((ref, key) async {
      final FriendDuelsApi api = ref.watch(friendDuelsApiProvider);
      return switch (await api.teamRound(key.groupId, key.duelId, key.round)) {
        Ok<FriendDuelTeamRoundDto>(:final value) => value,
        Err<FriendDuelTeamRoundDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);
