import 'package:intl/intl.dart';

/// Item configurável de Plano / Grupo de Cota no catálogo global.
class PlanCatalogItem {
  final String id; // ex: 'premium', 'gold', 'diamond', 'platinum'
  final String title; // ex: 'PREMIUM', 'GOLD', 'DIAMOND'
  final double monthlyPriceBrl;
  final int dailyTokens;
  final int monthlyPdfAnalyses;
  final int monthlyWhatsAppProposals;
  final int monthlyUploadMb;
  final String dailyMixedSummary;
  final int colorHex;
  final bool isBuiltIn;
  final bool isActive;

  const PlanCatalogItem({
    required this.id,
    required this.title,
    required this.monthlyPriceBrl,
    required this.dailyTokens,
    required this.monthlyPdfAnalyses,
    required this.monthlyWhatsAppProposals,
    required this.monthlyUploadMb,
    required this.dailyMixedSummary,
    this.colorHex = 0xFF6366F1,
    this.isBuiltIn = false,
    this.isActive = true,
  });

  PlanCatalogItem copyWith({
    String? id,
    String? title,
    double? monthlyPriceBrl,
    int? dailyTokens,
    int? monthlyPdfAnalyses,
    int? monthlyWhatsAppProposals,
    int? monthlyUploadMb,
    String? dailyMixedSummary,
    int? colorHex,
    bool? isBuiltIn,
    bool? isActive,
  }) {
    return PlanCatalogItem(
      id: id ?? this.id,
      title: title ?? this.title,
      monthlyPriceBrl: monthlyPriceBrl ?? this.monthlyPriceBrl,
      dailyTokens: dailyTokens ?? this.dailyTokens,
      monthlyPdfAnalyses: monthlyPdfAnalyses ?? this.monthlyPdfAnalyses,
      monthlyWhatsAppProposals:
          monthlyWhatsAppProposals ?? this.monthlyWhatsAppProposals,
      monthlyUploadMb: monthlyUploadMb ?? this.monthlyUploadMb,
      dailyMixedSummary: dailyMixedSummary ?? this.dailyMixedSummary,
      colorHex: colorHex ?? this.colorHex,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'monthlyPriceBrl': monthlyPriceBrl,
      'dailyTokens': dailyTokens,
      'monthlyPdfAnalyses': monthlyPdfAnalyses,
      'monthlyWhatsAppProposals': monthlyWhatsAppProposals,
      'monthlyUploadMb': monthlyUploadMb,
      'dailyMixedSummary': dailyMixedSummary,
      'colorHex': colorHex,
      'isBuiltIn': isBuiltIn,
      'isActive': isActive,
    };
  }

  factory PlanCatalogItem.fromMap(Map<String, dynamic> map) {
    return PlanCatalogItem(
      id: (map['id'] ?? 'premium').toString().trim().toLowerCase(),
      title: (map['title'] ?? 'PREMIUM').toString().trim().toUpperCase(),
      monthlyPriceBrl: (map['monthlyPriceBrl'] as num?)?.toDouble() ?? 59.90,
      dailyTokens: (map['dailyTokens'] as num?)?.toInt() ?? 300000,
      monthlyPdfAnalyses: (map['monthlyPdfAnalyses'] as num?)?.toInt() ?? 380,
      monthlyWhatsAppProposals:
          (map['monthlyWhatsAppProposals'] as num?)?.toInt() ?? 1280,
      monthlyUploadMb: (map['monthlyUploadMb'] as num?)?.toInt() ?? 700,
      dailyMixedSummary: (map['dailyMixedSummary'] ?? '').toString(),
      colorHex: (map['colorHex'] as num?)?.toInt() ?? 0xFF6366F1,
      isBuiltIn: map['isBuiltIn'] as bool? ?? false,
      isActive: map['isActive'] as bool? ?? true,
    );
  }
}

/// Política financeira de planos e margem mínima de 80% de lucro (teto de 20% de custo).
class PlanCostPolicy {
  static const double targetProfitMargin = 0.80;
  static const double maxCostRatioOfPlan = 0.20; // 100% - 80% = 20%
  static const double nearLimitRatioOfCap =
      0.75; // Alerta a partir de 75% do teto de custo

  static final NumberFormat _brlFmt =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  static List<PlanCatalogItem> defaultCatalog() => const [
        PlanCatalogItem(
          id: 'premium',
          title: 'PREMIUM',
          monthlyPriceBrl: 59.90,
          dailyTokens: 300000,
          monthlyPdfAnalyses: 380,
          monthlyWhatsAppProposals: 1280,
          monthlyUploadMb: 700,
          dailyMixedSummary: '~12 msgs Agente + ~8 PDFs/dia',
          colorHex: 0xFF6366F1,
          isBuiltIn: true,
          isActive: true,
        ),
        PlanCatalogItem(
          id: 'gold',
          title: 'GOLD',
          monthlyPriceBrl: 79.90,
          dailyTokens: 750000,
          monthlyPdfAnalyses: 510,
          monthlyWhatsAppProposals: 1715,
          monthlyUploadMb: 940,
          dailyMixedSummary: '~16 msgs Agente + ~11 PDFs/dia',
          colorHex: 0xFFF59E0B,
          isBuiltIn: true,
          isActive: true,
        ),
        PlanCatalogItem(
          id: 'diamond',
          title: 'DIAMOND',
          monthlyPriceBrl: 99.90,
          dailyTokens: 2000000,
          monthlyPdfAnalyses: 640,
          monthlyWhatsAppProposals: 2145,
          monthlyUploadMb: 1170,
          dailyMixedSummary: '~20 msgs Agente + ~13 PDFs/dia',
          colorHex: 0xFF06B6D4,
          isBuiltIn: true,
          isActive: true,
        ),
      ];

