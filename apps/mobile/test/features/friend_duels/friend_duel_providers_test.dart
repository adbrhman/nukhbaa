import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/core/error/error_presenter.dart';
import 'package:mobile/core/providers.dart';
import 'package:mobile/features/friend_duels/friend_duel_providers.dart';
import 'package:mobile/features/friend_duels/friend_duel_texts.dart';
import 'package:shared/shared.dart';

import '../../support/leaderboards_harness.dart'
    show errorEnvelope, okJsonObject;

// NKfdl24
const FriendDuelDto _duel = FriendDuelDto(
  id: 'd-1',
  groupId: 'g-1',
  name: 'Room A',
  size: 10,
  status: 'gathering',
  memberCount: 1,
  creatorId: 'u-1',
  creatorName: 'Sami',
  createdAt: '2026-12-12T10:00:00.000Z',
);

/// A container over the real client, its wire answered by [answer].
({ProviderContainer container, List<String> paths}) _container(
  http.Response Function(http.Request request) answer,
) {
  final List<String> paths = <String>[];
  final ProviderContainer container = ProviderContainer(
    overrides: [
      apiTransportProvider.overrideWith(
        (ref) => ApiTransport(
          baseUri: Uri.parse('https://api.test.example/'),
          httpClient: MockClient((request) async {
            paths.add(request.url.path);
            return answer(request);
          }),
          tokenProvider: () async => 'jwt',
          requestTimeout: null,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return (container: container, paths: paths);
}

void main() {
  test('the rooms of a group are read from its route', () async {
    final ctx = _container(
      (_) => okJsonObject(const FriendDuelListDto(duels: [_duel]).toJson()),
    );
    final provider = friendDuelsProvider('g-1');
    ctx.container.listen(provider, (_, _) {});

    final FriendDuelListDto list = await ctx.container.read(provider.future);

    expect(list.duels, [_duel]);
    expect(ctx.paths, ['/groups/g-1/duels']);
  });

  test('a room page is read by its group and id', () async {
    const FriendDuelSheetDto sheet = FriendDuelSheetDto(
      duel: _duel,
      members: [],
    );
    final ctx = _container((_) => okJsonObject(sheet.toJson()));
    final provider = friendDuelProvider((groupId: 'g-1', duelId: 'd-1'));
    ctx.container.listen(provider, (_, _) {});

    expect(await ctx.container.read(provider.future), sheet);
    expect(ctx.paths, ['/groups/g-1/duels/d-1']);
  });

  test('a paused switch is one read and its own words', () async {
    final ctx = _container(
      (_) => errorEnvelope(409, 'friend_duels.paused', 'Paused'),
    );
    final provider = friendDuelsProvider('g-1');
    ctx.container.listen(provider, (_, _) {});

    try {
      await ctx.container.read(provider.future);
    } on Object {
      // The failure is read from the provider's state below.
    }

    final Object? error = ctx.container.read(provider).error;
    expect(error, isA<AppError>());
    expect(
      friendDuelErrorMessage(error! as AppError),
      'غرف التحدّي متوقفة حاليًا.',
    );
    expect(ctx.paths, hasLength(1));
  });

  test('a status is named, and suspension covers it', () {
    expect(friendDuelStatusLabel('running'), 'جارية');
    expect(friendDuelStatusLabel('running', suspended: true), 'معلّقة');
    expect(friendDuelStatusLabel('something_new'), '-');
  });

  test('labels of seats, champion and outcome', () {
    expect(friendDuelSeatsLabel(7, 10), '7 من 10');
    expect(friendDuelChampionLabel('الأبطال'), 'بطل الأبطال');
    expect(friendDuelOutcomeLabel('walkover'), 'حُسم لغياب الخصم');
    expect(friendDuelOutcomeLabel(null), isEmpty);
    expect(friendDuelSizes, [10, 12, 14, 16, 18, 20]);
  });

  test('an unknown code keeps the app presenter words', () {
    const AppError error = AppError.transient('client.something', 'x');

    expect(friendDuelErrorMessage(error), ErrorPresenter.message(error));
  });

  // NKfdl27a tests
  test('a round is read by its room and number', () async {
    const FriendDuelRoundDto round = FriendDuelRoundDto(
      round: 3,
      status: 'live',
      opponentUserId: 'u-2',
      fixtures: [],
    );
    final ctx = _container((_) => okJsonObject(round.toJson()));
    final provider = friendDuelRoundProvider((
      groupId: 'g-1',
      duelId: 'd-1',
      round: 3,
    ));
    ctx.container.listen(provider, (_, _) {});

    expect(await ctx.container.read(provider.future), round);
    expect(ctx.paths, ['/groups/g-1/duels/d-1/rounds/3']);
  });

  test('a refused round is one read and its own words', () async {
    final ctx = _container(
      (_) => errorEnvelope(401, 'friend_duel.not_your_round', 'No'),
    );
    final provider = friendDuelRoundProvider((
      groupId: 'g-1',
      duelId: 'd-1',
      round: 20,
    ));
    ctx.container.listen(provider, (_, _) {});

    try {
      await ctx.container.read(provider.future);
    } on Object {
      // The failure is read from the provider's state below.
    }

    final Object? error = ctx.container.read(provider).error;
    expect(error, isA<AppError>());
    expect(
      friendDuelErrorMessage(error! as AppError),
      'النهائي للمتأهلَين إليه فقط.',
    );
    expect(ctx.paths, hasLength(1));
  });

  test('the round codes have words of their own', () {
    String say(String code) =>
        friendDuelErrorMessage(AppError.validation(code, 'x'));

    expect(say('friend_duel.not_a_player'), 'جولات الغرفة للاعبيها فقط.');
    expect(say('friend_duel.round_invalid'), 'رقم الجولة غير صحيح.');
    expect(say('friend_duel.round_not_found'), 'هذه الجولة لم تأتِ بعد.');
  });
}
