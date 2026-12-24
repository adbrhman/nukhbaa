/// بطاقة «صحة النظام» في مركز المالك (adm03b): أعداد الأخطاء المفتوحة
/// (الحرجة، المتكررة، الجديدة)، وكل عدد يفتح قائمته، ثم روابط سجل الأخطاء
/// والتحليلات وسجل التدقيق. الأحمر للأخطاء الحرجة وحدها، والقراءة الفاشلة
/// تقول إنها فشلت ولا تُعرض أصفارًا.
library;

import 'dart:ui' show FontFeature;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_radius.dart';
import '../../../../core/design/app_sizes.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../widgets/admin_ui_kit.dart';
import 'admin_analytics_section.dart';
import 'audit_log_section.dart';
import 'error_log_section.dart';

/// The read behind the counts. Every list's answer carries all the counts;
/// the critical list is the shortest one to ask for.
// NKadm03b_01
const ErrorLogQuery ownerHealthQuery = (list: 'critical', code: '');

/// The health of the system, as the owners' center shows it.
class OwnerHealthCard extends StatelessWidget {
  /// Creates the card.
  const OwnerHealthCard({
    super.key,
    required this.health,
    required this.onRetry,
    required this.onOpen,
  });

  /// The answer to [ownerHealthQuery].
  final AsyncValue<AdminErrorListDto> health;

  /// Reads the counts again.
  final VoidCallback onRetry;

  /// Opens [page] on its own page under [title].
  final void Function(String id, String title, Widget page) onOpen;

  void _openErrors([String list = 'new']) =>
      onOpen('errorLog', 'سجل الأخطاء', ErrorLogSection(initialList: list));

  @override
  Widget build(BuildContext context) {
    return health.when(
      loading: () => _card(context, const AdminSkeletonRows(rows: 1)),
      // The links stay: a failed count hides no tool.
      error: (Object error, StackTrace stack) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AdminFailureCard(
            key: const Key('admin.owner.health.failed'),
            title: 'تعذّر تحميل صحة النظام',
            error: error,
            onRetry: onRetry,
            retrying: health.isLoading,
            retryKey: const Key('admin.owner.health.retry'),
          ),
          const SizedBox(height: AppSpacing.sm),
          _card(context, null),
        ],
      ),
      data: (AdminErrorListDto data) => _card(
        context,
        Row(
          children: <Widget>[
            _count('critical', 'حرجة', data.critical, alarm: data.critical > 0),
            const SizedBox(width: AppSpacing.sm),
            _count('recurring', 'متكررة', data.recurring),
            const SizedBox(width: AppSpacing.sm),
            _count('new', 'جديدة', data.fresh),
          ],
        ),
      ),
    );
  }

  Widget _count(String list, String label, int value, {bool alarm = false}) =>
      Expanded(
        child: _HealthCount(
          key: Key('admin.owner.health.$list'),
          label: label,
          value: value,
          alarm: alarm,
          onTap: () => _openErrors(list),
        ),
      );

  Widget _link(String id, String label, VoidCallback onPressed) => TextButton(
    key: Key('admin.owner.health.$id'),
    style: TextButton.styleFrom(
      minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
    ),
    onPressed: onPressed,
    child: Text(label),
  );

  Widget _card(BuildContext context, Widget? counts) {
    final AppTokens t = context.tokens;
    final String audit = AppLocalizations.of(context).adminAuditLogTab;
    return AdminCard(
      key: const Key('admin.owner.health'),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'صحة النظام · الأخطاء المفتوحة',
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (counts != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            counts,
          ],
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              _link('errorLog', 'سجل الأخطاء', _openErrors),
              _link(
                'analytics',
                'التحليلات',
                () => onOpen(
                  'analytics',
                  'التحليلات',
                  const AdminAnalyticsSection(),
                ),
              ),
              _link(
                'audit',
                audit,
                () => onOpen('audit', audit, const AuditLogSection()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One count, and the way to its list.
class _HealthCount extends StatelessWidget {
  const _HealthCount({
    super.key,
    required this.label,
    required this.value,
    required this.alarm,
    required this.onTap,
  });

  final String label;
  final int value;

  /// Drawn in red; the label says which count it is without the colour.
  final bool alarm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.brButton,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                borderRadius: AppRadius.brButton,
                border: Border.all(color: alarm ? t.error : t.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '$value',
                    style: context.text.headlineSmall?.copyWith(
                      color: alarm ? t.errorText : t.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall?.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
