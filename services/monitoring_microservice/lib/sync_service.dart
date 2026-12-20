import 'adapters/adapter.dart';
import 'adapters/apsystems.dart';
import 'adapters/auxsol.dart';
import 'adapters/deye.dart';
import 'adapters/goodwe.dart';
import 'adapters/growatt.dart';
import 'adapters/hoymiles.dart';
import 'adapters/huawei.dart';
import 'adapters/solis.dart';
import 'alert_service.dart';
import 'crypto_box.dart';
import 'firestore_admin.dart';

/// Coleções:
/// - monitoring_credentials/{accountId}  → só backend (senha criptografada)
/// - monitoring_accounts/{accountId}     → leitura pela empresa (sem segredo)
/// - monitoring_plants/{accountId_extId} → leitura pela empresa; admin vincula cliente
/// - monitoring_plants/{id}/daily/{yyyy-MM-dd}
class SyncService {
  static final Map<String, InverterAdapter> adapters = {
    'growatt': GrowattAdapter(),
    'goodwe': GoodweAdapter(),
    'huawei': HuaweiAdapter(),
    'deye': DeyeAdapter(),
    'auxsol': AuxsolAdapter(),
    'solis': SolisAdapter(),
    'hoymiles': HoymilesAdapter(),
    'apsystems': ApsystemsAdapter(),
  };

  /// Marcas e se estão ativas neste servidor.
  static Map<String, bool> brandsAvailability() => {
        'growatt': true,
        'goodwe': true,
        'huawei': true,
        'deye': DeyeAdapter.isConfigured,
        'sungrow': false,
        'solis': true,
        'auxsol': true,
        'hoymiles': true,
        'apsystems': true,
      };

