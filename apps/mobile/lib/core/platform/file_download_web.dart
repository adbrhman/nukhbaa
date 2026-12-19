import 'dart:js_interop';
import 'dart:typed_data';

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external _Blob(JSArray<JSAny> parts, _BlobOptions options);
}

@JS()
@anonymous
extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({String type});
}

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

@JS('document.createElement')
external _Anchor _createElement(String tag);

@JS('URL.createObjectURL')
external String _createObjectUrl(JSObject blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

/// Saves [bytes] as the file [name] through the browser's own download, the
/// way out when the share sheet refuses (a tap too old for the browser, or no
/// file sharing). True when the download was started; never a throw.
bool saveFileInBrowser(Uint8List bytes, String name, String mimeType) {
  try {
    final blob = _Blob(<JSAny>[bytes.toJS].toJS, _BlobOptions(type: mimeType));
    final url = _createObjectUrl(blob);
    final anchor = _createElement('a')
      ..href = url
      ..download = name;
    anchor.click();
    _revokeObjectUrl(url);
    return true;
  } on Object {
    return false;
  }
}
