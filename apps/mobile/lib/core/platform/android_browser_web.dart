import 'dart:js_interop';

@JS('navigator.userAgent')
external String get _userAgent;

/// The page was opened in a browser on an Android device.
bool get isAndroidBrowser => _userAgent.contains('Android');
