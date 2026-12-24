import 'adapters/adapter.dart';
import 'firestore_admin.dart';

/// Alertas de usina (detecção). O envio (WhatsApp/push) e o "CIENTE" ficam
/// no mavis-bot, que observa os campos `notifyPending` / `resolvedPending`.
///
/// monitoring_alerts/{plantDocId__tipo} (um documento por problema; ao voltar
/// a falhar depois de resolvido, o mesmo documento vira um problema novo):
///   companyId, plantId, plantName, brand, clientName, type, title, detail,
///   status: open|resolved, openedAt, lastSeenAt, resolvedAt,
///   acked, ackedAt, ackedBy, ackedVia, notifyPending, resolvedPending
class AlertService {
  /// Hora local da verificação diária (padrão 10h) e fuso (padrão Brasília, -3).
  static int get checkHour => int.tryParse(env('MONITORING_ALERT_HOUR', '10')) ?? 10;
  static int get tzOffset => int.tryParse(env('MONITORING_TZ_OFFSET', '-3')) ?? -3;

  /// Janela solar diurna para alertas de "Sem comunicação" (padrão 08h às 17h).
  /// À noite/madrugada, inversores e microinversores desligam por falta de sol.
  static int get offlineStartHour => int.tryParse(env('MONITORING_OFFLINE_START_HOUR', '8')) ?? 8;
  static int get offlineEndHour => int.tryParse(env('MONITORING_OFFLINE_END_HOUR', '17')) ?? 17;

  static bool isDaylightWindow(DateTime local) =>
      local.hour >= offlineStartHour && local.hour < offlineEndHour;

  static DateTime localNow() => DateTime.now().toUtc().add(Duration(hours: tzOffset));

  static const _titles = {
    'stopped': 'Usina parada',
    'offline': 'Sem comunicação',
    'alarm': 'Inversor em alarme',
    'account_error': 'Conta do portal com erro',
  };

  static String alertId(String plantId, String type) => '${plantId}__$type';

  /// Tempo que um erro de conta (que não seja senha errada) precisa durar para virar aviso.
  /// Evita avisos por limite de chamadas ou instabilidade passageira do portal.
  static Duration get accountErrorGrace =>
      Duration(minutes: int.tryParse(env('MONITORING_ACCOUNT_ERROR_GRACE_MIN', '120')) ?? 120);

  static String _brandLabel(String b) => const {
        'growatt': 'Growatt',
        'goodwe': 'GoodWe',
        'huawei': 'Huawei',
        'deye': 'Deye',
        'solis': 'Solis',
        'auxsol': 'Auxsol',
        'hoymiles': 'Hoymiles',
        'apsystems': 'APsystems',
        'sungrow': 'Sungrow',
      }[b] ??
      b;

  static String _kwh(double v) => '${v.toStringAsFixed(v >= 100 ? 0 : 1).replaceAll('.', ',')} kWh';

  static bool _running = false;
  static String? _lastDailyRun;

  /// Chamado após cada sincronização: roda a verificação completa uma vez por
  /// dia (a partir da hora configurada) e, nas outras vezes, só fecha os
  /// problemas resolvidos.
  static Future<void> afterSync() async {
    final now = localNow();
    final today = ymd(now);
    if (now.hour >= checkHour && now.hour < offlineEndHour && _lastDailyRun != today) {
      final done = await FirestoreAdmin.get('monitoring_alert_runs/$today');
      if (done == null) {
        await runCheck(daily: true);
        return;
      }
      _lastDailyRun = today;
    }
    await runCheck(daily: false);
  }