  static String plantDocId(String accountId, String externalId) =>
      '${accountId}_${externalId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-')}';

  /// Valida a credencial no portal do fabricante, salva e importa as usinas.
  static Future<Map<String, dynamic>> createAccount({
    required String companyId,
    required String createdByUserId,
    required String createdByUserName,
    required String brand,
    required String label,
    required String username,
    required String password,
    required Map<String, dynamic> extra,
  }) async {
    final adapter = adapters[brand];
    if (adapter == null || brandsAvailability()[brand] != true) {
      throw ProviderError('Marca "$brand" ainda nao disponivel.');
    }
    final cred = InverterCredential(brand: brand, username: username, password: password, extra: extra);
    final plants = await adapter.fetchPlants(cred); // lança CredentialError se login falhar

    // Mesma conta já conectada nesta empresa? Atualiza em vez de duplicar.
    String? existing;
    for (final d in await FirestoreAdmin.where('monitoring_credentials', 'username', username)) {
      if (d.data['companyId'] == companyId && d.data['brand'] == brand) existing = d.id;
    }
    final id = existing ?? FirestoreAdmin.newId();
    final now = DateTime.now();
    await FirestoreAdmin.set('monitoring_credentials/$id', {
      'companyId': companyId,
      'brand': brand,
      'username': username,
      'passwordEnc': await CryptoBox.encrypt(password),
      'extra': extra,
      'createdAt': now,
    }, merge: false);
    await FirestoreAdmin.set('monitoring_accounts/$id', {
      'companyId': companyId,
      'brand': brand,
      'label': label.isEmpty ? username : label,
      'username': username,
      'status': 'ok',
      'errorMessage': null,
      'plantsCount': plants.length,
      'lastSyncAt': now,
      'createdAt': now,
      'createdByUserId': createdByUserId,
      'createdByUserName': createdByUserName,
    }, merge: false);
    await _savePlants(id, companyId, brand, plants);
    return {'accountId': id, 'plantsCount': plants.length};
  }

  static Future<void> deleteAccount(String accountId) async {
    final plants = await FirestoreAdmin.where('monitoring_plants', 'accountId', accountId);
    for (final p in plants) {
      for (final d in await FirestoreAdmin.list('${p.path}/daily')) {
        await FirestoreAdmin.delete(d.path);
      }
      await FirestoreAdmin.delete(p.path);
    }
    await FirestoreAdmin.delete('monitoring_credentials/$accountId');
    await FirestoreAdmin.delete('monitoring_accounts/$accountId');
  }

  /// Sincroniza uma conta. Nunca lança: grava o erro na conta.
  static Future<Map<String, dynamic>> syncAccount(String accountId) async {
    final c = await FirestoreAdmin.get('monitoring_credentials/$accountId');
    if (c == null) return {'ok': false, 'error': 'Conta nao encontrada'};
    final brand = c['brand'].toString();
    final companyId = c['companyId'].toString();
    try {
      final adapter = adapters[brand];
      if (adapter == null) throw ProviderError('Marca $brand sem adaptador.');
      final cred = InverterCredential(
        brand: brand,
        username: c['username'].toString(),
        password: await CryptoBox.decrypt(c['passwordEnc'].toString()),
        extra: Map<String, dynamic>.from(c['extra'] as Map? ?? const {}),
      );
      final plants = await adapter.fetchPlants(cred);
      await _savePlants(accountId, companyId, brand, plants);
      await FirestoreAdmin.set('monitoring_accounts/$accountId', {
        'status': 'ok',
        'errorMessage': null,
        'plantsCount': plants.length,
        'lastSyncAt': DateTime.now(),
      });
      return {'ok': true, 'plantsCount': plants.length};
    } catch (e) {
      await FirestoreAdmin.set('monitoring_accounts/$accountId', {
        'status': e is CredentialError ? 'invalid_credentials' : 'error',
        'errorMessage': e.toString(),
        'lastAttemptAt': DateTime.now(),
      });
      return {'ok': false, 'error': e.toString()};
    }
  }

  static bool _running = false;

  /// Roda em loop pelo servidor (a cada N minutos).
  static Future<void> syncAll() async {
    if (_running) return;
    _running = true;
    final started = DateTime.now();
    var ok = 0, fail = 0;
    try {
      final creds = await FirestoreAdmin.list('monitoring_credentials');
      for (final c in creds) {
        final r = await syncAccount(c.id);
        r['ok'] == true ? ok++ : fail++;
      }
    } catch (e) {
      print('❌ [monitoring] syncAll falhou: $e');
    } finally {
      _running = false;
      print('🔄 [monitoring] sync concluido: $ok ok, $fail falhas em '
          '${DateTime.now().difference(started).inSeconds}s');
    }
    // Alertas de usina parada / sem comunicação (verificação diária + resolvidos).
    await AlertService.afterSync();
  }

  static Future<void> _savePlants(
      String accountId, String companyId, String brand, List<PlantSnapshot> plants) async {
    final now = DateTime.now();
    for (final p in plants) {
      final docId = plantDocId(accountId, p.externalId);
      final path = 'monitoring_plants/$docId';
      // merge: preserva clientId/clientName que o admin vinculou.
      await FirestoreAdmin.set(path, {
        'companyId': companyId,
        'accountId': accountId,
        'brand': brand,
        'externalId': p.externalId,
        'name': p.name,
        'capacityKwp': p.capacityKwp,
        'currentPowerKw': p.currentPowerKw,
        'todayKwh': p.todayKwh,
        'monthKwh': p.monthKwh,
        'totalKwh': p.totalKwh,
        'status': p.status,
        'lastUpdate': p.lastUpdate ?? now,
        'syncedAt': now,
      });
      final days = {for (final d in p.daily) ymd(d.date): d.kwh};
      if (p.todayKwh != null) days[ymd(now)] = p.todayKwh!;
      for (final e in days.entries) {
        await FirestoreAdmin.set('$path/daily/${e.key}', {
          'date': e.key,
          'kwh': e.value,
          'companyId': companyId,
        });
      }
    }
  }
}
