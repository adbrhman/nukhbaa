library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/analytics/screen_views.dart';
import '../../core/design/app_typography.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/format/timestamps.dart';
import '../../l10n/app_localizations.dart';
import '../competition/widgets/async_list_view.dart';
import '../fixture_prediction/current_month_fixtures_providers.dart';
import '../fixture_prediction/widgets/fixture_predictions_board_page.dart';
import '../groups/group_invitations.dart';
import '../groups/my_groups_screen.dart';
import '../history/prediction_history_screen.dart';
import '../moderation/blocked_players.dart';
import 'notifications_providers.dart';

/// Opens an address taken from an announcement.
///
/// A provider so a test can see which address was opened without a real
/// browser; in the app it hands the address to the system (browser, WhatsApp).
final Provider<Future<bool> Function(Uri uri)> notificationLinkOpenerProvider =
    Provider<Future<bool> Function(Uri uri)>(
      (ref) =>
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
    );

/// The caller's own notification inbox, newest first, with a "mark read"
/// affordance per unread row.
///
/// Opening it is seeing it: once the list arrives, every unread notification
/// is marked read, so the bell's count clears and comes back only with the
/// next notification. The rows keep the look they arrived with until the
/// page is opened again, so the player still sees which ones are new.
class NotificationsScreen extends ConsumerStatefulWidget
    implements NamedScreen {
  @override
  String get screenName => ScreenNames.notifications;

  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

/// Marks the whole inbox read while its page may already be closed: the
/// controller is auto-disposed, so a listener holds it until the call and
/// its invalidation finish, as a single row's mark does.
Future<void> _markAllSeenKeptAlive(ProviderContainer container) async {
  final ProviderSubscription<void> hold = container.listen<void>(
    notificationControllerProvider,
    (_, _) {},
  );
  try {
    await container.read(notificationControllerProvider.notifier).markAllSeen();
  } finally {
    hold.close();
  }
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<NotificationListDto>>(
      myNotificationsProvider,
      (_, AsyncValue<NotificationListDto> next) => _markSeen(next.value),
      fireImmediately: true,
    );
  }

  void _markSeen(NotificationListDto? inbox) {
    if (_seen || inbox == null || inbox.unreadCount == 0) return;
    _seen = true;
    unawaited(
      _markAllSeenKeptAlive(ProviderScope.containerOf(context, listen: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<NotificationListDto> inbox = ref.watch(
      myNotificationsProvider,
    );
    return Scaffold(
      backgroundColor: context.tokens.background,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).notifications,
          key: const Key('notifications.title'),
        ),
      ),
      body: AsyncListView<NotificationDto>(
        value: inbox.whenData((dto) => dto.notifications),
        emptyMessage: AppLocalizations.of(context).notificationsEmpty,
        onRetry: () => ref.invalidate(myNotificationsProvider),
        itemBuilder: (context, notification) =>
            _NotificationRow(notification: notification),
      ),
    );
  }
}

/// Matches an https address in free text. Only characters legal in a URL are
/// accepted, so the match stops at the first Arabic letter or Arabic mark.
final RegExp _httpsLink = RegExp(
  r"https://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+",
  caseSensitive: false,
);

/// Drops sentence punctuation that trails an address but is not part of it.
String _withoutTrailingPunctuation(String address) {
  const String trailing = '.,;:!?)';
  int end = address.length;
  while (end > 0 && trailing.contains(address[end - 1])) {
    end--;
  }
  return address.substring(0, end);
}

/// The body of an announcement with every https address made tappable.
///
/// The address opens outside the app exactly as the admin typed it. Nothing
/// else is tappable: plain text stays plain and a non-https address is never
/// opened.
class _LinkifiedBody extends ConsumerStatefulWidget {
  const _LinkifiedBody({
    required this.text,
    required this.style,
    required this.linkStyle,
    this.maxLines,
    super.key,
  });

  final String text;
  final TextStyle style;
  final TextStyle linkStyle;

  /// Null shows the whole body.
  final int? maxLines;

  @override
  ConsumerState<_LinkifiedBody> createState() => _LinkifiedBodyState();
}

