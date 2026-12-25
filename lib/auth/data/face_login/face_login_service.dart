import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'webauthn_bridge.dart';

/// Login por rosto do TAOS CRM.
///
/// • Web (notebook): passkey (WebAuthn) — Windows Hello, Face ID, Touch ID.
/// • App (Android / iOS / Windows): Face ID ou biometria do aparelho libera
///   uma chave guardada com segurança no aparelho.
///
/// Nos dois casos o servidor taos-passkey confere e devolve um "custom token"
/// do Firebase. A senha e o Google continuam funcionando normalmente.
class FaceLoginService {
  FaceLoginService._();

  /// Endereço do serviço taos-passkey (Easypanel). Pode ser trocado no build:
  /// --dart-define=PASSKEY_API_URL=https://...
  static const String apiUrl = String.fromEnvironment(
    'PASSKEY_API_URL',
    defaultValue: 'https://mavis-ia-taos-passkey.fpcvyb.easypanel.host',
  );

  static const _kDeviceId = 'taos_face_device_id';
  static const _kDeviceSecret = 'taos_face_device_secret';
  static const _kDeviceEmail = 'taos_face_device_email';
  static const _kWebEnrolled = 'taos_face_web_enrolled_uids';
  static const _kDismissed = 'taos_face_offer_dismissed_uids';

  static const _secure = FlutterSecureStorage();
  static final _localAuth = LocalAuthentication();

  static bool get _isWeb => kIsWeb;

  // ───────────────────────── disponibilidade ─────────────────────────

  static bool? _online;
  static DateTime? _onlineCheckedAt;

  /// O servidor taos-passkey está no ar? Guarda só a resposta positiva, por 2 minutos:
  /// uma falha passageira não pode esconder o login por rosto.
  static Future<bool> isServiceOnline() async {
    final now = DateTime.now();
    if (_online == true &&
        _onlineCheckedAt != null &&
        now.difference(_onlineCheckedAt!) < const Duration(minutes: 2)) {
      return true;
    }
    try {
      final r = await http
          .get(Uri.parse('$apiUrl/health'))
          .timeout(const Duration(seconds: 6));
      _online = r.statusCode == 200 && r.body.contains('taos-passkey');
    } catch (_) {
      _online = false;
    }
    _onlineCheckedAt = now;
    return _online!;
  }

  /// O aparelho tem rosto / digital / Windows Hello para usar?
  static Future<bool> isSupportedHere() async {
    if (_isWeb) return WebAuthnBridge.isAvailable();
    try {
      return await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Mostrar o botão "Entrar com rosto" na tela de login?
  /// Na web o aparelho guarda a passkey, então basta suportar.
  /// No app, só se este aparelho já foi ativado.
  static Future<bool> canLoginHere() async {
    if (!await isSupportedHere()) return false;
    if (!await isServiceOnline()) return false;
    if (_isWeb) return true;
    return (await _secure.read(key: _kDeviceId)) != null;
  }

  /// E-mail da conta ativada neste aparelho (app).
  static Future<String?> enrolledEmailHere() async {
    if (_isWeb) return null;
    try {
      return await _secure.read(key: _kDeviceEmail);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isEnrolledHere(String uid) async {
    if (_isWeb) {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_kWebEnrolled) ?? const []).contains(uid);
    }
    return (await _secure.read(key: _kDeviceId)) != null;
  }

  /// Depois do login: vale oferecer "Ativar login por rosto"?
  static Future<bool> shouldOfferEnroll(String uid) async {
    if (!await isSupportedHere()) return false;
    if (await isEnrolledHere(uid)) return false;
    if (!await isServiceOnline()) return false;
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getStringList(_kDismissed) ?? const []).contains(uid);
  }

  static Future<void> dismissOffer(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final list = {
      ...(prefs.getStringList(_kDismissed) ?? const <String>[]),
      uid
    };
    await prefs.setStringList(_kDismissed, list.toList());
  }

  // ───────────────────────── cadastro ─────────────────────────

  /// Ativa o login por rosto neste aparelho para o usuário logado.
  static Future<void> enrollHere({String? deviceName}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Faça login primeiro.');
    final idToken = await user.getIdToken();
    final name = deviceName ?? _defaultDeviceName();

    if (_isWeb) {
      final start = await _post(
          '/passkey/register/options', {'deviceName': name},
          idToken: idToken);
      final response =
          await WebAuthnBridge.register(jsonEncode(start['options']));
      await _post(
        '/passkey/register/verify',
        {'challengeId': start['challengeId'], 'response': jsonDecode(response)},
        idToken: idToken,
      );
      final prefs = await SharedPreferences.getInstance();
      final list = {
        ...(prefs.getStringList(_kWebEnrolled) ?? const <String>[]),
        user.uid
      };
      await prefs.setStringList(_kWebEnrolled, list.toList());
      return;
    }

    final ok =
        await _askBiometric('Confirme seu rosto para ativar o login rápido');
    if (!ok) throw Exception('Confirmação cancelada.');
    final res = await _post(
      '/device/enroll',
      {'deviceName': name, 'platform': defaultTargetPlatform.name},
      idToken: idToken,
    );
    await _secure.write(key: _kDeviceId, value: res['deviceId'] as String);
    await _secure.write(key: _kDeviceSecret, value: res['secret'] as String);
    await _secure.write(key: _kDeviceEmail, value: user.email ?? '');
  }

  // ───────────────────────── login ─────────────────────────

  /// Pede o rosto e devolve o custom token do Firebase.
  static Future<String> obtainLoginToken() async {
    if (_isWeb) {
      final start = await _post('/passkey/login/options', const {});
      final response =
          await WebAuthnBridge.authenticate(jsonEncode(start['options']));
      final res = await _post('/passkey/login/verify', {
        'challengeId': start['challengeId'],
        'response': jsonDecode(response),
      });
      return res['token'] as String;
    }

    final deviceId = await _secure.read(key: _kDeviceId);
    final secret = await _secure.read(key: _kDeviceSecret);
    if (deviceId == null || secret == null) {
      throw Exception('Login por rosto não está ativado neste aparelho.');
    }
    final ok = await _askBiometric('Entre no TAOS CRM com seu rosto');
    if (!ok) throw Exception('Confirmação cancelada.');
    try {
      final res = await _post(
          '/device/login', {'deviceId': deviceId, 'secret': secret});
      return res['token'] as String;
    } on FaceLoginHttpError catch (e) {
      // Chave revogada no servidor: limpa o aparelho.
      if (e.status == 401) await _clearDevice();
      rethrow;
    }
  }

  // ───────────────────────── desativar ─────────────────────────

  /// Desativa neste aparelho (e remove no servidor, se estiver logado).
  static Future<void> disableHere() async {
    final user = FirebaseAuth.instance.currentUser;
    if (_isWeb) {
      if (user == null) return;
      final prefs = await SharedPreferences.getInstance();
      final list = (prefs.getStringList(_kWebEnrolled) ?? const <String>[])
          .where((e) => e != user.uid)
          .toList();
      await prefs.setStringList(_kWebEnrolled, list);
      // As passkeys deste domínio ficam listadas em "Aparelhos com login por
      // rosto" para remover lá (a web não sabe qual é a deste aparelho).
      return;
    }
    final deviceId = await _secure.read(key: _kDeviceId);
    if (deviceId != null && user != null) {
      try {
        await _post('/mine/remove', {'kind': 'device', 'id': deviceId},
            idToken: await user.getIdToken());
      } catch (_) {}
    }
    await _clearDevice();
  }

  /// Lista os aparelhos com login por rosto do usuário logado.
  static Future<List<FaceLoginItem>> listMine() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const [];
    final res = await _get('/mine', idToken: await user.getIdToken());
    final out = <FaceLoginItem>[];
    for (final p in (res['passkeys'] as List? ?? const [])) {
      out.add(FaceLoginItem.fromJson(p as Map<String, dynamic>, 'passkey'));
    }
    for (final d in (res['devices'] as List? ?? const [])) {
      out.add(FaceLoginItem.fromJson(d as Map<String, dynamic>, 'device'));
    }
    return out;
  }

