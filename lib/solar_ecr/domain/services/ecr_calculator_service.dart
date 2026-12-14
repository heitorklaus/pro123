import '../../data/ecr_distributors_seed.dart';
import '../models/ecr_models.dart';

/// Serviço único de cálculo do ECR (Encargo Complementar de Recursos - Lei 15.269/2025, REN ANEEL 1.176/2026).
/// Usado por: Configurações Globais, Propostas (Editor, PDF, Web), e Gestão de Créditos Solar (GD).
class EcrCalculatorService {
  const EcrCalculatorService._();

  /// Percentual do Fio B já pago pelo cliente no ano de referência.
  static double fioBPercentForYear(
    int year, {
    double post2028Hypothesis = 0.90,
  }) {
    if (year <= 2022) return 0.0;
    if (year == 2023) return 0.15;
    if (year == 2024) return 0.30;
    if (year == 2025) return 0.45;
    if (year == 2026) return 0.60;
    if (year == 2027) return 0.75;
    if (year == 2028) return 0.90;
    return post2028Hypothesis.clamp(0.0, 1.0);
  }

  /// Verifica se uma usina é isenta do ECR pela classe e porte da distribuidora.
  static bool isExemptClass({
    required EcrGenerationClass generationClass,
    required EcrDistributorTariff? distributor,
  }) {
    if (generationClass == EcrGenerationClass.gd1) {
      // GD I é isenta se distribuidora tem >= 700 GWh/ano (menor700Gwh == false)
      return !(distributor?.menor700Gwh ?? false);
    }
    return false;
  }

  /// Calcula a base do ECR (R$/kWh compensado) descontando a parte já paga pelo cliente.
  static double computeBaseEcr({
    required EcrDistributorTariff distributor,
    required EcrGenerationClass generationClass,
    required int year,
    double post2028FioBHypothesis = 0.90,
  }) {
    if (year < 2027) return 0.0;

    if (generationClass == EcrGenerationClass.gd1) {
      if (!distributor.menor700Gwh) return 0.0;
      // GD I em distribuidora < 700 GWh/ano: parte paga pelo cliente = 0
      return distributor.refScee < 0 ? 0.0 : distributor.refScee;
    }

    if (generationClass == EcrGenerationClass.gd3) {
      final paid = distributor.gd3Pago ??
          (distributor.fioB *
              fioBPercentForYear(
                year,
                post2028Hypothesis: post2028FioBHypothesis,
              ));
      final base = distributor.refScee - paid;
      return base < 0 ? 0.0 : base;
    }

    // GD II (padrão)
    final fioBPct = fioBPercentForYear(
      year,
      post2028Hypothesis: post2028FioBHypothesis,
    );
    final fioBPago = distributor.fioB * fioBPct;
    final base = distributor.refScee - fioBPago;
    return base < 0 ? 0.0 : base;
  }

