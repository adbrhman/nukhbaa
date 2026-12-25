// NK370_01
/// تفاصيل مواجهة واحدة من الكأس (دور الـ16 وربع النهائي ونصف النهائي
/// والنهائي) في ورقة تصعد من أسفل الشاشة: رأس بالدور واليوم، ثم اللاعبان
/// ونقاطهما وحال المواجهة، ثم مباريات المواجهة بتوقع كل لاعب.
///
/// **كل شيء من لوحة الكأس التي أرسلها الخادم.** الاسمان والنقاط والفائز
/// والمباريات كما جاءت، فلا يُحسم هنا شيء ولا يُخمَّن ولا تُقرأ الساعة، وتوقع
/// الخصم قبل الانطلاق محجوب في بطاقة المباريات نفسها.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../h2h_cup_texts.dart';
import '../h2h_texts.dart';
import 'h2h_cup_now.dart' show H2hCupFixturesCard;
// NK444_03
import 'h2h_cup_why_card.dart';

/// يفتح ورقة تفاصيل [pair] من مرحلة [stage]. تُغلق بالسحب لأسفل أو بالضغط
/// خارجها.
Future<void> showH2hCupPairSheet(
  BuildContext context, {
  required H2hCupBoardStageDto stage,
  required H2hCupBoardPairDto pair,
}) {
  final AppTokens t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: t.surfaceElevated, // NKscr06a
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (BuildContext sheetContext) =>
        H2hCupPairDetails(stage: stage, pair: pair),
  );
}

/// محتوى الورقة: يتمدد بقدر ما فيه ويتمرر إن طال.
class H2hCupPairDetails extends StatelessWidget {
  /// ينشئ المحتوى لزوج.
  const H2hCupPairDetails({required this.stage, required this.pair, super.key});

  /// المرحلة التي فيها الزوج.
  final H2hCupBoardStageDto stage;

  /// الزوج المعروض.
  final H2hCupBoardPairDto pair;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final String? day = stage.day;
    final String title = day == null
        ? h2hCupRoundName(stage.round)
        : '${h2hCupRoundName(stage.round)} · ${h2hDayLabel(day)}';
    return SingleChildScrollView(
      key: const Key('h2h.cupPairSheet'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            key: const Key('h2h.cupPairSheet.title'),
            textAlign: TextAlign.center,
            style: context.text.titleMedium?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _Scoreboard(stage: stage, pair: pair),
          const SizedBox(height: AppSpacing.md),
          // NK444_04
          H2hCupWhyCard(pair: pair, keyPrefix: 'h2h.cupPairSheet.why'),
          if (pair.fixtures.isEmpty)
            Text(
              h2hCupTreeNoFixtures,
              key: const Key('h2h.cupPairSheet.noFixtures'),
              textAlign: TextAlign.center,
              style: context.text.labelMedium?.copyWith(color: t.textSecondary),
            )
          else
            H2hCupFixturesCard(
              pair: pair,
              keyPrefix: 'h2h.cupPairSheet.fixtures',
            ),
        ],
      ),
    );
  }
}

/// لوحة النتيجة: اللاعب الأول، فنقاط الزوج وحاله، فالثاني. النقاط من الخادم
/// أو «ضد» حين لا تصل. الفائز بعد الحسم أثخن وعليه نقطة خضراء، ومن لم يفز
/// باهت.
class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.stage, required this.pair});

  final H2hCupBoardStageDto stage;
  final H2hCupBoardPairDto pair;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final int? home = pair.homePoints;
    final int? away = pair.awayPoints;
    final bool live = !pair.decided && stage.phase == 'live';
    final TextStyle? score = context.text.headlineSmall?.copyWith(
      color: t.textPrimary,
      fontWeight: FontWeight.w800,
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(
          color: pair.home.isMe || pair.away.isMe ? t.primary : t.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: _Player(
              keyName: 'h2h.cupPairSheet.home',
              player: pair.home,
              pair: pair,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (home == null || away == null)
                  Text(
                    h2hCupVersus,
                    key: const Key('h2h.cupPairSheet.versus'),
                    style: context.text.titleSmall?.copyWith(
                      color: t.textSecondary,
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '$home',
                        key: const Key('h2h.cupPairSheet.homePoints'),
                        style: score,
                      ),
                      Text(' : ', style: score),
                      Text(
                        '$away',
                        key: const Key('h2h.cupPairSheet.awayPoints'),
                        style: score,
                      ),
                    ],
                  ),
                Text(
                  h2hCupPairStatus(stage, pair),
                  key: const Key('h2h.cupPairSheet.status'),
                  textAlign: TextAlign.center,
                  style: context.text.labelSmall?.copyWith(
                    color: live ? t.primaryText : t.textSecondary,
                    fontWeight: live ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _Player(
              keyName: 'h2h.cupPairSheet.away',
              player: pair.away,
              pair: pair,
            ),
          ),
        ],
      ),
    );
  }
}

/// لاعب في لوحة النتيجة: اسمه، وتحته مجموعته إن عُرفت، ونقطة خضراء إن فاز.
class _Player extends StatelessWidget {
  const _Player({
    required this.keyName,
    required this.player,
    required this.pair,
  });

  final String keyName;
  final H2hCupPlayerDto player;
  final H2hCupBoardPairDto pair;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final bool won = h2hCupPairWon(pair, player);
    final bool lost = pair.decided && !won;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          h2hCupNameOf(player),
          key: Key(keyName),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.titleSmall?.copyWith(
            color: player.isMe
                ? t.gold
                : (lost ? t.textSecondary : t.textPrimary),
            fontWeight: won || player.isMe ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        if (won) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Container(
            key: Key('$keyName.winner'),
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.success),
          ),
        ],
      ],
    );
  }
}
