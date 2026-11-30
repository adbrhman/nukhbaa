/// Unit tests for [SessionController] — the four scenarios §4 mandates:
/// successful sign-in, bad-credentials sign-in, lost connection, and restoring
/// a saved session at app open. Each drives the real controller over the
/// [buildAuthHarness] wiring (MockClient transport + in-memory token store),
/// asserting both the resulting [SessionState] and the token-store side effect.
library;

import 'dart:async';
import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/biometric_unlock.dart';
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/auth/session_state.dart';
import 'package:shared/shared.dart';

import '../../support/auth_harness.dart';

void main() {
  group('SessionController.build (boot-time restore)', () {
    test(
      'no persisted token -> SessionUnauthenticated, no network call',
      () async {
        final harness = buildAuthHarness(
          (_) async => okMe(sampleUser),
          // no seedToken
        );
        addTearDown(harness.dispose);

        final state = await harness.container.read(
          sessionControllerProvider.future,
        );

        expect(state, const SessionUnauthenticated());
        expect(
          harness.captured,
          isEmpty,
          reason: 'must not probe /me when there is no token',
        );
      },
    );

    test(
      'valid persisted token -> SessionAuthenticated with the /me principal',
      () async {
        final harness = buildAuthHarness(
          (_) async => okMe(sampleUser),
          seedToken: 'saved-jwt',
        );
        addTearDown(harness.dispose);

        final state = await harness.container.read(
          sessionControllerProvider.future,
        );

        expect(state, const SessionAuthenticated(sampleUser));
        // The restore probe carried the persisted bearer token.
        expect(
          harness.captured.single.request.headers['authorization'],
          'Bearer saved-jwt',
        );
        // Still persisted (a good token is kept).
        expect(await harness.store.read(), 'saved-jwt');
      },
    );

    test('persisted-but-expired token -> SessionFailed(authorization) and the '
        'stale token is cleared', () async {
      final harness = buildAuthHarness(
        (_) async => errorEnvelope(401, 'auth.token_expired', 'Token expired.'),
        seedToken: 'stale-jwt',
      );
      addTearDown(harness.dispose);

      final state = await harness.container.read(
        sessionControllerProvider.future,
      );

      expect(state, isA<SessionFailed>());
      expect((state as SessionFailed).error.kind, ErrorKind.authorization);
      expect(
        await harness.store.read(),
        isNull,
        reason: 'a definitively-rejected token must not linger on disk',
      );
    });
  });

  group('SessionController.signIn', () {
    test('a third account on the phone (409 device.account_limit): '
        'SessionFailed, no retry and no token persisted', () async {
      final harness = buildAuthHarness(
        (_) async => errorEnvelope(
          409,
          'device.account_limit',
          '\u062d\u0633\u0627\u0628\u0627\u0646 \u0641\u0642\u0637.',
        ),
      );
      addTearDown(harness.dispose);
      await harness.container.read(sessionControllerProvider.future);

      await harness.container
          .read(sessionControllerProvider.notifier)
          .signIn('third-jwt');

      final state = harness.container.read(sessionControllerProvider).value;
      expect(state, isA<SessionFailed>());
      final failed = state as SessionFailed;
      expect(failed.error.code, deviceAccountLimitCode);
      expect(failed.canRetryRestore, isFalse);
      expect(await harness.store.read(), isNull);
    });

    test(
      'success: persists the token and yields SessionAuthenticated',
      () async {
        final harness = buildAuthHarness((_) async => okMe(sampleUser));
        addTearDown(harness.dispose);

        // Resolve the initial (unauthenticated) build first.
        await harness.container.read(sessionControllerProvider.future);

        await harness.container
            .read(sessionControllerProvider.notifier)
            .signIn('fresh-jwt');

        final state = harness.container.read(sessionControllerProvider).value;
        expect(state, const SessionAuthenticated(sampleUser));
        expect(
          await harness.store.read(),
          'fresh-jwt',
          reason: 'a validated token is persisted for next launch',
        );
        // The /me probe carried the token we just signed in with.
        expect(
          harness.captured.last.request.headers['authorization'],
          'Bearer fresh-jwt',
        );
      },
    );

    test('bad credentials (401): SessionFailed(authorization) and no token '
        'persisted', () async {
      final harness = buildAuthHarness(
        (_) async => errorEnvelope(401, 'auth.token_invalid', 'Invalid token.'),
      );
      addTearDown(harness.dispose);
      await harness.container.read(sessionControllerProvider.future);

      await harness.container
          .read(sessionControllerProvider.notifier)
          .signIn('bogus-jwt');

      final state = harness.container.read(sessionControllerProvider).value;
      expect(state, isA<SessionFailed>());
      final error = (state as SessionFailed).error;
      expect(error.kind, ErrorKind.authorization);
      expect(error.code, 'auth.token_invalid');
      expect(await harness.store.read(), isNull);
    });

    test('lost connection (transport throws): SessionFailed(transient, '
        'retryable) and the token is KEPT for retry', () async {
      final harness = buildAuthHarness(
        (_) async => throw Exception('socket reset'),
      );
      addTearDown(harness.dispose);
      await harness.container.read(sessionControllerProvider.future);

      await harness.container
          .read(sessionControllerProvider.notifier)
          .signIn('good-but-offline-jwt');

      final state = harness.container.read(sessionControllerProvider).value;
      expect(state, isA<SessionFailed>());
      final error = (state as SessionFailed).error;
      expect(error.kind, ErrorKind.transient);
      expect(error.isRetryable, isTrue);
      expect(
        await harness.store.read(),
        'good-but-offline-jwt',
        reason: 'a transient failure is not the token\'s fault; keep it',
      );
    });

    test(
      'empty token: SessionFailed(validation) without touching the network',
      () async {
        final harness = buildAuthHarness((_) async => okMe(sampleUser));
        addTearDown(harness.dispose);
        await harness.container.read(sessionControllerProvider.future);

        await harness.container
            .read(sessionControllerProvider.notifier)
            .signIn('   ');

        final state = harness.container.read(sessionControllerProvider).value;
        expect(state, isA<SessionFailed>());
        expect((state as SessionFailed).error.kind, ErrorKind.validation);
        expect(harness.captured, isEmpty);
      },
    );
  });

  group('SessionController.signOut', () {
    test('clears the token and returns to SessionUnauthenticated', () async {
      final harness = buildAuthHarness(
        (_) async => okMe(sampleUser),
        seedToken: 'saved-jwt',
      );
      addTearDown(harness.dispose);
      await harness.container.read(sessionControllerProvider.future);

      await harness.container
          .read(sessionControllerProvider.notifier)
          .signOut();

      expect(
        harness.container.read(sessionControllerProvider).value,
        const SessionUnauthenticated(),
      );
      expect(await harness.store.read(), isNull);
    });

    test(
      'a controller disposed while signing out still ends the session (C8ZS)',
      () async {
        final _SlowBiometricStore biometric = _SlowBiometricStore();
        final harness = buildAuthHarness(
          (_) async => okMe(sampleUser),
          seedToken: 'saved-jwt',
          biometricStore: biometric,
        );
        await harness.container.read(sessionControllerProvider.future);

        final Future<void> signingOut = harness.container
            .read(sessionControllerProvider.notifier)
            .signOut();
        // Sign-out is now waiting on the fingerprint store; the app closes.
        await biometric.reached.future;
        harness.dispose();
        biometric.release.complete();

        // Before the fix: UnmountedRefException from the last state write.
        await signingOut;

        expect(await harness.store.read(), isNull);
      },
    );
  });

  group('SessionController.retry (after a transient failure)', () {
    test(
      're-validates the kept token and can succeed the second time',
      () async {
        // Offline until the retry below. (One dropped GET is now absorbed by
        // the transport's single retry, batch 54, so the boot attempt only
        // fails if the connection stays down.)
        var online = false;
        final harness = buildAuthHarness((_) async {
          if (!online) throw Exception('offline');
          return okMe(sampleUser);
        }, seedToken: 'kept-jwt');
        addTearDown(harness.dispose);

        // First (boot) attempt fails transiently but keeps the token.
        final first = await harness.container.read(
          sessionControllerProvider.future,
        );
        expect(first, isA<SessionFailed>());
        expect((first as SessionFailed).error.kind, ErrorKind.transient);
        expect(await harness.store.read(), 'kept-jwt');

        // Retry: the connection is back, /me succeeds.
        online = true;
        await harness.container
            .read(sessionControllerProvider.notifier)
            .retry();

        expect(
          harness.container.read(sessionControllerProvider).value,
          const SessionAuthenticated(sampleUser),
        );
      },
    );
  });

  group('a remembered profile opens the app at once (M-04)', () {
    const AuthenticatedUserDto renamed = AuthenticatedUserDto(
      userId: 'u-1',
      role: 'user',
      status: 'active',
      email: 'a@example.com',
      displayName: 'Renamed',
    );

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    // In the app the session gate watches the controller for good. Here a
    // bare read would let the auto-dispose provider go between reads, and
    // the background check would find it gone; listen, as the gate does.
    void keepAlive(AuthHarness harness) {
      final sub = harness.container.listen(
        sessionControllerProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
    }

    test(
      'a confirmed profile is remembered, and sign-out forgets it',
      () async {
        final harness = buildAuthHarness(
          (_) async => okMe(sampleUser),
          seedToken: 'saved-jwt',
        );
        addTearDown(harness.dispose);

        await harness.container.read(sessionControllerProvider.future);
        expect(await harness.store.readProfile(), isNotNull);

        await harness.container
            .read(sessionControllerProvider.notifier)
            .signOut();
        expect(await harness.store.readProfile(), isNull);
      },
    );

    test(
      'opens on it before /me answers, then takes the fresh profile',
      () async {
        final answer = Completer<http.Response>();
        final harness = buildAuthHarness(
          (_) => answer.future,
          seedToken: 'saved-jwt',
        );
        addTearDown(harness.dispose);
        await harness.store.writeProfile(
          jsonEncode(const MeResponseDto(user: sampleUser).toJson()),
        );
        keepAlive(harness);

        final first = await harness.container.read(
          sessionControllerProvider.future,
        );
        expect(first, const SessionAuthenticated(sampleUser));

        answer.complete(okMe(renamed));
        await settle();

        expect(
          harness.container.read(sessionControllerProvider).value,
          const SessionAuthenticated(renamed),
        );
      },
    );

    test('a token refused in the background still ends the session', () async {
      final harness = buildAuthHarness(
        (_) async => errorEnvelope(401, 'auth.token_expired', 'Token expired.'),
        seedToken: 'stale-jwt',
      );
      addTearDown(harness.dispose);
      await harness.store.writeProfile(
        jsonEncode(const MeResponseDto(user: sampleUser).toJson()),
      );
      keepAlive(harness);

      await harness.container.read(sessionControllerProvider.future);
      await settle();

      final state = harness.container.read(sessionControllerProvider).value;
      expect(state, isA<SessionFailed>());
      expect((state! as SessionFailed).error.kind, ErrorKind.authorization);
      expect(await harness.store.read(), isNull);
      expect(await harness.store.readProfile(), isNull);
    });

    test('offline, the player stays in the app with the token kept', () async {
      final harness = buildAuthHarness(
        (_) async => throw Exception('offline'),
        seedToken: 'kept-jwt',
      );
      addTearDown(harness.dispose);
      await harness.store.writeProfile(
        jsonEncode(const MeResponseDto(user: sampleUser).toJson()),
      );
      keepAlive(harness);

      await harness.container.read(sessionControllerProvider.future);
      await settle();

      expect(
        harness.container.read(sessionControllerProvider).value,
        const SessionAuthenticated(sampleUser),
      );
      expect(await harness.store.read(), 'kept-jwt');
    });

    test('a profile that cannot be read back falls back to waiting', () async {
      final harness = buildAuthHarness(
        (_) async => okMe(sampleUser),
        seedToken: 'saved-jwt',
      );
      addTearDown(harness.dispose);
      await harness.store.writeProfile('not json');

      final state = await harness.container.read(
        sessionControllerProvider.future,
      );

      expect(state, const SessionAuthenticated(sampleUser));
      expect(harness.captured, hasLength(1));
    });
  });

  group('malformed /me body', () {
    test(
      '200 with wrong shape -> SessionFailed(validation, malformed)',
      () async {
        final harness = buildAuthHarness(
          (_) async => http.Response(
            jsonEncode({'unexpected': 'shape'}),
            200,
            headers: const {'content-type': 'application/json'},
          ),
          seedToken: 'jwt',
        );
        addTearDown(harness.dispose);

        final state = await harness.container.read(
          sessionControllerProvider.future,
        );

        expect(state, isA<SessionFailed>());
        expect((state as SessionFailed).error.kind, ErrorKind.validation);
      },
    );
  });
}

/// A fingerprint store whose first question waits, so a test can end the
/// controller while [SessionController.signOut] is in the middle of it.
class _SlowBiometricStore extends InMemoryBiometricPreferenceStore {
  /// Completes when sign-out has asked whether the fingerprint is on.
  final Completer<void> reached = Completer<void>();

  /// Lets that question be answered.
  final Completer<void> release = Completer<void>();

  @override
  Future<bool> isEnabled() async {
    if (!reached.isCompleted) reached.complete();
    await release.future;
    return super.isEnabled();
  }
}
