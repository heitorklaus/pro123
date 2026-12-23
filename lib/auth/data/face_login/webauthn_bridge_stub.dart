/// Fora da web não há WebAuthn: o app usa a biometria do aparelho.
class WebAuthnBridge {
  static bool get isWeb => false;

  static Future<bool> isAvailable() async => false;

  static Future<String> register(String optionsJson) =>
      throw UnsupportedError('WebAuthn só no navegador');

  static Future<String> authenticate(String optionsJson) =>
      throw UnsupportedError('WebAuthn só no navegador');
}
