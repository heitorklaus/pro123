import 'package:cloud_firestore/cloud_firestore.dart';

/// Classe da usina geradora de créditos para incidência do ECR
enum EcrGenerationClass {
  gd1('GD I', 'GD I (até 07/01/2023)'),
  gd2('GD II', 'GD II (padrão)'),
  gd3('GD III', 'GD III (> 500 kW / autoconsumo remoto / ≥ 25%)');

  final String code;
  final String label;
  const EcrGenerationClass(this.code, this.label);

  static EcrGenerationClass fromString(String? raw) {
    final norm = (raw ?? '').trim().toLowerCase().replaceAll(' ', '');
    if (norm == 'gd1' || norm == 'gdi') return EcrGenerationClass.gd1;
    if (norm == 'gd3' || norm == 'gdiii') return EcrGenerationClass.gd3;
    return EcrGenerationClass.gd2;
  }
}

/// Origem do valor do ECR (Automático pela tabela ou Manual digitado)
enum EcrValueSource {
  auto('auto', 'Automático'),
  manual('manual', 'Manual');

  final String code;
  final String label;
  const EcrValueSource(this.code, this.label);

  static EcrValueSource fromString(String? raw) {
    return (raw ?? '').trim().toLowerCase() == 'manual'
        ? EcrValueSource.manual
        : EcrValueSource.auto;
  }
}

/// Quem absorve o custo do ECR no módulo de Gestão de Créditos Solar (GD)
enum EcrAbsorber {
  eu('eu', 'Eu absorvo'),
  cliente('cliente', 'Cliente absorve'),
  dividir('dividir', 'Dividir');

  final String code;
  final String label;
  const EcrAbsorber(this.code, this.label);

  static EcrAbsorber fromString(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'cliente':
        return EcrAbsorber.cliente;
      case 'dividir':
        return EcrAbsorber.dividir;
      default:
        return EcrAbsorber.eu;
    }
  }
}

/// Fator nacional do ECR (ex: 0.524 = 52,4% estimado NT ANEEL 192/2026)
class EcrNationalConfig {
  final double factor; // 0.524 = 52.4%
  final String validSince; // ex: '2027-01-01'
  final String status; // 'estimado' | 'oficial'
  final String source; // ex: 'NT ANEEL 192/2026'
  final double post2028FioBPercent; // Hipótese editável para 2029+ (0.90)
  final DateTime? updatedAt;

  const EcrNationalConfig({
    this.factor = 0.524,
    this.validSince = '2027-01-01',
    this.status = 'estimado',
    this.source = 'NT ANEEL 192/2026',
    this.post2028FioBPercent = 0.90,
    this.updatedAt,
  });

  double get factorPercent => factor * 100.0;

