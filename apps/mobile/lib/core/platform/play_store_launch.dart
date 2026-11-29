/// Opens the Google Play app straight on this app's page. It never opens a
/// browser tab: on an Android browser the page hands over to the Play app, and
/// everywhere else (the native app, tests) it does nothing.
library;

export 'play_store_launch_stub.dart'
    if (dart.library.js_interop) 'play_store_launch_web.dart';
