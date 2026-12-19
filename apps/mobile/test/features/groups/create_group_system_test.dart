/// The group creation form through the real [CreateGroupScreen], its
/// controller and the real `GroupsApi`: the four systems are listed and
/// can be chosen, the choice travels in `POST /groups`, and the success
/// screen names it.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/groups/create_group_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const List<String> _tokens = <String>['monthly', 'weekly', 'daily', 'duels'];

Future<List<http.Request>> _pump(
  WidgetTester tester, {
  Size size = const Size(1080, 2400),
  double textScale = 1,
}) async {
  final List<http.Request> creates = <http.Request>[];
  final harness = buildAuthHarness((request) async {
    if (request.url.path == '/groups' && request.method == 'POST') {
      creates.add(request);
      final Map<String, Object?> body =
          jsonDecode(request.body) as Map<String, Object?>;
      return http.Response(
        jsonEncode(<String, Object?>{
          'schema_version': 1,
          'id': 'g-1',
          'name': body['name'],
          'owner_id': 'u-1',
          'invite_code': 'ABCD23EFGH',
          'created_at': '2026-12-14T10:00:00.000Z',
          'member_count': 1,
          'system': body['system'],
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return okMe(sampleUser);
  }, seedToken: 'saved-jwt');
  addTearDown(harness.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.dark,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const CreateGroupScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return creates;
}

ChoiceChip _chip(WidgetTester tester, String token) =>
    tester.widget<ChoiceChip>(find.byKey(Key('createGroup.system.$token')));

void main() {
  testWidgets('the four systems are listed and can be chosen', (tester) async {
    await _pump(tester);

    for (final String token in _tokens) {
      expect(find.byKey(Key('createGroup.system.$token')), findsOneWidget);
    }
    expect(_chip(tester, 'monthly').selected, isTrue);
    expect(_chip(tester, 'monthly').onSelected, isNotNull);
    expect(_chip(tester, 'weekly').selected, isFalse);
    expect(_chip(tester, 'weekly').onSelected, isNotNull);
    expect(_chip(tester, 'daily').selected, isFalse);
    expect(_chip(tester, 'daily').onSelected, isNotNull);
    expect(_chip(tester, 'duels').selected, isFalse);
    expect(_chip(tester, 'duels').onSelected, isNotNull);
    expect(find.text('شهري'), findsOneWidget);
    expect(find.text('أسبوعي'), findsOneWidget);
    expect(find.text('يومي'), findsOneWidget);
    expect(find.text('مواجهة يومية'), findsOneWidget);
  });

  testWidgets('duels, once chosen, travels and the success names it', (
    tester,
  ) async {
    final List<http.Request> creates = await _pump(tester);

    await tester.tap(find.byKey(const Key('createGroup.system.duels')));
    await tester.pump();
    expect(_chip(tester, 'duels').selected, isTrue);
    expect(_chip(tester, 'monthly').selected, isFalse);

    await tester.enterText(
      find.byKey(const Key('createGroup.nameField')),
      'Office',
    );
    await tester.tap(find.byKey(const Key('createGroup.submit')));
    await tester.pumpAndSettle();

    final Map<String, Object?> body =
        jsonDecode(creates.single.body) as Map<String, Object?>;
    expect(body, <String, Object?>{'name': 'Office', 'system': 'duels'});
    expect(
      tester
          .widget<Text>(find.byKey(const Key('createGroup.successSystem')))
          .data,
      'النظام: مواجهة يومية',
    );
  });

  testWidgets('weekly, once chosen, travels and the success names it', (
    tester,
  ) async {
    final List<http.Request> creates = await _pump(tester);

    await tester.tap(find.byKey(const Key('createGroup.system.weekly')));
    await tester.pump();
    expect(_chip(tester, 'weekly').selected, isTrue);
    expect(_chip(tester, 'monthly').selected, isFalse);
    expect(
      tester.widget<Text>(find.byKey(const Key('createGroup.systemHint'))).data,
      contains('اثنين'),
    );

    await tester.enterText(
      find.byKey(const Key('createGroup.nameField')),
      'Office',
    );
    await tester.tap(find.byKey(const Key('createGroup.submit')));
    await tester.pumpAndSettle();

    final Map<String, Object?> body =
        jsonDecode(creates.single.body) as Map<String, Object?>;
    expect(body, <String, Object?>{'name': 'Office', 'system': 'weekly'});
    expect(
      tester
          .widget<Text>(find.byKey(const Key('createGroup.successSystem')))
          .data,
      'النظام: أسبوعي',
    );
  });

  testWidgets('the four systems sit two to a row on a phone', (tester) async {
    await _pump(tester, size: const Size(360, 1600));

    double top(String token) =>
        tester.getTopLeft(find.byKey(Key('createGroup.system.$token'))).dy;
    expect(top('monthly'), top('weekly'));
    expect(top('daily'), top('duels'));
    expect(top('daily'), greaterThan(top('monthly')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the form fits a 360px phone at text x2', (tester) async {
    await _pump(tester, size: const Size(360, 1600), textScale: 2);

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byKey(const Key('createGroup.system.duels')), findsOneWidget);
    expect(find.byKey(const Key('createGroup.systemHint')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