class _LinkifiedBodyState extends ConsumerState<_LinkifiedBody> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _releaseRecognizers();
    super.dispose();
  }

  void _releaseRecognizers() {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  Future<void> _open(Uri uri) async {
    try {
      await ref.read(notificationLinkOpenerProvider)(uri);
    } on Object {
      // No app could open the address; the row stays as it was.
    }
  }

  @override
  Widget build(BuildContext context) {
    _releaseRecognizers();
    final String text = widget.text;
    final List<InlineSpan> spans = <InlineSpan>[];
    int cursor = 0;
    for (final RegExpMatch match in _httpsLink.allMatches(text)) {
      final String address = _withoutTrailingPunctuation(match.group(0)!);
      final Uri? uri = Uri.tryParse(address);
      if (uri == null || uri.host.isEmpty) {
        continue;
      }
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final TapGestureRecognizer recognizer = TapGestureRecognizer()
        ..onTap = () => _open(uri);
      _recognizers.add(recognizer);
      // A left-to-right mark after the address keeps a closing slash on its
      // right inside right-to-left text instead of jumping to the front.
      spans.add(
        TextSpan(
          text: '$address\u200E',
          style: widget.linkStyle,
          recognizer: recognizer,
        ),
      );
      cursor = match.start + address.length;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(
      TextSpan(children: spans),
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// Lines of an announcement's body shown before it folds (scr16).
const int _foldedBodyLines = 4;

/// [_LinkifiedBody] cut at [_foldedBodyLines] lines, with a button that opens
/// the rest when it runs longer. The source chips under it stay either way, so
/// a folded address is still one tap away.
class _FoldingBody extends StatefulWidget {
  const _FoldingBody({
    required this.notificationId,
    required this.text,
    required this.style,
    required this.linkStyle,
  });

  final String notificationId;
  final String text;
  final TextStyle style;
  final TextStyle linkStyle;

  @override
  State<_FoldingBody> createState() => _FoldingBodyState();
}

class _FoldingBodyState extends State<_FoldingBody> {
  bool _expanded = false;

  /// Whether the text needs more than [_foldedBodyLines] lines in [width].
  bool _runsLonger(BuildContext context, double width) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: widget.text,
        style: DefaultTextStyle.of(context).style.merge(widget.style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: _foldedBodyLines,
    )..layout(maxWidth: width);
    final bool longer = painter.didExceedMaxLines;
    painter.dispose();
    return longer;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool longer = _runsLonger(context, constraints.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _LinkifiedBody(
              key: Key('notifications.body.${widget.notificationId}'),
              text: widget.text,
              style: widget.style,
              linkStyle: widget.linkStyle,
              maxLines: longer && !_expanded ? _foldedBodyLines : null,
            ),
            if (longer)
              TextButton(
                key: Key('notifications.bodyToggle.${widget.notificationId}'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size.square(AppSizes.minTouchTarget),
                  alignment: AlignmentDirectional.centerStart,
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded
                      ? l10n.notificationShowLess
                      : l10n.notificationShowMore,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The brand mark a source chip shows for the app's own addresses.
const String _brandLogoAsset = 'assets/branding/nukhbaa_logo.png';

/// True for nukhbaa.app and any of its sub-domains (links.nukhbaa.app).
bool _isOwnHost(String host) =>
    host == 'nukhbaa.app' || host.endsWith('.nukhbaa.app');

/// Every distinct https address in [text], in order, cut as [_LinkifiedBody]
/// cuts it (trailing sentence punctuation is not part of the address).
List<Uri> _linksIn(String text) {
  final List<Uri> links = <Uri>[];
  for (final RegExpMatch match in _httpsLink.allMatches(text)) {
    final Uri? uri = Uri.tryParse(_withoutTrailingPunctuation(match.group(0)!));
    if (uri == null || uri.host.isEmpty || links.contains(uri)) {
      continue;
    }
    links.add(uri);
  }
  return links;
}

/// Opens [uri] through [notificationLinkOpenerProvider]; a failure leaves the
/// row as it was, as a tap on the link in the text does.
Future<void> _openSource(WidgetRef ref, Uri uri) async {
  try {
    await ref.read(notificationLinkOpenerProvider)(uri);
  } on Object {
    // No app could open the address.
  }
}

/// The addresses of an announcement as small source chips under its body:
/// the site's mark and its name, the app's logo for nukhbaa.app and a link
/// icon for any other site. Tapping a chip opens its address.
class _SourceChips extends ConsumerWidget {
  const _SourceChips({required this.notificationId, required this.links});

  final String notificationId;
  final List<Uri> links;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        for (final Uri link in links)
          GestureDetector(
            key: Key(
              'notifications.source.$notificationId.${links.indexOf(link)}',
            ),
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(_openSource(ref, link)),
            // script 214: the drawn chip is about 30 dp tall; the tap area
            // around it is a 48 dp one (Accessibility Scanner, 2026-11-05).
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Center(
                widthFactor: 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surfaceElevated,
                    borderRadius: AppRadius.brXl,
                    border: Border.all(color: tokens.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (_isOwnHost(link.host))
                        ClipRRect(
                          borderRadius: AppRadius.brXs,
                          child: Image.asset(
                            _brandLogoAsset,
                            width: 16,
                            height: 16,
                          ),
                        )
                      else
                        Icon(Icons.link, size: 16, color: tokens.textSecondary),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          link.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: AppFontSize.s12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NotificationRow extends ConsumerWidget {
  const _NotificationRow({required this.notification});
  final NotificationDto notification;

  static IconData _iconFor(String kind) => switch (kind) {
    'round_scored' => Icons.emoji_events_outlined,
    'fixture_scored' => Icons.sports_soccer_outlined,
    'group_member_joined' => Icons.group_add_outlined,
    'reaction_received' => Icons.favorite_border,
    'admin_announcement' => Icons.campaign_outlined,
    'prediction_reaction' => Icons.add_reaction_outlined,
    'group_invited' => Icons.group_add_rounded,
    'double_released' => Icons.bolt_rounded,
    _ => Icons.notifications_outlined,
  };

  /// العنوان المعروض: نصّ المشرف إن وُجد، وإلا وصف مقروء للنوع.
  ///
  /// النصّ الحر يصل جاهزًا من الخادم (`title`/`body`) لأنّه يخصّ إعلانًا
  /// بعينه؛ أمّا بقيّة الأنواع فلا نصّ لها أصلًا، فتُترجَم من الرمز. الرمز
  /// الخام (`fixture_scored`) لم يعد يظهر للمستخدم في أي حال.
  static String _titleFor(
    BuildContext context,
    NotificationDto notification,
    Map<String, String> blocked,
  ) {
    final String? title = notification.title;
    if (title != null && title.isNotEmpty) {
      return title;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    return switch (notification.kind) {
      'round_scored' => l10n.notificationRoundScored,
      'fixture_scored' => l10n.notificationFixtureScored,
      'group_member_joined' => l10n.notificationGroupMemberJoined,
      'reaction_received' => l10n.notificationReactionReceived,
      'admin_announcement' => l10n.notificationAdminAnnouncement,
      'prediction_reaction' => _reactionTitle(notification.actorName, blocked),
      'group_invited' => 'دعوة إلى شلة النخبة.',
      // Migration 0172: a hidden match's double is free again.
      'double_released' =>
        'أُوقفت مباراتك المضاعفة فتحرّرت مضاعفة يومها. ضعها على مباراة '
            'أخرى من مباريات ذلك اليوم لم تنطلق بعد.',
      _ => l10n.notificationsTitle,
    };
  }

  /// نصّ إشعار التفاعل: باسم اللاعب حين يصل من الخادم، وإلا النصّ العام
  /// (الاسم الفارغ أو الغائب سواء). واللاعب المحظور على هذا الهاتف يظهر
  /// بـ[blockedPlayerLabel] كما في لوحة التوقعات.
  static String _reactionTitle(String? actorName, Map<String, String> blocked) {
    final String name = actorName?.trim() ?? '';
    final String who = name.isEmpty
        ? 'لاعب'
        : blocked.containsKey(blockKeyOf(name))
        ? blockedPlayerLabel
        : name;
    return '$who تفاعل مع توقعك. اضغط لترى جدول التوقعات.';
  }

  /// The current month's fixture [fixtureId], or null.
  static SeasonFixtureCardDto? _fixtureOf(WidgetRef ref, String? fixtureId) {
    if (fixtureId == null) return null;
    for (final CurrentMonthFixtureItemDto item
        in ref.watch(currentMonthFixturesProvider).value ??
            const <CurrentMonthFixtureItemDto>[]) {
      if (item.fixture.fixtureId == fixtureId) return item.fixture;
    }
    return null;
  }

  /// Marks [id] read while this row's page may already be covered: the
  /// controller is auto-disposed, so a listener holds it until the call
  /// and its invalidations finish.
  static Future<void> _markReadKeptAlive(
    BuildContext context,
    String id,
  ) async {
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    final ProviderSubscription<void> hold = container.listen<void>(
      notificationControllerProvider,
      (_, _) {},
    );
    try {
      await container
          .read(notificationControllerProvider.notifier)
          .markRead(id);
    } finally {
      hold.close();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final String? body = notification.body;
    final bool hasBody = body != null && body.isNotEmpty;
    final List<Uri> links = _linksIn(body ?? '');
    // The name of a player this phone blocked never shows here either; only
    // a reaction row has a name to hide.
    final Map<String, String> blocked =
        notification.kind == 'prediction_reaction'
        ? ref.watch(blockedPlayersProvider)
        : const <String, String>{};
    // A reaction row opens the predictions board of its match's day, when
    // the match is in the current month's feed.
    final SeasonFixtureCardDto? reacted =
        notification.kind == 'prediction_reaction'
        ? _fixtureOf(ref, notification.fixtureId)
        : null;
    // Where the row leads: a reaction to its day's board; a scored match to
    // the history; a new member to My Groups (audit L-04). An announcement
    // reads in place.
    final Widget Function()? opens = reacted != null
        ? () => FixturePredictionsBoardPage(kickoffAt: reacted.kickoffAt)
        : notification.kind == 'fixture_scored'
        ? () => const PredictionHistoryScreen()
        : notification.kind == 'group_member_joined'
        ? () => const MyGroupsScreen()
        : null;
    return ListTile(
      key: Key('notifications.item.${notification.id}'),
      onTap: switch (opens) {
        null => null,
        final Widget Function() open => () {
          if (!notification.read) {
            unawaited(_markReadKeptAlive(context, notification.id));
          }
          unawaited(
            Navigator.of(
              context,
            ).push<void>(MaterialPageRoute<void>(builder: (_) => open())),
          );
        },
      },
      isThreeLine: hasBody || notification.kind == 'group_invited',
      leading: Icon(
        _iconFor(notification.kind),
        color: notification.read ? tokens.textSecondary : tokens.primary,
      ),
      title: Text(
        _titleFor(context, notification, blocked),
        key: Key('notifications.label.${notification.id}'),
        style: TextStyle(
          color: tokens.textPrimary,
          fontWeight: notification.read ? FontWeight.w500 : FontWeight.w700,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasBody) ...[
            const SizedBox(height: AppSpacing.xs),
            // A long body folds (scr16).
            _FoldingBody(
              notificationId: notification.id,
              text: body,
              style: TextStyle(color: tokens.textPrimary),
              linkStyle: TextStyle(
                color: tokens.primaryText,
                decoration: TextDecoration.underline,
                decorationColor: tokens.primaryText,
              ),
            ),
          ],
          // The addresses of the body as source chips: the site's mark and
          // name, the app's logo for nukhbaa.app.
          if (links.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SourceChips(notificationId: notification.id, links: links),
          ],
          // An invitation to a friends' league: who, which league, and
          // accept or decline (migration 0097).
          if (notification.kind == 'group_invited')
            GroupInvitationActions(groupId: notification.groupId),
          const SizedBox(height: AppSpacing.xs),
          Text(
            formatDayAndTime(context, notification.createdAt),
            key: Key('notifications.createdAt.${notification.id}'),
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: AppFontSize.s12,
            ),
          ),
        ],
      ),
      trailing: notification.read
          ? null
          : IconButton(
              key: Key('notifications.markRead.${notification.id}'),
              icon: const Icon(Icons.mark_email_read_outlined),
              tooltip: AppLocalizations.of(context).markNotificationRead,
              onPressed: () =>
                  unawaited(_markReadKeptAlive(context, notification.id)),
            ),
    );
  }
}
