import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/services/subscription_service.dart';
import '../../../settings/data/services/system_settings_service.dart';
import '../../../settings/domain/models/plan_cost_policy.dart';
import '../../../settings/presentation/widgets/plan_benefits_table_dialog.dart';
import 'pix_checkout_dialog.dart';

/// Modal oficial de Planos & Assinaturas acionado a qualquer momento pelo Dashboard
class SubscriptionPlansDialog extends StatefulWidget {
  final VoidCallback? onSubscribed;

  const SubscriptionPlansDialog({
    super.key,
    this.onSubscribed,
  });

  static Future<void> show(BuildContext context, {VoidCallback? onSubscribed}) {
    return showDialog(
      context: context,
      builder: (ctx) => SubscriptionPlansDialog(onSubscribed: onSubscribed),
    );
  }

  @override
  State<SubscriptionPlansDialog> createState() => _SubscriptionPlansDialogState();
}

class _SubscriptionPlansDialogState extends State<SubscriptionPlansDialog> {
  SubscriptionPlan _selectedPlan = SubscriptionPlan.monthly;
  String _selectedTierId = 'premium';
  List<PlanCatalogItem> _plans = PlanCostPolicy.plansCatalog
      .where((p) => p.isActive)
      .toList();

  @override
  void initState() {
    super.initState();
    if (_plans.isEmpty) {
      _plans = PlanCostPolicy.defaultCatalog();
    }
    _selectedTierId = _plans.first.id;
    _loadLatestPlans();
  }

  Future<void> _loadLatestPlans() async {
    try {
      final cfg = await SystemSettingsService.getGlobalConfig();
      if (!mounted) return;
      final active = cfg.effectivePlansCatalog.where((p) => p.isActive).toList();
      if (active.isNotEmpty) {
        setState(() {
          _plans = active;
          if (!_plans.any((p) => p.id == _selectedTierId)) {
            _selectedTierId = _plans.first.id;
          }
        });
      }
    } catch (_) {}
  }

  PlanCatalogItem get _currentTier => _plans.firstWhere(
        (p) => p.id == _selectedTierId,
        orElse: () => _plans.first,
      );

  double get _monthlyPrice => _currentTier.monthlyPriceBrl;
  double get _semiannualPrice =>
      double.parse((_monthlyPrice * 6 * 0.76).toStringAsFixed(2));
  double get _exactPrice =>
      _selectedPlan == SubscriptionPlan.monthly ? _monthlyPrice : _semiannualPrice;

  String _fmtBrl(double v) =>
      'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

