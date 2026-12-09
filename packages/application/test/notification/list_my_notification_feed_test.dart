import 'package:application/src/notification/ports/announcement_repository.dart';
import 'package:application/src/notification/list_my_notification_feed.dart';
import 'package:application/src/notification/list_my_notifications.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _me = 'aaaaaaaa-0000-0000-0000-000000000001';
const _ana = 'bbbbbbbb-0000-0000-0000-000000000002';
const _omar = 'bbbbbbbb-0000-0000-0000-000000000003';
const _fixtureA = '55555555-5555-5555-5555-555555555501';
const _fixtureB = '55555555-5555-5555-5555-555555555502';
const _group = '66666666-6666-6666-6666-666666666601';
const _n1 = 'cccccccc-0000-0000-0000-000000000001';
const _n2 = 'cccccccc-0000-0000-0000-000000000002';
const _n3 = 'cccccccc-0000-0000-0000-000000000003';
const _n4 = 'cccccccc-0000-0000-0000-000000000004';
const _n5 = 'cccccccc-0000-0000-0000-000000000005';

/// A stored `predictionReaction` notification for [_me] from [actor].
Notification _reaction({
  required String id,
  required String actor,
  String fixture = _fixtureA,
  DateTime? createdAt,
}) => Notification.fromStored(
  id: NotificationId(id),
  recipientId: const UserId(_me),
  kind: NotificationKind.predictionReaction,
  subject: NotificationSubject.predictionReaction(
    fixture: FixtureRef(fixture),
    actorUserId: UserId(actor),
  ),
  createdAt: createdAt ?? DateTime.utc(2026, 7, 5, 12),
  readAt: null,
);

/// A stored `groupInvited` notification: it also carries an actor, but its
/// text never uses a name.
Notification _invited({required String id, required String actor}) =>
    Notification.fromStored(
      id: NotificationId(id),
      recipientId: const UserId(_me),
      kind: NotificationKind.groupInvited,
      subject: NotificationSubject.groupInvited(
        groupId: GroupId(_group),
        actorUserId: UserId(actor),
      ),
      createdAt: DateTime.utc(2026, 7, 4, 12),
      readAt: null,
    );

/// A profile reader that records every call and answers from [known]
/// (user id to display name), or fails with [failure].
final class _Profiles implements WeeklyLeagueProfileReader {
  _Profiles({this.known = const <String, String>{}, this.failure});

  final Map<String, String> known;
  final AppError? failure;
  final List<List<String>> calls = <List<String>>[];

  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
    calls.add(<String>[for (final id in userIds) id.value]);
    final error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(<UserId, WeeklyLeagueMemberProfile>{
      for (final id in userIds)
        if (known.containsKey(id.value))
          id: WeeklyLeagueMemberProfile(displayName: known[id.value]!),
    });
  }
}

/// An announcement store that must never be read: none of these pages holds
/// an announcement row, so any call is a bug.
final class _NoAnnouncements implements AnnouncementRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('announcements must not be read for this page');
}

Future<Map<String, NotificationFeedItem>> _read(
  InMemoryNotificationRepository repo,
  _Profiles profiles,
) async {
  final result = await ListMyNotificationFeed(
    list: ListMyNotifications(notifications: repo),
    announcements: _NoAnnouncements(),
    profiles: profiles,
  )(principal: principalUser(userId: _me));
  final items = (result as Ok<List<NotificationFeedItem>>).value;
  return <String, NotificationFeedItem>{
    for (final item in items) item.notification.id.value: item,
  };
}

void main() {
  group('ListMyNotificationFeed actor names', () {
    test('names prediction_reaction rows with one batched read', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(_reaction(id: _n1, actor: _ana))
        ..seed(_reaction(id: _n2, actor: _omar, fixture: _fixtureB))
        ..seed(_reaction(id: _n3, actor: _ana, fixture: _fixtureB));
      final profiles = _Profiles(known: {_ana: 'Ana', _omar: 'Omar'});

      final byId = await _read(repo, profiles);

      expect(profiles.calls, hasLength(1));
      expect(profiles.calls.single.toSet(), {_ana, _omar});
      expect(profiles.calls.single, hasLength(2));
      expect(byId[_n1]!.actorName, 'Ana');
      expect(byId[_n2]!.actorName, 'Omar');
      expect(byId[_n3]!.actorName, 'Ana');
    });

    test('only prediction_reaction rows are named or looked up', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(_reaction(id: _n1, actor: _ana))
        ..seed(_invited(id: _n2, actor: _ana))
        ..seed(_invited(id: _n3, actor: _omar))
        ..seed(storedRoundScored(id: _n4, recipientId: _me, roundId: uuidA));
      final profiles = _Profiles(known: {_ana: 'Ana', _omar: 'Omar'});

      final byId = await _read(repo, profiles);

      expect(profiles.calls.single, [_ana]);
      expect(byId[_n1]!.actorName, 'Ana');
      expect(byId[_n2]!.actorName, isNull);
      expect(byId[_n3]!.actorName, isNull);
      expect(byId[_n4]!.actorName, isNull);
    });

    test('reads no names when the page has no prediction_reaction', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(storedRoundScored(id: _n1, recipientId: _me, roundId: uuidA))
        ..seed(_invited(id: _n2, actor: _ana));
      final profiles = _Profiles(known: {_ana: 'Ana'});

      final byId = await _read(repo, profiles);

      expect(profiles.calls, isEmpty);
      expect(byId.values.every((item) => item.actorName == null), isTrue);
      expect(byId, hasLength(2));
    });

    test('a player with no profile leaves that row unnamed', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(_reaction(id: _n1, actor: _ana))
        ..seed(_reaction(id: _n2, actor: _omar, fixture: _fixtureB));
      final profiles = _Profiles(known: {_ana: 'Ana'});

      final byId = await _read(repo, profiles);

      expect(byId[_n1]!.actorName, 'Ana');
      expect(byId[_n2]!.actorName, isNull);
      expect(byId, hasLength(2));
    });

    test('a blank display name counts as no name', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(_reaction(id: _n1, actor: _ana));
      final profiles = _Profiles(known: {_ana: '   '});

      final byId = await _read(repo, profiles);

      expect(byId[_n1]!.actorName, isNull);
    });

    test('a failed name read still returns every row, unnamed', () async {
      final repo = InMemoryNotificationRepository()
        ..seed(_reaction(id: _n1, actor: _ana))
        ..seed(storedRoundScored(id: _n5, recipientId: _me, roundId: uuidA));
      final profiles = _Profiles(
        failure: const AppError.transient('league.profiles_failed', 'boom'),
      );

      final byId = await _read(repo, profiles);

      expect(profiles.calls, hasLength(1));
      expect(byId, hasLength(2));
      expect(byId[_n1]!.actorName, isNull);
      expect(byId[_n5]!.actorName, isNull);
    });

    test(
      'a failed inbox read is returned as is, without a name read',
      () async {
        final repo = InMemoryNotificationRepository()
          ..failNextWith(
            const AppError.transient('notification.row_corrupt', 'boom'),
          );
        final profiles = _Profiles();

        final result = await ListMyNotificationFeed(
          list: ListMyNotifications(notifications: repo),
          announcements: _NoAnnouncements(),
          profiles: profiles,
        )(principal: principalUser(userId: _me));

        expect(
          (result as Err<List<NotificationFeedItem>>).error.kind,
          ErrorKind.transient,
        );
        expect(profiles.calls, isEmpty);
      },
    );
  });
}
