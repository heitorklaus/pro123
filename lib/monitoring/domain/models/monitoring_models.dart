import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Campo extra pedido no cadastro de uma conta (ex.: servidor regional).
class BrandExtraField {
  final String key;
  final String label;
  final String hint;
  const BrandExtraField(this.key, this.label, this.hint);
}

enum InverterBrand { growatt, goodwe, huawei, deye, sungrow, solis, auxsol, hoymiles, apsystems }

extension InverterBrandInfo on InverterBrand {
  String get id => name;

  String get label => const {
        InverterBrand.growatt: 'Growatt',
        InverterBrand.goodwe: 'GoodWe',
        InverterBrand.huawei: 'Huawei',
        InverterBrand.deye: 'Deye',
        InverterBrand.sungrow: 'Sungrow',
        InverterBrand.solis: 'Solis',
        InverterBrand.auxsol: 'Auxsol',
        InverterBrand.hoymiles: 'Hoymiles',
        InverterBrand.apsystems: 'APsystems',
      }[this]!;

  String get portal => const {
        InverterBrand.growatt: 'ShineServer / ShinePhone',
        InverterBrand.goodwe: 'SEMS Portal',
        InverterBrand.huawei: 'FusionSolar',
        InverterBrand.deye: 'Deye Cloud',
        InverterBrand.sungrow: 'iSolarCloud',
        InverterBrand.solis: 'SolisCloud',
        InverterBrand.auxsol: 'AuxSol Cloud',
        InverterBrand.hoymiles: 'S-Miles Cloud',
        InverterBrand.apsystems: 'EMA (OpenAPI)',
      }[this]!;

  Color get color => const {
        InverterBrand.growatt: Color(0xFFF59E0B),
        InverterBrand.goodwe: Color(0xFFEF4444),
        InverterBrand.huawei: Color(0xFFDC2626),
        InverterBrand.deye: Color(0xFF0EA5E9),
        InverterBrand.sungrow: Color(0xFF2563EB),
        InverterBrand.solis: Color(0xFF10B981),
        InverterBrand.auxsol: Color(0xFF8B5CF6),
        InverterBrand.hoymiles: Color(0xFFF97316),
        InverterBrand.apsystems: Color(0xFF16A34A),
      }[this]!;

  /// Marcas que dependem de aprovação do fabricante (fase 2).
  bool get comingSoon =>
      this == InverterBrand.sungrow;

  String get usernameLabel => this == InverterBrand.huawei
      ? 'Usuário de API (Northbound)'
      : this == InverterBrand.growatt
          ? 'Usuário do ShineServer'
      : this == InverterBrand.deye
          ? 'E-mail da conta Deye Cloud'
          : this == InverterBrand.auxsol
              ? 'E-mail da conta AuxSol Cloud'
              : this == InverterBrand.hoymiles
                  ? 'Usuário / e-mail do S-Miles'
                  : this == InverterBrand.apsystems
                      ? 'App Id (OpenAPI APsystems)'
              : this == InverterBrand.solis
                  ? 'KeyId (API SolisCloud)'
              : 'Usuário / e-mail do portal';

  String get passwordLabel => this == InverterBrand.huawei
      ? 'Senha do usuário de API'
      : this == InverterBrand.growatt
          ? 'API token do ShineServer (ou senha do app)'
      : this == InverterBrand.solis
          ? 'KeySecret (API SolisCloud)'
          : this == InverterBrand.apsystems
              ? 'App Secret (OpenAPI APsystems)'
          : 'Senha do portal';

  String get helpText => const {
        InverterBrand.growatt:
            'Use o API token do ShineServer (recomendado, veja o passo a passo abaixo). Com a conta de instalador, todas as usinas dela entram de uma vez.',
        InverterBrand.goodwe:
            'Use o mesmo login do app SEMS Portal (cliente ou instalador). Se nenhuma usina aparecer, informe o ID da usina do SEMS.',
        InverterBrand.huawei:
            'Use um usuário de API criado no FusionSolar (não o login normal). Veja o passo a passo com imagens abaixo.',
        InverterBrand.deye: 'Use o e-mail e a senha da conta Deye Cloud (cliente ou instalador).',
        InverterBrand.sungrow: 'Aguardando aprovação do fabricante.',
        InverterBrand.solis:
            'Use o KeyId e o KeySecret da API SolisCloud (não é o login e a senha do app).',
        InverterBrand.auxsol: 'Use o mesmo e-mail e senha do portal/app AuxSol Cloud (cliente ou instalador).',
        InverterBrand.hoymiles:
            'Use o mesmo login do app S-Miles Installer (instalador) ou S-Miles Enduser (cliente). Contas do app S-Miles Home não são suportadas.',
        InverterBrand.apsystems:
            'Use o App Id e o App Secret da OpenAPI APsystems (não é o login do EMA). A APsystems não informa a potência instantânea, só a energia gerada.',
      }[this]!;

