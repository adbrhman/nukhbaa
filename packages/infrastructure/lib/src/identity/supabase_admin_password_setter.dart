/// Sets an account's password through Supabase Auth's admin API (script 439).
library;

import 'dart:convert';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';

/// [AccountPasswordSetter] over GoTrue's `PUT /admin/users/{id}`, with the
/// project's secret key (`NUKHBA_SUPABASE_SERVICE_KEY`).
///
/// The password travels only in the request body: it is never put in an
/// error, a message or a log, and an upstream answer's body is never copied
/// into an error either.
final class SupabaseAdminPasswordSetter implements AccountPasswordSetter {
  /// Talks to [gotrueUri] (`https://<ref>.supabase.co/auth/v1/`).
  SupabaseAdminPasswordSetter({
    required Uri gotrueUri,
    required String serviceKey,
    required http.Client httpClient,
    Duration timeout = const Duration(seconds: 15),
  }) : _gotrue = gotrueUri,
       _key = serviceKey,
       _http = httpClient,
       _timeout = timeout;

  /// The setter for [env], or null without `NUKHBA_SUPABASE_SERVICE_KEY` or
  /// `NUKHBA_SUPABASE_PROJECT_REF`: the owner's reset is then unavailable.
  static SupabaseAdminPasswordSetter? fromEnv(
    Map<String, String> env,
    http.Client httpClient,
  ) {
    final String key = (env['NUKHBA_SUPABASE_SERVICE_KEY'] ?? '').trim();
    final String ref = (env['NUKHBA_SUPABASE_PROJECT_REF'] ?? '').trim();
    if (key.isEmpty || ref.isEmpty) {
      return null;
    }
    return SupabaseAdminPasswordSetter(
      gotrueUri: Uri.parse('https://$ref.supabase.co/auth/v1/'),
      serviceKey: key,
      httpClient: httpClient,
    );
  }

  final Uri _gotrue;
  final String _key;
  final http.Client _http;
  final Duration _timeout;

  /// The legacy service_role key is a JWT and goes in Authorization too;
  /// a secret key (sb_secret_...) only in apikey, as the gateway expects.
  Map<String, String> get _auth => <String, String>{
    'apikey': _key,
    if (_key.startsWith('eyJ')) 'authorization': 'Bearer $_key',
  };

  @override
  Future<Result<void>> setPassword(UserId target, String password) async {
    try {
      final http.Response response = await _http
          .put(
            _gotrue.resolve('admin/users/${target.value}'),
            headers: <String, String>{
              ..._auth,
              'content-type': 'application/json',
              'accept': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'password': password}),
          )
          .timeout(_timeout);
      final int status = response.statusCode;
      if (status >= 200 && status < 300) {
        return const Result.ok(null);
      }
      if (status == 404) {
        return const Result.err(
          AppError.invariant('admin.user_not_found', 'No such user'),
        );
      }
      if (status == 422) {
        return const Result.err(
          AppError.validation(
            'admin.password_rejected',
            'رفض مزوّد الدخول كلمة المرور المولَّدة. حاول مرة أخرى.',
          ),
        );
      }
      return Result.err(
        AppError.transient(
          'admin.password_reset_refused',
          'Supabase Auth refused the password change ($status)',
        ),
      );
    } on Object catch (cause) {
      return Result.err(
        AppError.transient(
          'admin.password_reset_unreachable',
          'Supabase Auth is unreachable',
          // The type only: nothing from the request may travel in a cause.
          cause.runtimeType.toString(),
        ),
      );
    }
  }
}
