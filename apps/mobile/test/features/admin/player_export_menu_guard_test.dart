import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/widgets/player_export_button.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

/// The export from a player menu (tmo10a): while one is running, a second
/// tap adds no second request and says the file is being prepared; once it
/// ends, the next export opens its sheet again.
void main() {
  testWidgets('a second tap while an export runs sends no second request', (
    tester,
  ) async {
    final gate = Completer<http.Response>();
    var exportRequests = 0;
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
      if (request.method == 'POST' &&
          request.url.path.endsWith('/export/jobs')) {
        exportRequests++;
        return gate.future;
      }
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
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const Key('test.menuExport'),
                onPressed: () {
                  unawaited(
                    exportPlayerFile(
                      context,
                      container: ProviderScope.containerOf(
                        context,
                        listen: false,
                      ),
                      id: '88888888-8888-8888-8888-888888888888',
                      byParticipant: true,
                    ),
                  );
                },
                child: const Text('export'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));

    await tester.tap(find.byKey(const Key('test.menuExport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.scope.all')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('admin.playerExport.confirm')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.confirm')));
    await tester.pumpAndSettle();

    expect(exportRequests, 1);
    expect(find.text(l10n.adminPlayerExportPreparing), findsOneWidget);

    await tester.tap(find.byKey(const Key('test.menuExport')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.playerExport.scope.all')), findsNothing);
    expect(exportRequests, 1);
    expect(find.text(l10n.adminPlayerExportPreparing), findsOneWidget);

    gate.complete(http.Response('boom', 500));
    await tester.pumpAndSettle();

    expect(find.text(l10n.adminPlayerExportPreparing), findsNothing);
    expect(find.text(l10n.adminPlayerExportFailed), findsOneWidget);

    await tester.tap(find.byKey(const Key('test.menuExport')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('admin.playerExport.scope.all')),
      findsOneWidget,
    );
  });
}