  void _proceedToPix() {
    final isMonthly = _selectedPlan == SubscriptionPlan.monthly;
    final tier = _currentTier;
    Navigator.of(context).pop();
    PixCheckoutDialog.show(
      context,
      plan: _selectedPlan,
      customPriceBrl: _exactPrice,
      customPlanTitle:
          'Plano TAOS ${tier.title} (${isMonthly ? 'Mensal' : 'Semestral'})',
      tierId: tier.id,
      onSuccess: widget.onSubscribed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final isDesktop = screenSize.width >= 720;
    final isMonthly = _selectedPlan == SubscriptionPlan.monthly;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 24 : 14,
        vertical: isDesktop ? 24 : 16,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: screenSize.height * 0.88,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header responsivo (zero overflow em iPhone/Android)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 24 : 16,
                    vertical: isDesktop ? 20 : 14,
                  ),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F172A),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(isDesktop ? 8 : 7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.star_rounded,
                                color: const Color(0xFFFBBF24),
                                size: isDesktop ? 24 : 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Planos TAOS CRM PRO',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      fontSize: isDesktop ? 19 : 16.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Acesso ilimitado a todas as ferramentas e IA',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: isDesktop ? 12.5 : 11.5,
                                      color: const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message:
                                'O que cada plano inclui (propostas, IA e uploads)',
                            child: IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              onPressed: () =>
                                  PlanBenefitsTableDialog.show(context),
                              icon: const Icon(
                                Icons.info_outline_rounded,
                                color: Color(0xFF38BDF8),
                                size: 20,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFF94A3B8),
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Conteúdo com rolagem segura em telas compactas
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(isDesktop ? 28 : 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Seletor dinâmico de Plano (PREMIUM, GOLD, DIAMOND + Customizados)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: _plans.map((item) {
                            final selected = item.id == _currentTier.id;
                            final color = Color(item.colorHex);
                            return InkWell(
                              onTap: () =>
                                  setState(() => _selectedTierId = item.id),
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? color.withValues(alpha: 0.12)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected
                                        ? color
                                        : const Color(0xFFE2E8F0),
                                    width: selected ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${item.title} • ${_fmtBrl(item.monthlyPriceBrl)}',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: selected
                                            ? const Color(0xFF0F172A)
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),

                        // Seletor de Frequência (Mensal vs Semestral)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(
                                      () => _selectedPlan = SubscriptionPlan.monthly),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      vertical: isDesktop ? 12 : 10,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMonthly
                                          ? Colors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: isMonthly
                                          ? [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: isDesktop
                                        ? Center(
                                            child: Text(
                                              'MENSAL • ${_fmtBrl(_monthlyPrice)}',
                                              style: GoogleFonts.inter(
                                                fontSize: 13,
                                                fontWeight: isMonthly
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isMonthly
                                                    ? const Color(0xFF0F172A)
                                                    : const Color(0xFF64748B),
                                              ),
                                            ),
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'MENSAL',
                                                style: GoogleFonts.inter(
                                                  fontSize: 11,
                                                  fontWeight: isMonthly
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: isMonthly
                                                      ? const Color(0xFF0F172A)
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _fmtBrl(_monthlyPrice),
                                                style: GoogleFonts.inter(
                                                  fontSize: 12.5,
                                                  fontWeight: isMonthly
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: isMonthly
                                                      ? const Color(0xFF0F172A)
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(() =>
                                      _selectedPlan = SubscriptionPlan.semiannual),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      vertical: isDesktop ? 12 : 10,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: !isMonthly
                                          ? Colors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: !isMonthly
                                          ? [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: isDesktop
                                        ? Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                'SEMESTRAL • ${_fmtBrl(_semiannualPrice)}',
                                                style: GoogleFonts.inter(
                                                  fontSize: 13,
                                                  fontWeight: !isMonthly
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: !isMonthly
                                                      ? const Color(0xFF0F172A)
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDCFCE7),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '-24%',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        const Color(0xFF16A34A),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      'SEMESTRAL',
                                                      style: GoogleFonts.inter(
                                                        fontSize: 11,
                                                        fontWeight: !isMonthly
                                                            ? FontWeight.w800
                                                            : FontWeight.w600,
                                                        color: !isMonthly
                                                            ? const Color(
                                                                0xFF0F172A)
                                                            : const Color(
                                                                0xFF64748B),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 5,
                                                          vertical: 1.5),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFFDCFCE7),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(5),
                                                      ),
                                                      child: Text(
                                                        '-24%',
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 9.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: const Color(
                                                              0xFF16A34A),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _fmtBrl(_semiannualPrice),
                                                style: GoogleFonts.inter(
                                                  fontSize: 12.5,
                                                  fontWeight: !isMonthly
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: !isMonthly
                                                      ? const Color(0xFF0F172A)
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: isDesktop ? 24 : 16),

                        // Card do Preço em Destaque (responsivo sem overflow)
                        Container(
                          padding: EdgeInsets.all(isDesktop ? 20 : 14),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF8FAFC), Color(0xFFEFF6FF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      isMonthly
                                          ? 'Plano ${_currentTier.title} Mensal'
                                          : 'Plano ${_currentTier.title} Semestral (6 meses)',
                                      style: GoogleFonts.outfit(
                                        fontSize: isDesktop ? 17 : 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isMonthly
                                          ? '${_currentTier.monthlyPdfAnalyses} PDFs/mês • ${_currentTier.monthlyWhatsAppProposals} WhatsApp/mês • ${_currentTier.monthlyUploadMb} MB'
                                          : 'Equivalente a ${_fmtBrl(_semiannualPrice / 6)}/mês (Economize ${_fmtBrl((_monthlyPrice * 6) - _semiannualPrice)})',
                                      style: GoogleFonts.inter(
                                        fontSize: isDesktop ? 12.5 : 11.5,
                                        color: isMonthly
                                            ? const Color(0xFF64748B)
                                            : const Color(0xFF16A34A),
                                        fontWeight: isMonthly
                                            ? FontWeight.w400
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _fmtBrl(_exactPrice),
                                    style: GoogleFonts.outfit(
                                      fontSize: isDesktop ? 26 : 22,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    isMonthly
                                        ? '/ mês via PIX'
                                        : 'por 6 meses via PIX',
                                    style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: isDesktop ? 20 : 14),

                        // Lista de Recursos Inclusos
                        _buildBenefitItem(
                            'Usinas Solares, Kits e Produtos ilimitados no catálogo'),
                        _buildBenefitItem(
                            'Geração e Compartilhamento de Propostas em PDF de alta conversão'),
                        _buildBenefitItem(
                            'Emissão e Assinatura de Contratos com tags inteligentes'),
                        _buildBenefitItem(
                            'Visão Computacional e OCR com IA (Faturas de Energia e Cotações)'),
                        _buildBenefitItem(
                            'Suporte Técnico humanizado e atualizações inclusas'),

                        SizedBox(height: isDesktop ? 26 : 18),

                        // Botão Prosseguir para o PIX
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F172A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              elevation: 4,
                            ),
                            onPressed: _proceedToPix,
                            icon: const Icon(Icons.pix_rounded,
                                color: Color(0xFF10B981), size: 20),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'PAGAR AGORA • ${_fmtBrl(_exactPrice)}',
                                style: GoogleFonts.inter(
                                    fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBenefitItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_rounded, size: 17, color: Color(0xFF10B981)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
