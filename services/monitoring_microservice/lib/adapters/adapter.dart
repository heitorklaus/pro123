import 'dart:convert';
import 'dart:io';

/// Credencial descriptografada de um portal de inversor.
class InverterCredential {
  final String brand;
  final String username;
  final String password;
  final Map<String, dynamic> extra;
  InverterCredential({
    required this.brand,
    required this.username,
    required this.password,
    this.extra = const {},
  });

  String extraStr(String key) => (extra[key] ?? '').toString().trim();
}

/// Ponto de geração diária (kWh).
class DailyPoint {
  final DateTime date;
  final double kwh;
  DailyPoint(this.date, this.kwh);
}

/// Situação normalizada de uma usina, igual para todas as marcas.
class PlantSnapshot {
  final String externalId;
  final String name;
  double? capacityKwp;
  double? currentPowerKw;
  double? todayKwh;
  double? monthKwh;
  double? totalKwh;

  /// online | offline | alarm | unknown
  String status;
  DateTime? lastUpdate;
  final List<DailyPoint> daily;

  PlantSnapshot({
    required this.externalId,
    required this.name,
    this.capacityKwp,
    this.currentPowerKw,
    this.todayKwh,
    this.monthKwh,
    this.totalKwh,
    this.status = 'unknown',
    this.lastUpdate,
    List<DailyPoint>? daily,
  }) : daily = daily ?? [];
}

/// Erro de login/credencial (mostrado ao admin como "verifique usuário e senha").
class CredentialError implements Exception {
  final String message;
  CredentialError(this.message);
  @override
  String toString() => message;
}

/// Erro temporário da API do fabricante (limite de chamadas, fora do ar...).
class ProviderError implements Exception {
  final String message;
  ProviderError(this.message);
  @override
  String toString() => message;
}

abstract class InverterAdapter {
  String get brand;

  /// Faz login, lista as usinas da conta e lê os valores atuais.
  Future<List<PlantSnapshot>> fetchPlants(InverterCredential cred);
}

// ───── Utilitários comuns ─────

String env(String key, [String fallback = '']) =>
    (Platform.environment[key] ?? fallback).trim();

double? toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final m = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(v.toString());
  if (m == null) return null;
  return double.tryParse(m.group(0)!.replaceAll(',', '.'));
}

/// Converte "1.2 MWh", "350 Wh", "12.5 kWh" ou número puro em kWh.
double? energyToKwh(dynamic v, {String defaultUnit = 'kwh'}) {
  final n = toDouble(v);
  if (n == null) return null;
  final s = v is String ? v.toLowerCase() : defaultUnit;
  if (s.contains('gwh')) return n * 1000000;
  if (s.contains('mwh')) return n * 1000;
  if (s.contains('kwh')) return n;
  if (s.contains('wh')) return n / 1000;
  return _applyDefault(n, defaultUnit, 'kwh', 'wh', 'mwh');
}

/// Converte "1.2 kW", "350 W", "0.5 MW" ou número puro em kW.
double? powerToKw(dynamic v, {String defaultUnit = 'kw'}) {
  final n = toDouble(v);
  if (n == null) return null;
  final s = v is String ? v.toLowerCase() : defaultUnit;
  if (s.contains('mw')) return n * 1000;
  if (s.contains('kw')) return n;
  if (RegExp(r'\dw|\sw').hasMatch(s) || s.endsWith('w')) return n / 1000;
  return _applyDefault(n, defaultUnit, 'kw', 'w', 'mw');
}

double _applyDefault(double n, String unit, String base, String small, String big) {
  switch (unit) {
    case 'w':
    case 'wh':
      return n / 1000;
    case 'mw':
    case 'mwh':
      return n * 1000;
    default:
      return n;
  }
}

/// Cookie jar mínimo para APIs que trabalham com sessão (Growatt, Huawei).
class CookieJar {
  final Map<String, String> _cookies = {};

  void absorb(Map<String, String> headers) {
    final raw = headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    for (final part in raw.split(RegExp(r',(?=\s*[^;,\s]+=)'))) {
      final pair = part.split(';').first.trim();
      final i = pair.indexOf('=');
      if (i > 0) _cookies[pair.substring(0, i)] = pair.substring(i + 1);
    }
  }

  String? operator [](String name) => _cookies[name];

  String get header => _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
}

/// Decodifica a resposta JSON de um fabricante; bloqueios (403), páginas HTML
/// e respostas vazias viram um ProviderError legível para o admin.
Map decodeJson(String brandLabel, int status, String body) {
  if (status == 401 || status == 403) {
    throw ProviderError('$brandLabel recusou o acesso do servidor (HTTP $status). '
        'Esse acesso precisa ser liberado pelo fabricante (API oficial).');
  }
  if (status >= 500) throw ProviderError('$brandLabel esta fora do ar (HTTP $status). Tente mais tarde.');
  try {
    final j = jsonDecode(body);
    if (j is Map) return j;
  } catch (_) {}
  throw ProviderError('$brandLabel respondeu em formato inesperado (HTTP $status).');
}

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
