import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared/shared.dart';

import 'google_id_token_source.dart';
import 'google_redirect.dart';
import 'google_web_redirect.dart';

@JS('localStorage.getItem')
external String? _getItem(String key);

@JS('localStorage.setItem')
external void _setItem(String key, String value);

@JS('localStorage.removeItem')
external void _removeItem(String key);

@JS('location.assign')
external void _assign(String url);

@JS('history.replaceState')
external void _replaceState(JSAny? state, String title, String url);

@JS('document.baseURI')
external String get _baseUri;

@JS('crypto.subtle.digest')
external JSPromise<JSArrayBuffer> _digest(String algorithm, JSUint8Array data);

/// What must survive the trip to Google and back.
const String _key = 'nukhba.google_redirect';

GoogleReturn? _returned;

GoogleWebRedirect? createGoogleWebRedirect() => _BrowserGoogleRedirect();

/// The app's own page without query or fragment: the registered redirect URI.
Uri _appPage() {
  final Uri base = Uri.parse(_baseUri);
  return Uri.parse('${base.origin}${base.path}');
}

/// Reads Google's answer and takes it off the address bar, before the app
/// (and its router) starts. The query the player left with is put back.
void captureGoogleReturn() {
  try {
    final String? raw = _getItem(_key);
    if (raw == null) return;
    final Map<String, Object?> pending =
        jsonDecode(raw) as Map<String, Object?>;
    final String state = pending['state']! as String;
    final String fragment = Uri.base.fragment;
    if (!fragment.contains('state=$state')) return;
    _removeItem(_key);
    final String query = pending['query']! as String;
    final Uri page = _appPage();
    _replaceState(null, '', query.isEmpty ? '$page' : '$page?$query');
    final String? token = googleIdTokenFrom(fragment, state: state);
    if (token != null) {
      _returned = (idToken: token, nonce: pending['nonce']! as String);
    }
  } on Object {
    // Storage refused or unreadable: the form shows as usual.
  }
}

/// 24 random bytes, safe inside a URL.
String _random() {
  final Random random = Random.secure();
  return base64Url.encode(List<int>.generate(24, (_) => random.nextInt(256)));
}

final class _BrowserGoogleRedirect implements GoogleWebRedirect {
  @override
  Future<Result<void>> start() async {
    try {
      final String nonce = _random();
      final String state = _random();
      // Google gets the hash, Supabase the raw value, which it hashes itself.
      final ByteBuffer digest = (await _digest(
        'SHA-256',
        utf8.encode(nonce).toJS,
      ).toDart).toDart;
      final String hashed = digest
          .asUint8List()
          .map((int byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      _setItem(
        _key,
        jsonEncode(<String, String>{
          'state': state,
          'nonce': nonce,
          'query': Uri.base.query,
        }),
      );
      _assign(
        googleAuthorizeUri(
          clientId: googleServerClientId,
          redirectUri: _appPage(),
          hashedNonce: hashed,
          state: state,
        ).toString(),
      );
      return const Result<void>.ok(null);
    } on Object catch (cause) {
      return Result<void>.err(
        AppError.transient(
          'auth.google_failed',
          'تعذّر الدخول بحساب Google. حاول مرة أخرى.',
          cause,
        ),
      );
    }
  }

  @override
  GoogleReturn? take() {
    final GoogleReturn? returned = _returned;
    _returned = null;
    return returned;
  }
}
