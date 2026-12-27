import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:infrastructure/src/identity/auth_config.dart';
import 'package:shared/shared.dart';

/// The outcome of a successful Supabase Auth (GoTrue) sign-in / sign-up.
///
/// A pure infrastructure value: the raw session facts returned by GoTrue,
/// mapped by the server route into the transport DTO. [accessToken] is null
/// only when GoTrue created the account but withheld a session pending email
/// confirmation.
final class SupabaseSession {
  /// Creates a session value.
  const SupabaseSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.email,
    required this.emailConfirmationRequired,
  });

  /// The Supabase access token (JWT), or null when confirmation is pending.
  final String? accessToken;

  /// The Supabase refresh token, or null when no session was issued.
  final String? refreshToken;

  /// The user's id (UUID string), when known.
  final String? userId;

  /// The user's email, when known.
  final String? email;

  /// Whether a session was withheld pending email confirmation.
  final bool emailConfirmationRequired;
}

/// The sign-in methods GoTrue itself counts as a recovery
/// (`AuthenticationMethod.IsRecovery` in supabase/auth): the code of a reset
/// e-mail verifies as `otp` (POST /verify), its link as `recovery`.
const Set<String> recoveryAuthMethods = <String>{
  'otp',
  'magiclink',
  'recovery',
};

/// How long after a recovery was proven its session may set a password: the
/// life of the reset e-mail's code.
const Duration recoveryWindow = Duration(hours: 1);

/// Refuses [token] as the proof of a password reset unless its `amr` claim
/// carries one of [recoveryAuthMethods] stamped within [recoveryWindow] of
/// [nowUtc] (a minute of clock skew allowed); null when it does.
///
/// GoTrue's `PUT /user` takes any signed-in player's access token, so
/// without this a token seen once (a shared phone, a copied log) set a new
/// password and kept the account for good. A password, Google or refreshed
/// session never carries a recovery method.
///
/// The claims are read without checking the signature on purpose: the same
/// token goes to `PUT /user` next, and GoTrue refuses a forged or expired
/// one there, so a claim that passes here and there is one GoTrue signed.
AppError? recoveryProofRefusal(String token, {required DateTime nowUtc}) {
  final Object? amr = _unverifiedClaims(token)?['amr'];
  if (amr is List) {
    for (final Object? entry in amr) {
      if (entry is! Map) {
        continue;
      }
      final Object? method = entry['method'];
      final Object? stamp = entry['timestamp'];
      if (method is! String ||
          !recoveryAuthMethods.contains(method) ||
          stamp is! num) {
        continue;
      }
      final DateTime proven = DateTime.fromMillisecondsSinceEpoch(
        (stamp * 1000).round(),
        isUtc: true,
      );
      final Duration age = nowUtc.toUtc().difference(proven);
      if (age <= recoveryWindow && age >= const Duration(minutes: -1)) {
        return null;
      }
    }
  }
  return const AppError.validation(
    'auth.recovery_required',
    'انتهت صلاحية رمز الاستعادة أو أنه غير صالح. اطلب رمزاً جديداً من «نسيت كلمة المرور؟».',
  );
}

