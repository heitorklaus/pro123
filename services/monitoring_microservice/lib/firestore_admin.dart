import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;

/// Documento lido do Firestore (id + campos já decodificados).
class FsDoc {
  final String id;
  final String path;
  final Map<String, dynamic> data;
  FsDoc(this.id, this.path, this.data);
}

/// Cliente REST do Cloud Firestore autenticado com a conta de serviço
/// (`FIREBASE_SERVICE_ACCOUNT_JSON`). Ignora as regras de segurança, por isso
/// só o backend acessa as coleções sensíveis (ex.: `monitoring_credentials`).
class FirestoreAdmin {
  static const String projectId = 'mavis-crm-80885';
  static const String _root =
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  static String? _token;
  static DateTime? _tokenExpiry;

  static Map<String, dynamic> _serviceAccount() {
    final raw = (Platform.environment['FIREBASE_SERVICE_ACCOUNT_JSON'] ?? '').trim();
    if (raw.isEmpty) {
      throw StateError('Variavel FIREBASE_SERVICE_ACCOUNT_JSON nao configurada.');
    }
    // Nunca repassar a exceção original: ela inclui o conteúdo (segredo) da variável.
    try {
      final sa = jsonDecode(raw);
      if (sa is Map<String, dynamic> && sa['client_email'] != null && sa['private_key'] != null) {
        return sa;
      }
    } catch (_) {}
    throw StateError(
        'FIREBASE_SERVICE_ACCOUNT_JSON invalida: deve ser o JSON da conta de servico do Firebase '
        '(com client_email e private_key).');
  }

  static bool get isConfigured {
    try {
      _serviceAccount();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> _accessToken() async {
    if (_token != null && _tokenExpiry != null && DateTime.now().isBefore(_tokenExpiry!)) {
      return _token!;
    }
    final sa = _serviceAccount();
    final now = DateTime.now().toUtc();
    final jwt = JWT({
      'iss': sa['client_email'].toString(),
      'scope': 'https://www.googleapis.com/auth/datastore',
      'aud': 'https://oauth2.googleapis.com/token',
      'iat': now.millisecondsSinceEpoch ~/ 1000,
      'exp': now.add(const Duration(minutes: 55)).millisecondsSinceEpoch ~/ 1000,
    });
    final signed = jwt.sign(
      RSAPrivateKey(sa['private_key'].toString().replaceAll(r'\n', '\n')),
      algorithm: JWTAlgorithm.RS256,
    );
    final resp = await http.post(
      Uri.parse('https://oauth2.googleapis.com/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion': signed,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('Falha OAuth2 Firebase: ${resp.body}');
    }
    _token = (jsonDecode(resp.body) as Map)['access_token'].toString();
    _tokenExpiry = DateTime.now().add(const Duration(minutes: 50));
    return _token!;
  }

  static Future<Map<String, String>> _headers() async => {
        'Authorization': 'Bearer ${await _accessToken()}',
        'Content-Type': 'application/json',
      };

  static String newId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rnd = Random.secure();
    return List.generate(20, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  /// Lê um documento. Retorna null se não existir.
  static Future<Map<String, dynamic>?> get(String path) async {
    final resp = await http.get(Uri.parse('$_root/$path'), headers: await _headers());
    if (resp.statusCode == 404) return null;
    _check(resp, 'get $path');
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    return decodeFields(json['fields'] as Map<String, dynamic>? ?? {});
  }

  /// Cria/atualiza um documento. Com [merge] = true só os campos informados
  /// são alterados (os demais, como `clientId`, são preservados).
  static Future<void> set(String path, Map<String, dynamic> data, {bool merge = true}) async {
    var url = '$_root/$path';
    if (merge && data.isNotEmpty) {
      final mask = data.keys
          .map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(_quoteField(k))}')
          .join('&');
      url = '$url?$mask';
    }
    final resp = await http.patch(
      Uri.parse(url),
      headers: await _headers(),
      body: jsonEncode({'fields': encodeFields(data)}),
    );
    _check(resp, 'set $path');
  }

  static Future<void> delete(String path) async {
    final resp = await http.delete(Uri.parse('$_root/$path'), headers: await _headers());
    if (resp.statusCode == 404) return;
    _check(resp, 'delete $path');
  }

  /// Lista todos os documentos de uma coleção (com paginação).
  static Future<List<FsDoc>> list(String collectionPath) async {
    final result = <FsDoc>[];
    String? pageToken;
    do {
      final q = pageToken == null ? '' : '&pageToken=$pageToken';
      final resp = await http.get(
        Uri.parse('$_root/$collectionPath?pageSize=300$q'),
        headers: await _headers(),
      );
      if (resp.statusCode == 404) break;
      _check(resp, 'list $collectionPath');
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      for (final d in (json['documents'] as List? ?? const [])) {
        result.add(_toDoc(d as Map<String, dynamic>));
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return result;
  }

  /// Consulta simples `where field == value` numa coleção de primeiro nível.
  static Future<List<FsDoc>> where(String collection, String field, dynamic value) async {
    final resp = await http.post(
      Uri.parse('$_root:runQuery'),
      headers: await _headers(),
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': collection}
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': field},
              'op': 'EQUAL',
              'value': encodeValue(value),
            }
          },
        }
      }),
    );
    _check(resp, 'query $collection');
    final rows = jsonDecode(resp.body) as List;
    return rows
        .whereType<Map>()
        .where((r) => r['document'] != null)
        .map((r) => _toDoc(Map<String, dynamic>.from(r['document'] as Map)))
        .toList();
  }

