import 'dart:js_interop';

@JS('window.open')
external void _windowOpen(String url, String target);

/// Opens the Google Play app on [appId]'s page from the player's tap. Android
/// browsers hand an `intent://` link with the Play package to the Play app; if
/// the Play app is missing, the browser falls back to the store web page.
/// Synchronous on purpose: a browser only opens another app from the tap itself.
void openPlayStoreApp(String appId) {
  final String web = Uri.encodeComponent(
    'https://play.google.com/store/apps/details?id=$appId',
  );
  _windowOpen(
    'intent://details?id=$appId#Intent;scheme=market;'
        'package=com.android.vending;S.browser_fallback_url=$web;end',
    '_self',
  );
}