/// The payload of a JWT, or null when [token] is not one.
Map<String, Object?>? _unverifiedClaims(String token) {
  final List<String> parts = token.split('.');
  if (parts.length != 3) {
    return null;
  }
  try {
    final Object? decoded = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Talks to a Supabase project's GoTrue (Auth) REST API to exchange an
/// email/password for a Supabase session. This is the ONLY component that
/// issues HTTP to Supabase Auth (Infrastructure ADR: external connections live
/// here, never in a route handler).
///
/// Every method is total: it always returns a [Result] and never throws. A
/// hard [_timeout] bounds every call so a stalled network can never leave the
/// caller (and, one layer up, the client's sign-in spinner) hanging forever —
/// a timeout maps to a transient [AppError] just like any transport failure.
final class SupabaseAuthClient {
  /// Creates a client for the project described by [config], using
  /// [httpClient] for I/O. [timeout] bounds every individual GoTrue call
  /// (default 15s; pass null in tests that intentionally leave a call
  /// unresolved). [clock] dates a password reset's recovery proof
  /// ([recoveryProofRefusal]); the system clock by default.
  SupabaseAuthClient({
    required AuthConfig config,
    required http.Client httpClient,
    Duration? timeout = const Duration(seconds: 15),
    DateTime Function()? clock,
  }) : _config = config,
       _httpClient = httpClient,
       _timeout = timeout,
       _clock = clock ?? DateTime.now;

  final AuthConfig _config;
  final http.Client _httpClient;
  final Duration? _timeout;
  final DateTime Function() _clock;

  /// Exchanges [email] + [password] for a session via
  /// POST /token?grant_type=password.
  Future<Result<SupabaseSession>> signIn({
    required String email,
    required String password,
  }) {
    return _post(
      path: 'token',
      query: {'grant_type': 'password'},
      body: {'email': email, 'password': password},
      onSuccess: _sessionFromLogin,
    );
  }

  /// Renews a session via POST /token?grant_type=refresh_token. GoTrue
  /// rotates the refresh token: the response carries a new one, and the
  /// old one stops working after the project's reuse interval.
  Future<Result<SupabaseSession>> refresh({required String refreshToken}) {
    return _post(
      path: 'token',
      query: {'grant_type': 'refresh_token'},
      body: {'refresh_token': refreshToken},
      onSuccess: _sessionFromLogin,
    );
  }

  /// Signs in with an external provider's ID token via
  /// POST /token?grant_type=id_token. GoTrue verifies the token against the
  /// provider's client ids configured in the dashboard, creates the user on
  /// first use and links a verified email to an existing account.
  Future<Result<SupabaseSession>> signInWithIdToken({
    required String provider,
    required String idToken,
    String? nonce,
  }) {
    return _post(
      path: 'token',
      query: {'grant_type': 'id_token'},
      body: {'provider': provider, 'id_token': idToken, 'nonce': ?nonce},
      onSuccess: _sessionFromLogin,
    );
  }

  /// Creates an account via POST /signup and returns the resulting session (or
  /// a confirmation-pending marker when the project requires email
  /// confirmation).
  Future<Result<SupabaseSession>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) {
    return _post(
      path: 'signup',
      query: const {},
      body: {
        'email': email,
        'password': password,
        // GoTrue stores this under auth.users.raw_user_meta_data and mirrors
        // it into the issued JWT's `user_metadata` claim, where
        // SupabaseJwtVerifier reads it back to seed identity.users on first
        // sight. Omitted entirely (not sent as null/empty) when absent.
        if (displayName != null && displayName.trim().isNotEmpty)
          'data': {'display_name': displayName.trim()},
      },
      onSuccess: _sessionFromSignup,
    );
  }

  /// Requests a password-reset email through GoTrue's `/recover` endpoint.
  /// The redirect is server-configured.
  Future<Result<void>> requestPasswordReset({required String email}) {
    return _postAction(
      path: 'recover',
      body: {
        'email': email,
        'redirect_to': _config.passwordResetRedirectUri.toString(),
      },
    );
  }

  /// Changes the password using a recovery access token.
  /// The token is sent only in the Authorization header.
  Future<Result<void>> updatePassword({
    required String recoveryToken,
    required String password,
  }) {
    final token = recoveryToken.trim();

    if (token.isEmpty) {
      return Future.value(
        const Result.err(
          AppError.validation(
            'auth.recovery_token_required',
            'Password reset link is invalid or expired',
          ),
        ),
      );
    }

    // Only a session that proved a recovery may set a password; GoTrue
    // alone would take any player's token (see recoveryProofRefusal).
    final AppError? notRecovery = recoveryProofRefusal(token, nowUtc: _clock());
    if (notRecovery != null) {
      return Future.value(Result.err(notRecovery));
    }

    return _actionRequest(
      method: 'PUT',
      path: 'user',
      body: {'password': password},
      token: token,
    );
  }

  /// Trades the one-time code of a password-reset e-mail for a session via
  /// POST /verify (type `recovery`); its access token then changes the
  /// password through [updatePassword]. The project's "Reset password"
  /// e-mail template must show the code (`{{ .Token }}`).
  Future<Result<SupabaseSession>> verifyRecoveryCode({
    required String email,
    required String code,
  }) {
    return _post(
      path: 'verify',
      query: const {},
      body: {'type': 'recovery', 'email': email, 'token': code},
      onSuccess: _sessionFromLogin,
    );
  }

  /// Shared request pipeline: builds the GoTrue request, applies the required
  /// apikey + JSON headers, bounds it with [_timeout], and maps the response.
  /// Never throws.
  Future<Result<SupabaseSession>> _post({
    required String path,
    required Map<String, String> query,
    required Map<String, Object?> body,
    required Result<SupabaseSession> Function(Map<String, Object?> json)
    onSuccess,
  }) async {
    final anonKey = _config.anonKey;
    if (anonKey == null) {
      // The deployment did not configure the auth proxy — fail clearly instead
      // of sending a keyless request GoTrue would reject obscurely. Not
      // retryable: this is a deployment invariant, not a transient blip.
      return const Result.err(
        AppError.invariant(
          'auth.not_configured',
          'Email/password auth is not configured on this server',
        ),
      );
    }

    final uri = _config.gotrueUri
        .resolve(path)
        .replace(queryParameters: query.isEmpty ? null : query);

    final http.Response response;
    try {
      final pending = _httpClient.post(
        uri,
        headers: {
          'apikey': anonKey,
          // Legacy anon keys are JWTs and were accepted as a bearer too.
          // Their replacement (`sb_publishable_...`, required before the
          // legacy keys are retired at the end of 2026) is not a JWT and
          // must travel in `apikey` only.
          if (_isLegacyJwtKey(anonKey)) 'authorization': 'Bearer $anonKey',
          'content-type': 'application/json',
          'accept': 'application/json',
        },
        body: jsonEncode(body),
      );
      final timeout = _timeout;
      response = timeout == null
          ? await pending
          : await pending.timeout(timeout);
    } on TimeoutException catch (cause) {
      return Result.err(
        AppError.transient(
          'auth.upstream_timeout',
          'Supabase Auth did not respond in time',
          cause,
        ),
      );
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'auth.upstream_unreachable',
          'Could not reach Supabase Auth',
          cause,
        ),
      );
    }

    return _dispatch(response, onSuccess);
  }

  Future<Result<void>> _postAction({
    required String path,
    required Map<String, Object?> body,
  }) {
    return _actionRequest(method: 'POST', path: path, body: body);
  }

  Future<Result<void>> _actionRequest({
    required String method,
    required String path,
    required Map<String, Object?> body,
    String? token,
  }) async {
    final anonKey = _config.anonKey;

    if (anonKey == null) {
      return const Result.err(
        AppError.invariant(
          'auth.not_configured',
          'Email/password auth is not configured on this server',
        ),
      );
    }

    final uri = _config.gotrueUri.resolve(path);

    final headers = <String, String>{
      'apikey': anonKey,
      'content-type': 'application/json',
      'accept': 'application/json',
      if (token != null && token.isNotEmpty)
        'authorization': 'Bearer $token'
      else if (_isLegacyJwtKey(anonKey))
        'authorization': 'Bearer $anonKey',
    };

    try {
      final pending = switch (method) {
        'POST' => _httpClient.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PUT' => _httpClient.put(uri, headers: headers, body: jsonEncode(body)),
        _ => throw ArgumentError.value(method, 'method', 'unsupported'),
      };

      final response = _timeout == null
          ? await pending
          : await pending.timeout(_timeout);

      final status = response.statusCode;

      if (status >= 200 && status < 300) {
        return const Result.ok(null);
      }

      Map<String, Object?> json = <String, Object?>{};

      try {
        final decoded = jsonDecode(response.body);

        if (decoded is Map) {
          json = decoded.cast<String, Object?>();
        }
      } on Object {
        // Keep generic validation error.
      }

      return Result.err(
        _rejection(status, json, 'Authentication action failed'),
      );
    } on TimeoutException catch (cause) {
      return Result.err(
        AppError.transient(
          'auth.upstream_timeout',
          'Supabase Auth did not respond in time',
          cause,
        ),
      );
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'auth.upstream_unreachable',
          'Could not reach Supabase Auth',
          cause,
        ),
      );
    }
  }

  Result<SupabaseSession> _dispatch(
    http.Response response,
    Result<SupabaseSession> Function(Map<String, Object?> json) onSuccess,
  ) {
    final status = response.statusCode;
    Map<String, Object?> json;
    try {
      final decoded = jsonDecode(response.body);
      json = decoded is Map<String, Object?> ? decoded : <String, Object?>{};
    } on Object {
      json = <String, Object?>{};
    }

    if (status >= 200 && status < 300) {
      return onSuccess(json);
    }

    // Non-2xx from GoTrue: this is a REJECTION of the submitted credentials
    // or signup payload (bad password, wrong password, already-registered
    // email, invalid email, etc.) — a validation-class, terminal outcome the
    // user must correct. This is deliberately NOT `ErrorKind.authorization`,
    // which this codebase reserves for "the caller's bearer token is
    // missing/invalid on a protected route" (see `AuthenticateRequest` /
    // `TokenVerifier`). Conflating the two collapses every distinct GoTrue
    // rejection reason into one generic "session expired" message on the
    // client (`ErrorPresenter` deliberately does not surface `message` for
    // `authorization`, since that case's cause is never useful/actionable
    // detail) and reports the wrong HTTP status (401 instead of 400) for
    // things like "email already registered". `validation` preserves
    // GoTrue's actual message end-to-end via `ErrorPresenter`.
    //
    // Except when GoTrue itself is busy or failing (429, 408, 5xx): that
    // says nothing about the credentials, so it is `transient` -- see
    // [_rejection] (audit C-02).
    return Result.err(_rejection(status, json, 'Authentication failed'));
  }

  /// A non-2xx answer from GoTrue as an [AppError].
  ///
  /// A 4xx refuses what was sent (a wrong password, a spent refresh token)
  /// and is terminal: `validation`, code `auth.rejected`. But 429 (the
  /// project's auth rate limit, shared by every player behind this server's
  /// one address), 408 and any 5xx mean GoTrue is busy or failing, which says
  /// nothing about the credentials: `transient`, answered 503, which the app
  /// retries. Classed as a rejection, a renewal that met one signed the
  /// player out (audit C-02).
  static AppError _rejection(
    int status,
    Map<String, Object?> json,
    String fallback,
  ) {
    final message = _errorMessage(json) ?? fallback;
    if (status == 429) {
      return AppError.transient('auth.rate_limited', message);
    }
    if (status == 408 || status >= 500) {
      return AppError.transient('auth.upstream_error', message);
    }
    return AppError.validation(
      'auth.rejected',
      _arabicRejection(json, message) ?? message,
    );
  }

  /// GoTrue's refusal in the player's words (audit M-17). The code stays
  /// `auth.rejected` -- callers branch on it -- but the message says what
  /// went wrong, and the app shows an Arabic message as it is, so every
  /// installed app reads it without an update. Matched on GoTrue's
  /// `error_code` and, for versions without one, its message. Null keeps
  /// GoTrue's own message (the app then shows its generic line).
  static String? _arabicRejection(Map<String, Object?> json, String message) {
    final Object? code = json['error_code'];
    final String said =
        '${code is String ? code : ''} ${message.toLowerCase()}';
    bool any(List<String> needles) => needles.any(said.contains);
    if (any(const ['invalid_credentials', 'invalid login credentials'])) {
      return 'البريد أو كلمة المرور غير صحيحة.';
    }
    if (any(const ['email_not_confirmed', 'email not confirmed'])) {
      return 'لم تؤكد بريدك بعد. افتح رسالة التأكيد التي وصلتك، ثم سجّل '
          'الدخول.';
    }
    if (any(const [
      'user_already_exists',
      'email_exists',
      'already registered',
      'already been registered',
    ])) {
      return 'هذا البريد مسجّل من قبل. سجّل الدخول، أو استعد كلمة المرور إن '
          'نسيتها.';
    }
    if (any(const ['weak_password', 'password should', 'password is too'])) {
      return 'كلمة المرور ضعيفة. استعمل 8 أحرف على الأقل تجمع أحرفاً وأرقاماً.';
    }
    if (any(const ['same_password', 'different from the old'])) {
      return 'اختر كلمة مرور مختلفة عن السابقة.';
    }
    if (said.contains('email_address_invalid') ||
        (said.contains('email') && said.contains('invalid'))) {
      return 'صيغة البريد غير صحيحة. تأكد منه وحاول مجدداً.';
    }
    if (any(const ['signup_disabled', 'signups not allowed'])) {
      return 'التسجيل الجديد متوقف مؤقتاً.';
    }
    if (any(const ['user_banned', 'banned'])) {
      return 'هذا الحساب موقوف.';
    }
    return null;
  }

  /// Extracts a human-readable error message from a GoTrue error body, trying
  /// the several shapes GoTrue uses across versions.
  static String? _errorMessage(Map<String, Object?> json) {
    final msg =
        json['msg'] ??
        json['error_description'] ??
        json['error'] ??
        json['message'];
    return msg is String && msg.isNotEmpty ? msg : null;
  }

  /// Whether [key] is a legacy JWT-shaped anon key rather than a
  /// publishable key.
  static bool _isLegacyJwtKey(String key) =>
      !key.startsWith('sb_') && key.split('.').length == 3;

  /// Maps a GoTrue /token success body to a [SupabaseSession].
  static Result<SupabaseSession> _sessionFromLogin(Map<String, Object?> json) {
    final accessToken = json['access_token'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      return const Result.err(
        AppError.transient(
          'auth.malformed_response',
          'Supabase Auth returned no access token',
        ),
      );
    }
    final user = json['user'] as Map<String, Object?>?;
    return Result.ok(
      SupabaseSession(
        accessToken: accessToken,
        refreshToken: json['refresh_token'] as String?,
        userId: user?['id'] as String?,
        email: user?['email'] as String?,
        emailConfirmationRequired: false,
      ),
    );
  }

  /// Maps a GoTrue /signup success body to a [SupabaseSession]. On
  /// confirm-email projects GoTrue returns the user WITHOUT a session; we
  /// surface that as [SupabaseSession.emailConfirmationRequired].
  static Result<SupabaseSession> _sessionFromSignup(Map<String, Object?> json) {
    // A signup that immediately yields a session includes access_token at the
    // top level (autoconfirm projects). Otherwise the body is the user object.
    final accessToken = json['access_token'] as String?;
    if (accessToken != null && accessToken.isNotEmpty) {
      final user = json['user'] as Map<String, Object?>?;
      return Result.ok(
        SupabaseSession(
          accessToken: accessToken,
          refreshToken: json['refresh_token'] as String?,
          userId: user?['id'] as String?,
          email: user?['email'] as String?,
          emailConfirmationRequired: false,
        ),
      );
    }
    // No session: the top-level object IS the created user.
    final userId = json['id'] as String?;
    final email = json['email'] as String?;
    return Result.ok(
      SupabaseSession(
        accessToken: null,
        refreshToken: null,
        userId: userId,
        email: email,
        emailConfirmationRequired: true,
      ),
    );
  }
}