  Map<String, dynamic> toMap() => {
        'factor': factor,
        'validSince': validSince,
        'status': status,
        'source': source,
        'post2028FioBPercent': post2028FioBPercent,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory EcrNationalConfig.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const EcrNationalConfig();
    return EcrNationalConfig(
      factor: (map['factor'] as num?)?.toDouble() ?? 0.524,
      validSince: map['validSince'] as String? ?? '2027-01-01',
      status: map['status'] as String? ?? 'estimado',
      source: map['source'] as String? ?? 'NT ANEEL 192/2026',
      post2028FioBPercent:
          (map['post2028FioBPercent'] as num?)?.toDouble() ?? 0.90,
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  EcrNationalConfig copyWith({
    double? factor,
    String? validSince,
    String? status,
    String? source,
    double? post2028FioBPercent,
    DateTime? updatedAt,
  }) {
    return EcrNationalConfig(
      factor: factor ?? this.factor,
      validSince: validSince ?? this.validSince,
      status: status ?? this.status,
      source: source ?? this.source,
      post2028FioBPercent: post2028FioBPercent ?? this.post2028FioBPercent,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Tarifa SCEE de uma distribuidora para cálculo do ECR (R$/kWh, sem tributos)
class EcrDistributorTariff {
  final String sigla;
  final String cnpj; // 14 dígitos sem máscara
  final double tusdScee;
  final double teScee;
  final double fioB;
  final double? gd3Pago;
  final double ecrGd22027;
  final String vigenciaAte; // yyyy-MM-dd
  final bool menor700Gwh;

  const EcrDistributorTariff({
    required this.sigla,
    required this.cnpj,
    required this.tusdScee,
    required this.teScee,
    required this.fioB,
    this.gd3Pago,
    required this.ecrGd22027,
    required this.vigenciaAte,
    required this.menor700Gwh,
  });

  double get refScee => tusdScee + teScee;

  DateTime? get vigenciaDate => DateTime.tryParse(vigenciaAte);

  bool isExpiredAt([DateTime? referenceDate]) {
    final d = vigenciaDate;
    if (d == null) return false;
    final ref = referenceDate ?? DateTime.now();
    final refDateOnly = DateTime(ref.year, ref.month, ref.day);
    final expDateOnly = DateTime(d.year, d.month, d.day);
    return refDateOnly.isAfter(expDateOnly);
  }

  String get formattedVigenciaBr {
    final d = vigenciaDate;
    if (d == null) return vigenciaAte;
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  Map<String, dynamic> toMap() => {
        'sigla': sigla,
        'cnpj': cnpj,
        'tusdScee': tusdScee,
        'teScee': teScee,
        'fioB': fioB,
        'gd3Pago': gd3Pago,
        'ecrGd22027': ecrGd22027,
        'vigenciaAte': vigenciaAte,
        'menor700Gwh': menor700Gwh,
      };

  factory EcrDistributorTariff.fromMap(Map<String, dynamic> map) {
    return EcrDistributorTariff(
      sigla: map['sigla'] as String? ?? '',
      cnpj: (map['cnpj'] as String? ?? '').replaceAll(RegExp(r'\D'), ''),
      tusdScee: (map['tusdScee'] as num?)?.toDouble() ?? 0.0,
      teScee: (map['teScee'] as num?)?.toDouble() ?? 0.0,
      fioB: (map['fioB'] as num?)?.toDouble() ?? 0.0,
      gd3Pago: (map['gd3Pago'] as num?)?.toDouble(),
      ecrGd22027: (map['ecrGd22027'] as num?)?.toDouble() ?? 0.0,
      vigenciaAte: map['vigenciaAte'] as String? ?? '',
      menor700Gwh: map['menor700Gwh'] == true || map['menor700gwh'] == 'S',
    );
  }

  EcrDistributorTariff copyWith({
    String? sigla,
    String? cnpj,
    double? tusdScee,
    double? teScee,
    double? fioB,
    double? gd3Pago,
    double? ecrGd22027,
    String? vigenciaAte,
    bool? menor700Gwh,
  }) {
    return EcrDistributorTariff(
      sigla: sigla ?? this.sigla,
      cnpj: cnpj ?? this.cnpj,
      tusdScee: tusdScee ?? this.tusdScee,
      teScee: teScee ?? this.teScee,
      fioB: fioB ?? this.fioB,
      gd3Pago: gd3Pago ?? this.gd3Pago,
      ecrGd22027: ecrGd22027 ?? this.ecrGd22027,
      vigenciaAte: vigenciaAte ?? this.vigenciaAte,
      menor700Gwh: menor700Gwh ?? this.menor700Gwh,
    );
  }
}

/// Configuração do cartão ECR (reutilizada na empresa, proposta, módulo GD e cliente)
class EcrConfig {
  final bool enabled;
  final EcrValueSource source;
  final double factor; // 0.524 = 52.4%
  final double? manualValuePerKwh;
  final String? distributorCnpj;
  final String? distributorName;
  final double taxAdditionPercent; // Acréscimo de tributos (%) padrão 0, só no automático

  const EcrConfig({
    this.enabled = false,
    this.source = EcrValueSource.auto,
    this.factor = 0.524,
    this.manualValuePerKwh,
    this.distributorCnpj,
    this.distributorName,
    this.taxAdditionPercent = 0.0,
  });

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'source': source.code,
        'factor': factor,
        'manualValuePerKwh': manualValuePerKwh,
        'distributorCnpj': distributorCnpj,
        'distributorName': distributorName,
        'taxAdditionPercent': taxAdditionPercent,
      };

  factory EcrConfig.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const EcrConfig();
    return EcrConfig(
      enabled: map['enabled'] as bool? ?? false,
      source: EcrValueSource.fromString(map['source'] as String?),
      factor: (map['factor'] as num?)?.toDouble() ?? 0.524,
      manualValuePerKwh: (map['manualValuePerKwh'] as num?)?.toDouble(),
      distributorCnpj: map['distributorCnpj'] as String?,
      distributorName: map['distributorName'] as String?,
      taxAdditionPercent:
          (map['taxAdditionPercent'] as num?)?.toDouble() ?? 0.0,
    );
  }

  EcrConfig copyWith({
    bool? enabled,
    EcrValueSource? source,
    double? factor,
    double? manualValuePerKwh,
    bool clearManualValue = false,
    String? distributorCnpj,
    String? distributorName,
    double? taxAdditionPercent,
  }) {
    return EcrConfig(
      enabled: enabled ?? this.enabled,
      source: source ?? this.source,
      factor: factor ?? this.factor,
      manualValuePerKwh: clearManualValue
          ? null
          : (manualValuePerKwh ?? this.manualValuePerKwh),
      distributorCnpj: distributorCnpj ?? this.distributorCnpj,
      distributorName: distributorName ?? this.distributorName,
      taxAdditionPercent: taxAdditionPercent ?? this.taxAdditionPercent,
    );
  }
}

/// Resultado da resolução do valor do ECR em R$/kWh
class EcrResolvedValue {
  final double ecrPerKwh;
  final double baseEcr;
  final double factorUsed;
  final EcrValueSource source;
  final bool isExempt;
  final bool missingDistributorBase;
  final String? expiredWarning;
  final EcrDistributorTariff? distributor;

  const EcrResolvedValue({
    required this.ecrPerKwh,
    required this.baseEcr,
    required this.factorUsed,
    required this.source,
    this.isExempt = false,
    this.missingDistributorBase = false,
    this.expiredWarning,
    this.distributor,
  });
}

/// Resultado da simulação de Proposta (Com Solar x Sem Solar) com ECR
class EcrProposalSimulationResult {
  final double compensatedKwh; // Q
  final double semSolar;
  final double comSolar;
  final double ecrAmountRs; // Q * E
  final double economiaRs;
  final double economiaPercent;

  const EcrProposalSimulationResult({
    required this.compensatedKwh,
    required this.semSolar,
    required this.comSolar,
    required this.ecrAmountRs,
    required this.economiaRs,
    required this.economiaPercent,
  });
}

/// Resultado da simulação de Créditos Solar (GD) com ECR
class EcrCreditsSimulationResult {
  final double compensatedKwh;
  final double semSolar;
  final double fioBTotalRs;
  final double ecrTotalRs;
  final double pagoConcessionariaRs;
  final double meuPrecoPerKwh;
  final double minhaReceitaRs;
  final double totalClienteRs;
  final double economiaClienteRs;
  final double descontoRealPercent;
  final double? desagioMaximoPercent;
  final bool cenarioInviavel;

  const EcrCreditsSimulationResult({
    required this.compensatedKwh,
    required this.semSolar,
    required this.fioBTotalRs,
    required this.ecrTotalRs,
    required this.pagoConcessionariaRs,
    required this.meuPrecoPerKwh,
    required this.minhaReceitaRs,
    required this.totalClienteRs,
    required this.economiaClienteRs,
    required this.descontoRealPercent,
    this.desagioMaximoPercent,
    required this.cenarioInviavel,
  });
}
