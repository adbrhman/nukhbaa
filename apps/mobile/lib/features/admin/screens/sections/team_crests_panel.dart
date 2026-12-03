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
/// Script 401b2a lists the teams; script 401b2b gives each a «اختر صورة»
/// button: the owner picks a picture from the gallery, [teamCrestPng] turns
/// it into the PNG the server takes, a preview asks «رفع» or «إلغاء», and the
/// upload is sent with `uploadTeamCrest`. Afterwards the phone's crests are
/// read again, so the team leaves the list and draws its crest everywhere,
/// and the owner's log is read again (`onUploaded`).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared/shared.dart';

import '../../../../core/crests/club_crests.dart';
import '../../../../core/crests/team_crest_png.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/providers.dart';
import '../../../competition/team_identity.dart';
import '../../../competition/teams_providers.dart';
import '../../widgets/admin_ui_kit.dart';

/// How many teams the list draws before the owner searches.
const int teamCrestsPageSize = 30;

/// Opens the gallery for a crest picture; null when nothing was picked. It
/// asks for no resize and no quality: either may turn a PNG into a JPEG and
/// lose its transparency, and [teamCrestPng] scales the picture itself.
/// Replaced in tests.
final Provider<Future<Uint8List?> Function()> teamCrestPickerProvider =
    Provider<Future<Uint8List?> Function()>(
      (ref) => () async {
        final XFile? picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
        );
        if (picked == null) return null;
        return picked.readAsBytes();
      },
    );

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
  /// holds it, and [onUploaded] runs once a crest was uploaded and the
  /// phone's crests were read again.
  const TeamCrestsPanel({
    super.key,
    required this.clubsEnabled,
    required this.onUploaded,
  });

  /// Whether the club crests are switched on.
  final bool clubsEnabled;

  /// Called after an upload went through.
  final VoidCallback onUploaded;

  @override
  ConsumerState<TeamCrestsPanel> createState() => _TeamCrestsPanelState();
}

class _TeamCrestsPanelState extends ConsumerState<TeamCrestsPanel> {
  final TextEditingController _search = TextEditingController();

  /// The id of the team whose picture is being picked, converted or sent;
  /// one at a time.
  String? _uploading;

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

  void _say(String text, {Key? key}) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(key: key, content: Text(text)));

  Future<void> _pick(TeamDto team) async {
    if (_uploading != null) return;
    final ClubCrests? crests = context
        .getInheritedWidgetOfExactType<ClubCrestScope>()
        ?.notifier;
    setState(() => _uploading = team.id);
    try {
      await _pickAndSend(team, crests);
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _pickAndSend(TeamDto team, ClubCrests? crests) async {
    final Uint8List? picked;
    try {
      picked = await ref.read(teamCrestPickerProvider)();
    } on Object {
      if (mounted) _say('تعذّر فتح الصور. حاول مرة أخرى.');
      return;
    }
    if (picked == null) return;
    String? why;
    final Uint8List? png = await teamCrestPng(
      picked,
      onFailure: (String reason) => why = reason,
    );
    if (!mounted) return;
    if (png == null) {
      _say(
        'تعذّر تحويل الصورة إلى شعار. اختر صورة JPEG أو PNG أو WEBP أخرى.\n'
        '(الملف ${picked.length} بايت، السبب: ${why ?? 'غير معروف'})',
        key: const Key('admin.teamCrests.refused'),
      );
      return;
    }
    final bool? send = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('admin.teamCrests.preview'),
        title: Text('رفع هذا الشعار لـ«${team.name}»؟'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: Image.memory(png, fit: BoxFit.contain),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('admin.teamCrests.cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('admin.teamCrests.upload'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('رفع'),
          ),
        ],
      ),
    );
    if (send != true || !mounted) return;
    final Result<String> result = await ref
        .read(adminApiProvider)
        .uploadTeamCrest(team.id, png);
    if (!mounted) return;
    switch (result) {
      case Ok<String>():
        _say('رُفع شعار «${team.name}»');
        await _readCrestsAgain(team, crests);
        if (!mounted) return;
        widget.onUploaded();
      case Err<String>(:final error):
        _say(ErrorPresenter.message(error));
    }
  }

  /// Brings the phone's crests up to date after an upload, so the team
  /// leaves the list. One read, and a second when the team is still bare:
  /// a read already in flight is shared, and may have begun before the
  /// upload.
  Future<void> _readCrestsAgain(TeamDto team, ClubCrests? crests) async {
    if (crests == null) return;
    await crests.refresh();
    final bool bare = teamsWithoutCrest(
      <TeamDto>[team],
      (String? slug, String id) => crests.imageOf(slug, teamId: id),
    ).isNotEmpty;
    if (bare) await crests.refresh();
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
          _TeamRow(
            key: Key('admin.teamCrests.row.${team.id}'),
            team: team,
            busy: _uploading == team.id,
            locked: _uploading != null,
            onPick: () => unawaited(_pick(team)),
          ),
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
  const _TeamRow({
    super.key,
    required this.team,
    required this.busy,
    required this.locked,
    required this.onPick,
  });

  final TeamDto team;

  /// This team's picture is being picked, converted or sent.
  final bool busy;

  /// Some team's picture is, so no button starts another.
  final bool locked;
  final VoidCallback onPick;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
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
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AdminSecondaryButton(
                key: Key('admin.teamCrests.pick.${team.id}'),
                label: 'اختر صورة',
                semanticsLabel: 'اختر صورة: ${team.name}',
                icon: Icons.add_photo_alternate_outlined,
                loading: busy,
                onPressed: locked ? null : onPick,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
