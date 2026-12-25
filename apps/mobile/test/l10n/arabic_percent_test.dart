import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/l10n/app_localizations_ar.dart';

/// True when the percent sign after [number] is painted to its right in a
/// right-to-left paragraph: it reads "15%", not "%15".
bool _signAfterNumber(String text, String number) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 20)),
    textDirection: TextDirection.rtl,
  )..layout();
  double leftOf(int offset) => painter
      .getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: offset + 1),
      )
      .single
      .left;
  final int digit = text.indexOf(number);
  final int sign = text.indexOf('%', digit);
  final bool after = leftOf(sign) > leftOf(digit);
  painter.dispose();
  return after;
}

void main() {
  testWidgets('an unmarked percentage after Arabic text flips', (tester) async {
    expect(_signAfterNumber('الدقة 15%', '15'), isFalse);
  });

  testWidgets('every Arabic percentage reads number then sign', (tester) async {
    final AppLocalizationsAr l10n = AppLocalizationsAr();
    final String bias = l10n.insightsFollowedBias(15, 30);

    expect(_signAfterNumber(l10n.leaderboardAccuracy(15), '15'), isTrue);
    expect(_signAfterNumber(l10n.boardAccuracyIs(15), '15'), isTrue);
    expect(_signAfterNumber(l10n.insightsCommunity(15), '15'), isTrue);
    expect(_signAfterNumber(l10n.badgeSharpshooter, '50'), isTrue);
    expect(_signAfterNumber(bias, '15'), isTrue);
    expect(_signAfterNumber(bias, '30'), isTrue);
  });

  test('no Arabic message carries an unmarked percent sign', () {
    final Map<String, Object?> arb =
        jsonDecode(File('lib/l10n/app_ar.arb').readAsStringSync())
            as Map<String, Object?>;
    final RegExp marked = RegExp(r'\u200E(\{\w+\}|\d+)%');
    final List<String> unmarked = <String>[
      for (final MapEntry<String, Object?> entry in arb.entries)
        if (!entry.key.startsWith('@') &&
            '%'.allMatches('${entry.value}').length !=
                marked.allMatches('${entry.value}').length)
          entry.key,
    ];

    expect(unmarked, isEmpty);
  });
}
