import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'adapter.dart';

/// SolisCloud Platform API (oficial). Cada conta SolisCloud (cliente ou
/// instalador) pede o acesso de API à Solis e recebe um KeyId + KeySecret,
/// que o admin informa no lugar de usuário e senha.
/// Assinatura: HMAC-SHA1 de "POST\nContent-MD5\nContent-Type\nDate\nPath".
class SolisAdapter extends InverterAdapter {
  @override
  String get brand => 'solis';

  static String get _base => env('SOLIS_BASE_URL', 'https://www.soliscloud.com:13333');
  // A Solis aceita as duas formas, conforme a conta: tenta uma e, se recusar, a outra.
  static const _contentTypes = ['application/json;charset=UTF-8', 'application/json'];
  static int _preferred = 0;

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final keyId = cred.username.trim();
    final secret = cred.password.trim();

    Future<http.Response> send(String path, String payload, String contentType) {
      final bytes = utf8.encode(payload);
      final md5b64 = base64.encode(md5.convert(bytes).bytes);
      final date = HttpDate.format(DateTime.now().toUtc());
      final toSign = 'POST\n$md5b64\n$contentType\n$date\n$path';
      final sign = base64.encode(Hmac(sha1, utf8.encode(secret)).convert(utf8.encode(toSign)).bytes);
      // Corpo em bytes: assim o pacote http não acrescenta "; charset" ao Content-Type
      // (o cabeçalho precisa ser idêntico ao que foi assinado).
      return http
          .post(
            Uri.parse('$_base$path'),
            headers: {
              'Content-Type': contentType,
              'Content-MD5': md5b64,
              'Date': date,
              'Authorization': 'API $keyId:$sign',
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 25));
    }

    Future<Map> post(String path, Map body) async {
      final payload = jsonEncode(body);
      var r = await send(path, payload, _contentTypes[_preferred]);
      if (r.statusCode == 401 || r.statusCode == 403) {
        final other = 1 - _preferred;
        final r2 = await send(path, payload, _contentTypes[other]);
        if (r2.statusCode != 401 && r2.statusCode != 403) {
          _preferred = other;
          r = r2;
        }
      }
      // 401/403 aqui quase sempre é KeyId/KeySecret errados ou API não liberada.
      if (r.statusCode == 401 || r.statusCode == 403) {
        final why = r.body.trim().replaceAll(RegExp(r'\s+'), ' ');
        throw CredentialError(
            'SolisCloud recusou as chaves (HTTP ${r.statusCode}${why.isEmpty ? '' : ': ${why.length > 160 ? why.substring(0, 160) : why}'}). Confira o KeyId e o KeySecret (32 caracteres, sem espaços).');
      }
      final j = decodeJson('SolisCloud', r.statusCode, r.body);
      final ok = j['success'] == true || j['code']?.toString() == '0';
      if (!ok) {
        final msg = (j['msg'] ?? j['code']).toString();
        if (RegExp(r'sign|auth|key|permission', caseSensitive: false).hasMatch(msg)) {
          throw CredentialError('SolisCloud recusou as chaves: $msg');
        }
        throw ProviderError('SolisCloud $path: $msg');
      }
      return j;
    }

    // Valor + unidade separada (ex.: dayEnergy=12.3, dayEnergyStr="kWh").
    String? wu(Map m, String field) => m[field] == null ? null : '${m[field]} ${m['${field}Str'] ?? ''}';

    final records = <Map>[];
    for (var page = 1; page <= 50; page++) {
      final r = await post('/v1/api/userStationList', {'pageNo': page, 'pageSize': 100});
      final pageData = r['data'] is Map ? (r['data'] as Map)['page'] : null;
      final list = (pageData is Map ? pageData['records'] : null) as List? ?? const [];
      records.addAll(list.whereType<Map>());
      final total = pageData is Map ? toDouble(pageData['total'])?.toInt() : null;
      if (list.isEmpty || total == null || records.length >= total) break;
    }

    final now = DateTime.now();
    final plants = <PlantSnapshot>[];
    for (final s in records) {
      final id = s['id']?.toString();
      if (id == null) continue;
      final state = toDouble(s['state'])?.toInt();
      final ts = toDouble(s['dataTimestamp']);
      final p = PlantSnapshot(
        externalId: id,
        name: (s['stationName'] ?? s['sno'] ?? 'Usina $id').toString(),
        capacityKwp: powerToKw(wu(s, 'capacity') ?? s['capacity'], defaultUnit: 'kw'),
        currentPowerKw: powerToKw(wu(s, 'power'), defaultUnit: 'kw'),
        todayKwh: energyToKwh(wu(s, 'dayEnergy')),
        monthKwh: energyToKwh(wu(s, 'monthEnergy')),
        totalKwh: energyToKwh(wu(s, 'allEnergy')),
        // 1 online, 2 offline, 3 alarme
        status: state == 1
            ? 'online'
            : state == 2
                ? 'offline'
                : state == 3
                    ? 'alarm'
                    : 'unknown',
        lastUpdate: ts == null ? null : DateTime.fromMillisecondsSinceEpoch((ts > 1e12 ? ts : ts * 1000).toInt()),
      );

      // Geração diária do mês corrente (limite da API: poucas req/s por chave).
      try {
        await Future.delayed(const Duration(milliseconds: 400));
        final m = await post('/v1/api/stationMonth', {
          'id': id,
          'money': (s['money'] ?? 'BRL').toString(),
          'month': '${now.year}-${now.month.toString().padLeft(2, '0')}',
          'timeZone': int.tryParse(env('SOLIS_TIMEZONE', '-3')) ?? -3,
        });
        for (final d in (m['data'] as List? ?? const []).whereType<Map>()) {
          final date = DateTime.tryParse((d['dateStr'] ?? '').toString()) ??
              (toDouble(d['date']) != null ? DateTime.fromMillisecondsSinceEpoch(toDouble(d['date'])!.toInt()) : null);
          final kwh = energyToKwh(wu(d, 'energy'));
          if (date == null || kwh == null) continue;
          p.daily.add(DailyPoint(DateTime(date.year, date.month, date.day), kwh));
        }
      } catch (e) {
        if (e is CredentialError) rethrow;
      }
      plants.add(p);
    }
    return plants;
  }
}
