import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

// NKtlg10f
const FriendDuelBalanceDto _balance = FriendDuelBalanceDto(
  percent: 62,
  unbalanced: true,
  weakestTeamId: 't-2',
  strongestTeamId: 't-1',
);

void main() {
  test('balance reads the server numbers', () async {
    final ctx = buildTransport(
      (_) async => okJson({'balance': _balance.toJson()}),
    );

    final result = await FriendDuelsApi(ctx.transport).balance('g-1', 'd-1');

    final balance = (result as Ok<FriendDuelBalanceDto?>).value!;
    expect(balance.percent, 62);
    expect(balance.unbalanced, isTrue);
    expect(balance.weakestTeamId, 't-2');
    expect(balance.strongestTeamId, 't-1');
    expect(ctx.captured.single.method, 'GET');
    expect(ctx.captured.single.url.path, '/groups/g-1/duels/d-1/balance');
  });

  test('a null balance is nothing to compare', () async {
    final ctx = buildTransport((_) async => okJson({'balance': null}));

    final result = await FriendDuelsApi(ctx.transport).balance('g-1', 'd-1');

    expect((result as Ok<FriendDuelBalanceDto?>).value, isNull);
  });

  test('an answer without a balance is malformed', () async {
    final ctx = buildTransport((_) async => okJson(<String, Object?>{}));

    final result = await FriendDuelsApi(ctx.transport).balance('g-1', 'd-1');

    expect(result, isA<Err<FriendDuelBalanceDto?>>());
  });

  test('a move puts the player on the team path', () async {
    final ctx = buildTransport((_) async => okJson({'moved': true}));

    final result = await FriendDuelsApi(
      ctx.transport,
    ).moveTeamMember('g-1', 'd-1', 't-2', 'u-2');

    expect((result as Ok<bool>).value, isTrue);
    expect(ctx.captured.single.method, 'PUT');
    expect(
      ctx.captured.single.url.path,
      '/groups/g-1/duels/d-1/teams/t-2/members/u-2',
    );
    expect(jsonDecode(ctx.captured.single.body), <String, Object?>{});
  });

  test('a swap names the player going back', () async {
    final ctx = buildTransport((_) async => okJson({'moved': true}));

    await FriendDuelsApi(
      ctx.transport,
    ).moveTeamMember('g-1', 'd-1', 't-2', 'u-2', swapWith: 'u-8');

    expect(jsonDecode(ctx.captured.single.body), {'swap_with': 'u-8'});
  });

  test('distribute posts with no choice of its own', () async {
    final ctx = buildTransport((_) async => okJson({'distributed': true}));

    final result = await FriendDuelsApi(ctx.transport).distribute('g-1', 'd-1');

    expect((result as Ok<bool>).value, isTrue);
    expect(ctx.captured.single.method, 'POST');
    expect(ctx.captured.single.url.path, '/groups/g-1/duels/d-1/distribute');
  });

  test('start confirms only when asked to', () async {
    final ctx = buildTransport((_) async => okJson({'started': true}));
    final api = FriendDuelsApi(ctx.transport);

    final plain = await api.start('g-1', 'd-1');
    await api.start('g-1', 'd-1', confirmed: true);

    expect((plain as Ok<bool>).value, isTrue);
    expect(ctx.captured.first.method, 'POST');
    expect(ctx.captured.first.url.path, '/groups/g-1/duels/d-1/start');
    expect(jsonDecode(ctx.captured.first.body), {'confirmed': false});
    expect(jsonDecode(ctx.captured.last.body), {'confirmed': true});
  });

  test('a refused start keeps the server code', () async {
    final ctx = buildTransport(
      (_) async =>
          errorEnvelope(409, 'friend_duel.unbalanced_not_confirmed', 'Confirm'),
    );

    final result = await FriendDuelsApi(ctx.transport).start('g-1', 'd-1');

    expect(
      (result as Err<bool>).error.code,
      'friend_duel.unbalanced_not_confirmed',
    );
  });
}