  List<BrandExtraField> get extraFields {
    switch (this) {
      case InverterBrand.growatt:
        return const [
          BrandExtraField('host', 'Servidor (opcional)', 'https://server.growatt.com/'),
        ];
      case InverterBrand.goodwe:
        return const [
          BrandExtraField('stationId', 'ID da usina SEMS (opcional)', 'Ex.: 1a2b3c4d-...'),
        ];
      case InverterBrand.huawei:
        return const [
          BrandExtraField('host', 'Servidor FusionSolar (opcional)', 'Deixe vazio: o sistema encontra (Brasil: la5.fusionsolar.huawei.com)'),
        ];
      case InverterBrand.apsystems:
        return const [
          BrandExtraField('sid', 'ID do sistema (SID) — só para chave de usuário final', 'Deixe vazio se a chave for de instalador'),
        ];
      default:
        return const [];
    }
  }

  static InverterBrand? fromId(String? id) {
    for (final b in InverterBrand.values) {
      if (b.name == id) return b;
    }
    return null;
  }
}

double? _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
DateTime? _t(dynamic v) => v is Timestamp ? v.toDate() : (v is DateTime ? v : null);

/// Conta de portal de inversor cadastrada pelo admin (sem a senha).
class MonitoringAccount {
  final String id;
  final String companyId;
  final String brandId;
  final String label;
  final String username;

  /// ok | error | invalid_credentials
  final String status;
  final String? errorMessage;
  final int plantsCount;
  final DateTime? lastSyncAt;

  MonitoringAccount({
    required this.id,
    required this.companyId,
    required this.brandId,
    required this.label,
    required this.username,
    required this.status,
    this.errorMessage,
    this.plantsCount = 0,
    this.lastSyncAt,
  });

  InverterBrand? get brand => InverterBrandInfo.fromId(brandId);

  factory MonitoringAccount.fromMap(Map<String, dynamic> m, String id) => MonitoringAccount(
        id: id,
        companyId: (m['companyId'] ?? '').toString(),
        brandId: (m['brand'] ?? '').toString(),
        label: (m['label'] ?? m['username'] ?? '').toString(),
        username: (m['username'] ?? '').toString(),
        status: (m['status'] ?? 'ok').toString(),
        errorMessage: m['errorMessage'] as String?,
        plantsCount: (_d(m['plantsCount']) ?? 0).toInt(),
        lastSyncAt: _t(m['lastSyncAt']),
      );
}

enum PlantStatus { online, offline, alarm, unknown }

/// Usina importada de um portal, com os últimos valores lidos.
class MonitoringPlant {
  final String id;
  final String companyId;
  final String accountId;
  final String brandId;
  final String externalId;
  final String name;
  final double? capacityKwp;
  final double? currentPowerKw;
  final double? todayKwh;
  final double? monthKwh;
  final double? totalKwh;
  final PlantStatus status;
  final DateTime? lastUpdate;
  final DateTime? syncedAt;
  final String? clientId;
  final String? clientName;
  final PlantAdminNotify notify;

  MonitoringPlant({
    required this.id,
    required this.companyId,
    required this.accountId,
    required this.brandId,
    required this.externalId,
    required this.name,
    this.capacityKwp,
    this.currentPowerKw,
    this.todayKwh,
    this.monthKwh,
    this.totalKwh,
    this.status = PlantStatus.unknown,
    this.lastUpdate,
    this.syncedAt,
    this.clientId,
    this.clientName,
    this.notify = const PlantAdminNotify(),
  });

  InverterBrand? get brand => InverterBrandInfo.fromId(brandId);
  bool get isLinked => (clientId ?? '').isNotEmpty;

  /// Geração de hoje dividida pela potência instalada (kWh/kWp).
  double? get todayYield =>
      (capacityKwp ?? 0) > 0 && todayKwh != null ? todayKwh! / capacityKwp! : null;

  factory MonitoringPlant.fromMap(Map<String, dynamic> m, String id) => MonitoringPlant(
        id: id,
        companyId: (m['companyId'] ?? '').toString(),
        accountId: (m['accountId'] ?? '').toString(),
        brandId: (m['brand'] ?? '').toString(),
        externalId: (m['externalId'] ?? '').toString(),
        name: (m['name'] ?? 'Usina').toString(),
        capacityKwp: _d(m['capacityKwp']),
        currentPowerKw: _d(m['currentPowerKw']),
        todayKwh: _d(m['todayKwh']),
        monthKwh: _d(m['monthKwh']),
        totalKwh: _d(m['totalKwh']),
        status: PlantStatus.values.firstWhere(
          (s) => s.name == m['status'],
          orElse: () => PlantStatus.unknown,
        ),
        lastUpdate: _t(m['lastUpdate']),
        syncedAt: _t(m['syncedAt']),
        clientId: m['clientId'] as String?,
        clientName: m['clientName'] as String?,
        notify: PlantAdminNotify.fromMap(m['adminNotify']),
      );
}