  static Future<void> removeItem(FaceLoginItem item) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await _post('/mine/remove', {'kind': item.kind, 'id': item.id},
        idToken: await user.getIdToken());
    if (!_isWeb && item.kind == 'device') {
      final mine = await _secure.read(key: _kDeviceId);
      if (mine == item.id) await _clearDevice();
    }
  }

  // ───────────────────────── internos ─────────────────────────

  static Future<void> _clearDevice() async {
    await _secure.delete(key: _kDeviceId);
    await _secure.delete(key: _kDeviceSecret);
    await _secure.delete(key: _kDeviceEmail);
  }

  static Future<bool> _askBiometric(String reason) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      throw Exception('Biometria indisponível: $e');
    }
  }

  static String _defaultDeviceName() {
    if (_isWeb) return 'Navegador (notebook/computador)';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'iPhone / iPad';
      case TargetPlatform.android:
        return 'Celular Android';
      case TargetPlatform.windows:
        return 'Computador Windows';
      default:
        return 'Este aparelho';
    }
  }

  static const _offlineMsg =
      'O serviço de login por rosto está fora do ar. Entre com a senha por enquanto.';

  static Future<http.Response> _send(
      Future<http.Response> Function() call) async {
    try {
      return await call();
    } catch (_) {
      _online = false;
      _onlineCheckedAt = DateTime.now();
      throw FaceLoginHttpError(0, _offlineMsg);
    }
  }

  static Future<Map<String, dynamic>> _post(
      String path, Map<String, dynamic> body,
      {String? idToken}) async {
    final r = await _send(() => http
        .post(
          Uri.parse('$apiUrl$path'),
          headers: {
            'Content-Type': 'application/json',
            if (idToken != null) 'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25)));
    return _decode(r);
  }

  static Future<Map<String, dynamic>> _get(String path,
      {String? idToken}) async {
    final r = await _send(() => http.get(
          Uri.parse('$apiUrl$path'),
          headers: {if (idToken != null) 'Authorization': 'Bearer $idToken'},
        ).timeout(const Duration(seconds: 25)));
    return _decode(r);
  }

  static Map<String, dynamic> _decode(http.Response r) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      data = {};
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    if (r.statusCode == 404 && data['error'] == null) {
      throw FaceLoginHttpError(404, _offlineMsg);
    }
    throw FaceLoginHttpError(
      r.statusCode,
      (data['error'] as String?) ??
          'Serviço de login por rosto indisponível (${r.statusCode}).',
    );
  }
}

class FaceLoginHttpError implements Exception {
  final int status;
  final String message;
  FaceLoginHttpError(this.status, this.message);
  @override
  String toString() => message;
}

class FaceLoginItem {
  final String id;
  final String kind; // passkey | device
  final String deviceName;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;

  FaceLoginItem({
    required this.id,
    required this.kind,
    required this.deviceName,
    this.createdAt,
    this.lastUsedAt,
  });

  factory FaceLoginItem.fromJson(Map<String, dynamic> j, String kind) =>
      FaceLoginItem(
        id: j['id'] as String,
        kind: kind,
        deviceName: (j['deviceName'] as String?) ?? 'Aparelho',
        createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? ''),
        lastUsedAt: DateTime.tryParse((j['lastUsedAt'] as String?) ?? ''),
      );
}
