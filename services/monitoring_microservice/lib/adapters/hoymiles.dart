import 'dart:convert';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import 'adapter.dart';

/// Hoymiles S-Miles Cloud — mesmo login do S-Miles Installer / Enduser
/// (cliente ou instalador). A Hoymiles não publica API: usa os endpoints do
/// próprio portal, que podem mudar sem aviso. Contas do app "S-Miles Home"
/// (microinversor de varanda) usam outra API e não são suportadas aqui.
class HoymilesAdapter extends InverterAdapter {
  @override
  String get brand => 'hoymiles';

  static String get _base => env('HOYMILES_BASE_URL', 'https://neapi.hoymiles.com');
  static const _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'User-Agent': 'Mozilla/5.0 (TAOS CRM monitoring)',
  };

  static Future<Map> _post(String path, Map body, {String? token}) async {
    final r = await http
        .post(
          Uri.parse('$_base$path'),
          headers: {..._headers, if (token != null) 'Authorization': token},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25));
    return decodeJson('Hoymiles S-Miles', r.statusCode, r.body);
  }

  static bool _ok(Map j) => j['status']?.toString() == '0';

  static List<int> _saltBytes(String a) {
    final hex = RegExp(r'^[0-9a-fA-F]+$');
    if (a.length.isEven && hex.hasMatch(a)) {
      return [for (var i = 0; i < a.length; i += 2) int.parse(a.substring(i, i + 2), radix: 16)];
    }
    try {
      return base64.decode(a);
    } catch (_) {
      return utf8.encode(a);
    }
  }

  static String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  /// Login v3 (pre-insp + desafio). Sem sal: tenta os formatos antigos; por
  /// fim o login v0 (MD5). Para na primeira recusa de senha para não bloquear a conta.
  static Future<String> _login(String user, String password) async {
    String? lastMsg;
    Future<String?> v3(Future<String> Function(Map data) challenge) async {
      final pre = await _post('/iam/pub/3/auth/pre-insp', {'u': user});
      if (!_ok(pre)) {
        lastMsg = pre['message']?.toString();
        return null;
      }
      final data = pre['data'] is Map ? pre['data'] as Map : pre;
      final ch = await challenge(data);
      final r = await _post('/iam/pub/3/auth/login', {'u': user, 'ch': ch, 'n': data['n']});
      if (_ok(r) && r['data'] is Map && (r['data'] as Map)['token'] != null) {
        return (r['data'] as Map)['token'].toString();
      }
      lastMsg = r['message']?.toString();
      return null;
    }

    final pw = utf8.encode(password);
    final md5hex = c.md5.convert(pw).toString();

    // Descobre se a conta usa sal (Argon2id) ou o formato sem sal.
    final probe = await _post('/iam/pub/3/auth/pre-insp', {'u': user});
    final probeData = probe['data'] is Map ? probe['data'] as Map : probe;
    final salt = probeData['a']?.toString();

    final attempts = <Future<String> Function(Map)>[
      if (salt != null && salt.isNotEmpty)
        (d) async {
          final key = await Argon2id(parallelism: 1, memory: 32768, iterations: 3, hashLength: 32)
              .deriveKey(secretKey: SecretKey(pw), nonce: _saltBytes(d['a'].toString()));
          return _hex(await key.extractBytes());
        }
      else ...[
        (d) async => '$md5hex.${base64.encode(c.sha256.convert(pw).bytes)}',
        (d) async => c.sha256.convert(pw).toString(),
      ],
    ];
    for (final a in attempts) {
      final t = await v3(a);
      if (t != null) return t;
    }

    final legacy = await _post('/iam/pub/0/auth/login', {'user_name': user, 'password': md5hex});
    if (_ok(legacy) && legacy['data'] is Map && (legacy['data'] as Map)['token'] != null) {
      return (legacy['data'] as Map)['token'].toString();
    }
    final msg = legacy['message']?.toString() ?? lastMsg ?? 'usuario ou senha invalidos';
    if (msg.toLowerCase().contains('home')) {
      throw CredentialError('Essa conta e do app S-Miles Home, que nao e suportado. Use uma conta do S-Miles Installer ou S-Miles Enduser.');
    }
    throw CredentialError('Hoymiles S-Miles recusou o login: $msg');
  }

  @override
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred) async {
    final token = await _login(cred.username.trim(), cred.password);

    Future<Map> api(String path, Map body) async {
      final j = await _post(path, body, token: token);
      if (!_ok(j)) throw ProviderError('Hoymiles $path: ${j['message'] ?? j['status']}');
      return j['data'] is Map ? j['data'] as Map : const {};
    }

    final stations = <Map>[];
    for (var page = 1; page <= 50; page++) {
      final d = await api('/pvm/api/0/station/select_by_page', {'page_size': 100, 'page_num': page});
      final list = (d['list'] as List? ?? const []).whereType<Map>().toList();
      stations.addAll(list);
      final total = toDouble(d['total'])?.toInt();
      if (list.length < 100 || (total != null && stations.length >= total)) break;
    }

    Future<PlantSnapshot> load(Map s) async {
      final id = s['id'].toString();
      final sid = int.tryParse(id) ?? id;
      final p = PlantSnapshot(
        externalId: id,
        name: (s['name'] ?? 'Usina $id').toString(),
        capacityKwp: powerToKw(s['capacitor'] ?? s['capacity'], defaultUnit: 'kw'),
      );
      // Alertas vêm em warn_data (ex.: s_uoff = offline, s_ustable = instável).
      final warn = s['warn_data'] is Map ? s['warn_data'] as Map : const {};
      bool flag(String k) => warn[k] == true || warn[k]?.toString() == '1';
      try {
        final r = await api('/pvm-data/api/0/station/data/count_station_real_data', {'sid': sid});
        p.currentPowerKw = powerToKw(r['real_power'], defaultUnit: 'w');
        p.todayKwh = energyToKwh(r['today_eq'], defaultUnit: 'wh');
        p.monthKwh = energyToKwh(r['month_eq'], defaultUnit: 'wh');
        p.totalKwh = energyToKwh(r['total_eq'], defaultUnit: 'wh');
        p.capacityKwp ??= powerToKw(r['capacitor'], defaultUnit: 'kw');
        final t = (r['last_data_time'] ?? r['data_time'])?.toString();
        if (t != null) p.lastUpdate = DateTime.tryParse(t.replaceFirst(' ', 'T'));
      } catch (_) {}
      p.status = flag('s_uoff')
          ? 'offline'
          : (flag('s_ustable') || flag('s_uid') || flag('l3_warn') || flag('g_warn'))
              ? 'alarm'
              : p.lastUpdate != null && DateTime.now().difference(p.lastUpdate!).inHours > 24
                  ? 'offline'
                  : 'online';
      return p;
    }

    // Até 6 usinas ao mesmo tempo.
    final results = List<PlantSnapshot?>.filled(stations.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < stations.length) {
        final i = next++;
        results[i] = await load(stations[i]);
      }
    }

    await Future.wait(List.generate(6, (_) => worker()));
    return results.whereType<PlantSnapshot>().toList();
  }
}
