import 'dart:convert';

import 'package:http/http.dart' as http;

import 'adapter.dart';

/// GoodWe SEMS Portal — mesmo login do app SEMS (cliente ou instalador).
/// Endpoints não oficiais do app móvel: podem mudar.
class GoodweAdapter extends InverterAdapter {
  @override
  String get brand => 'goodwe';

  static const _loginUrl = 'https://www.semsportal.com/api/v2/Common/CrossLogin';
  static final _baseToken = {'version': 'v2.1.0', 'client': 'ios', 'language': 'en'};

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final login = await http.post(
      Uri.parse(_loginUrl),
      headers: {'Content-Type': 'application/json', 'Token': jsonEncode(_baseToken)},
      body: jsonEncode({'account': cred.username, 'pwd': cred.password}),
    );
    final lj = decodeJson('GoodWe SEMS', login.statusCode, login.body);
    final data = lj['data'];
    if (lj['hasError'] == true || data is! Map || data['token'] == null) {
      throw CredentialError('GoodWe SEMS recusou o login: ${lj['msg'] ?? 'usuario ou senha invalidos'}');
    }
    var api = (lj['api'] ?? 'https://www.semsportal.com/api/').toString();
    if (!api.endsWith('/')) api = '$api/';
    final headers = {
      'Content-Type': 'application/json',
      'Token': jsonEncode({..._baseToken, ...Map<String, dynamic>.from(data)}),
    };

    Future<Map> post(String path, Map body) async {
      final r = await http.post(Uri.parse('$api$path'), headers: headers, body: jsonEncode(body));
      return decodeJson('GoodWe SEMS', r.statusCode, r.body);
    }

    // Lista de usinas: tenta os endpoints conhecidos; o admin também pode
    // informar o ID da usina manualmente (extra.stationId).
    final ids = <String>{};
    final manual = cred.extraStr('stationId');
    if (manual.isNotEmpty) ids.addAll(manual.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
    if (ids.isEmpty) {
      for (final attempt in [
        () => post('v2/HistoryData/QueryPowerStationByHistory', {}),
        () => post('v1/PowerStationMonitor/QueryPowerStationMonitorForApp',
            {'page_index': 1, 'page_size': 100, 'orderby': '', 'powerstation_status': '', 'key': ''}),
      ]) {
        try {
          final r = await attempt();
          final d = r['data'];
          final list = d is List ? d : (d is Map ? (d['list'] ?? d['records']) : null);
          if (list is List) {
            for (final item in list.whereType<Map>()) {
              final id = item['powerstation_id'] ?? item['powerStationId'] ?? item['id'] ?? item['pw_id'];
              if (id != null && id.toString().isNotEmpty) ids.add(id.toString());
            }
          }
          if (ids.isNotEmpty) break;
        } catch (_) {}
      }
    }
    if (ids.isEmpty) {
      throw ProviderError('Login OK, mas nao encontramos usinas nessa conta GoodWe. Informe o ID da usina do SEMS.');
    }

    final plants = <PlantSnapshot>[];
    for (final id in ids) {
      final r = await post('v2/PowerStation/GetMonitorDetailByPowerstationId', {'powerStationId': id});
      final d = r['data'];
      if (d is! Map) continue;
      final info = d['info'] as Map? ?? const {};
      final kpi = d['kpi'] as Map? ?? const {};
      final snap = PlantSnapshot(
        externalId: id,
        name: (info['stationname'] ?? 'Usina $id').toString(),
        capacityKwp: toDouble(info['capacity']),
        currentPowerKw: powerToKw(kpi['pac'], defaultUnit: 'w'),
        todayKwh: energyToKwh(kpi['power']),
        monthKwh: energyToKwh(kpi['month_generation']),
        totalKwh: energyToKwh(kpi['total_power']),
        lastUpdate: DateTime.now(),
      );
      // SEMS: -1 offline, 0 aguardando, 1 gerando, 2 falha
      switch (toDouble(info['status'])?.toInt()) {
        case 1:
          snap.status = 'online';
          break;
        case -1:
          snap.status = 'offline';
          break;
        case 2:
          snap.status = 'alarm';
          break;
        default:
          snap.status = (snap.currentPowerKw ?? 0) > 0 ? 'online' : 'unknown';
      }
      plants.add(snap);
    }
    return plants;
  }
}
