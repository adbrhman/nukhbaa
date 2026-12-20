import 'dart:io';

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

/// The export end to end (NK429b): button -> sheet -> the request -> the
/// file leaves through the share sheet. When the share sheet refuses, the
/// owner is told; before this batch the throw was swallowed and the page
/// came back as it was, with no file and no message.
void main() {
  const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  Future<void> pumpButton(WidgetTester tester) async {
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
      final job = exportJobAnswer(request);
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

  Future<void> runExport(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('admin.playerExport.button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.scope.all')));
    await tester.pumpAndSettle();
    // 435: a scope only picks; the confirm button builds the PDF.
    await tester.ensureVisible(
      find.byKey(const Key('admin.playerExport.confirm')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.playerExport.confirm')));
    await tester.pumpAndSettle();
    // The share plugin writes the file to disk in real time, one step per
    // round: give real time, then flush the fake microtasks, until the
    // owner's message is up.
    for (var i = 0; i < 40 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('a refused share is reported, not swallowed', (tester) async {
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
    await pumpButton(tester);
    await runExport(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      find.text(
        AppLocalizations.of(
          tester.element(find.byType(Scaffold)),
        ).adminPlayerExportFailed,
      ),
      findsOneWidget,
    );
  });

  testWidgets('an accepted share ends with the done message', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      (call) async => 'dev.fluttercommunity.plus/share/unavailable',
    );
    // The share plugin keeps a file from memory in the temp directory.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.path,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pathChannel,
        null,
      ),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        shareChannel,
        null,
      ),
    );
    await pumpButton(tester);
    await runExport(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.text(
        AppLocalizations.of(
          tester.element(find.byType(Scaffold)),
        ).adminPlayerExportDone,
      ),
      findsOneWidget,
    );
  });
}
