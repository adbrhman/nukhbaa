/// The web half of "Continue with Google" (NKgsw01). A browser cannot open
/// the account picker from code: the sign-in starts from Google's own
/// rendered button, and the ID token arrives on a stream.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import 'google_web_button_stub.dart'
    if (dart.library.js_interop) 'google_web_button_web.dart';

/// Google's own button, behind a seam for tests.
abstract interface class GoogleWebButton {
  /// An ID token for every account chosen with the button, or why it failed.
  Stream<Result<String>> get idTokens;

  /// Loads Google's script. [build] is used only after it succeeds.
  Future<Result<void>> prepare();

  /// The button itself, [width] wide.
  Widget build(double width);
}

/// Null outside the web build.
final googleWebButtonProvider = Provider<GoogleWebButton?>(
  (ref) => createGoogleWebButton(),
);
