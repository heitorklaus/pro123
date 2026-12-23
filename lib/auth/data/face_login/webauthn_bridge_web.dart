import 'dart:js_interop';

@JS('taosPasskey.isAvailable')
external JSPromise<JSBoolean> _isAvailable();

@JS('taosPasskey.register')
external JSPromise<JSString> _register(JSString optionsJson);

@JS('taosPasskey.authenticate')
external JSPromise<JSString> _authenticate(JSString optionsJson);

@JS('taosPasskey')
external JSObject? get _bridge;

/// Ponte com web/passkey.js (WebAuthn do navegador).
class WebAuthnBridge {
  static bool get isWeb => true;

  static Future<bool> isAvailable() async {
    if (_bridge == null) return false;
    try {
      return (await _isAvailable().toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<String> register(String optionsJson) async =>
      (await _register(optionsJson.toJS).toDart).toDart;

  static Future<String> authenticate(String optionsJson) async =>
      (await _authenticate(optionsJson.toJS).toDart).toDart;
}