  /// Resolve o valor efetivo do ECR (R$/kWh) seguindo prioridade, classe, ano e origem (automático/manual).
  static EcrResolvedValue resolveEcrPerKwh({
    required bool enabled,
    required EcrValueSource source,
    required double factor,
    double? manualValuePerKwh,
    String? distributorCnpj,
    String? distributorName,
    List<EcrDistributorTariff>? catalog,
    EcrGenerationClass generationClass = EcrGenerationClass.gd2,
    int year = 2027,
    double taxAdditionPercent = 0.0,
    double post2028FioBHypothesis = 0.90,
    DateTime? referenceDate,
  }) {
    final dist = EcrDistributorsSeed.findByCnpjOrName(
      cnpj: distributorCnpj,
      name: distributorName,
      catalog: catalog,
    );

    String? expiredWarning;
    if (dist != null && dist.isExpiredAt(referenceDate)) {
      expiredWarning = 'Tarifa vencida em ${dist.formattedVigenciaBr}';
    }

    if (!enabled || year < 2027) {
      return EcrResolvedValue(
        ecrPerKwh: 0.0,
        baseEcr: dist != null
            ? computeBaseEcr(
                distributor: dist,
                generationClass: generationClass,
                year: year < 2027 ? 2027 : year,
                post2028FioBHypothesis: post2028FioBHypothesis,
              )
            : 0.0,
        factorUsed: factor,
        source: source,
        isExempt: year < 2027,
        expiredWarning: expiredWarning,
        distributor: dist,
      );
    }

    // Modo Manual: usa exatamente o valor digitado sem aplicar fator de novo
    if (source == EcrValueSource.manual) {
      final manualVal = (manualValuePerKwh ?? 0.0).clamp(0.0, double.infinity);
      if (isExemptClass(generationClass: generationClass, distributor: dist)) {
        return EcrResolvedValue(
          ecrPerKwh: 0.0,
          baseEcr: 0.0,
          factorUsed: factor,
          source: source,
          isExempt: true,
          expiredWarning: expiredWarning,
          distributor: dist,
        );
      }
      return EcrResolvedValue(
        ecrPerKwh: manualVal,
        baseEcr: dist != null
            ? computeBaseEcr(
                distributor: dist,
                generationClass: generationClass,
                year: year,
                post2028FioBHypothesis: post2028FioBHypothesis,
              )
            : 0.0,
        factorUsed: factor,
        source: EcrValueSource.manual,
        expiredWarning: expiredWarning,
        distributor: dist,
      );
    }

    // Modo Automático: requer base da distribuidora
    if (dist == null) {
      return EcrResolvedValue(
        ecrPerKwh: 0.0,
        baseEcr: 0.0,
        factorUsed: factor,
        source: EcrValueSource.auto,
        missingDistributorBase: true,
      );
    }

    if (isExemptClass(generationClass: generationClass, distributor: dist)) {
      return EcrResolvedValue(
        ecrPerKwh: 0.0,
        baseEcr: 0.0,
        factorUsed: factor,
        source: EcrValueSource.auto,
        isExempt: true,
        expiredWarning: expiredWarning,
        distributor: dist,
      );
    }

    final baseEcr = computeBaseEcr(
      distributor: dist,
      generationClass: generationClass,
      year: year,
      post2028FioBHypothesis: post2028FioBHypothesis,
    );
    final clampedFactor = factor.clamp(0.0, 1.0);
    final taxMultiplier = 1.0 + (taxAdditionPercent.clamp(0.0, 100.0) / 100.0);
    final ecrPerKwh = baseEcr * clampedFactor * taxMultiplier;

    return EcrResolvedValue(
      ecrPerKwh: ecrPerKwh,
      baseEcr: baseEcr,
      factorUsed: clampedFactor,
      source: EcrValueSource.auto,
      expiredWarning: expiredWarning,
      distributor: dist,
    );
  }

  /// Resolve a prioridade para Propostas:
  /// 1. Proposta > 2. Empresa (Concessionária e Tarifas) > 3. Tabela padrão TAOS.
  static EcrConfig resolveEffectiveProposalConfig({
    EcrConfig? proposalOverride,
    EcrConfig? companyConfig,
    EcrNationalConfig nationalConfig = const EcrNationalConfig(),
  }) {
    if (proposalOverride != null) {
      return proposalOverride;
    }
    if (companyConfig != null) {
      return companyConfig;
    }
    return EcrConfig(
      enabled: false,
      source: EcrValueSource.auto,
      factor: nationalConfig.factor,
    );
  }

  /// Resolve a prioridade para Créditos Solar (GD):
  /// 1. Cliente > 2. Módulo > 3. Tabela padrão TAOS.
  static EcrConfig resolveEffectiveCreditsConfig({
    bool? clientEnabled,
    EcrValueSource? clientSource,
    double? clientManualValue,
    String? clientDistributorCnpj,
    String? clientDistributorName,
    EcrConfig? moduleConfig,
    EcrNationalConfig nationalConfig = const EcrNationalConfig(),
  }) {
    final base = moduleConfig ??
        EcrConfig(
          enabled: false,
          source: EcrValueSource.auto,
          factor: nationalConfig.factor,
        );
    return base.copyWith(
      enabled: clientEnabled ?? base.enabled,
      source: clientSource ?? base.source,
      manualValuePerKwh: clientManualValue ?? base.manualValuePerKwh,
      distributorCnpj: clientDistributorCnpj ?? base.distributorCnpj,
      distributorName: clientDistributorName ?? base.distributorName,
    );
  }

