/// The device's time zone, from the browser on the web build. Off the web
/// there is no browser, so it is unknown.
library;

export 'device_time_zone_stub.dart'
    if (dart.library.js_interop) 'device_time_zone_web.dart';
