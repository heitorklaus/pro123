import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'adapter.dart';

/// APsystems OpenAPI (oficial, api.apsystemsema.com:9282).
/// O App Id / App Secret são liberados pela APsystems por e-mail, por conta
/// (instalador ou usuário final) e o uso pode ser cobrado por volume de
/// chamadas — por isso este conector faz o mínimo de requisições.
/// - Conta de instalador: lista todos os sistemas (/installer/api/v2/...).
/// - Usuário final: informe o SID do sistema no campo extra "sid" (/user/api/v2/...).
/// A API não informa potência instantânea, só energia.
class ApsystemsAdapter extends InverterAdapter {
  @override
  String get brand => 'apsystems';

  static String get _base => env('APSYSTEMS_BASE_URL', 'https://api.apsystemsema.com:9282');

  static String _nonce() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final appId = cred.username.trim();
    final secret = cred.password.trim();

    Future<dynamic> call(String method, String path, {Map<String, String>? query, Map? body}) async {
      final ts = DateTime.now().millisecondsSinceEpoch.toString();
      final nonce = _nonce();
      const algo = 'HmacSHA256';
      final lastSegment = path.split('/').where((s) => s.isNotEmpty).last;
      final toSign = '$ts/$nonce/$appId/$lastSegment/$method/$algo';
      final sign = base64.encode(Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(toSign)).bytes);
      final headers = {
        'X-CA-AppId': appId,
        'X-CA-Timestamp': ts,
        'X-CA-Nonce': nonce,
        'X-CA-Signature-Method': algo,
        'X-CA-Signature': sign,
        'Content-Type': 'application/json',
      };
      final uri = Uri.parse('$_base$path').replace(queryParameters: query);
      final r = await (method == 'POST'
              ? http.post(uri, headers: headers, body: jsonEncode(body ?? {}))
              : http.get(uri, headers: headers))
          .timeout(const Duration(seconds: 25));
      // Com App Id inexistente a APsystems devolve HTTP 500 (página HTML), não um código JSON.
      if (r.statusCode >= 500 && !r.body.trimLeft().startsWith('{')) {
        throw ProviderError(
            'APsystems recusou o acesso (HTTP ${r.statusCode}). Confira o App Id e o App Secret; se estiverem certos, a APsystems pode estar fora do ar.');
      }
      final j = decodeJson('APsystems', r.statusCode, r.body);
      final code = toDouble(j['code'])?.toInt() ?? -1;
      if (code == 0) return j['data'];
      if (code == 1001) return null; // sem dados
      if (code >= 2000 && code < 2005) {
        throw CredentialError('APsystems recusou as chaves (codigo $code). Confira o App Id e o App Secret.');
      }
      if (code == 2005 || (code >= 7000 && code < 8000)) {
        throw ProviderError('APsystems: limite de acesso da API atingido (codigo $code). Tente mais tarde.');
      }
      throw ProviderError('APsystems $path: codigo $code');
    }

    final singleSid = cred.extraStr('sid');
    final scope = singleSid.isEmpty ? 'installer' : 'user';

    final systems = <Map>[];
    if (singleSid.isNotEmpty) {
      final d = await call('GET', '/user/api/v2/systems/details/$singleSid');
      systems.add(d is Map ? d : {'sid': singleSid});
    } else {
      for (var page = 1; page <= 100; page++) {
        final d = await call('POST', '/installer/api/v2/systems', body: {'page': page, 'size': 50});
        final list = (d is Map ? d['systems'] as List? : null) ?? const [];
        systems.addAll(list.whereType<Map>());
        final total = d is Map ? toDouble(d['total'])?.toInt() : null;
        if (list.length < 50 || (total != null && systems.length >= total)) break;
      }
    }

    final now = DateTime.now();
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final plants = <PlantSnapshot>[];
    for (final s in systems) {
      final sid = s['sid']?.toString();
      if (sid == null || sid.isEmpty) continue;
      final light = toDouble(s['light'])?.toInt();
      final p = PlantSnapshot(
        externalId: sid,
        name: (s['name'] ?? s['username'] ?? 'Sistema $sid').toString(),
        capacityKwp: toDouble(s['capacity']),
        // 1 verde, 2 amarelo (alarme), 3 vermelho (sem rede), 4 cinza (sem dados)
        status: light == 1
            ? 'online'
            : light == 2
                ? 'alarm'
                : light == 3
                    ? 'offline'
                    : 'unknown',
      );
      try {
        final sum = await call('GET', '/$scope/api/v2/systems/summary/$sid');
        if (sum is Map) {
          p.todayKwh = toDouble(sum['today']);
          p.monthKwh = toDouble(sum['month']);
          p.totalKwh = toDouble(sum['lifetime']);
        }
        final days = await call('GET', '/$scope/api/v2/systems/energy/$sid',
            query: {'energy_level': 'daily', 'date_range': month});
        if (days is List) {
          for (var i = 0; i < days.length && i < now.day; i++) {
            final kwh = toDouble(days[i]);
            if (kwh != null) p.daily.add(DailyPoint(DateTime(now.year, now.month, i + 1), kwh));
          }
        }
        p.lastUpdate = now;
      } on CredentialError {
        rethrow;
      } on ProviderError catch (e) {
        if (e.toString().contains('limite')) rethrow;
      } catch (_) {}
      plants.add(p);
    }
    return plants;
  }
}
