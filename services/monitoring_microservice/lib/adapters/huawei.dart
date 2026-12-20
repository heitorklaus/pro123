import 'dart:convert';

import 'package:http/http.dart' as http;

import 'adapter.dart';

/// Huawei FusionSolar — Northbound API oficial (thirdData).
/// O admin cria um "usuário de API" na conta de instalador do FusionSolar
/// (Sistema > Gerenciamento de empresa > Northbound) e informa usuário + senha.
class HuaweiAdapter extends InverterAdapter {
  @override
  String get brand => 'huawei';

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    // Servidor informado pelo admin primeiro; depois os conhecidos. O Brasil
    // fica no la5 (América Latina). Se um nome não resolver na rede, tenta o próximo.
    var custom = cred.extraStr('host');
    custom = custom.replaceAll(RegExp(r'^https?://'), '').replaceAll(RegExp(r'/.*$'), '');
    final hosts = <String>{
      if (custom.isNotEmpty) custom,
      'la5.fusionsolar.huawei.com',
      'intl.fusionsolar.huawei.com',
      'eu5.fusionsolar.huawei.com',
    }.toList();

    final jar = CookieJar();
    late String base;
    http.Response? login;
    Object? netError;
    for (final h in hosts) {
      try {
        base = 'https://$h/thirdData';
        login = await http
            .post(
              Uri.parse('$base/login'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'userName': cred.username, 'systemCode': cred.password}),
            )
            .timeout(const Duration(seconds: 25));
        break;
      } catch (e) {
        netError = e; // DNS/conexão: tenta o próximo servidor
      }
    }
    if (login == null) {
      throw ProviderError('Nao foi possivel conectar ao FusionSolar ($netError). Confira o campo Servidor FusionSolar.');
    }
    jar.absorb(login.headers);
    final lj = decodeJson('Huawei FusionSolar', login.statusCode, login.body);
    final xsrf = login.headers['xsrf-token'] ?? jar['XSRF-TOKEN'];
    if (lj['success'] != true || xsrf == null) {
      if (lj['failCode'] == 407) throw ProviderError('Huawei: limite de chamadas atingido, tente mais tarde.');
      if (lj['failCode'] == 20400) {
        throw CredentialError('FusionSolar recusou o login: usuario de API (Northbound) ou senha invalidos. Nao e o login normal do app.');
      }
      throw CredentialError('FusionSolar recusou o login (failCode ${lj['failCode']}): ${lj['message'] ?? 'verifique usuario de API e senha'}');
    }

    Future<dynamic> call(String path, Map body) async {
      final r = await http.post(
        Uri.parse('$base/$path'),
        headers: {'Content-Type': 'application/json', 'XSRF-TOKEN': xsrf, 'Cookie': jar.header},
        body: jsonEncode(body),
      );
      final j = decodeJson('Huawei FusionSolar', r.statusCode, r.body);
      if (j['success'] != true) {
        if (j['failCode'] == 407) throw ProviderError('Huawei: limite de chamadas atingido ($path).');
        throw ProviderError('Huawei $path falhou: ${j['message'] ?? j['failCode']}');
      }
      return j['data'];
    }

    // 1) Usinas
    final plants = <String, PlantSnapshot>{};
    var page = 1;
    while (true) {
      final data = await call('stations', {'pageNo': page, 'pageSize': 100});
      final list = (data is Map ? data['list'] : null) as List? ?? const [];
      for (final s in list.whereType<Map>()) {
        final code = s['plantCode'].toString();
        var cap = toDouble(s['capacity']);
        // A API informa a capacidade em MW; usinas < 1 MW chegam fracionadas.
        if (cap != null && cap < 1) cap = cap * 1000;
        plants[code] = PlantSnapshot(
          externalId: code,
          name: (s['plantName'] ?? code).toString(),
          capacityKwp: cap,
          lastUpdate: DateTime.now(),
        );
      }
      final pageCount = toDouble(data is Map ? data['pageCount'] : null)?.toInt() ?? 1;
      if (page >= pageCount || list.isEmpty) break;
      page++;
    }
    if (plants.isEmpty) return [];

    // A API aceita até 100 usinas por chamada.
    final codes = plants.keys.toList();
    for (var i = 0; i < codes.length; i += 100) {
      final chunk = codes.sublist(i, i + 100 > codes.length ? codes.length : i + 100).join(',');

      // 2) Geração do dia/mês/total e saúde
      final kpis = await call('getStationRealKpi', {'stationCodes': chunk});
      for (final k in (kpis as List? ?? const []).whereType<Map>()) {
        final p = plants[k['stationCode'].toString()];
        final m = k['dataItemMap'] as Map? ?? const {};
        if (p == null) continue;
        p.todayKwh = toDouble(m['day_power']);
        p.monthKwh = toDouble(m['month_power']);
        p.totalKwh = toDouble(m['total_power']);
        switch (toDouble(m['real_health_state'])?.toInt()) {
          case 1:
            p.status = 'offline';
            break;
          case 2:
            p.status = 'alarm';
            break;
          case 3:
            p.status = 'online';
            break;
        }
      }

      // 3) Potência atual somando os inversores
      try {
        final devs = await call('getDevList', {'stationCodes': chunk}) as List? ?? const [];
        final byType = <int, List<Map>>{};
        for (final d in devs.whereType<Map>()) {
          final t = toDouble(d['devTypeId'])?.toInt();
          if (t == 1 || t == 38) byType.putIfAbsent(t!, () => []).add(d);
        }
        for (final entry in byType.entries) {
          final ids = entry.value.map((d) => d['id'].toString()).join(',');
          final real = await call('getDevRealKpi', {'devIds': ids, 'devTypeId': entry.key}) as List? ?? const [];
          final stationOf = {for (final d in entry.value) d['id'].toString(): d['stationCode'].toString()};
          for (final r in real.whereType<Map>()) {
            final p = plants[stationOf[r['devId'].toString()]];
            final kw = toDouble((r['dataItemMap'] as Map?)?['active_power']);
            if (p != null && kw != null) p.currentPowerKw = (p.currentPowerKw ?? 0) + kw;
          }
        }
      } on ProviderError {
        // Potência instantânea é opcional (limite de chamadas é rígido na Huawei).
      }
    }
    return plants.values.toList();
  }
}
