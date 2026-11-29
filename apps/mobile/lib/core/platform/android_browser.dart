/// Whether this build runs in an Android browser: the web build opened on an
/// Android phone, where the Google Play app is the better way to play. Always
/// false off the web, so the native Android app never sees the offer.
library;

export 'android_browser_stub.dart'
    if (dart.library.js_interop) 'android_browser_web.dart';
