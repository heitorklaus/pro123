import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'adapter.dart';

/// Deye Cloud — OpenAPI oficial (developer.deyecloud.com). Contas do Brasil ficam no
/// data center AMEA (Américas) = us1-developer; EU = eu1-developer (via DEYE_BASE_URL).
/// O app do TAOS (appId/appSecret) é cadastrado uma vez e fica no Easypanel
/// (DEYE_APP_ID / DEYE_APP_SECRET); cada admin informa o e-mail e senha da
/// conta Deye Cloud (cliente ou instalador).
class DeyeAdapter extends InverterAdapter {
  @override
  String get brand => 'deye';

  static bool get isConfigured => env('DEYE_APP_ID').isNotEmpty && env('DEYE_APP_SECRET').isNotEmpty;

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    if (!isConfigured) {
      throw ProviderError('Integracao Deye ainda nao ativada no servidor (DEYE_APP_ID/DEYE_APP_SECRET).');
    }
    var base = cred.extraStr('host');
    if (base.isEmpty) base = env('DEYE_BASE_URL', 'https://us1-developer.deyecloud.com/v1.0');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);

    final loginField = cred.username.contains('@') ? 'email' : 'username';
    final passwordHash = sha256.convert(utf8.encode(cred.password)).toString();

    // Token pessoal; com companyId vira token "de empresa" (conta de instalador).
    Future<String> token({String? companyId}) async {
      final r = await http.post(
        Uri.parse('$base/account/token?appId=${Uri.encodeQueryComponent(env('DEYE_APP_ID'))}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'appSecret': env('DEYE_APP_SECRET'),
          loginField: cred.username,
          'password': passwordHash,
          if (companyId != null) 'companyId': companyId,
        }),
      );
      final tj = decodeJson('Deye Cloud', r.statusCode, r.body);
      final t = tj['accessToken'];
      if (tj['success'] != true || t == null) {
        throw CredentialError('Deye Cloud recusou o login: ${tj['msg'] ?? 'verifique e-mail e senha'}');
      }
      return t.toString();
    }

    Future<Map> post(String tok, String path, Map body) async {
      final r = await http.post(
        Uri.parse('$base$path'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'bearer $tok'},
        body: jsonEncode(body),
      );
      final j = decodeJson('Deye Cloud', r.statusCode, r.body);
      if (j['success'] == false) throw ProviderError('Deye $path: ${j['msg'] ?? j['code']}');
      return j;
    }

    // 1) Login pessoal → 2) empresas da conta → 3) um token por empresa.
    final personal = await token();
    final tokens = <String>[];
    try {
      final info = await post(personal, '/account/info', {});
      for (final org in (info['orgInfoList'] as List? ?? const []).whereType<Map>()) {
        final cid = org['companyId']?.toString();
        if (cid != null) tokens.add(await token(companyId: cid));
      }
    } catch (e) {
      if (e is CredentialError) rethrow;
    }
    if (tokens.isEmpty) tokens.add(personal);

    final plants = <PlantSnapshot>[];
    final tokenOf = <String, String>{};
    for (final tok in tokens) {
      var page = 1;
      while (true) {
        final r = await post(tok, '/station/list', {'page': page, 'size': 100});
        final list = (r['stationList'] as List? ?? const []).whereType<Map>().toList();
        for (final s in list) {
          final id = s['id'].toString();
          if (tokenOf.containsKey(id)) continue;
          tokenOf[id] = tok;
          final status = (s['connectionStatus'] ?? '').toString().toUpperCase();
          final last = toDouble(s['lastUpdateTime']);
          plants.add(PlantSnapshot(
            externalId: id,
            name: (s['name'] ?? 'Usina $id').toString(),
            capacityKwp: toDouble(s['installedCapacity']),
            currentPowerKw: powerToKw(s['generationPower'], defaultUnit: 'w'),
            status: status == 'NORMAL'
                ? 'online'
                : status.contains('PARTIAL')
                    ? 'alarm'
                    : status.contains('OFFLINE')
                        ? 'offline'
                        : 'unknown',
            lastUpdate: last == null
                ? DateTime.now()
                : DateTime.fromMillisecondsSinceEpoch((last > 1e12 ? last : last * 1000).toInt()),
          ));
        }
        final total = toDouble(r['total'])?.toInt() ?? list.length;
        if (list.isEmpty || page * 100 >= total) break;
        page++;
      }
    }

    final now = DateTime.now();
    for (final p in plants) {
      try {
        final latest = await post(tokenOf[p.externalId]!, '/station/latest', {'stationId': int.tryParse(p.externalId) ?? p.externalId});
        p.currentPowerKw = powerToKw(latest['generationPower'], defaultUnit: 'w') ?? p.currentPowerKw;
        p.totalKwh = energyToKwh(latest['generationTotal'] ?? latest['totalGeneration']);
      } catch (_) {}
      try {
        final hist = await post(tokenOf[p.externalId]!, '/station/history', {
          'stationId': int.tryParse(p.externalId) ?? p.externalId,
          'granularity': 2, // diário
          'startAt': ymd(DateTime(now.year, now.month, 1)),
          'endAt': ymd(now),
        });
        double sum = 0;
        for (final item in (hist['stationDataItems'] as List? ?? const []).whereType<Map>()) {
          final kwh = toDouble(item['generationValue']);
          final day = toDouble(item['day'])?.toInt();
          if (kwh == null || day == null) continue;
          final date = DateTime(
              toDouble(item['year'])?.toInt() ?? now.year, toDouble(item['month'])?.toInt() ?? now.month, day);
          p.daily.add(DailyPoint(date, kwh));
          sum += kwh;
          if (ymd(date) == ymd(now)) p.todayKwh = kwh;
        }
        p.monthKwh = sum;
      } catch (_) {}
    }
    return plants;
  }
}
