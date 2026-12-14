import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/ecr_distributors_seed.dart';
import '../../data/repositories/ecr_repository.dart';
import '../../domain/models/ecr_models.dart';
import '../../domain/services/ecr_calculator_service.dart';
import 'ecr_master_tariffs_dialog.dart';

/// Cartão reutilizável "ECR" (Seção 4) usado em Concessionária e Tarifas e no Módulo Créditos Solar (GD).
class EcrConfigCard extends StatefulWidget {
  final EcrConfig config;
  final String? distributorName;
  final String? distributorCnpj;
  final EcrGenerationClass generationClass;
  final int referenceYear;
  final bool canEdit;
  final bool isMasterUser;
  final String? currentUserEmail;
  final String helpText;
  final ValueChanged<EcrConfig> onChanged;
  final Future<void> Function(EcrConfig)? onSave;

  const EcrConfigCard({
    super.key,
    required this.config,
    this.distributorName,
    this.distributorCnpj,
    this.generationClass = EcrGenerationClass.gd2,
    this.referenceYear = 2027,
    this.canEdit = true,
    this.isMasterUser = false,
    this.currentUserEmail,
    this.helpText =
        'O ECR é um encargo cobrado a partir de 2027 sobre a energia solar compensada. Ligado, ele entra no cálculo Com Solar das novas propostas.',
    required this.onChanged,
    this.onSave,
  });

  @override
  State<EcrConfigCard> createState() => _EcrConfigCardState();
}

class _EcrConfigCardState extends State<EcrConfigCard> {
  late final TextEditingController _factorPctCtrl;
  late final TextEditingController _manualValCtrl;
  late final TextEditingController _taxPctCtrl;

