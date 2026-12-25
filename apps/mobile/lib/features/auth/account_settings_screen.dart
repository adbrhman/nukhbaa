/// "الإعدادات" from the account tab: the account's records and groups,
/// which the redesigned account page no longer lists at the top level.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ads/privacy_options.dart';
import '../../core/analytics/screen_views.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../groups/create_group_screen.dart';
import '../groups/join_group_screen.dart';
import '../groups/my_groups_screen.dart';
import '../moderation/blocked_players_screen.dart';
import '../notifications/favorite_teams_screen.dart';
import '../notifications/notification_settings_screen.dart';
import '../record/my_seasons_screen.dart';
import '../record/season_record_screen.dart';
import 'consent_box.dart';
import 'delete_account_screen.dart';
import 'rules_screen.dart';
import 'widgets/account_menu.dart';

/// The settings page.
class AccountSettingsScreen extends StatelessWidget implements NamedScreen {
  @override
  String get screenName => ScreenNames.settings;

  /// Creates the page. [checkPrivacyOptions] and [openPrivacyOptions] replace
  /// the SDK calls in tests.
  const AccountSettingsScreen({
    super.key,
    this.checkPrivacyOptions,
    this.openPrivacyOptions,
  });

  /// Says whether the consent choices must be reachable from this page.
  final Future<bool> Function()? checkPrivacyOptions;

  /// Opens the consent choices and says whether they opened.
  final Future<bool> Function()? openPrivacyOptions;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    void open(Widget page) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          l10n.accountSettings,
          key: const Key('accountSettings.title'),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.maxAccountWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                AccountSectionTitle(l10n.accountRecordsSection),
                AccountMenuCard(
                  children: <Widget>[
                    AccountMenuRow(
                      key: const Key('account.seasonRecord'),
                      icon: Icons.emoji_events_outlined,
                      title: l10n.seasonRecord,
                      onTap: () => open(const SeasonRecordScreen()),
                    ),
                    AccountMenuRow(
                      key: const Key('account.mySeasons'),
                      icon: Icons.calendar_month_outlined,
                      title: l10n.mySeasonsLabel,
                      onTap: () => open(const MySeasonsScreen()),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                AccountSectionTitle(l10n.rulesTitle),
                AccountMenuCard(
                  children: <Widget>[
                    AccountMenuRow(
                      key: const Key('account.rules'),
                      icon: Icons.menu_book_outlined,
                      title: l10n.accountRules,
                      onTap: () => open(const RulesScreen()),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                _PrivacySection(
                  key: const Key('accountSettings.privacy'),
                  onOpenBlocked: () => open(const BlockedPlayersScreen()),
                  check: checkPrivacyOptions,
                  open: openPrivacyOptions,
                ),
                const SizedBox(height: AppSpacing.xl),
                AccountSectionTitle(l10n.notificationSettingsTitle),
                AccountMenuCard(
                  children: <Widget>[
                    AccountMenuRow(
                      key: const Key('account.notifications'),
                      icon: Icons.notifications_outlined,
                      title: l10n.notificationSettingsReminderTitle,
                      onTap: () => open(const NotificationSettingsScreen()),
                    ),
                    AccountMenuRow(
                      key: const Key('account.favoriteTeams'),
                      icon: Icons.shield_outlined,
                      title: l10n.favoriteTeamsTitle,
                      onTap: () => open(const FavoriteTeamsScreen()),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                AccountSectionTitle(l10n.accountGroupsSection),
                AccountMenuCard(
                  children: <Widget>[
                    AccountMenuRow(
                      key: const Key('account.myGroups'),
                      icon: Icons.groups_outlined,
                      title: l10n.myGroups,
                      onTap: () => open(const MyGroupsScreen()),
                    ),
                    AccountMenuRow(
                      key: const Key('account.createGroup'),
                      icon: Icons.group_add_outlined,
                      title: l10n.createGroup,
                      onTap: () => open(const CreateGroupScreen()),
                    ),
                    AccountMenuRow(
                      key: const Key('account.joinGroup'),
                      icon: Icons.group_outlined,
                      title: l10n.joinGroup,
                      onTap: () => open(const JoinGroupScreen()),
                    ),
                  ],
                ),
                // Google Play asks that an account can be deleted from the
                // app (audit M-05, script 114).
                const SizedBox(height: AppSpacing.xl),
                AccountSectionTitle(l10n.accountManageSection),
                AccountMenuCard(
                  children: <Widget>[
                    AccountMenuRow(
                      key: const Key('account.deleteAccount'),
                      icon: Icons.delete_forever_outlined,
                      title: l10n.accountDeleteAccount,
                      onTap: () => open(const DeleteAccountScreen()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The privacy rows: the block list, the policy and, only where the ads SDK
/// says the player must be able to open the consent choices again
/// (script 07b), those choices.
class _PrivacySection extends ConsumerStatefulWidget {
  const _PrivacySection({
    required this.onOpenBlocked,
    this.check,
    this.open,
    super.key,
  });

  final VoidCallback onOpenBlocked;
  final Future<bool> Function()? check;
  final Future<bool> Function()? open;

  @override
  ConsumerState<_PrivacySection> createState() => _PrivacySectionState();
}

class _PrivacySectionState extends ConsumerState<_PrivacySection> {
  bool _consentNeeded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final Future<bool> Function() check =
        widget.check ?? () => privacyOptionsRequired();
    bool needed;
    try {
      needed = await check();
    } on Object {
      needed = false;
    }
    if (!mounted || !needed) return;
    setState(() => _consentNeeded = true);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Future<bool> Function() openConsent =
        widget.open ?? () => showPrivacyOptions();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AccountSectionTitle(l10n.accountPrivacySection),
        AccountMenuCard(
          children: <Widget>[
            AccountMenuRow(
              key: const Key('account.blocked'),
              icon: Icons.block_outlined,
              title: l10n.accountBlockedPlayers,
              onTap: widget.onOpenBlocked,
            ),
            AccountMenuRow(
              key: const Key('account.privacy'),
              icon: Icons.privacy_tip_outlined,
              title: l10n.accountPrivacyPolicy,
              onTap: () => unawaited(
                ref.read(legalLinkOpenerProvider)(Uri.parse(privacyPolicyUrl)),
              ),
            ),
            if (_consentNeeded)
              AccountMenuRow(
                key: const Key('account.privacyOptions'),
                icon: Icons.tune,
                title: l10n.accountPrivacyOptions,
                subtitle: l10n.accountPrivacyOptionsSubtitle,
                onTap: () => unawaited(openConsent()),
              ),
          ],
        ),
      ],
    );
  }
}
