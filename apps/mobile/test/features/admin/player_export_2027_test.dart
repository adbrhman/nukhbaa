import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/widgets/player_export_button.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;
import '../../support/export_job_fake.dart';

/// The export sheet across the new year (436). The months offered are the
/// one of the fixed "today" and the eleven before it, each with its own
/// year: in January 2027 the list runs 2027-01 back to 2026-02 (January
/// 2026 is a year old and is not offered), and in December 2026 no month
/// of 2027 is offered yet. The pick travels as `YYYY-MM`.
void main() {
  const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
  final requests = <Uri>[];

  Future<void> pumpButton(WidgetTester tester, DateTime now) async {
    requests.clear();
    final harness = buildAdminHarness((request) async {
      if (request.url.path == '/me') {
        return okMe(
          const AuthenticatedUserDto(
            userId: 'u-owner-id',
            role: 'admin',
            status: 'active',
            isOwner: true,
          ),
        );
      }
      final job = exportJobAnswer(
        request,
        onStart: (start) => requests.add(start.url),
      );
      if (job != null) return job;
      return http.Response('not found', 404);
    });
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: PlayerExportButton(
              userId: '88888888-8888-8888-8888-888888888888',
              now: now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.button')));
    await tester.pumpAndSettle();
  }

  Finder month(String key) => find.byKey(Key('admin.playerExport.month.$key'));

  testWidgets('in January 2027 the list runs 2027-01 back to 2026-02', (
    tester,
  ) async {
    await pumpButton(tester, DateTime(2027, 1, 15));

    expect(month('2027-01'), findsOneWidget);
    expect(month('2026-12'), findsOneWidget);
    expect(month('2026-02'), findsOneWidget);
    expect(month('2026-01'), findsNothing);
    expect(find.text('\u064a\u0646\u0627\u064a\u0631 2027'), findsOneWidget);
    expect(find.text('\u064a\u0646\u0627\u064a\u0631 2026'), findsNothing);
    // This month is the first pick.
    expect(tester.widget<ChoiceChip>(month('2027-01')).selected, isTrue);
    expect(tester.widget<ChoiceChip>(month('2026-12')).selected, isFalse);
  });

  testWidgets('in December 2026 no month of 2027 is offered', (tester) async {
    await pumpButton(tester, DateTime(2026, 12, 19));

    expect(month('2026-12'), findsOneWidget);
    expect(month('2026-01'), findsOneWidget);
    expect(month('2027-01'), findsNothing);
    expect(tester.widget<ChoiceChip>(month('2026-12')).selected, isTrue);
  });

  testWidgets('a January 2027 pick travels as 2027-01', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      (call) async => throw PlatformException(code: 'share_failed'),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        shareChannel,
        null,
      ),
    );
    await pumpButton(tester, DateTime(2027, 1, 15));

    await tester.tap(month('2027-01'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('admin.playerExport.confirm')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.confirm')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 40 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 100));

    expect(requests, hasLength(1));
    expect(requests.single.toString(), contains('month=2027-01'));
  });
}
