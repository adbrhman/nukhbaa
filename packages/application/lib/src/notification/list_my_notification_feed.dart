import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:application/src/notification/list_my_notifications.dart';
import 'package:application/src/notification/ports/announcement_repository.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One row of the caller's inbox: the stored [notification] plus, for an
/// `adminAnnouncement`, the [announcement] whose text it references.
///
/// The pairing is done HERE rather than by widening `Notification`, because
/// the notification row deliberately carries no prose (Notifications decision
/// #1): the text is a separate aggregate, joined only at read time.
final class NotificationFeedItem {
  /// Creates a feed item.
  const NotificationFeedItem({
    required this.notification,
    this.announcement,
    this.actorName,
  });

  /// The stored notification.
  final Notification notification;

  /// The referenced announcement text, or null for every other kind (and for
  /// an announcement that no longer exists).
  final Announcement? announcement;

  /// The display name of the player who reacted, for a `predictionReaction`
  /// row whose player has a name; null for every other kind and when the name
  /// could not be read (the client then shows its generic text).
  final String? actorName;
}

/// Query use-case: the caller's own inbox, newest-first, with the
/// announcement text already resolved so the client renders a readable row
/// instead of a bare kind token.
///
/// Composes [ListMyNotifications] (which owns the recipient-only gate and the
/// limit clamp — decision #4) with one batched announcement read. Two queries,
/// never N: the ids are collected from the page and fetched together. The
/// names of the players who reacted to the caller's predictions are read the
/// same way, in one batched read keyed by user, only when the page holds such
/// a row.
///
/// Never throws; returns a typed [Result].
final class ListMyNotificationFeed {
  /// Creates the use-case over its collaborators.
  const ListMyNotificationFeed({
    required ListMyNotifications list,
    required AnnouncementRepository announcements,
    required WeeklyLeagueProfileReader profiles,
  }) : _list = list,
       _announcements = announcements,
       _profiles = profiles;

  final ListMyNotifications _list;
  final AnnouncementRepository _announcements;
  final WeeklyLeagueProfileReader _profiles;

  /// Reads [principal]'s own inbox, newest-first. [limit] is clamped by the
  /// wrapped [ListMyNotifications].
  Future<Result<List<NotificationFeedItem>>> call({
    required AuthenticatedUser principal,
    int? limit,
  }) async {
    final listed = await _list(principal: principal, limit: limit);
    if (listed is Err<List<Notification>>) {
      return Result.err(listed.error);
    }
    final notifications = (listed as Ok<List<Notification>>).value;

    final ids = <String, AnnouncementId>{};
    final actorIds = <String, UserId>{};
    for (final notification in notifications) {
      final id = notification.subject.announcementId;
      if (id != null) {
        ids[id.value] = id;
      }
      final actor = _reactorOf(notification);
      if (actor != null) {
        actorIds[actor.value] = actor;
      }
    }

    final byId = <String, Announcement>{};
    if (ids.isNotEmpty) {
      final found = await _announcements.findByIds(ids.values.toList());
      if (found is Err<List<Announcement>>) {
        return Result.err(found.error);
      }
      for (final announcement in (found as Ok<List<Announcement>>).value) {
        byId[announcement.id.value] = announcement;
      }
    }
    final names = await _namesOf(actorIds.values.toList());

    String? actorNameOf(Notification notification) {
      final actor = _reactorOf(notification);
      return actor == null ? null : names[actor.value];
    }

    return Result.ok([
      for (final notification in notifications)
        NotificationFeedItem(
          notification: notification,
          announcement: byId[notification.subject.announcementId?.value],
          actorName: actorNameOf(notification),
        ),
    ]);
  }

  /// The player who reacted, for a `predictionReaction` row; null for every
  /// other kind (a name is shown only where the row's text uses one).
  static UserId? _reactorOf(Notification notification) =>
      notification.kind == NotificationKind.predictionReaction
      ? notification.subject.actorUserId
      : null;

  /// The display name of each of [userIds], keyed by user id: one batched
  /// read, and none when there is nobody to name. A failed read, or a player
  /// without a name, leaves that row unnamed (the client then shows its
  /// generic text) instead of failing the whole inbox.
  Future<Map<String, String>> _namesOf(List<UserId> userIds) async {
    if (userIds.isEmpty) {
      return const <String, String>{};
    }
    final read = await _profiles.profilesOf(userIds);
    if (read is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return const <String, String>{};
    }
    final profiles = (read as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value;
    return <String, String>{
      for (final entry in profiles.entries)
        if (entry.value.displayName.trim().isNotEmpty)
          entry.key.value: entry.value.displayName,
    };
  }
}
