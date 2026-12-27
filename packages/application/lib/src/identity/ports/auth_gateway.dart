/// The application-owned port for email/password authentication. Concrete
/// implementations live in infrastructure (adapting the Supabase Auth REST
/// API); the application layer never depends on how a session is issued,
/// only on this contract.
library;

import 'package:shared/shared.dart';

/// A session issued by the identity provider on successful login/register.
///
/// [accessToken] is null exactly when [emailConfirmationRequired] is true:
/// the project requires the user to confirm their email before a session is
/// issued.
final class IssuedSession {
  /// Creates an issued session.
  const IssuedSession({
    required this.accessToken,
    required this.refreshToken,
    required this.emailConfirmationRequired,
  });

  /// The access token (a JWT), or null if email confirmation is pending.
  final String? accessToken;

  /// The refresh token, when present.
  final String? refreshToken;

  /// Whether the account was created but a session was withheld pending
  /// email confirmation.
  final bool emailConfirmationRequired;
}

/// Port: exchanges email/password credentials for an [IssuedSession].
abstract class AuthGateway {
  /// Signs in with an existing email/password account.
  Future<Result<IssuedSession>> signInWithPassword({
    required String email,
    required String password,
  });

  /// Registers a new email/password account, seeding the identity provider's
  /// `user_metadata.display_name` with [displayName] (already validated) so
  /// the platform's first-sight upsert (`UserDirectory.ensureUser`) can seed
  /// the canonical row with the chosen name instead of an email-derived one.
  Future<Result<IssuedSession>> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
  });

  /// Exchanges a live [refreshToken] for a fresh session; the provider
  /// rotates the refresh token too. A spent or revoked token is a
  /// validation-class rejection, and the client then asks the user to
  /// sign in again.
  Future<Result<IssuedSession>> refreshSession({required String refreshToken});

  /// Signs in (or signs up) with an ID token minted by an external
  /// [provider] such as `google`. The identity provider verifies it and
  /// links it to an existing account with the same verified email.
  Future<Result<IssuedSession>> signInWithIdToken({
    required String provider,
    required String idToken,
    String? nonce,
  });

  /// Sends a password-reset email without revealing whether the address exists.
  Future<Result<void>> requestPasswordReset({required String email});

  /// Updates the password using a Supabase recovery access token.
  Future<Result<void>> updatePassword({
    required String recoveryToken,
    required String password,
  });

  /// Trades the one-time code of a password-reset e-mail for a recovery
  /// access token, the one [updatePassword] takes. An unknown, used or
  /// expired code is a validation error (`auth.recovery_code_invalid`).
  Future<Result<String>> verifyRecoveryCode({
    required String email,
    required String code,
  });
}