  /// Simulação de Proposta (Com Solar x Sem Solar) com regra opcional de conta mínima Grupo B.
  static EcrProposalSimulationResult simulateProposal({
    required double consumoKwh,
    required double autoconsumoKwh, // A
    required double availableCreditsKwh,
    required double tarifaCheia, // T
    required double fioBEfetivo, // F (já com percentual do ano)
    required double ecrPerKwh, // E (0 se desligado, isento ou antes de 2027)
    double fixedItemsRs = 0.0,
    int? availabilityKwh, // 30, 50 ou 100 se aplicar regra de conta mínima Grupo B
  }) {
    final r = (consumoKwh - autoconsumoKwh).clamp(0.0, double.infinity);
    double q = r < availableCreditsKwh ? r : availableCreditsKwh;
    if (q < 0) q = 0.0;

    final semSolarRaw = (consumoKwh * tarifaCheia) + fixedItemsRs;

    double comSolarRaw;
    if (availabilityKwh != null && availabilityKwh > 0) {
      final disponibilidade = availabilityKwh * tarifaCheia;
      if (r * tarifaCheia <= disponibilidade) {
        q = 0.0;
        comSolarRaw = disponibilidade + fixedItemsRs;
      } else {
        final denom = tarifaCheia - fioBEfetivo;
        if (denom > 0) {
          final maxQ = (r * tarifaCheia - disponibilidade) / denom;
          if (q > maxQ) q = maxQ < 0 ? 0.0 : maxQ;
        }
        final ecrTotal = q * ecrPerKwh;
        comSolarRaw =
            ((r - q) * tarifaCheia) + (q * fioBEfetivo) + ecrTotal + fixedItemsRs;
      }
    } else {
      final ecrTotal = q * ecrPerKwh;
      comSolarRaw =
          ((r - q) * tarifaCheia) + (q * fioBEfetivo) + ecrTotal + fixedItemsRs;
    }

    final ecrAmount = _round2(q * ecrPerKwh);
    final semSolar = _round2(semSolarRaw);
    final comSolar = _round2(comSolarRaw);
    final economiaRs = _round2((semSolar - comSolar).clamp(0.0, double.infinity));
    final economiaPct =
        semSolar > 0 ? _round2((economiaRs / semSolar) * 100.0) : 0.0;

    return EcrProposalSimulationResult(
      compensatedKwh: q,
      semSolar: semSolar,
      comSolar: comSolar,
      ecrAmountRs: ecrAmount,
      economiaRs: economiaRs,
      economiaPercent: economiaPct,
    );
  }

  /// Simulação do Módulo Gestão de Créditos Solar (GD) - Seção 5.3.
  static EcrCreditsSimulationResult simulateCredits({
    required double compensatedKwh, // Q
    required double tarifaCheia, // T
    required double desagioFraction, // d (ex: 0.20 = 20%)
    required double fioBEfetivo, // F
    required double ecrPerKwh, // E (0 se desligado, isento ou antes de 2027)
    required EcrAbsorber absorber,
    double myShareFraction = 1.0, // s quando absorber == dividir (0.0 a 1.0)
    bool desagioSobreTarifaCheia = true,
  }) {
    final q = compensatedKwh.clamp(0.0, double.infinity);
    final t = tarifaCheia.clamp(0.0, double.infinity);
    final d = desagioFraction.clamp(0.0, 1.0);
    final f = fioBEfetivo.clamp(0.0, double.infinity);
    final e = ecrPerKwh.clamp(0.0, double.infinity);

    final double s;
    switch (absorber) {
      case EcrAbsorber.eu:
        s = 1.0;
        break;
      case EcrAbsorber.cliente:
        s = 0.0;
        break;
      case EcrAbsorber.dividir:
        s = myShareFraction.clamp(0.0, 1.0);
        break;
    }

    final semSolar = _round2(q * t);
    final fioBTotal = _round2(q * f);
    final ecrTotal = _round2(q * e);
    final concessionaria = _round2(q * (f + e));

    final double meuPreco = desagioSobreTarifaCheia
        ? (t * (1.0 - d) - f - (s * e))
        : ((t - f - (s * e)) * (1.0 - d));

    final double? desagioMaximoPct = (desagioSobreTarifaCheia && t > 0)
        ? _round2(((1.0 - ((f + (s * e)) / t)) * 100.0).clamp(0.0, 100.0))
        : null;

    final cenarioInviavel = meuPreco < 0;
    final minhaReceita = _round2(q * meuPreco);
    final totalCliente = _round2(concessionaria + minhaReceita);
    final economia = _round2(semSolar - totalCliente);
    final descontoRealPct =
        semSolar > 0 ? _round2((economia / semSolar) * 100.0) : 0.0;

    return EcrCreditsSimulationResult(
      compensatedKwh: q,
      semSolar: semSolar,
      fioBTotalRs: fioBTotal,
      ecrTotalRs: ecrTotal,
      pagoConcessionariaRs: concessionaria,
      meuPrecoPerKwh: meuPreco,
      minhaReceitaRs: minhaReceita,
      totalClienteRs: totalCliente,
      economiaClienteRs: economia,
      descontoRealPercent: descontoRealPct,
      desagioMaximoPercent: desagioMaximoPct,
      cenarioInviavel: cenarioInviavel,
    );
  }

  static double _round2(double value) =>
      (value * 100.0).roundToDouble() / 100.0;
}