  static FsDoc _toDoc(Map<String, dynamic> d) {
    final name = d['name'].toString();
    final path = name.split('/documents/').last;
    return FsDoc(
      path.split('/').last,
      path,
      decodeFields(d['fields'] as Map<String, dynamic>? ?? {}),
    );
  }

  static String _quoteField(String k) =>
      RegExp(r'^[A-Za-z_][A-Za-z_0-9]*$').hasMatch(k) ? k : '`$k`';

  static void _check(http.Response resp, String op) {
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('Firestore $op falhou (${resp.statusCode}): ${resp.body}');
    }
  }

  // ───── Codificação de valores ─────

  static Map<String, dynamic> encodeFields(Map<String, dynamic> data) =>
      data.map((k, v) => MapEntry(k, encodeValue(v)));

  static Map<String, dynamic> encodeValue(dynamic v) {
    if (v == null) return {'nullValue': null};
    if (v is bool) return {'booleanValue': v};
    if (v is int) return {'integerValue': v.toString()};
    if (v is double) {
      if (v.isNaN || v.isInfinite) return {'nullValue': null};
      return {'doubleValue': v};
    }
    if (v is DateTime) return {'timestampValue': v.toUtc().toIso8601String()};
    if (v is String) return {'stringValue': v};
    if (v is Map) {
      return {
        'mapValue': {'fields': encodeFields(Map<String, dynamic>.from(v))}
      };
    }
    if (v is Iterable) {
      return {
        'arrayValue': {'values': v.map(encodeValue).toList()}
      };
    }
    return {'stringValue': v.toString()};
  }

  static Map<String, dynamic> decodeFields(Map<String, dynamic> fields) =>
      fields.map((k, v) => MapEntry(k, decodeValue(v as Map<String, dynamic>)));

  static dynamic decodeValue(Map<String, dynamic> v) {
    if (v.containsKey('stringValue')) return v['stringValue'];
    if (v.containsKey('integerValue')) return int.tryParse(v['integerValue'].toString());
    if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
    if (v.containsKey('booleanValue')) return v['booleanValue'];
    if (v.containsKey('timestampValue')) return DateTime.tryParse(v['timestampValue'].toString());
    if (v.containsKey('mapValue')) {
      return decodeFields(
          Map<String, dynamic>.from((v['mapValue'] as Map)['fields'] as Map? ?? {}));
    }
    if (v.containsKey('arrayValue')) {
      final values = (v['arrayValue'] as Map)['values'] as List? ?? const [];
      return values.map((e) => decodeValue(Map<String, dynamic>.from(e as Map))).toList();
    }
    return null;
  }
}
