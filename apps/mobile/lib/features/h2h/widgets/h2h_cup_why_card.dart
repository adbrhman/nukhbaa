// NK444_02
/// «بماذا فاز» (script 444): خطوات الحسم مرقّمة بالترتيب الذي يطبقه الخادم،
/// والخطوة الحاسمة مظللة ومعها «هنا فاز فلان»، وما بعدها باهت. لا يُحسم هنا
/// شيء: النتيجة والفائز والأرقام من لوحة الكأس كما أرسلها الخادم، ولا تظهر
/// البطاقة قبل الحسم ولا مع خادم لا يرسل السبب.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../h2h_cup_texts.dart';

/// بطاقة خطوات الحسم لزوج محسوم.
class H2hCupWhyCard extends StatelessWidget {
  /// ينشئ البطاقة؛ [keyPrefix] يميز مفاتيحها بين الورقة والشجرة.
  const H2hCupWhyCard({required this.pair, required this.keyPrefix, super.key});

  /// الزوج المعروض.
  final H2hCupBoardPairDto pair;

  /// بادئة المفاتيح.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final H2hCupWhyStep? deciding = h2hCupDecidingStep(pair);
    if (deciding == null) return const SizedBox.shrink();
    final AppTokens t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        key: Key(keyPrefix),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.brMd,
          border: Border.all(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              h2hCupWhyTitle(pair),
              key: Key('$keyPrefix.heading'),
              style: context.text.titleSmall?.copyWith(
                color: t.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            for (final H2hCupWhyStep step in H2hCupWhyStep.values)
              _Step(
                pair: pair,
                step: step,
                deciding: deciding,
                keyPrefix: keyPrefix,
              ),
          ],
        ),
      ),
    );
  }
}

/// خطوة واحدة: رقمها واسمها، ثم رقما الطرفين أو كلمتها، وإن كانت الحاسمة
/// فتفاصيل دوري المواجهات والحكم.
class _Step extends StatelessWidget {
  const _Step({
    required this.pair,
    required this.step,
    required this.deciding,
    required this.keyPrefix,
  });

  final H2hCupBoardPairDto pair;
  final H2hCupWhyStep step;
  final H2hCupWhyStep deciding;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final String id = '$keyPrefix.step.${step.name}';
    final bool decisive = step == deciding;
    final bool after = step.index > deciding.index;
    final TextStyle? name = context.text.labelLarge?.copyWith(
      color: after ? t.textSecondary : t.textPrimary,
      fontWeight: decisive
          ? FontWeight.w800
          : (after ? FontWeight.w500 : FontWeight.w700),
    );
    final TextStyle? body = context.text.labelMedium?.copyWith(
      color: after ? t.textSecondary : t.textPrimary,
    );
    final ({int home, int away})? figures = h2hCupWhyFigures(pair, step);
    final String? note = h2hCupWhyStepNote(pair, step, deciding: deciding);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Semantics(
        container: true,
        label: h2hCupWhyStepLabel(pair, step, deciding: deciding),
        child: ExcludeSemantics(
          child: Container(
            key: Key(id),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: decisive
                ? BoxDecoration(
                    color: t.primary.withValues(alpha: t.tintStrength),
                    borderRadius: AppRadius.brSm,
                    border: Border.all(color: t.primary),
                  )
                : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('${step.index + 1}.', style: name),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(h2hCupWhyStepName(step), style: name),
                      if (figures != null)
                        _Figures(
                          keyPrefix: id,
                          home: figures.home,
                          away: figures.away,
                          style: body,
                        ),
                      if (note != null)
                        Text(note, key: Key('$id.note'), style: body),
                      if (decisive && step == H2hCupWhyStep.league)
                        _League(pair: pair, keyPrefix: '$keyPrefix.league'),
                      if (decisive)
                        Text(
                          h2hCupWhyVerdict(pair),
                          key: Key('$keyPrefix.won'),
                          style: context.text.labelLarge?.copyWith(
                            color: t.primaryText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// معايير دوري المواجهات: ما تساوى قبل الحاسم، ثم الحاسم بعلامته، وما بعده
/// باهت.
class _League extends StatelessWidget {
  const _League({required this.pair, required this.keyPrefix});

  final H2hCupBoardPairDto pair;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final List<H2hCupLeagueRow> rows = h2hCupLeagueRows(pair);
    if (rows.isEmpty) return const SizedBox.shrink();
    final AppTokens t = context.tokens;
    final int at = h2hCupLeagueDecidingRow(rows);
    TextStyle? style(int i) => context.text.labelMedium?.copyWith(
      color: at >= 0 && i > at ? t.textSecondary : t.textPrimary,
      fontWeight: i == at ? FontWeight.w800 : FontWeight.w500,
    );
    final TextStyle? small = context.text.labelSmall?.copyWith(
      color: t.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (int i = 0; i < rows.length; i++)
            Wrap(
              key: Key('$keyPrefix.${rows[i].id}'),
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(rows[i].label, style: style(i)),
                _Figures(
                  keyPrefix: '$keyPrefix.${rows[i].id}',
                  home: rows[i].home,
                  away: rows[i].away,
                  style: style(i),
                ),
                if (i == at)
                  Icon(Icons.check_circle, size: 16, color: t.success),
              ],
            ),
          if (at < 0)
            Text(h2hCupWhyTieNote, key: Key('$keyPrefix.tie'), style: small),
          Text(h2hCupWhyLeagueNote, key: Key('$keyPrefix.note'), style: small),
        ],
      ),
    );
  }
}

/// رقما الطرفين في نصين مستقلين، فيبقى صاحب الأرض على اليمين كما في لوحة
/// النتيجة، ويلتف السطر بدل أن يفيض مع النص الكبير.
class _Figures extends StatelessWidget {
  const _Figures({
    required this.keyPrefix,
    required this.home,
    required this.away,
    required this.style,
  });

  final String keyPrefix;
  final int home;
  final int away;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Wrap(
    children: <Widget>[
      Text('$home', key: Key('$keyPrefix.home'), style: style),
      Text(' : ', style: style),
      Text('$away', key: Key('$keyPrefix.away'), style: style),
    ],
  );
}