  /// Verifica todas as empresas (ou só uma).
  /// [daily]: abre alertas novos e repete o aviso dos abertos e não confirmados.
  /// Sem [daily]: só marca como resolvidos os que voltaram ao normal.
  static Future<Map<String, dynamic>> runCheck({bool daily = true, String? companyId}) async {
    if (_running) return {'ok': false, 'error': 'Verificação já em andamento.'};
    _running = true;
    final now = DateTime.now();
    final local = localNow();
    final today = ymd(local);
    final yesterday = ymd(local.subtract(const Duration(days: 1)));
    var opened = 0, reminded = 0, resolved = 0, open = 0;
    try {
      final plants = companyId == null
          ? await FirestoreAdmin.list('monitoring_plants')
          : await FirestoreAdmin.where('monitoring_plants', 'companyId', companyId);
      final accounts = {
        for (final a in companyId == null
            ? await FirestoreAdmin.list('monitoring_accounts')
            : await FirestoreAdmin.where('monitoring_accounts', 'companyId', companyId))
          a.id: a.data
      };
      final existing = {
        for (final a in companyId == null
            ? await FirestoreAdmin.list('monitoring_alerts')
            : await FirestoreAdmin.where('monitoring_alerts', 'companyId', companyId))
          a.id: a.data
      };

      // Problemas encontrados agora: id › dados.
      final found = <String, Map<String, dynamic>>{};

      // Contas que têm pelo menos uma usina com "Avisar problemas desta usina" ligado.
      final notifyAccounts = <String>{
        for (final p in plants)
          if ((p.data['adminNotify'] as Map?)?['enabled'] == true) (p.data['accountId'] ?? '').toString(),
      };

      // Conta com erro: um alerta só, em vez de um por usina.
      final badAccounts = <String>{};
      for (final e in accounts.entries) {
        final st = (e.value['status'] ?? 'ok').toString();
        if (st == 'ok') continue;
        badAccounts.add(e.key);
        // Só avisa se alguém pediu aviso de alguma usina dessa conta.
        if (!notifyAccounts.contains(e.key)) continue;
        // Erro passageiro (limite de chamadas, rede): só avisa se já dura [accountErrorGrace].
        if (st != 'invalid_credentials') {
          final lastOk = e.value['lastSyncAt'];
          if (lastOk is DateTime && now.difference(lastOk) < accountErrorGrace) continue;
        }
        final brand = (e.value['brand'] ?? '').toString();
        found[alertId(e.key, 'account_error')] = {
          'companyId': e.value['companyId'],
          'plantId': e.key,
          'plantName': (e.value['label'] ?? e.value['username'] ?? 'Conta ${_brandLabel(brand)}').toString(),
          'brand': brand,
          'type': 'account_error',
          'detail': st == 'invalid_credentials'
              ? 'O portal ${_brandLabel(brand)} recusou o login. As usinas dessa conta não estão sendo atualizadas.'
              : 'Não foi possível sincronizar com o portal ${_brandLabel(brand)}: ${e.value['errorMessage'] ?? 'erro'}',
        };
      }

      for (final p in plants) {
        final d = p.data;
        if (badAccounts.contains(d['accountId'])) continue; // dados desatualizados
        final status = (d['status'] ?? 'unknown').toString();
        final brand = (d['brand'] ?? '').toString();
        final base = {
          'companyId': d['companyId'],
          'plantId': p.id,
          'plantName': (d['name'] ?? 'Usina').toString(),
          'brand': brand,
          'clientName': d['clientName'],
        };
        if (status == 'offline') {
          final offlineId = alertId(p.id, 'offline');
          final wasOfflineOpen = existing[offlineId]?['status'] == 'open';
          if (isDaylightWindow(local) || wasOfflineOpen) {
            found[offlineId] = {
              ...base,
              'type': 'offline',
              'detail': 'O portal ${_brandLabel(brand)} não recebe dados dessa usina (Wi-Fi ou datalogger).',
            };
          }
          continue;
        }
        if (status == 'alarm') {
          found[alertId(p.id, 'alarm')] = {
            ...base,
            'type': 'alarm',
            'detail': 'O portal ${_brandLabel(brand)} mostra o inversor em alarme.',
          };
        }
        // Parada: gerou ontem e hoje nada (só depois da hora da verificação).
        if (local.hour >= checkHour || existing[alertId(p.id, 'stopped')]?['status'] == 'open') {
          final todayKwh = toDouble(d['todayKwh']) ?? 0;
          final power = toDouble(d['currentPowerKw']) ?? 0;
          if (todayKwh <= 0.05 && power <= 0) {
            final y = await FirestoreAdmin.get('${p.path}/daily/$yesterday');
            final yKwh = toDouble(y?['kwh']) ?? 0;
            final wasOpen = existing[alertId(p.id, 'stopped')]?['status'] == 'open';
            if (yKwh > 0.5 || wasOpen) {
              found[alertId(p.id, 'stopped')] = {
                ...base,
                'type': 'stopped',
                'detail': yKwh > 0.5
                    ? 'Gerou ${_kwh(yKwh)} ontem e hoje está em 0 kWh.'
                    : 'Continua sem gerar hoje.',
              };
            }
          }
        }
      }

      // Abre / reabre / lembra.
      for (final e in found.entries) {
        final old = existing[e.key];
        final isOpen = old != null && old['status'] == 'open';
        final data = <String, dynamic>{
          ...e.value,
          'title': _titles[e.value['type']],
          'lastSeenAt': now,
        };
        if (!isOpen) {
          if (!daily && e.value['type'] == 'stopped') continue;
          // Voltou a falhar logo depois de resolver um problema que já tinha "CIENTE":
          // reabre sem mandar mensagem de novo.
          final resolvedAt = old?['resolvedAt'];
          final recentAck = old != null &&
              old['acked'] == true &&
              resolvedAt is DateTime &&
              now.difference(resolvedAt) < const Duration(hours: 24);
          data.addAll({
            'status': 'open',
            'openedAt': now,
            'openedDay': today,
            'resolvedAt': null,
            'acked': recentAck,
            'ackedAt': recentAck ? old['ackedAt'] : null,
            'ackedBy': recentAck ? old['ackedBy'] : null,
            'ackedVia': recentAck ? old['ackedVia'] : null,
            'notifyPending': !recentAck,
            'resolvedPending': false,
            'lastNotifyDay': today,
          });
          opened++;
        } else if (daily && old['acked'] != true && old['lastNotifyDay'] != today) {
          data['notifyPending'] = true; // lembrete diário até alguém dar "CIENTE"
          data['lastNotifyDay'] = today;
          reminded++;
        }
        await FirestoreAdmin.set('monitoring_alerts/${e.key}', data);
        open++;
      }

      // Resolve o que voltou ao normal.
      for (final e in existing.entries) {
        if (e.value['status'] != 'open' || found.containsKey(e.key)) continue;
        if (companyId != null && e.value['companyId'] != companyId) continue;
        await FirestoreAdmin.set('monitoring_alerts/${e.key}', {
          'status': 'resolved',
          'resolvedAt': now,
          'notifyPending': false,
          'resolvedPending': true,
        });
        resolved++;
      }

      if (daily && companyId == null) {
        await FirestoreAdmin.set('monitoring_alert_runs/$today', {'ranAt': now, 'opened': opened, 'open': open});
        _lastDailyRun = today;
      }
      print('🚨 [alerts] ${daily ? 'verificação' : 'revisão'}: $opened novos, $reminded lembretes, '
          '$resolved resolvidos, $open abertos');
      return {'ok': true, 'opened': opened, 'reminded': reminded, 'resolved': resolved, 'open': open};
    } catch (e) {
      print('❌ [alerts] falhou: $e');
      return {'ok': false, 'error': e.toString()};
    } finally {
      _running = false;
    }
  }
}
