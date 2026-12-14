import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import '../../../auth/domain/models/user_model.dart';
import '../ecr_distributors_seed.dart';
import '../../domain/models/ecr_models.dart';

/// Repositório central do Fator Nacional e Tabela de Tarifas ECR por distribuidora.
/// A edição da tabela padrão e do fator nacional é restrita a `heitorklaus@hotmail.com`.
class EcrRepository {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _configCollection = 'ecr_config';
  static const String _globalDocId = 'global';
  static const String _distributorsCollection = 'ecr_distributors';

  static EcrNationalConfig? _cachedNational;
  static List<EcrDistributorTariff>? _cachedDistributors;

  static Future<EcrNationalConfig> loadNationalConfig({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cachedNational != null) {
      return _cachedNational!;
    }
    try {
      final doc =
          await _db.collection(_configCollection).doc(_globalDocId).get();
      if (doc.exists && doc.data() != null) {
        _cachedNational = EcrNationalConfig.fromMap(doc.data());
        return _cachedNational!;
      }
    } catch (_) {}
    _cachedNational = const EcrNationalConfig();
    return _cachedNational!;
  }

  static Future<void> saveNationalConfig(
    EcrNationalConfig config, {
    required String? userEmail,
  }) async {
    if (!UserModel.isMasterEmail(userEmail)) {
      throw Exception('Apenas heitorklaus@hotmail.com pode alterar o fator nacional.');
    }
    await _db
        .collection(_configCollection)
        .doc(_globalDocId)
        .set(config.toMap(), SetOptions(merge: true));
    _cachedNational = config;
  }

  static Future<List<EcrDistributorTariff>> loadDistributors({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cachedDistributors != null) {
      return _cachedDistributors!;
    }
    try {
      final snap = await _db.collection(_distributorsCollection).get();
      if (snap.docs.isNotEmpty) {
        final list = snap.docs
            .map((d) => EcrDistributorTariff.fromMap(d.data()))
            .toList()
          ..sort((a, b) => a.sigla.toLowerCase().compareTo(b.sigla.toLowerCase()));
        _cachedDistributors = list;
        return list;
      }
    } catch (_) {}

    final seed = List<EcrDistributorTariff>.from(
      EcrDistributorsSeed.defaultTariffs,
    )..sort((a, b) => a.sigla.toLowerCase().compareTo(b.sigla.toLowerCase()));
    _cachedDistributors = seed;
    return seed;
  }

  static Future<void> upsertDistributor(
    EcrDistributorTariff tariff, {
    required String? userEmail,
  }) async {
    if (!UserModel.isMasterEmail(userEmail)) {
      throw Exception('Apenas heitorklaus@hotmail.com pode editar tarifas padrão.');
    }
    await _db
        .collection(_distributorsCollection)
        .doc(tariff.cnpj)
        .set(tariff.toMap(), SetOptions(merge: true));
    _cachedDistributors = null;
  }

  static Future<int> importDistributorsBatch(
    List<EcrDistributorTariff> tariffs, {
    required String? userEmail,
  }) async {
    if (!UserModel.isMasterEmail(userEmail)) {
      throw Exception('Apenas heitorklaus@hotmail.com pode importar a tabela.');
    }
    final batch = _db.batch();
    for (final t in tariffs) {
      if (t.cnpj.isEmpty) continue;
      final ref = _db.collection(_distributorsCollection).doc(t.cnpj);
      batch.set(ref, t.toMap(), SetOptions(merge: true));
    }
    await batch.commit();
    _cachedDistributors = null;
    return tariffs.length;
  }

  /// Importação opcional da API de dados abertos da ANEEL (resource 2026: e8717aa8-2521-453f-bf16-fbb9a16eea39)
  static Future<List<EcrDistributorTariff>> fetchFromAneelApi({
    String resourceId = 'e8717aa8-2521-453f-bf16-fbb9a16eea39',
  }) async {
    final filters = jsonEncode({
      'DscBaseTarifaria': 'Tarifa de Aplicação',
      'DscDetalheConsumidor': 'SCEE',
      'DscSubGrupoTarifario': 'B1',
      'DscSubClasseConsumidor': 'Residencial',
      'DscModalidadeTarifaria': 'Convencional',
    });
    final uri = Uri.https(
      'dadosabertos.aneel.gov.br',
      '/api/3/action/datastore_search',
      {
        'resource_id': resourceId,
        'filters': filters,
        'limit': '5000',
      },
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('ANEEL API retornou HTTP ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final records =
        (body['result']?['records'] as List?)?.cast<Map<String, dynamic>>() ??
            [];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final Map<String, Map<String, dynamic>> grouped = {};
    for (final r in records) {
      final start = DateTime.tryParse(
        (r['DatInicioVigencia'] as String? ?? '').split('T').first,
      );
      final end = DateTime.tryParse(
        (r['DatFimVigencia'] as String? ?? '').split('T').first,
      );
      if (start != null && today.isBefore(start)) continue;
      if (end != null && today.isAfter(end)) continue;

      final cnpj =
          (r['NumCNPJDistribuidora'] as String? ?? '').replaceAll(RegExp(r'\D'), '');
      if (cnpj.isEmpty) continue;
      final sigla = (r['SigAgente'] as String? ?? '').trim();
      final comp = (r['DscComponenteTarifario'] as String? ?? '').trim();
      final rawVal = (r['VlrComponenteTarifario'] ?? '').toString().replaceAll(',', '.');
      final valKwh = (double.tryParse(rawVal) ?? 0.0) / 1000.0;

      grouped.putIfAbsent(cnpj, () => {
        'sigla': sigla,
        'cnpj': cnpj,
        'tusd': 0.0,
        'te': 0.0,
        'fioB': 0.0,
        'vigencia': end != null
            ? '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}'
            : '2027-12-31',
      });
      if (comp == 'TUSD') grouped[cnpj]!['tusd'] = valKwh;
      if (comp == 'TE') grouped[cnpj]!['te'] = valKwh;
      if (comp == 'TUSD_FioB') grouped[cnpj]!['fioB'] = valKwh;
    }

    final existingByCnpj = {
      for (final d in EcrDistributorsSeed.defaultTariffs) d.cnpj: d,
    };

    final List<EcrDistributorTariff> parsed = [];
    for (final g in grouped.values) {
      final cnpj = g['cnpj'] as String;
      final tusd = g['tusd'] as double;
      final te = g['te'] as double;
      final fioB = g['fioB'] as double;
      final prev = existingByCnpj[cnpj];
      final base = (tusd + te - (fioB * 0.75)).clamp(0.0, double.infinity);
      parsed.add(
        EcrDistributorTariff(
          sigla: (g['sigla'] as String).isNotEmpty
              ? g['sigla'] as String
              : (prev?.sigla ?? cnpj),
          cnpj: cnpj,
          tusdScee: tusd,
          teScee: te,
          fioB: fioB > 0 ? fioB : (prev?.fioB ?? 0.0),
          gd3Pago: prev?.gd3Pago,
          ecrGd22027: double.parse((base * 0.524).toStringAsFixed(5)),
          vigenciaAte: g['vigencia'] as String,
          menor700Gwh: prev?.menor700Gwh ?? false,
        ),
      );
    }
    return parsed;
  }
}
