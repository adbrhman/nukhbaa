/// The web half of "Continue with Google" (NKgac02): the page leaves for
/// Google's account chooser and comes back with an ID token, so the app draws
/// its own button, the same one as on Android.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import 'google_web_redirect_stub.dart'
    if (dart.library.js_interop) 'google_web_redirect_web.dart';

export 'google_web_redirect_stub.dart'
    if (dart.library.js_interop) 'google_web_redirect_web.dart'
    show captureGoogleReturn;

/// What the page came back from Google with: the ID token, and the raw nonce
/// whose SHA-256 Google put inside it.
typedef GoogleReturn = ({String idToken, String nonce});

/// The redirect, behind a seam for tests.
abstract interface class GoogleWebRedirect {
  /// Leaves the page for Google. `Err` when it cannot.
  Future<Result<void>> start();

  /// What this page load came back with, once; null otherwise.
  GoogleReturn? take();
}

/// Null outside the web build.
final googleWebRedirectProvider = Provider<GoogleWebRedirect?>(
  (ref) => createGoogleWebRedirect(),
);