  List<EcrDistributorTariff> _catalog = EcrDistributorsSeed.defaultTariffs;
  EcrNationalConfig _nationalConfig = const EcrNationalConfig();
  bool _isSaving = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _factorPctCtrl = TextEditingController(
      text: _fmtDec(widget.config.factor * 100, decimals: 1),
    );
    _manualValCtrl = TextEditingController(
      text: widget.config.manualValuePerKwh != null
          ? _fmtDec(widget.config.manualValuePerKwh!, decimals: 4)
          : '',
    );
    _taxPctCtrl = TextEditingController(
      text: _fmtDec(widget.config.taxAdditionPercent, decimals: 2),
    );
    _loadMasterData();
  }

  Future<void> _loadMasterData() async {
    final nat = await EcrRepository.loadNationalConfig();
    final cat = await EcrRepository.loadDistributors();
    if (!mounted) return;
    setState(() {
      _nationalConfig = nat;
      _catalog = cat;
    });
  }

  @override
  void didUpdateWidget(covariant EcrConfigCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.factor != widget.config.factor) {
      final expected = _fmtDec(widget.config.factor * 100, decimals: 1);
      if (_parseNum(_factorPctCtrl.text) != widget.config.factor * 100) {
        _factorPctCtrl.text = expected;
      }
    }
    if (oldWidget.config.manualValuePerKwh != widget.config.manualValuePerKwh &&
        widget.config.source == EcrValueSource.manual) {
      _manualValCtrl.text = widget.config.manualValuePerKwh != null
          ? _fmtDec(widget.config.manualValuePerKwh!, decimals: 4)
          : '';
    }
  }

  @override
  void dispose() {
    _factorPctCtrl.dispose();
    _manualValCtrl.dispose();
    _taxPctCtrl.dispose();
    super.dispose();
  }

  String _fmtDec(double v, {int decimals = 4}) =>
      v.toStringAsFixed(decimals).replaceAll('.', ',');

  double? _parseNum(String raw) {
    final clean = raw.trim().replaceAll(',', '.');
    if (clean.isEmpty) return null;
    return double.tryParse(clean);
  }

  EcrResolvedValue get _resolved => EcrCalculatorService.resolveEcrPerKwh(
        enabled: true, // Sempre resolve o valor para exibição no cartão
        source: widget.config.source,
        factor: widget.config.factor,
        manualValuePerKwh: widget.config.manualValuePerKwh,
        distributorCnpj: widget.distributorCnpj ?? widget.config.distributorCnpj,
        distributorName: widget.distributorName ?? widget.config.distributorName,
        catalog: _catalog,
        generationClass: widget.generationClass,
        year: widget.referenceYear < 2027 ? 2027 : widget.referenceYear,
        taxAdditionPercent: widget.config.taxAdditionPercent,
        post2028FioBHypothesis: _nationalConfig.post2028FioBPercent,
      );

  void _onFactorChanged(String raw) {
    final parsed = _parseNum(raw);
    if (parsed == null) return;
    if (parsed < 0 || parsed > 100) {
      setState(() => _validationError = 'O fator ECR deve ficar entre 0% e 100%.');
      return;
    }
    setState(() => _validationError = null);
    widget.onChanged(widget.config.copyWith(factor: parsed / 100.0));
  }

  void _onTaxChanged(String raw) {
    final parsed = _parseNum(raw) ?? 0.0;
    if (parsed < 0 || parsed > 100) {
      setState(() => _validationError = 'Acréscimo de tributos deve ficar entre 0% e 100%.');
      return;
    }
    setState(() => _validationError = null);
    widget.onChanged(widget.config.copyWith(taxAdditionPercent: parsed));
  }

  void _onManualChanged(String raw) {
    final parsed = _parseNum(raw);
    if (parsed == null) return;
    if (parsed < 0) {
      setState(() => _validationError = 'O valor do ECR não pode ser negativo.');
      return;
    }
    setState(() => _validationError = null);
    widget.onChanged(
      widget.config.copyWith(
        source: EcrValueSource.manual,
        manualValuePerKwh: parsed,
      ),
    );
  }

  void _restoreAuto() {
    setState(() {
      _validationError = null;
      _factorPctCtrl.text = _fmtDec(_nationalConfig.factor * 100, decimals: 1);
      _taxPctCtrl.text = _fmtDec(0.0, decimals: 2);
      _manualValCtrl.text = '';
    });
    widget.onChanged(
      widget.config.copyWith(
        source: EcrValueSource.auto,
        factor: _nationalConfig.factor,
        taxAdditionPercent: 0.0,
        clearManualValue: true,
      ),
    );
  }

  Future<void> _handleSave() async {
    if (widget.onSave == null || _validationError != null) return;
    setState(() => _isSaving = true);
    try {
      await widget.onSave!(widget.config);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Configuração do ECR salva com sucesso!'),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolved = _resolved;
    final isManual = widget.config.source == EcrValueSource.manual;
    final distLabel = resolved.distributor?.sigla ??
        widget.distributorName ??
        widget.config.distributorName ??
        'Não identificada';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: widget.config.enabled
              ? const Color(0xFF0284C7).withValues(alpha: 0.55)
              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          width: widget.config.enabled ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.electric_bolt_rounded,
                  color: Color(0xFFF59E0B), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ECR (Encargo Complementar de Recursos 2027+)',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (widget.isMasterUser)
                TextButton.icon(
                  onPressed: () async {
                    await EcrMasterTariffsDialog.show(
                      context,
                      userEmail: widget.currentUserEmail,
                    );
                    await _loadMasterData();
                  },
                  icon: const Icon(Icons.tune_rounded, size: 14),
                  label: const Text('Tabela Nacional'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF38BDF8),
                    textStyle: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.helpText,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: const Color(0xFF10B981),
            title: Text(
              'Calcular com ECR',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            value: widget.config.enabled,
            onChanged: widget.canEdit
                ? (v) => widget.onChanged(widget.config.copyWith(enabled: v))
                : null,
          ),
          const Divider(height: 16),
          Row(
            children: [
              Text(
                'Origem do valor:',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                ),
              ),
              const SizedBox(width: 12),
              ChoiceChip(
                label: const Text('Automático'),
                selected: !isManual,
                onSelected: widget.canEdit
                    ? (sel) {
                        if (sel) {
                          widget.onChanged(
                            widget.config.copyWith(source: EcrValueSource.auto),
                          );
                        }
                      }
                    : null,
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Manual'),
                selected: isManual,
                onSelected: widget.canEdit
                    ? (sel) {
                        if (sel) {
                          final fallback =
                              widget.config.manualValuePerKwh ?? resolved.ecrPerKwh;
                          _manualValCtrl.text = _fmtDec(fallback, decimals: 4);
                          widget.onChanged(
                            widget.config.copyWith(
                              source: EcrValueSource.manual,
                              manualValuePerKwh: fallback,
                            ),
                          );
                        }
                      }
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _factorPctCtrl,
                  enabled: widget.canEdit && !isManual,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: _onFactorChanged,
                  decoration: InputDecoration(
                    labelText:
                        'Fator ECR (%) • ${_nationalConfig.status == 'oficial' ? 'Oficial' : 'Estimado'}',
                    suffixText: '%',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _taxPctCtrl,
                  enabled: widget.canEdit && !isManual,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: _onTaxChanged,
                  decoration: const InputDecoration(
                    labelText: 'Tributos sobre ECR (%)',
                    suffixText: '%',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: isManual
                    ? TextFormField(
                        controller: _manualValCtrl,
                        enabled: widget.canEdit,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: _onManualChanged,
                        decoration: const InputDecoration(
                          labelText: 'Valor do ECR (R\$/kWh)',
                          prefixText: 'R\$ ',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      )
                    : InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Valor do ECR (R\$/kWh)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        child: Text(
                          'R\$ ${_fmtDec(resolved.ecrPerKwh, decimals: 4)}',
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Base da distribuidora: R\$ ${_fmtDec(resolved.baseEcr, decimals: 4)}/kWh  •  $distLabel',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          if (resolved.missingDistributorBase && !isManual) ...[
            const SizedBox(height: 6),
            Text(
              '⚠️ Distribuidora sem base cadastrada. Selecione Manual e informe o valor em R\$/kWh.',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFF59E0B),
              ),
            ),
          ],
          if (resolved.expiredWarning != null) ...[
            const SizedBox(height: 6),
            Text(
              '⚠️ ${resolved.expiredWarning}',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFF59E0B),
              ),
            ),
          ],
          if (_validationError != null) ...[
            const SizedBox(height: 6),
            Text(
              _validationError!,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFEF4444),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: widget.canEdit ? _restoreAuto : null,
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: const Text('Restaurar automático'),
              ),
              if (widget.onSave != null)
                ElevatedButton.icon(
                  onPressed:
                      (widget.canEdit && !_isSaving && _validationError == null)
                          ? _handleSave
                          : null,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 16),
                  label: const Text('Salvar ECR'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
