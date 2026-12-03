/// The owner's list of teams that have no crest (script 401b2a, plan 395 to
/// 401): the team catalog minus every team that draws a mark today -- a club
/// crest of the owner's list, a crest uploaded for the team's id, or the
/// country's flag shipped with the app. It resolves a team the way a match
/// card does (`resolveTeamIdentity`), so the list is what a player sees: a
/// team in it draws its initials circle.
///
/// It reads what this phone holds ([ClubCrests]), the phone's own copy of the
/// server's list, and says so instead of listing teams when that copy cannot
/// be trusted: the club crests are switched off (a crest uploaded for a team
/// follows that switch, so an upload would not show), or the phone holds no
/// crest yet (every team would look bare).
///
/// Script 401b2a lists only; picking a picture and uploading it come in
/// 401b2b.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/crests/club_crests.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../competition/team_identity.dart';
import '../../../competition/teams_providers.dart';
import '../../widgets/admin_ui_kit.dart';

/// How many teams the list draws before the owner searches.
const int teamCrestsPageSize = 30;

/// The teams of [catalog] that draw no mark: no flag, and no crest by
/// [crestOf] (a club's by its slug, or the one uploaded for the team's id).
List<TeamDto> teamsWithoutCrest(
  List<TeamDto> catalog,
  ImageProvider? Function(String? slug, String teamId) crestOf,
) {
  return <TeamDto>[
    for (final TeamDto team in catalog)
      if (!_drawsMark(team, crestOf)) team,
  ];
}

bool _drawsMark(
  TeamDto team,
  ImageProvider? Function(String? slug, String teamId) crestOf,
) {
  final ResolvedTeamIdentity identity = resolveTeamIdentity(
    catalog: null,
    catalogById: <String, TeamDto>{team.id: team},
    teamId: team.id,
    teamName: team.name,
  );
  if (identity.assetPath != null) return true;
  return crestOf(identity.crestSlug, team.id) != null;
}

/// The owner admin's list of teams with no crest, inside the crests tab.
class TeamCrestsPanel extends ConsumerStatefulWidget {
  /// Creates the panel; [clubsEnabled] is the crests switch as the server
  /// holds it.
  const TeamCrestsPanel({super.key, required this.clubsEnabled});

  /// Whether the club crests are switched on.
  final bool clubsEnabled;

  @override
  ConsumerState<TeamCrestsPanel> createState() => _TeamCrestsPanelState();
}

class _TeamCrestsPanelState extends ConsumerState<TeamCrestsPanel> {
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Widget> _body(BuildContext context, AppTokens tokens) {
    final TextStyle? note = context.text.bodySmall?.copyWith(
      color: tokens.textSecondary,
    );
    if (!widget.clubsEnabled) {
      return <Widget>[
        Text(
          'شعارات الأندية متوقفة، فلا يظهر شعار يُرفع لفريق حتى تُشغّلها من '
          'المفتاح أعلاه.',
          key: const Key('admin.teamCrests.off'),
          style: note,
        ),
      ];
    }
    final ClubCrests? crests = context
        .dependOnInheritedWidgetOfExactType<ClubCrestScope>()
        ?.notifier;
    if (crests == null || crests.count == 0) {
      return <Widget>[
        Text(
          'لا شعارات محمّلة على هذا الهاتف بعد، فلا يمكن تحديد الفرق بلا شعار '
          'الآن. افتح التطبيق من جديد ثم عُد.',
          key: const Key('admin.teamCrests.notReady'),
          style: note,
        ),
      ];
    }
    return ref
        .watch(teamCatalogProvider)
        .when(
          loading: () => const <Widget>[
            Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: CircularProgressIndicator(
                  key: Key('admin.teamCrests.loading'),
                ),
              ),
            ),
          ],
          error: (Object e, _) => <Widget>[
            Text(
              ErrorPresenter.messageOf(e),
              key: const Key('admin.teamCrests.loadError'),
              style: TextStyle(color: tokens.errorText),
            ),
            TextButton(
              key: const Key('admin.teamCrests.retry'),
              onPressed: () => ref.invalidate(teamCatalogProvider),
              child: const Text('إعادة المحاولة'),
            ),
          ],
          data: (List<TeamDto> teams) => _list(context, note, crests, teams),
        );
  }

  List<Widget> _list(
    BuildContext context,
    TextStyle? note,
    ClubCrests crests,
    List<TeamDto> teams,
  ) {
    final List<TeamDto> missing = teamsWithoutCrest(
      teams,
      (String? slug, String id) => crests.imageOf(slug, teamId: id),
    );
    final String query = _search.text.trim().toLowerCase();
    final List<TeamDto> matching = <TeamDto>[
      for (final TeamDto team in missing)
        if (query.isEmpty ||
            team.name.toLowerCase().contains(query) ||
            (team.shortName?.toLowerCase().contains(query) ?? false))
          team,
    ];
    final List<TeamDto> shown = matching.take(teamCrestsPageSize).toList();
    return <Widget>[
      Text(
        'بلا شعار: ${missing.length} من ${teams.length}',
        key: const Key('admin.teamCrests.count'),
        style: note,
      ),
      if (missing.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            'لكل فريق شعار',
            key: const Key('admin.teamCrests.none'),
            style: note,
          ),
        )
      else ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        AdminTextField(
          key: const Key('admin.teamCrests.search'),
          controller: _search,
          hint: 'ابحث باسم الفريق',
          prefixIcon: Icons.search_rounded,
        ),
        for (final TeamDto team in shown)
          _TeamRow(key: Key('admin.teamCrests.row.${team.id}'), team: team),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'لا فريق بهذا الاسم',
              key: const Key('admin.teamCrests.empty'),
              style: note,
            ),
          ),
        if (matching.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'يظهر ${shown.length} من ${matching.length}: اكتب للبحث',
              key: const Key('admin.teamCrests.more'),
              style: note,
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'فرق بلا شعار',
            style: context.text.titleSmall?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ..._body(context, tokens),
        ],
      ),
    );
  }
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({super.key, required this.team});

  final TeamDto team;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.shield_outlined, color: tokens.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                team.name,
                style: context.text.bodyLarge?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
