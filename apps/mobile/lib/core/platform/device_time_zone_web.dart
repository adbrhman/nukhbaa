import 'dart:js_interop';

extension type _Options._(JSObject _) implements JSObject {
  external JSString? get timeZone;
}

extension type _Format._(JSObject _) implements JSObject {
  external _Options resolvedOptions();
}

@JS('Intl.DateTimeFormat')
external _Format _dateTimeFormat();

/// The device's IANA time zone, such as "Asia/Riyadh", or null when the browser
/// does not say.
String? readDeviceTimeZone() {
  try {
    return _dateTimeFormat().resolvedOptions().timeZone?.toDart;
  } on Object {
    return null;
  }
}
