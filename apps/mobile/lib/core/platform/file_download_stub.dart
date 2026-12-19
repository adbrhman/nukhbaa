import 'dart:typed_data';

/// Off the web there is no browser to save into; the share sheet is the way.
bool saveFileInBrowser(Uint8List bytes, String name, String mimeType) => false;
