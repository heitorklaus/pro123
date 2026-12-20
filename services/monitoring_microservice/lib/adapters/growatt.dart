import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'adapter.dart';

/// Growatt ShineServer — usa o mesmo login do app ShinePhone (conta do cliente
/// ou do instalador). Endpoints não oficiais do app móvel: podem mudar.
class GrowattAdapter extends InverterAdapter {
  @override
  String get brand => 'growatt';

  static const _ua = 'Dalvik/2.1.0 (Linux; U; Android 12; SM-G975F Build/SP1A.210812.016)';

  /// Hash MD5 do app Growatt: '0' nas posições pares vira 'c'.
  static String hashPassword(String password) {
    final chars = md5.convert(utf8.encode(password)).toString().split('');
    for (var i = 0; i < chars.length; i += 2) {
      if (chars[i] == '0') chars[i] = 'c';
    }
    return chars.join();
  }

  /// Token da OpenAPI oficial (ShineServer › Setting › Account Management ›
  /// API Secret Key token): texto longo sem espaços. Senha comum cai no login antigo.
  static bool looksLikeToken(String v) => v.length >= 24 && !v.contains(' ');

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final token = cred.extraStr('token').isNotEmpty ? cred.extraStr('token') : cred.password;
    if (looksLikeToken(token)) {
      try {
        return await _fetchOpenApi(cred, token);
      } on CredentialError {
        if (cred.extraStr('token').isNotEmpty) rethrow;
        // Pode ser só uma senha longa: tenta o login do app abaixo.
      }
    }
    return _fetchLegacy(cred);
  }

  /// OpenAPI V1 oficial: https://openapi.growatt.com/v1/ com cabeçalho `token`.
  Future<List<PlantSnapshot>> _fetchOpenApi(InverterCredential cred, String token) async {
    var host = cred.extraStr('host');
    String base;
    if (host.contains('openapi')) {
      base = host.startsWith('http') ? host : 'https://$host';
      base = base.replaceAll(RegExp(r'/+$'), '');
      if (!base.endsWith('/v1')) base = '$base/v1';
    } else {
      base = env('GROWATT_OPENAPI_URL', 'https://openapi.growatt.com/v1');
    }
    final headers = {'token': token};

    Future<Map> call(String path, Map<String, String> q) async {
      final r = await http
          .get(Uri.parse('$base/$path').replace(queryParameters: q), headers: headers)
          .timeout(const Duration(seconds: 25));
      final j = decodeJson('Growatt OpenAPI', r.statusCode, r.body);
      final code = toDouble(j['error_code'])?.toInt() ?? -1;
      if (code != 0) {
        final msg = (j['error_msg'] ?? j['msg'] ?? 'erro $code').toString();
        final low = msg.toLowerCase();
        if (low.contains('token') || low.contains('permission') || code == 10011 || code == 10014) {
          throw CredentialError('Growatt recusou o token da API ($msg). Gere de novo em Setting › Account Management › API Secret Key token.');
        }
        if (low.contains('frequen') || low.contains('limit') || code == 10012) {
          throw ProviderError('Growatt: limite de chamadas da API atingido, tente em alguns minutos.');
        }
        throw ProviderError('Growatt OpenAPI $path: $msg');
      }
      final d = j['data'];
      return d is Map ? d : const {};
    }

    // 1) Usinas (paginado, 100 por página).
    final rows = <Map>[];
    for (var page = 1; page <= 50; page++) {
      final d = await call('plant/list', {'page': '$page', 'perpage': '100'});
      final list = (d['plants'] as List? ?? const []).whereType<Map>().toList();
      rows.addAll(list);
      final count = toDouble(d['count'])?.toInt() ?? rows.length;
      if (list.isEmpty || rows.length >= count) break;
    }

    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final plants = <PlantSnapshot>[];
    for (final p in rows) {
      final id = (p['plant_id'] ?? p['id']).toString();
      final snap = PlantSnapshot(
        externalId: id,
        name: (p['name'] ?? p['plant_name'] ?? 'Usina $id').toString(),
        capacityKwp: toDouble(p['peak_power']),
        currentPowerKw: powerToKw(p['current_power'], defaultUnit: 'w'),
        totalKwh: energyToKwh(p['total_energy']),
        lastUpdate: now,
      );
      // status: 1 online, 0/4 offline, 2/3 aguardando/falha.
      final st = toDouble(p['status'])?.toInt();
      snap.status = switch (st) { 1 => 'online', 0 || 4 => 'offline', 2 || 3 => 'alarm', _ => 'unknown' };

      try {
        final d = await call('plant/data', {'plant_id': id});
        snap.currentPowerKw = powerToKw(d['current_power'], defaultUnit: 'w') ?? snap.currentPowerKw;
        snap.todayKwh = energyToKwh(d['today_energy']);
        snap.monthKwh = energyToKwh(d['monthly_energy']);
        snap.totalKwh = energyToKwh(d['total_energy']) ?? snap.totalKwh;
        final lu = DateTime.tryParse((d['last_update_time'] ?? '').toString());
        if (lu != null) snap.lastUpdate = lu;
      } on CredentialError {
        rethrow;
      } catch (_) {}

      // Geração diária do mês (a API aceita no máximo 7 dias por chamada).
      try {
        var start = first;
        while (!start.isAfter(now)) {
          var end = start.add(const Duration(days: 6));
          if (end.isAfter(now)) end = now;
          final d = await call('plant/energy', {
            'plant_id': id,
            'start_date': ymd(start),
            'end_date': ymd(end),
            'time_unit': 'day',
            'perpage': '100',
          });
          for (final e in (d['energys'] as List? ?? const []).whereType<Map>()) {
            final day = DateTime.tryParse((e['date'] ?? '').toString());
            final kwh = energyToKwh(e['energy']);
            if (day != null && kwh != null) snap.daily.add(DailyPoint(day, kwh));
          }
          start = end.add(const Duration(days: 1));
        }
        if (snap.monthKwh == null && snap.daily.isNotEmpty) {
          snap.monthKwh = snap.daily.fold<double>(0, (a, b) => a + b.kwh);
        }
      } on CredentialError {
        rethrow;
      } catch (_) {}
      plants.add(snap);
    }
    return plants;
  }

  Future<List<PlantSnapshot>> _fetchLegacy(InverterCredential cred) async {
    var base = cred.extraStr('host');
    if (base.isEmpty) base = 'https://server.growatt.com/';
    if (!base.startsWith('http')) base = 'https://$base';
    if (!base.endsWith('/')) base = '$base/';

    final jar = CookieJar();
    final loginResp = await http.post(
      Uri.parse('${base}newTwoLoginAPI.do'),
      headers: {'User-Agent': _ua, 'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'userName': cred.username, 'password': hashPassword(cred.password)},
    );
    jar.absorb(loginResp.headers);
    final back = decodeJson('Growatt', loginResp.statusCode, loginResp.body)['back'] as Map? ?? const {};
    if (back['success'] != true) {
      throw CredentialError('Growatt recusou o login: ${back['msg'] ?? back['error'] ?? 'usuario ou senha invalidos'}');
    }
    final userId = ((back['user'] as Map?)?['id'] ?? back['userId']).toString();

    final headers = {'User-Agent': _ua, 'Cookie': jar.header};
    final listResp = await http.get(
      Uri.parse('${base}PlantListAPI.do?userId=$userId'),
      headers: headers,
    );
    final listBack = decodeJson('Growatt', listResp.statusCode, listResp.body)['back'] as Map? ?? const {};
    final rows = (listBack['data'] as List? ?? const []).whereType<Map>();

    final now = DateTime.now();
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final plants = <PlantSnapshot>[];
    for (final p in rows) {
      final snap = PlantSnapshot(
        externalId: p['plantId'].toString(),
        name: (p['plantName'] ?? 'Usina ${p['plantId']}').toString(),
        currentPowerKw: powerToKw(p['currentPower'], defaultUnit: 'w'),
        todayKwh: energyToKwh(p['todayEnergy']),
        totalKwh: energyToKwh(p['totalEnergy']),
        capacityKwp: powerToKw(p['nominalPower'], defaultUnit: 'w'),
        lastUpdate: now,
      );
      snap.status = (snap.currentPowerKw ?? 0) > 0 ? 'online' : 'unknown';

      // Geração diária do mês corrente (type=2 = mês).
      try {
        final detail = await http.get(
          Uri.parse('${base}PlantDetailAPI.do?plantId=${snap.externalId}&type=2&date=$month'),
          headers: headers,
        );
        final dBack = decodeJson('Growatt', detail.statusCode, detail.body)['back'] as Map? ?? const {};
        final data = dBack['data'];
        if (data is Map) {
          double sum = 0;
          data.forEach((day, value) {
            final d = int.tryParse(day.toString());
            final kwh = toDouble(value);
            if (d != null && kwh != null) {
              snap.daily.add(DailyPoint(DateTime(now.year, now.month, d), kwh));
              sum += kwh;
            }
          });
          snap.monthKwh = sum;
        }
        final plantData = dBack['plantData'];
        if (plantData is Map && snap.capacityKwp == null) {
          snap.capacityKwp = powerToKw(plantData['nominalPower'], defaultUnit: 'w');
        }
      } catch (_) {
        // Histórico é opcional; segue com os valores atuais.
      }
      plants.add(snap);
    }
    return plants;
  }
}
