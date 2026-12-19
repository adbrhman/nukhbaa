import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/widgets/player_export_button.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

/// The export button (NK429): the sheet opens with the scopes and the
/// formats, a tap pops the pick, and the whole thing draws at 360px
/// with text x2 without overflowing (the owner's every-section rule).
/// The widget hides for a non-owner session; the request itself is the
/// api_client test's business.
void main() {
  Future<void> pumpSheet(WidgetTester tester, {double textScale = 1}) async {
    final harness = buildAdminHarness(
      (request) async => request.url.path == '/me'
          ? okMe(
              const AuthenticatedUserDto(
                userId: 'u-owner-id',
                role: 'admin',
                status: 'active',
                isOwner: true,
              ),
            )
          : http.Response('not found', 404),
    );
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(
            body: PlayerExportButton(
              userId: '88888888-8888-8888-8888-888888888888',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the sheet shows every scope, the months and one PDF button', (
    tester,
  ) async {
    await pumpSheet(tester);

    expect(find.byKey(const Key('admin.playerExport.button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin.playerExport.button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('admin.playerExport.scope.all')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.playerExport.scope.h2h')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.playerExport.month.all')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('admin.playerExport.confirm')), findsOneWidget);
    // Excel left the sheet (435).
    expect(
      find.byKey(const Key('admin.playerExport.format.xlsx')),
      findsNothing,
    );

    // A scope tap only picks; the confirm button closes the sheet.
    await tester.tap(find.byKey(const Key('admin.playerExport.scope.h2h')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('admin.playerExport.scope.h2h')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const Key('admin.playerExport.confirm')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin.playerExport.scope.h2h')), findsNothing);
  });

  testWidgets('no overflow at 360px with text x2', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpSheet(tester, textScale: 2);
    await tester.tap(find.byKey(const Key('admin.playerExport.button')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