/// Avisos da usina no WhatsApp do ADMIN (nunca do cliente). Sem configuração = desligado.
class PlantAdminNotify {
  final bool enabled;
  final int intervalHours; // 2, 4, 6 ou 24 (1x por dia)
  final int startHour;
  final int endHour;
  final bool dailySummary;
  final int summaryHour;
  final String? lastProblem;

  const PlantAdminNotify({
    this.enabled = false,
    this.intervalHours = 4,
    this.startHour = 6,
    this.endHour = 18,
    this.dailySummary = false,
    this.summaryHour = 18,
    this.lastProblem,
  });

  factory PlantAdminNotify.fromMap(dynamic raw) {
    if (raw is! Map) return const PlantAdminNotify();
    int i(dynamic v, int d) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
    return PlantAdminNotify(
      enabled: raw['enabled'] == true,
      intervalHours: i(raw['intervalHours'], 4),
      startHour: i(raw['startHour'], 6),
      endHour: i(raw['endHour'], 18),
      dailySummary: raw['dailySummary'] == true,
      summaryHour: i(raw['summaryHour'], 18),
      lastProblem: raw['lastProblem'] as String?,
    );
  }

  List<int> get checkHours {
    if (intervalHours >= 24) return [startHour];
    return [for (var h = startHour; h <= endHour; h += intervalHours) h];
  }

  /// Ex.: "6h, 10h, 14h e 18h".
  String get checkHoursLabel {
    final hs = checkHours.map((h) => '${h}h').toList();
    if (hs.length <= 1) return hs.join();
    return '${hs.sublist(0, hs.length - 1).join(', ')} e ${hs.last}';
  }
}

class DailyGeneration {
  final DateTime date;
  final double kwh;
  DailyGeneration(this.date, this.kwh);

  factory DailyGeneration.fromMap(Map<String, dynamic> m) => DailyGeneration(
        DateTime.tryParse((m['date'] ?? '').toString()) ?? DateTime(1970),
        _d(m['kwh']) ?? 0,
      );
}

/// Alerta de usina gerado pelo backend (parada, sem comunicação, alarme, conta com erro).
class MonitoringAlert {
  final String id;
  final String companyId;
  final String plantId;
  final String plantName;
  final InverterBrand? brand;
  final String? clientName;
  final String type;
  final String title;
  final String detail;
  final String status;
  final DateTime? openedAt;
  final DateTime? resolvedAt;
  final bool acked;
  final DateTime? ackedAt;
  final String? ackedBy;
  final String? ackedVia;

  MonitoringAlert({
    required this.id,
    required this.companyId,
    required this.plantId,
    required this.plantName,
    this.brand,
    this.clientName,
    required this.type,
    required this.title,
    required this.detail,
    required this.status,
    this.openedAt,
    this.resolvedAt,
    this.acked = false,
    this.ackedAt,
    this.ackedBy,
    this.ackedVia,
  });

  bool get isOpen => status == 'open';
  bool get needsAttention => isOpen && !acked;

  Color get color => switch (type) {
        'stopped' => const Color(0xFFEF4444),
        'offline' => const Color(0xFFF97316),
        'alarm' => const Color(0xFFF59E0B),
        _ => const Color(0xFF8B5CF6),
      };

  IconData get icon => switch (type) {
        'stopped' => Icons.power_off_rounded,
        'offline' => Icons.wifi_off_rounded,
        'alarm' => Icons.warning_amber_rounded,
        _ => Icons.key_off_rounded,
      };

  factory MonitoringAlert.fromMap(Map<String, dynamic> m, String id) => MonitoringAlert(
        id: id,
        companyId: (m['companyId'] ?? '').toString(),
        plantId: (m['plantId'] ?? '').toString(),
        plantName: (m['plantName'] ?? 'Usina').toString(),
        brand: InverterBrandInfo.fromId(m['brand']?.toString()),
        clientName: m['clientName']?.toString(),
        type: (m['type'] ?? '').toString(),
        title: (m['title'] ?? 'Alerta').toString(),
        detail: (m['detail'] ?? '').toString(),
        status: (m['status'] ?? 'open').toString(),
        openedAt: _t(m['openedAt']),
        resolvedAt: _t(m['resolvedAt']),
        acked: m['acked'] == true,
        ackedAt: _t(m['ackedAt']),
        ackedBy: m['ackedBy']?.toString(),
        ackedVia: m['ackedVia']?.toString(),
      );
}
