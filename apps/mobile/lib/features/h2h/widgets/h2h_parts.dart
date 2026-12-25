/// Small pieces the head-to-head sections share: a side of a match, a
/// result, a round's phase, and the names the server may leave empty.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_badge.dart';
import '../../../core/ui/user_avatar.dart';
import '../h2h_texts.dart';

/// Whether any round of the month was settled: until then every line of
/// the table is level, and its order (seat time, then id) means nothing to
/// a player, so no rank is shown.
bool h2hAnyPlayed(MyH2hLeagueDto league) =>
    league.standings.any((H2hStandingDto s) => s.played > 0);

/// The caller's line of the table, when the server sent one.
H2hStandingDto? h2hMyStanding(MyH2hLeagueDto league) {
  for (final H2hStandingDto s in league.standings) {
    if (s.isMe) return s;
  }
  return null;
}

/// A member's name, never blank.
String h2hNameOf(String? name) =>
    (name ?? '').trim().isEmpty ? h2hUnnamed : name!.trim();

/// The opponent of [round] in words: a member, the group average, or
/// secret while the server names nobody. NK278: from December 2026 an
/// empty seat is a vacant seat, not the group average.
String h2hOpponentOf(H2hRoundViewDto round) {
  if (round.opponentHidden) return h2hSecretOpponent;
  if (round.opponentUserId != null) return h2hNameOf(round.opponentName);
  return h2hEmptySeatName(round.day);
}

/// NKscr04b: whether the league is over: the server says round 19, the last
/// one, is settled. The client counts no result and no day.
bool h2hLeagueOver(MyH2hLeagueDto league) => league.rounds.any(
  (H2hRoundViewDto r) => r.round >= 19 && r.status == 'settled',
);

/// The round that matters now: the one being played, else the next one
/// (`open`; a version 1 server's first `upcoming`), else the last one
/// played. Null when the month has no round yet, or only void ones.
H2hRoundViewDto? h2hCurrentRound(MyH2hLeagueDto league) {
  for (final H2hRoundViewDto r in league.rounds) {
    if (r.status == 'live') return r;
  }
  for (final H2hRoundViewDto r in league.rounds) {
    if (r.status == 'open') return r;
  }
  for (final H2hRoundViewDto r in league.rounds) {
    if (r.status == 'upcoming') return r;
  }
  for (final H2hRoundViewDto r in league.rounds.reversed) {
    if (r.status == 'settled') return r;
  }
  return null;
}

/// One side of a match: picture and name, the group average as a group.
class H2hSide extends StatelessWidget {
  /// Creates a side.
  const H2hSide({
    required this.name,
    required this.avatarUrl,
    required this.average,
    this.size = 48,
    this.secret = false,
    super.key,
  });

  /// The name under the picture.
  final String name;

  /// The picture, or null for initials.
  final String? avatarUrl;

  /// Whether this side is the group average.
  final bool average;

  /// Whether this side is an opponent the server has not named yet.
  final bool secret;

  /// The picture's size.
  final double size;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return Column(
      children: <Widget>[
        if (secret)
          CircleAvatar(
            key: const Key('h2h.side.secret'),
            radius: size / 2,
            backgroundColor: t.surfaceHigh,
            child: Icon(Icons.lock_outline_rounded, color: t.textSecondary),
          )
        else if (average)
          CircleAvatar(
            radius: size / 2,
            backgroundColor: t.surfaceHigh,
            child: Icon(Icons.groups_rounded, color: t.textSecondary),
          )
        else
          UserAvatar(displayName: name, avatarUrl: avatarUrl, size: size),
        const SizedBox(height: AppSpacing.xs),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelLarge?.copyWith(
            color: t.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// A result in words, coloured; a live one says it is so far.
class H2hResultBadge extends StatelessWidget {
  /// Creates the badge.
  const H2hResultBadge({required this.result, required this.live, super.key});

  /// `win`, `draw` or `loss`.
  final String result;

  /// Whether the round is still being played.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final String label = h2hResultLabel(result);
    return AppBadge(
      label: live ? '$label حتى الآن' : label,
      tone: switch (result) {
        'win' => AppBadgeTone.success,
        'loss' => AppBadgeTone.danger,
        _ => AppBadgeTone.neutral,
      },
    );
  }
}

/// A round's phase as a chip.
class H2hStatusChip extends StatelessWidget {
  /// Creates the chip.
  const H2hStatusChip({required this.status, super.key});

  /// The phase the server sent.
  final String status;

  @override
  Widget build(BuildContext context) => AppBadge(
    label: h2hRoundStatusLabel(status),
    tone: switch (status) {
      'open' || 'live' => AppBadgeTone.primary,
      _ => AppBadgeTone.neutral,
    },
    icon: switch (status) {
      'live' => Icons.sports_soccer_rounded,
      'open' => Icons.edit_calendar_rounded,
      'voided' => Icons.block_rounded,
      _ => null,
    },
  );
}

/// When a secret opponent is named, as a small muted line.
class H2hRevealLine extends StatelessWidget {
  /// Creates the line for [revealsAt] (ISO-8601 UTC, or null).
  const H2hRevealLine({required this.revealsAt, super.key});

  /// The round's last kickoff, when the server sent it.
  final String? revealsAt;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Icon(Icons.lock_clock_outlined, size: 16, color: t.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            h2hRevealLabel(revealsAt),
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// A section's heading.
class H2hSectionTitle extends StatelessWidget {
  /// Creates the heading.
  const H2hSectionTitle({required this.text, super.key});

  /// The words.
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: context.text.titleMedium?.copyWith(
      color: context.tokens.textPrimary,
      fontWeight: FontWeight.w800,
    ),
  );
}
