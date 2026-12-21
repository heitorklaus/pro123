import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../domain/models/monitoring_models.dart';

/// Erro amigável vindo do microserviço de monitoramento.
class MonitoringApiException implements Exception {
  final String message;
  final String? code;
  MonitoringApiException(this.message, [this.code]);
  @override
  String toString() => message;
}

/// Leitura das usinas no Firestore + chamadas ao microserviço de monitoramento
/// (as senhas dos portais nunca passam pelo Firestore do app).
class MonitoringRepository {
  final FirebaseFirestore _db;
  MonitoringRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  // URL definida em build (--dart-define=MONITORING_API_URL=...) ou em
  // system_config/global_settings.monitoringServiceUrl.
  static const String _envUrl = String.fromEnvironment('MONITORING_API_URL');
  static String? _cachedUrl;

  Stream<List<MonitoringAccount>> accountsStream(String companyId) => _db
      .collection('monitoring_accounts')
      .where('companyId', isEqualTo: companyId)
      .snapshots()
      .map((s) => s.docs.map((d) => MonitoringAccount.fromMap(d.data(), d.id)).toList()
        ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase())));

  Stream<List<MonitoringPlant>> plantsStream(String companyId) => _db
      .collection('monitoring_plants')
      .where('companyId', isEqualTo: companyId)
      .snapshots()
      .map((s) => s.docs.map((d) => MonitoringPlant.fromMap(d.data(), d.id)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  /// Últimos [days] dias de geração, do mais antigo para o mais novo.
  Stream<List<DailyGeneration>> dailyStream(String plantId, {int days = 30}) => _db
      .collection('monitoring_plants')
      .doc(plantId)
      .collection('daily')
      .orderBy('date', descending: true)
      .limit(days)
      .snapshots()
      .map((s) => s.docs.map((d) => DailyGeneration.fromMap(d.data())).toList().reversed.toList());

  /// Alertas da empresa: abertos primeiro, depois os resolvidos dos últimos dias.
  Stream<List<MonitoringAlert>> alertsStream(String companyId) => _db
      .collection('monitoring_alerts')
      .where('companyId', isEqualTo: companyId)
      .snapshots()
      .map((s) {
        final list = s.docs.map((d) => MonitoringAlert.fromMap(d.data(), d.id)).toList();
        final cutoff = DateTime.now().subtract(const Duration(days: 3));
        list.removeWhere((a) => !a.isOpen && (a.resolvedAt == null || a.resolvedAt!.isBefore(cutoff)));
        int rank(MonitoringAlert a) => a.needsAttention ? 0 : (a.isOpen ? 1 : 2);
        list.sort((a, b) {
          final r = rank(a).compareTo(rank(b));
          if (r != 0) return r;
          return (b.openedAt ?? DateTime(2000)).compareTo(a.openedAt ?? DateTime(2000));
        });
        return list;
      });

  /// "Estou ciente": para de lembrar desse alerta até surgir um problema novo.
  Future<void> ackAlerts(List<String> ids, {required String byName}) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.update(_db.collection('monitoring_alerts').doc(id), {
        'acked': true,
        'ackedAt': FieldValue.serverTimestamp(),
        'ackedBy': byName,
        'ackedVia': 'app',
        'notifyPending': false,
      });
    }
    await batch.commit();
  }

  /// Configuração dos avisos da usina no WhatsApp do admin.
  Future<void> setAdminNotify(String plantId, Map<String, dynamic> values) =>
      _db.collection('monitoring_plants').doc(plantId).set({
        'adminNotify': {...values, 'setByAdmin': true, 'legacy': false},
      }, SetOptions(merge: true));

  /// Pede ao bot um teste (resumo + verificação agora) no WhatsApp de quem pediu.
  Future<Map<String, dynamic>?> requestNotifyTest({
    required String plantId,
    required String companyId,
    required String requestedBy,
  }) async {
    final ref = await _db.collection('plant_notify_requests').add({
      'plantId': plantId,
      'companyId': companyId,
      'requestedBy': requestedBy,
      'action': 'test',
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      final snap = await ref
          .snapshots()
          .firstWhere((s) => ['done', 'error'].contains(s.data()?['status']))
          .timeout(const Duration(seconds: 60));
      return snap.data();
    } on TimeoutException {
      return null;
    }
  }

  Future<void> linkClient(String plantId, {String? clientId, String? clientName}) =>
      _db.collection('monitoring_plants').doc(plantId).update({
        'clientId': clientId,
        'clientName': clientName,
        'linkedAt': FieldValue.serverTimestamp(),
      });

  // ───── Microserviço ─────

  Future<String> _baseUrl() async {
    if (_envUrl.trim().isNotEmpty) return _normalize(_envUrl);
    if (_cachedUrl != null) return _cachedUrl!;
    final doc = await _db.collection('system_config').doc('global_settings').get();
    final url = (doc.data()?['monitoringServiceUrl'] ?? '').toString().trim();
    if (url.isEmpty) {
      throw MonitoringApiException(
          'Serviço de monitoramento ainda não configurado (system_config/global_settings.monitoringServiceUrl).');
    }
    return _cachedUrl = _normalize(url);
  }

  static String _normalize(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw MonitoringApiException('Sessão expirada. Entre novamente.');
    final token = await user.getIdToken();
    final resp = await http
        .post(
          Uri.parse('${await _baseUrl()}$path'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 90));
    Map<String, dynamic> json;
    try {
      json = Map<String, dynamic>.from(jsonDecode(resp.body) as Map);
    } catch (_) {
      throw MonitoringApiException('Resposta inválida do servidor (HTTP ${resp.statusCode}).');
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw MonitoringApiException((json['error'] ?? 'Erro HTTP ${resp.statusCode}').toString(),
          json['code']?.toString());
    }
    return json;
  }

  /// Valida o login no portal do fabricante e importa as usinas. Retorna o nº de usinas.
  Future<int> createAccount({
    required InverterBrand brand,
    required String label,
    required String username,
    required String password,
    Map<String, String> extra = const {},
  }) async {
    final r = await _post('/monitoring/accounts', {
      'brand': brand.id,
      'label': label,
      'username': username,
      'password': password,
      'extra': extra,
    });
    return (r['plantsCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> syncAccount(String accountId) async {
    final r = await _post('/monitoring/accounts/sync', {'accountId': accountId});
    if (r['ok'] == false) throw MonitoringApiException((r['error'] ?? 'Falha ao sincronizar').toString());
  }

  /// Sincroniza as contas da empresa e verifica os alertas na hora.
  Future<Map<String, dynamic>> checkAlertsNow() => _post('/monitoring/alerts/check', const {});

  Future<void> deleteAccount(String accountId) => _post('/monitoring/accounts/delete', {'accountId': accountId});
}
