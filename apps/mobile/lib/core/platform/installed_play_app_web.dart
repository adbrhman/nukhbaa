import 'dart:js_interop';

/// One entry of what `navigator.getInstalledRelatedApps()` answers.
extension type _RelatedApp._(JSObject _) implements JSObject {
  external String? get platform;
  external String? get id;
}

@JS('navigator')
external _Navigator get _navigator;

/// `navigator`, called as a method so the browser keeps its `this`.
extension type _Navigator._(JSObject _) implements JSObject {
  external JSPromise<JSArray<_RelatedApp>> getInstalledRelatedApps();
}

/// True when Chrome on Android says the Play app [appId] is installed. Chrome
/// answers only for an app that `manifest.json` (related_applications) and
/// `/.well-known/assetlinks.json` both tie to this site. A browser without the
/// call (Samsung Internet, Firefox), a refusal, an error or no answer within
/// four seconds all give false, so the banner then shows as it always did.
Future<bool> isPlayAppInstalled(String appId) async {
  try {
    final JSArray<_RelatedApp> apps = await _navigator
        .getInstalledRelatedApps()
        .toDart
        .timeout(const Duration(seconds: 4));
    return apps.toDart.any(
      (_RelatedApp app) => app.platform == 'play' && app.id == appId,
    );
  } on Object {
    return false;
  }
}
