import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// Criptografia AES-256-GCM das senhas dos portais dos inversores.
/// A chave fica só na variável de ambiente `MONITORING_ENCRYPTION_KEY`
/// (32 bytes em base64). Sem ela o serviço se recusa a salvar credenciais.
class CryptoBox {
  static final _algo = AesGcm.with256bits();
  static const _prefix = 'v1:';

  static SecretKey _key() {
    final raw = (Platform.environment['MONITORING_ENCRYPTION_KEY'] ?? '').trim();
    if (raw.isEmpty) {
      throw StateError('Variavel MONITORING_ENCRYPTION_KEY nao configurada.');
    }
    List<int> bytes;
    try {
      bytes = base64Decode(raw);
    } catch (_) {
      // Não repassar a exceção: ela traria o conteúdo da chave para o log.
      throw StateError('MONITORING_ENCRYPTION_KEY invalida: nao e base64.');
    }
    if (bytes.length != 32) {
      throw StateError('MONITORING_ENCRYPTION_KEY deve ter 32 bytes em base64.');
    }
    return SecretKey(bytes);
  }

  static bool get isConfigured {
    try {
      _key();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> encrypt(String plain) async {
    final box = await _algo.encrypt(
      utf8.encode(plain),
      secretKey: _key(),
      nonce: _algo.newNonce(),
    );
    return _prefix + base64Encode(box.concatenation());
  }

  static Future<String> decrypt(String encoded) async {
    if (!encoded.startsWith(_prefix)) {
      throw StateError('Formato de credencial desconhecido.');
    }
    final box = SecretBox.fromConcatenation(
      base64Decode(encoded.substring(_prefix.length)),
      nonceLength: _algo.nonceLength,
      macLength: _algo.macAlgorithm.macLength,
    );
    final plain = await _algo.decrypt(box, secretKey: _key());
    return utf8.decode(plain);
  }
}
