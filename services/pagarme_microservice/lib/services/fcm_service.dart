import 'dart:convert';
import 'dart:io';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;

/// Serviço backend para disparo de Push Notifications reais via Firebase Cloud Messaging (FCM HTTP v1)
/// usando a variável de ambiente `FIREBASE_SERVICE_ACCOUNT_JSON`.
class FcmService {
  static const String _projectId = 'mavis-crm-80885';
  static String? _cachedAccessToken;
  static DateTime? _cachedTokenExpiry;

  static Map<String, dynamic> _requireServiceAccount() {
    final raw =
        (Platform.environment['FIREBASE_SERVICE_ACCOUNT_JSON'] ?? '').trim();
    if (raw.isEmpty) {
      throw Exception(
        'Variável FIREBASE_SERVICE_ACCOUNT_JSON não configurada no servidor.',
      );
    }
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<String> _getAccessToken() async {
    if (_cachedAccessToken != null &&
        _cachedTokenExpiry != null &&
        DateTime.now().isBefore(_cachedTokenExpiry!)) {
      return _cachedAccessToken!;
    }

    final sa = _requireServiceAccount();
    final clientEmail = (sa['client_email'] ?? '').toString();
    final privateKeyPem =
        (sa['private_key'] ?? '').toString().replaceAll(r'\n', '\n');

    final now = DateTime.now().toUtc();
    final jwt = JWT(
      {
        'iss': clientEmail,
        'scope':
            'https://www.googleapis.com/auth/firebase.messaging https://www.googleapis.com/auth/datastore',
        'aud': 'https://oauth2.googleapis.com/token',
        'iat': now.millisecondsSinceEpoch ~/ 1000,
        'exp':
            now.add(const Duration(minutes: 55)).millisecondsSinceEpoch ~/ 1000,
      },
    );

    final signed = jwt.sign(
      RSAPrivateKey(privateKeyPem),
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

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Falha OAuth2 Firebase: ${resp.body}');
    }

    _cachedAccessToken = data['access_token'].toString();
    _cachedTokenExpiry = DateTime.now().add(const Duration(minutes: 50));
    return _cachedAccessToken!;
  }

  static String? _strField(Map<String, dynamic> fields, String key) {
    final f = fields[key];
    if (f is Map && f['stringValue'] != null) {
      return f['stringValue'].toString();
    }
    return null;
  }

  static List<String> _arrStringField(Map<String, dynamic> fields, String key) {
    final f = fields[key];
    if (f is Map && f['arrayValue'] is Map) {
      final values = (f['arrayValue'] as Map)['values'];
      if (values is List) {
        return values
            .whereType<Map>()
            .map((v) => v['stringValue']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }
    return const [];
  }

  static Future<Map<String, dynamic>> sendCampaignPush({
    required String campaignId,
    required String pushTitle,
    required String pushBody,
    required String audience,
    List<String> targetUserIds = const [],
  }) async {
    final accessToken = await _getAccessToken();
    const base =
        'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents';

    // Busca TODOS os usuários (paginado, 300 por página).
    final docs = <dynamic>[];
    String? pageToken;
    do {
      final usersResp = await http.get(
        Uri.parse(
          '$base/users?pageSize=300${pageToken != null ? '&pageToken=${Uri.encodeQueryComponent(pageToken)}' : ''}',
        ),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (usersResp.statusCode < 200 || usersResp.statusCode >= 300) {
        throw Exception('Erro ao listar usuários Firestore: ${usersResp.body}');
      }
      final usersJson = jsonDecode(usersResp.body) as Map<String, dynamic>;
      docs.addAll((usersJson['documents'] as List?) ?? const []);
      final next = (usersJson['nextPageToken'] ?? '').toString();
      pageToken = next.isEmpty ? null : next;
    } while (pageToken != null);

    final tokens = <String>{};
    final tokenOwner = <String, String>{}; // token -> caminho do doc do usuário
    final normAudience = audience.trim().toLowerCase();

    for (final rawDoc in docs) {
      if (rawDoc is! Map) continue;
      final fullName = (rawDoc['name'] ?? '').toString();
      final uid = fullName.split('/').last;
      final fields = (rawDoc['fields'] as Map?)?.cast<String, dynamic>() ?? {};

      final tier =
          (_strField(fields, 'aiPlanTier') ?? 'premium').trim().toLowerCase();
      final subStatus =
          (_strField(fields, 'subscriptionStatus') ?? '').trim().toLowerCase();

      bool matches = false;
      switch (normAudience) {
        case 'all':
          matches = true;
          break;
        case 'paid':
          matches = subStatus == 'active';
          break;
        case 'trial':
          matches = subStatus == 'trial' || subStatus.isEmpty;
          break;
        case 'diamond':
          matches = tier == 'diamond';
          break;
        case 'gold':
          matches = tier == 'gold';
          break;
        case 'premium':
          matches = tier == 'premium' || tier.isEmpty;
          break;
        case 'specific':
          matches = targetUserIds.contains(uid);
          break;
        default:
          matches = true;
      }

      if (!matches) continue;
      for (final t in _arrStringField(fields, 'fcmTokens')) {
        tokens.add(t);
        tokenOwner[t] = fullName;
      }
    }

    int sentCount = 0;
    int failedCount = 0;
    int removedCount = 0;
    String? lastError;
    final deadByDoc = <String, List<String>>{};

    Future<void> sendOne(String token) async {
      final fcmResp = await http.post(
        Uri.parse(
          'https://fcm.googleapis.com/v1/projects/$_projectId/messages:send',
        ),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'message': {
            'token': token,
            'notification': {
              'title': pushTitle,
              'body': pushBody,
            },
            'data': {
              'type': 'promo_campaign',
              'campaignId': campaignId,
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            },
            'android': {
              'priority': 'HIGH',
              'notification': {
                'sound': 'default',
              },
            },
            'apns': {
              'payload': {
                'aps': {'sound': 'default'},
              },
            },
          },
        }),
      );

      if (fcmResp.statusCode >= 200 && fcmResp.statusCode < 300) {
        sentCount++;
      } else {
        failedCount++;
        lastError = fcmResp.body;
        // Token morto (app desinstalado, aparelho trocado...): remove do usuário.
        final dead = fcmResp.statusCode == 404 ||
            fcmResp.body.contains('UNREGISTERED') ||
            (fcmResp.statusCode == 400 &&
                fcmResp.body.contains('registration token'));
        final owner = tokenOwner[token];
        if (dead && owner != null) {
          deadByDoc.putIfAbsent(owner, () => []).add(token);
        }
      }
    }

    // Envia em lotes de 20 em paralelo.
    final list = tokens.toList();
    for (var i = 0; i < list.length; i += 20) {
      await Future.wait(
        list.skip(i).take(20).map((t) => sendOne(t).catchError((Object e) {
              failedCount++;
              lastError = e.toString();
            })),
      );
    }

    for (final entry in deadByDoc.entries) {
      try {
        final r = await http.post(
          Uri.parse('$base:commit'),
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'writes': [
              {
                'transform': {
                  'document': entry.key,
                  'fieldTransforms': [
                    {
                      'fieldPath': 'fcmTokens',
                      'removeAllFromArray': {
                        'values': [
                          for (final t in entry.value) {'stringValue': t},
                        ],
                      },
                    },
                  ],
                },
              },
            ],
          }),
        );
        if (r.statusCode >= 200 && r.statusCode < 300) {
          removedCount += entry.value.length;
        }
      } catch (_) {}
    }

    return {
      'success': true,
      'usersScanned': docs.length,
      'tokensFound': tokens.length,
      'sentCount': sentCount,
      'failedCount': failedCount,
      'removedDeadTokens': removedCount,
      if (lastError != null) 'lastError': lastError,
    };
  }
}
