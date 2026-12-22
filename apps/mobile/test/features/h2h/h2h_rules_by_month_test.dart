/// The rules text is chosen by the month a player is in, never by today's
/// date (decided 2026-10-29): November keeps its own eight rules, December
/// 2026 and every month after it read the December rules (eight even
/// groups, no carry and the one bracket cup, NK362C), and the sheet and the
/// card draw the list of the month they are given.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/h2h/h2h_screen.dart';
import 'package:mobile/features/h2h/h2h_texts.dart';
import 'package:mobile/l10n/app_localizations.dart';

Future<void> _pumpRules(WidgetTester tester, {String? monthStart}) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: H2hRulesList(monthStart: monthStart),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('h2hRulesForMonth', () {
    test('October keeps the ladder rules, eight of them', () {
      expect(h2hRulesForMonth('2026-10-01'), same(h2hRules));
      expect(h2hRules, hasLength(8));
      expect(h2hRules.join(' '), isNot(contains('متوسط نقاط')));
    });

    test('November reads the elite draw rules: groups, absence, the cup', () {
      expect(h2hRulesForMonth('2026-11-01'), same(h2hNovemberRules));
      expect(h2hNovemberRules, hasLength(8));
      final String all = h2hNovemberRules.join('\n');
      expect(all, contains('4 مجموعات من 20'));
      expect(all, contains('بعد الثالثة يُبدَّل مقعدك'));
      expect(all, contains('كأس النخبة'));
      expect(all, isNot(contains('درجة')));
      expect(
        h2hNovemberRules,
        contains('خصمك في كل جولة سري، ويُكشف عند انطلاق آخر مباراة فيها.'),
      );
    });

    test('December 2026 and every later month read the December rules', () {
      expect(h2hRulesForMonth('2026-12-01'), same(h2hDecemberRules));
      // NK428: January 2027 on read their own list.
      // NK446: January 2027 alone reads the bracket of thirty-two.
      expect(h2hRulesForMonth('2027-01-01'), same(h2hRound32Rules));
      expect(h2hRulesForMonth('2027-02-01'), same(h2hJanuaryRules));
      final String january = h2hRound32Rules.join('\n');
      expect(january, contains('من المجموعات 1 إلى 16'));
      expect(january, contains('يُسحب دور الـ32'));
      expect(january, isNot(contains('وأفضل 7')));
      expect(h2hRulesForMonth('2028-06-01'), same(h2hJanuaryRules));
    });

    // NK440_11
    test('January says nine groups and seven second places', () {
      final String all = h2hJanuaryRules.join('\n');
      expect(all, contains('المجموعات 1 إلى 9 تضم 180 لاعبًا'));
      expect(all, contains('تبدأ بالمجموعة 10'));
      expect(all, contains('وأفضل 7 من أصحاب المركز الثاني'));
      expect(all, contains('أول 180 على المجموعات التسع'));
      expect(all, isNot(contains('1 إلى 8')));
      expect(all, isNot(contains('160')));
    });

    // NK279: December tells the league going on past the month's end.
    test('December says the 19 rounds are all played, past the month\'s '
        'end if need be, and the month\'s champion stays the calendar\'s', () {
      final String all = h2hDecemberRules.join('\n');
      expect(all, contains('في الدوري 19 جولة تُلعب كلها'));
      expect(all, contains('تستمر الجولات في الشهر التالي حتى الجولة 19'));
      expect(all, contains('ولا تبدأ قبل أول أيامه'));
      expect(all, contains('بطل الشهر يُحسب على أيام الشهر وحدها'));
      expect(all, contains('من نهاية يوم الجولة 19 إن جاء بعده'));
      expect(all, isNot(contains('وفي الشهر 19 جولة على الأكثر')));
      final String november = h2hNovemberRules.join('\n');
      expect(november, isNot(contains('تستمر الجولات في الشهر التالي')));
    });

    // NK318_02
    test('December says the cup board shows a pick after its kickoff '
        'only', () {
      final String line = h2hDecemberRules.singleWhere(
        (String r) => r.startsWith('في تبويب الكأس'),
      );
      expect(line, contains('توقعك أنت يظهر دائمًا'));
      expect(line, contains('توقع كل خصم بعد انطلاق مباراته فقط'));
      expect(line, contains('لا يظهر لك حتى هل توقّع'));
      final String all = h2hDecemberRules.join('\n');
      expect(all.indexOf('تُحسم مواجهة الكأس'), lessThan(all.indexOf(line)));
      expect(h2hNovemberRules.join('\n'), isNot(contains('في تبويب الكأس')));
      expect(h2hRules.join('\n'), isNot(contains('في تبويب الكأس')));
    });

    test('a month that cannot be read keeps the rules it had', () {
      expect(h2hRulesForMonth(''), same(h2hRules));
      expect(h2hRulesForMonth('soon'), same(h2hRules));
    });

    test('December says how an absent opponent is faced', () {
      final String all = h2hDecemberRules.join('\n');
      // NK216_22: a walkover, not the group average.
      expect(all, contains('إذا غاب خصمك وأنت توقّعت'));
      expect(all, contains('توقّع صحيح واحد على الأقل'));
      expect(all, contains('نقطة واحدة فقط'));
      expect(all, isNot(contains('متوسط نقاط')));
      expect(all, contains('غيابك أنت يبقى خسارة'));
      expect(all, contains('إذا غاب الطرفان يخسران معًا'));
    });

    test('November says the walkover and the seat record from round 7', () {
      final String all = h2hNovemberRules.join('\n');
      expect(all, contains('ومن الجولة 7: إذا غاب خصمك وأنت توقّعت'));
      expect(all, contains('توقّع صحيح واحد على الأقل'));
      expect(all, contains('تبقى نقاط المقعد مع المقعد'));
      expect(all, isNot(contains('ويحتفظ كل لاعب بنقاطه.')));
    });

    // NK362C: December tells the one bracket cup of sixteen.
    test('December says the Elite Cup is one bracket of sixteen in four '
        'days, a round a day', () {
      final String all = h2hDecemberRules.join('\n');
      expect(all, contains('شجرة واحدة من 16 لاعبًا'));
      expect(all, contains('أول اثنين من كل مجموعة من المجموعات 1 إلى 8'));
      expect(all, contains('في 4 أيام مباريات ودور في كل يوم'));
      final List<int> at = <String>[
        'دور الـ16',
        'ثم ربع النهائي',
        'ثم نصف النهائي',
        'ثم النهائي',
        'ويُتوَّج بطل كأس النخبة بلقب واحد',
      ].map(all.indexOf).toList();
      expect(at.every((int i) => i >= 0), isTrue, reason: '$at');
      expect(at, orderedEquals(<int>[...at]..sort()));
      expect(all, contains('يُسحب دور الـ16 بقرعة متباعدة'));
      expect(all, contains('أول المجموعة يلاقي ثاني مجموعة أخرى'));
      expect(all, isNot(contains('ثلاث كؤوس')));
      expect(all, isNot(contains('كأس منفصلة')));
      expect(all, isNot(contains('أصحاب المركز الثالث')));
    });

    test('December says how a cup pair is decided, in order', () {
      final String line = h2hDecemberRules.singleWhere(
        (String r) => r.startsWith('تُحسم مواجهة الكأس'),
      );
      final List<int> at = <String>[
        'من توقّع يفوز على من لم يتوقّع',
        'نقاط توقّع',
        'إصابات دقيقة',
        'اتجاهات صحيحة',
        'الأفضل في دوري هذا الشهر',
        'نقاط دوري',
        'إذا غاب الطرفان يخسران معًا',
      ].map(line.indexOf).toList();
      expect(at.every((int i) => i >= 0), isTrue, reason: '$at');
      expect(at, orderedEquals(<int>[...at]..sort()));
    });

    // NK362C: nothing is carried; every month deals the players afresh.
    test('December says nothing is carried: the players are dealt afresh '
        'each month into eight even groups', () {
      final String line = h2hDecemberRules.singleWhere(
        (String r) => r.startsWith('لا صعود ولا هبوط بين الأشهر'),
      );
      final List<int> at = <String>[
        'يُوزَّع المؤهلون من جديد',
        'الأقل غيابًا',
        'الأكثر نقاطًا',
        'الأكثر نتائج صحيحة',
        'الأكثر إصابات دقيقة',
        'أول 160',
        'المجموعات الثماني بالتساوي',
        'توزيع متعرّج',
        'المجموعات الإضافية',
      ].map(line.indexOf).toList();
      expect(at.every((int i) => i >= 0), isTrue, reason: '$at');
      expect(at, orderedEquals(<int>[...at]..sort()));
      final String all = h2hDecemberRules.join('\n');
      expect(all, isNot(contains('يهبط آخر 3')));
      expect(all, isNot(contains('يهبط آخر 5')));
      expect(all, isNot(contains('المجموعتين 5 و6')));
      expect(all, isNot(contains('المجموعات 1 إلى 4')));
      expect(all, isNot(contains('80 لاعبًا')));
      expect(all, contains('المجموعات 1 إلى 8 تضم 160 لاعبًا'));
      expect(all, contains('تبدأ بالمجموعة 9'));
      // NK385_01: the extra groups hold twenty, the last what is left.
      expect(all, contains('مجموعات من 20 لاعبًا تبدأ بالمجموعة 9'));
      expect(all, isNot(contains('20 إلى 22')));
      expect(all, contains('تأخذ الأخيرة ما تبقّى'));
    });

    test('December says an absent player goes down from groups 1 to 8 to '
        'group 9', () {
      final String all = h2hDecemberRules.join('\n');
      expect(all, contains('(من المجموعات 1 إلى 8 إلى المجموعة 9)'));
      expect(all, isNot(contains('إلى المجموعة 5)')));
    });

    // NK388_10: the top of the table below takes an absent seat; the
    // commitment order no longer fills one.
    test('December takes the substitute from the table below', () {
      final String all = h2hDecemberRules.join('\n');
      expect(all, contains('أعلى لاعب في جدولها لعب آخر 3 جولات'));
      expect(all, isNot(contains('الالتزام عند ملء مقعد غائب')));
    });

    test('December says how a tie inside a group is broken, in order', () {
      final String line = h2hDecemberRules.singleWhere(
        (String r) => r.startsWith('داخل المجموعة'),
      );
      final List<int> at = <String>[
        'نقاط الدوري',
        'نقاط التوقع',
        'المواجهات بين المتعادلين',
        'الإصابات الدقيقة',
        'أسبقية المقعد',
      ].map(line.indexOf).toList();
      expect(at.every((int i) => i >= 0), isTrue);
      expect(at, orderedEquals(<int>[...at]..sort()));
    });
  });

  group('H2hRulesList', () {
    testWidgets('draws the eight November rules for a November month', (
      tester,
    ) async {
      await _pumpRules(tester, monthStart: '2026-11-01');

      expect(find.byKey(const Key('h2h.rule.8')), findsOneWidget);
      expect(find.byKey(const Key('h2h.rule.9')), findsNothing);
      expect(find.text(h2hNovemberRules.first), findsOneWidget);
      expect(find.text(h2hDecemberRules.first), findsNothing);
    });

    testWidgets('draws the December rules for a December month', (
      tester,
    ) async {
      await _pumpRules(tester, monthStart: '2026-12-01');

      final int last = h2hDecemberRules.length;
      expect(find.byKey(Key('h2h.rule.$last')), findsOneWidget);
      expect(find.byKey(Key('h2h.rule.${last + 1}')), findsNothing);
      for (final String rule in h2hDecemberRules) {
        expect(find.text(rule), findsOneWidget);
      }
    });

    testWidgets('with no month it draws the rules it always drew', (
      tester,
    ) async {
      await _pumpRules(tester);

      expect(find.byKey(const Key('h2h.rule.8')), findsOneWidget);
      expect(find.byKey(const Key('h2h.rule.9')), findsNothing);
    });
  });
}
