// The pending predictions card and the home header (imp05d),
// moved as they were.
part of 'home_screen.dart';

/// The month's unpredicted matches in one card: how many are left and a
/// button through to the matches tab.
///
/// Renders nothing while either input is still loading (`pending == null`):
/// a claim about what you have not done must not appear before it is known.
/// Once everything is predicted it becomes a quiet confirmation rather than
/// disappearing, so the row does not blink out of the layout mid-scroll.
class _PendingPredictionsCard extends StatelessWidget {
  const _PendingPredictionsCard({
    required this.pending,
    required this.onPredict,
  });

  final PendingPredictions? pending;

  /// Opens the matches tab.
  final VoidCallback onPredict;

  @override
  Widget build(BuildContext context) {
    final summary = pending;
    if (summary == null) return const SizedBox.shrink();

    final tokens = context.tokens;
    // script 126: which match is nearest, so the card says what waits.
    final String? nextLine = _nextLine(context, summary.next);
    if (summary.isEmpty) {
      return Container(
        key: const Key('home.pendingPredictions.done'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.verified_rounded, color: tokens.primaryLight, size: 22),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'أكملت جميع توقعاتك',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('home.pendingPredictions'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'مباريات بانتظار توقعك',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _countLine(summary.count),
                      key: const Key('home.pendingPredictions.count'),
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: AppFontSize.s13,
                      ),
                    ),
                    if (nextLine != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        nextLine,
                        key: const Key('home.pendingPredictions.next'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: AppFontSize.s12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Icon(
                Icons.emoji_events_rounded,
                // goldAccent: the text gold reads olive in the light theme.
                color: tokens.goldAccent,
                size: AppSizes.iconXl,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            key: const Key('home.pendingPredictions.cta'),
            label: 'توقّع الآن',
            icon: Icons.arrow_forward_rounded,
            onPressed: onPredict,
          ),
        ],
      ),
    );
  }

  /// Arabic counts are not a plural suffix: one, two, few (3-10) and many
  /// (11+) are four different sentences, so the line is chosen rather than
  /// interpolated into a single template.
  /// What the count is (script 126): the matches still to come that the
  /// player has not called, not every match to come.
  static String _countLine(int count) {
    if (count == 1) return 'مباراة واحدة لم تتوقعها بعد';
    if (count == 2) return 'مباراتان لم تتوقعهما بعد';
    if (count <= 10) return '$count مباريات لم تتوقعها بعد';
    return '$count مباراة لم تتوقعها بعد';
  }

  /// The nearest of them: its teams and when.
  static String? _nextLine(
    BuildContext context,
    CurrentMonthFixtureItemDto? next,
  ) {
    if (next == null) return null;
    final SeasonFixtureCardDto fixture = next.fixture;
    final String teams =
        '${fixture.homeTeam ?? '؟'} × ${fixture.awayTeam ?? '؟'}';
    final String? kickoff = fixture.kickoffAt;
    return kickoff == null
        ? 'أقربها: $teams'
        : 'أقربها: $teams · ${formatDayAndTime(context, kickoff)}';
  }
}

class _HomeHeader extends ConsumerWidget {
  const _HomeHeader({required this.onAccount});

  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final int unread = ref.watch(unreadCountProvider).value ?? 0;
    return Row(
      children: <Widget>[
        // The wordmark gives way first: at large system text it scales
        // down beside the two icons instead of pushing them off screen.
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              // The mark and the name in Arabic (script 161), in place of a
              // Latin wordmark on an Arabic page.
              child: Row(
                key: const Key('home.brand'),
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const BrandMark(size: 30),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'نُخبة',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: AppFontSize.s24,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          key: const Key('home.notifications'),
          // Named for screen readers: the badge alone read "19" (UI-27).
          tooltip: 'الإشعارات',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const NotificationsScreen(),
            ),
          ),
          icon: UnreadBadge(
            count: unread,
            child: const Icon(Icons.notifications_none_rounded),
          ),
          color: tokens.textSecondary,
        ),
        IconButton(
          key: const Key('home.account'),
          tooltip: 'الحساب',
          onPressed: onAccount,
          icon: const Icon(Icons.person_outline_rounded),
          color: tokens.textSecondary,
        ),
      ],
    );
  }
}