  static List<PlanCatalogItem> _catalog = defaultCatalog();

  static List<PlanCatalogItem> get plansCatalog => List.unmodifiable(_catalog);

  static void updateCatalog(List<PlanCatalogItem> items) {
    if (items.isEmpty) {
      _catalog = defaultCatalog();
      return;
    }
    final defaults = defaultCatalog();
    final byId = <String, PlanCatalogItem>{
      for (final d in defaults) d.id: d,
    };
    final orderedIds = <String>[];
    for (final item in items) {
      final cleanId = item.id.trim().toLowerCase();
      if (cleanId.isEmpty) continue;
      final isDefault =
          cleanId == 'premium' || cleanId == 'gold' || cleanId == 'diamond';
      byId[cleanId] = item.copyWith(id: cleanId, isBuiltIn: isDefault);
      if (!orderedIds.contains(cleanId)) orderedIds.add(cleanId);
    }
    for (final d in defaults) {
      if (!orderedIds.contains(d.id)) {
        orderedIds.insert(0, d.id);
      }
    }
    _catalog = [for (final id in orderedIds) byId[id]!];
  }

  static bool isUnlimitedTier(String? tier) =>
      (tier ?? '').trim().toLowerCase() == 'unlimited';

  static PlanCatalogItem findPlan(String? tier) {
    final norm = normalizeTier(tier);
    return _catalog.firstWhere(
      (p) => p.id == norm,
      orElse: () => _catalog.first,
    );
  }

  static String normalizeTier(String? tier) {
    final t = (tier ?? 'premium').trim().toLowerCase();
    if (t == 'unlimited') return 'unlimited';
    for (final p in _catalog) {
      if (p.id == t) return p.id;
    }
    if (t == 'gold') return 'gold';
    if (t == 'diamond') return 'diamond';
    return 'premium';
  }

  static String tierDisplayName(String? tier) =>
      isUnlimitedTier(tier) ? 'LIVRE (ILIMITADO)' : findPlan(tier).title;

  /// Valor mensal cobrado do cliente em R$.
  static double planPriceBrl(String? tier) =>
      isUnlimitedTier(tier) ? 0.0 : findPlan(tier).monthlyPriceBrl;

  /// Teto máximo de custo mensal permitido (20% do valor do plano) para garantir 80% de lucro.
  static double maxMonthlyCostBrl(String? tier) {
    if (isUnlimitedTier(tier)) return 0.0;
    return planPriceBrl(tier) * maxCostRatioOfPlan;
  }

  /// Custo estimado em R$ de um upload (capa, logo, PDF ou mídia) + gravação em banco/storage.
  /// Considera tráfego/armazenamento + operações Firestore convertidos em centavos de R$.
  static double calculateUploadCostBrl(
    int bytes, {
    double usdToBrlRate = 5.80,
    bool isAgentOrPdf = false,
  }) {
    final mb = bytes / (1024.0 * 1024.0);
    // Storage + Egress + Operações (~US$ 0.002/MB + base operacional) convertido para BRL
    final usd = (mb * 0.0025) + (isAgentOrPdf ? 0.0008 : 0.0004);
    final brl = usd * usdToBrlRate;
    return brl < 0.005 ? 0.005 : brl; // Mínimo de 0,5 centavo por operação registrada
  }

  static String formatBrl(double value) => _brlFmt.format(value);

  /// Estimativas exibidas ao cliente final (em MB, análises de PDF e propostas WhatsApp).
  /// Podem ser ajustadas livremente a qualquer momento sem expor custos internos.
  static ({
    String title,
    String priceLabel,
    int monthlyPdfAnalyses,
    int monthlyWhatsAppProposals,
    int monthlyUploadMb,
    String dailyMixedSummary,
  }) clientBenefitsForTier(String? tier) {
    final plan = findPlan(tier);
    final priceFormatted =
        'R\$ ${plan.monthlyPriceBrl.toStringAsFixed(2).replaceAll('.', ',')}';
    return (
      title: plan.title,
      priceLabel: priceFormatted,
      monthlyPdfAnalyses: plan.monthlyPdfAnalyses,
      monthlyWhatsAppProposals: plan.monthlyWhatsAppProposals,
      monthlyUploadMb: plan.monthlyUploadMb,
      dailyMixedSummary: plan.dailyMixedSummary,
    );
  }
}
