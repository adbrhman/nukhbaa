/// Whether the Google Play app [appId] is installed on this device, asked of
/// the browser. Always false off the web (the native app has no banner to
/// hide), and false whenever the browser cannot or will not say.
library;

export 'installed_play_app_stub.dart'
    if (dart.library.js_interop) 'installed_play_app_web.dart';
