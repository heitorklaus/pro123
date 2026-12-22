import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Nota fiscal de serviço (NFS-e) emitida pelo backend (coleção `nfse_invoices`).
class NfseInvoice {
  final String id;
  final String status; // processing | authorized | rejected | unknown | cancelled
  final String environment; // homologacao | producao
  final String clientName;
  final String? clientId;
  final String tomadorDoc;
  final double valor;
  final String descricao;
  final String numero;
  final String chaveAcesso;
  final String idDps;
  final String? error;
  final String nfseXml;
  final DateTime? createdAt;
  final DateTime? authorizedAt;

  NfseInvoice.fromDoc(DocumentSnapshot<Map<String, dynamic>> d)
      : id = d.id,
        status = (d.data()?['status'] as String?) ?? 'processing',
        environment = (d.data()?['environment'] as String?) ?? 'homologacao',
        clientName = (d.data()?['clientName'] as String?) ?? '',
        clientId = d.data()?['clientId'] as String?,
        tomadorDoc = (d.data()?['tomadorDoc'] as String?) ?? '',
        valor = (d.data()?['valor'] as num?)?.toDouble() ?? 0,
        descricao = (d.data()?['descricao'] as String?) ?? '',
        numero = (d.data()?['numero'] as String?) ?? '',
        chaveAcesso = (d.data()?['chaveAcesso'] as String?) ?? '',
        idDps = (d.data()?['idDps'] as String?) ?? '',
        error = d.data()?['error'] as String?,
        nfseXml = (d.data()?['nfseXml'] as String?) ?? '',
        createdAt = (d.data()?['createdAt'] as Timestamp?)?.toDate(),
        authorizedAt = (d.data()?['authorizedAt'] as Timestamp?)?.toDate();

  bool get isTest => environment != 'producao';
  bool get isAuthorized => status == 'authorized';
}

/// Cidade no mapa da NF (coleção `nfse_city_config`, editada só pelo superAdmin).
/// Documento `UF-XX` vale para o estado inteiro.
class NfseCity {
  final String id;
  final String ibge;
  final String city;
  final String uf;
  final String? manualStatus; // ok | blocked | null (segue o automático)
  final String? autoStatus; // ok | blocked (consulta ao convênio)
  final String provider; // gov | api
  final String? apiProvider;
  final String note;
  final String source; // seed | manual | auto
  final DateTime? updatedAt;

  NfseCity({
    required this.id,
    required this.ibge,
    required this.city,
    required this.uf,
    this.manualStatus,
    this.autoStatus,
    this.provider = 'gov',
    this.apiProvider,
    this.note = '',
    this.source = 'manual',
    this.updatedAt,
  });

  factory NfseCity.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return NfseCity(
      id: d.id,
      ibge: (m['ibge'] as String?) ?? '',
      city: (m['city'] as String?) ?? '',
      uf: (m['uf'] as String?) ?? '',
      manualStatus: m['manualStatus'] as String?,
      autoStatus: m['autoStatus'] as String?,
      provider: (m['provider'] as String?) ?? 'gov',
      apiProvider: m['apiProvider'] as String?,
      note: (m['note'] as String?) ?? '',
      source: (m['source'] as String?) ?? 'manual',
      updatedAt: (m['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  bool get isState => id.startsWith('UF-');
  String get effectiveStatus => manualStatus ?? autoStatus ?? 'ok';

  /// Não emite direto com o Governo (bloqueada ou desviada para um serviço de API).
  bool get notDirect => effectiveStatus == 'blocked' || provider == 'api';
  String get label => isState ? 'Estado inteiro – $uf' : '$city – $uf';
}

String normCity(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const to = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

class NfseRepository {
  final FirebaseFirestore _fs;
  NfseRepository([FirebaseFirestore? fs]) : _fs = fs ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> companyRef(String cid) => _fs.collection('companies').doc(cid);

  Stream<List<NfseInvoice>> invoices(String companyId) => _fs
      .collection('nfse_invoices')
      .where('companyId', isEqualTo: companyId)
      .snapshots()
      .map((s) => s.docs.map(NfseInvoice.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(2100)).compareTo(a.createdAt ?? DateTime(2100))));

  Future<void> saveSettings(String companyId, Map<String, dynamic> values) => companyRef(companyId).set({
        'nfse': {...values, 'updatedAt': FieldValue.serverTimestamp()},
      }, SetOptions(merge: true));

  /// Cria um pedido para o backend e espera a resposta (done/error).
  Future<Map<String, dynamic>?> request({
    required String action,
    required String companyId,
    required String userId,
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final ref = await _fs.collection('nfse_requests').add({
      'action': action,
      'companyId': companyId,
      'requestedBy': userId,
      'payload': payload,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      final snap = await ref
          .snapshots()
          .firstWhere((s) => ['done', 'error'].contains(s.data()?['status']))
          .timeout(timeout);
      return {...?snap.data(), 'requestId': ref.id};
    } on TimeoutException {
      return null;
    }
  }

  /// Envia o certificado A1: o backend lê, valida, guarda criptografado e apaga o envio.
  Future<Map<String, dynamic>?> uploadCertificate({
    required String companyId,
    required String userId,
    required Uint8List pfx,
    required String password,
  }) async {
    await _fs.collection('nfse_cert_uploads').doc(companyId).set({
      'pfxB64': base64Encode(pfx),
      'password': password,
      'requestedBy': userId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return request(action: 'cert_upload', companyId: companyId, userId: userId);
  }

  // ── Mapa de cidades (superAdmin) ─────────────────────────────────────────
  Stream<List<NfseCity>> cities() => _fs.collection('nfse_city_config').snapshots().map((s) =>
      s.docs.map(NfseCity.fromDoc).toList()..sort((a, b) => '${a.uf}${a.city}'.compareTo('${b.uf}${b.city}')));

  Future<void> saveCity({
    required String id,
    required String ibge,
    required String city,
    required String uf,
    required String? manualStatus,
    required String provider,
    String? apiProvider,
    required String note,
  }) =>
      _fs.collection('nfse_city_config').doc(id).set({
        'ibge': ibge,
        'city': city,
        'uf': uf.toUpperCase(),
        'manualStatus': manualStatus,
        'provider': provider,
        'apiProvider': apiProvider,
        'note': note,
        'source': 'manual',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  Future<void> deleteCity(String id) => _fs.collection('nfse_city_config').doc(id).delete();

  DocumentReference<Map<String, dynamic>> get globalSettingsRef => _fs.collection('nfse_settings').doc('global');
}
