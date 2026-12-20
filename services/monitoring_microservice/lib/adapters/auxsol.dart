import 'dart:convert';

import 'package:http/http.dart' as http;

import 'adapter.dart';

/// AuxSol Cloud (auxsolcloud.com) — mesmo login do portal/app (cliente ou instalador).
/// A AuxSol não publica API oficial: usa os endpoints REST do próprio portal,
/// que podem mudar sem aviso.
class AuxsolAdapter extends InverterAdapter {
  @override
  String get brand => 'auxsol';

  static String get _base => env('AUXSOL_BASE_URL', 'https://eu.auxsolcloud.com/auxsol-api');

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final login = await http
        .post(
      Uri.parse('$_base/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'account': cred.username, 'password': cred.password, 'lang': 'pt-BR'}),
    )
        .timeout(const Duration(seconds: 25));
    final lj = decodeJson('AuxSol Cloud', login.statusCode, login.body);
    final data = lj['data'];
    final token = data is Map ? data['access_token'] : null;
    if (lj['code'] != 'AWX-0000' || token == null) {
      throw CredentialError('AuxSol Cloud recusou o login: ${lj['msg'] ?? 'e-mail ou senha invalidos'}');
    }
    final headers = {'Authorization': 'Bearer $token', 'Accept': 'application/json'};

    Future<dynamic> get(String path, [Map<String, String>? params]) async {
      final r = await http
          .get(Uri.parse('$_base$path').replace(queryParameters: params), headers: headers)
          .timeout(const Duration(seconds: 25));
      final j = decodeJson('AuxSol Cloud', r.statusCode, r.body);
      if (j['code'] != 'AWX-0000') throw ProviderError('AuxSol $path: ${j['msg'] ?? j['code']}');
      return j['data'];
    }

    // Listas paginadas (padrão {rows, total}); lê todas as páginas.
    Future<List<Map>> rows(String path) async {
      final out = <Map>[];
      final seen = <String>{};
      for (var page = 1; page <= 50; page++) {
        final d = await get(path, {'pageNum': '$page', 'pageSize': '100'});
        final list = d is Map ? d['rows'] : d;
        final items = (list is List ? list : const []).whereType<Map>().toList();
        var added = 0;
        for (final it in items) {
          final key = (it['plantId'] ?? it['sn'] ?? it['id'] ?? jsonEncode(it)).toString();
          if (seen.add(key)) {
            out.add(it);
            added++;
          }
        }
        final total = d is Map ? toDouble(d['total'])?.toInt() : null;
        // Para se a página veio vazia, repetida (API ignorou a paginação) ou já tem tudo.
        if (added == 0 || total == null || out.length >= total) break;
      }
      return out;
    }

    final plantRows = await rows('/archive/plant/list');
    List<Map> inverters = const [];
    try {
      inverters = await rows('/archive/inverter/list');
    } catch (_) {}

    final now = DateTime.now();
    Future<PlantSnapshot?> load(Map row) async {
      final id = (row['plantId'] ?? row['id'])?.toString();
      if (id == null) return null;
      final p = PlantSnapshot(
        externalId: id,
        name: (row['plantName'] ?? row['name'] ?? 'Usina $id').toString(),
        capacityKwp: toDouble(row['capacity']),
      );

      // Soma os inversores da usina (potência e energia vêm por número de série).
      final invs = inverters.where((i) => i['plantId']?.toString() == id).toList();
      final statuses = <String>{};
      double? power, today, month, total;
      for (final inv in invs) {
        statuses.add((inv['status'] ?? '').toString());
        final sn = inv['sn']?.toString();
        if (sn == null || sn.isEmpty) continue;
        try {
          final rt = await get('/analysis/inverterReport/findInverterRealTimeInfoBySnV1', {'sn': sn});
          final e = rt is Map && rt['energyData'] is Map ? rt['energyData'] as Map : const {};
          double? add(double? acc, dynamic v) {
            final d = toDouble(v);
            return d == null ? acc : (acc ?? 0) + d;
          }

          power = add(power, e['power']);
          today = add(today, e['y']);
          month = add(month, e['ym']);
          total = add(total, e['yt']);
          final dt = rt is Map ? DateTime.tryParse((rt['dt'] ?? '').toString().replaceFirst(' ', 'T')) : null;
          if (dt != null && (p.lastUpdate == null || dt.isAfter(p.lastUpdate!))) p.lastUpdate = dt;
        } catch (_) {}
      }
      p.currentPowerKw = power;
      p.todayKwh = today;
      p.monthKwh = month;
      p.totalKwh = total;
      // 01 online, 02 offline, 03 alarme, 04 falha
      p.status = statuses.contains('03') || statuses.contains('04')
          ? 'alarm'
          : statuses.contains('01')
              ? 'online'
              : statuses.contains('02')
                  ? 'offline'
                  : 'unknown';

      // Geração diária do mês (melhor esforço: formato não documentado).
      try {
        final rep = await get('/analysis/plantReport/queryPlantReportByPlantId', {
          'plantId': id,
          'reportType': '1',
          'dataItems': '4032',
          'dataTime': ymd(DateTime(now.year, now.month, 1)),
        });
        for (final block in (rep is List ? rep : const []).whereType<Map>()) {
          if (toDouble(block['dataItem'])?.toInt() != 6) continue;
          final points = block['dataList'] ?? block['data'] ?? block['list'];
          for (final pt in (points is List ? points : const []).whereType<Map>()) {
            final raw = (pt['dt'] ?? '').toString();
            final day = int.tryParse(raw) ?? DateTime.tryParse(raw)?.day;
            final kwh = toDouble(pt['value']);
            if (day == null || kwh == null || day < 1 || day > 31) continue;
            p.daily.add(DailyPoint(DateTime(now.year, now.month, day), kwh));
          }
        }
      } catch (_) {}

      return p;
    }

    // Busca até 8 usinas ao mesmo tempo (contas de instalador têm dezenas).
    final results = List<PlantSnapshot?>.filled(plantRows.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < plantRows.length) {
        final i = next++;
        results[i] = await load(plantRows[i]);
      }
    }

    await Future.wait(List.generate(8, (_) => worker()));
    return results.whereType<PlantSnapshot>().toList();
  }
}
