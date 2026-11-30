import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../../auth/domain/models/user_model.dart';
import '../../proposals/data/repositories/proposal_repository.dart';
import '../../proposals/domain/models/proposal_model.dart';
import '../../solar_credits/data/repositories/solar_credit_repository.dart';
import '../../solar_credits/domain/models/solar_credit_models.dart';
import '../data/repositories/financial_repository.dart';
import '../data/services/financial_report_pdf_service.dart';
import '../domain/models/financial_entry_model.dart';

class FinanceView extends StatefulWidget {
  final UserModel? currentUser;
  final FinancialEntryOrigin? initialOriginFilter;
  final VoidCallback? onBack;

  const FinanceView({
    super.key,
    this.currentUser,
    this.initialOriginFilter,
    this.onBack,
  });

  @override
  State<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends State<FinanceView> {
  final FinancialRepository _financeRepo = FinancialRepository();
  final ProposalRepository _proposalRepo = ProposalRepository();
  final SolarCreditRepository _solarCreditRepo = SolarCreditRepository();

  final _currencyFmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _dateFmt = DateFormat('dd/MM/yyyy');
  final _searchCtrl = TextEditingController();

  String _searchQuery = '';
  FinancialEntryType? _typeFilter; // null = Todos, receivable = A Receber, payable = A Pagar
  FinancialEntryOrigin? _originFilter;
  FinancialEntryStatus? _statusFilter;

  String get _companyId =>
      widget.currentUser?.effectiveCompanyId ?? 'default_company';

  bool get _canSeeSolarCredits =>
      UserModel.isMasterEmail(widget.currentUser?.email);

  @override
  void initState() {
    super.initState();
    if (widget.initialOriginFilter != null &&
        (widget.initialOriginFilter != FinancialEntryOrigin.solarCredit ||
            _canSeeSolarCredits)) {
      _originFilter = widget.initialOriginFilter;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  DateTime _parseDdMmYyyy(String raw) {
    final parts = raw.trim().split('/');
    if (parts.length == 3) {
      final d = int.tryParse(parts[0]) ?? 1;
      final m = int.tryParse(parts[1]) ?? 1;
      final y = int.tryParse(parts[2]) ?? DateTime.now().year;
      return DateTime(y, m, d);
    }
    return DateTime.now();
  }

  List<FinancialEntryModel> _mergeAllEntries({
    required List<FinancialEntryModel> manualAndSynced,
    required List<ProposalModel> approvedProposals,
    required List<SolarCreditBillModel> solarCreditBills,
  }) {
    final result = <FinancialEntryModel>[];
    final proposalStatusMap = <String, FinancialEntryModel>{};

    for (final e in manualAndSynced) {
      if (e.origin == FinancialEntryOrigin.proposal && e.referenceId != null) {
        proposalStatusMap[e.referenceId!] = e;
      } else if (e.origin != FinancialEntryOrigin.solarCredit) {
        result.add(e);
      }
    }

    // 1. Propostas Fechadas (Aprovadas) -> Contas a Receber
    for (final p in approvedProposals) {
      final synced = proposalStatusMap[p.id];
      result.add(
        FinancialEntryModel(
          id: synced?.id ?? 'prop_${p.id}',
          companyId: p.companyId ?? _companyId,
          title: p.title.isNotEmpty ? p.title : 'Proposta ${p.proposalNumber}',
          description: 'Proposta comercial fechada (${p.proposalNumber})',
          counterpartyName: p.clientName,
          category: 'Proposta Fechada',
          type: FinancialEntryType.receivable,
          origin: FinancialEntryOrigin.proposal,
          status: synced?.status ?? FinancialEntryStatus.pending,
          amount: p.totalAmount,
          dueDate: synced?.dueDate ?? p.updatedAt,
          paidAt: synced?.paidAt,
          referenceId: p.id,
          referenceLabel: p.proposalNumber,
          createdByUserId: p.createdByUserId,
          createdByUserName: p.createdByUserName,
          createdAt: p.createdAt,
          updatedAt: synced?.updatedAt ?? p.updatedAt,
        ),
      );
    }

    // 2. Créditos Solar (GD) -> Contas a Receber (EXCLUSIVO heitorklaus@hotmail.com)
    if (_canSeeSolarCredits) {
      for (final bill in solarCreditBills) {
        final due = _parseDdMmYyyy(
          bill.promisedPaymentDate?.trim().isNotEmpty == true
              ? bill.promisedPaymentDate!
              : bill.dueDate,
        );
        final isPaid = bill.paymentStatus == 'paid';
        result.add(
          FinancialEntryModel(
            id: 'gd_${bill.id}',
            companyId: bill.companyId,
            title: 'Créditos Solar • ${bill.referenceMonth}',
            description:
                'UC ${bill.ucNumber} • ${bill.generatorPlantName.isNotEmpty ? bill.generatorPlantName : "Usina GD"}',
            counterpartyName: bill.clientName,
            category: 'Créditos Solar (GD)',
            type: FinancialEntryType.receivable,
            origin: FinancialEntryOrigin.solarCredit,
            status:
                isPaid ? FinancialEntryStatus.paid : FinancialEntryStatus.pending,
            amount: bill.solarCompanyAmountToPayRs,
            dueDate: due,
            paidAt: isPaid ? bill.updatedAt : null,
            referenceId: bill.id,
            referenceLabel: 'UC ${bill.ucNumber}',
            createdAt: bill.createdAt,
            updatedAt: bill.updatedAt,
          ),
        );
      }
    }

    result.sort((a, b) {
      final aPaid = a.effectiveStatus == FinancialEntryStatus.paid;
      final bPaid = b.effectiveStatus == FinancialEntryStatus.paid;
      if (aPaid != bPaid) return aPaid ? 1 : -1;
      return a.dueDate.compareTo(b.dueDate);
    });

    return result;
  }

  Future<void> _togglePaymentStatus(
    FinancialEntryModel entry,
    Map<String, ProposalModel> proposalById,
  ) async {
    final willPay = entry.effectiveStatus != FinancialEntryStatus.paid;
    try {
      if (entry.origin == FinancialEntryOrigin.solarCredit &&
          entry.referenceId != null) {
        await _solarCreditRepo.updateBillPaymentStatus(
          entry.referenceId!,
          willPay ? 'paid' : 'pending',
        );
      } else if (entry.origin == FinancialEntryOrigin.proposal &&
          entry.referenceId != null) {
        final prop = proposalById[entry.referenceId!];
        if (prop != null) {
          await _financeRepo.setProposalPaymentStatus(
            proposal: prop,
            currentUser: widget.currentUser,
            isPaid: willPay,
          );
        }
      } else {
        if (willPay) {
          await _financeRepo.markAsPaid(entry.id);
        } else {
          await _financeRepo.markAsPending(entry.id);
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              willPay
                  ? 'Baixa registrada com sucesso!'
                  : 'Lançamento reaberto como pendente.',
            ),
            backgroundColor:
                willPay ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao atualizar lançamento: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteManual(FinancialEntryModel entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir Lançamento'),
        content: Text('Deseja excluir "${entry.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('EXCLUIR'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _financeRepo.deleteEntry(entry.id);
    }
  }

  void _openEntryForm({FinancialEntryModel? editing}) {
    showDialog(
      context: context,
      builder: (_) => _FinancialEntryFormDialog(
        companyId: _companyId,
        currentUser: widget.currentUser,
        editingEntry: editing,
        onSave: (entry) async {
          if (editing == null) {
            await _financeRepo.addEntry(entry);
          } else {
            await _financeRepo.updateEntry(entry);
          }
        },
      ),
    );
  }

  void _openReceivablesReport(List<FinancialEntryModel> allEntries) {
    final receivables = allEntries
        .where((e) => e.type == FinancialEntryType.receivable)
        .toList();
    showDialog(
      context: context,
      builder: (_) => _ReceivablesReportDialog(
        allReceivables: receivables,
        canSeeSolarCredits: _canSeeSolarCredits,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final isSuper = widget.currentUser?.isSuperAdmin ?? false;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 768;

        return Container(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          color: pageBg,
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 10 : 24,
            vertical: isMobile ? 12 : 24,
          ),
          child: StreamBuilder<List<FinancialEntryModel>>(
            stream: _financeRepo.getEntriesStream(companyId: _companyId),
            builder: (context, entriesSnap) {
              return StreamBuilder<List<ProposalModel>>(
                stream: _proposalRepo.getProposalsStream(
                  companyId: _companyId,
                  currentUserId: widget.currentUser?.uid,
                  isAllProposalsVisible:
                      widget.currentUser?.canViewAllProposals ?? true,
                  isSuperAdmin: isSuper,
                ),
                builder: (context, proposalsSnap) {
                  final approvedProposals = (proposalsSnap.data ?? [])
                      .where((p) => p.status == ProposalStatus.closed)
                      .toList();
                  final proposalById = {
                    for (final p in approvedProposals) p.id: p,
                  };

                  return StreamBuilder<List<SolarCreditBillModel>>(
                    stream: _canSeeSolarCredits
                        ? _solarCreditRepo.getBillsStream(companyId: _companyId)
                        : Stream.value(const <SolarCreditBillModel>[]),
                    builder: (context, billsSnap) {
                      final allEntries = _mergeAllEntries(
                        manualAndSynced: entriesSnap.data ?? [],
                        approvedProposals: approvedProposals,
                        solarCreditBills: billsSnap.data ?? [],
                      );

                      // KPIs
                      double toReceivePending = 0;
                      double receivedTotal = 0;
                      double toPayPending = 0;
                      double paidTotal = 0;

                      for (final e in allEntries) {
                        final st = e.effectiveStatus;
                        if (e.type == FinancialEntryType.receivable) {
                          if (st == FinancialEntryStatus.paid) {
                            receivedTotal += e.amount;
                          } else {
                            toReceivePending += e.amount;
                          }
                        } else {
                          if (st == FinancialEntryStatus.paid) {
                            paidTotal += e.amount;
                          } else {
                            toPayPending += e.amount;
                          }
                        }
                      }
                      final netProjected =
                          (receivedTotal + toReceivePending) -
                              (paidTotal + toPayPending);

                      // Filtros aplicados
                      final filtered = allEntries.where((e) {
                        if (_typeFilter != null && e.type != _typeFilter) {
                          return false;
                        }
                        if (_originFilter != null && e.origin != _originFilter) {
                          return false;
                        }
                        if (_statusFilter != null &&
                            e.effectiveStatus != _statusFilter) {
                          return false;
                        }
                        final q = _searchQuery.toLowerCase().trim();
                        if (q.isEmpty) return true;
                        return e.title.toLowerCase().contains(q) ||
                            e.counterpartyName.toLowerCase().contains(q) ||
                            e.category.toLowerCase().contains(q) ||
                            (e.referenceLabel?.toLowerCase().contains(q) ??
                                false) ||
                            (e.description?.toLowerCase().contains(q) ?? false);
                      }).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Cabeçalho ─────────────────────────────────────
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (widget.onBack != null) ...[
                                      IconButton(
                                        onPressed: widget.onBack,
                                        icon: Icon(
                                          Icons.arrow_back_rounded,
                                          color: textPrimary,
                                        ),
                                        tooltip: 'Voltar',
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isMobile
                                              ? 'Financeiro'
                                              : 'Financeiro • Contas a Receber & Pagar',
                                          style: GoogleFonts.outfit(
                                            fontSize: isMobile ? 20 : 24,
                                            fontWeight: FontWeight.bold,
                                            color: textPrimary,
                                          ),
                                        ),
                                        Text(
                                          _canSeeSolarCredits
                                              ? 'Propostas fechadas, Créditos Solar (GD) e despesas'
                                              : 'Controle de propostas fechadas, receitas e despesas',
                                          style: GoogleFonts.inter(
                                            fontSize: 12.5,
                                            color: textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _openReceivablesReport(allEntries),
                                      icon: const Icon(
                                        Icons.assessment_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        isMobile
                                            ? 'RELATÓRIO'
                                            : 'RELATÓRIO A RECEBER',
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0284C7),
                                        side: BorderSide(
                                          color: isDark
                                              ? const Color(0xFF38BDF8)
                                              : const Color(0xFF0284C7),
                                        ),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: isMobile ? 12 : 16,
                                          vertical: isMobile ? 10 : 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _openEntryForm(),
                                      icon: const Icon(Icons.add_rounded,
                                          size: 18),
                                      label: Text(
                                        isMobile
                                            ? 'NOVO LANÇAMENTO'
                                            : 'NOVO LANÇAMENTO',
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF10B981),
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: isMobile ? 14 : 18,
                                          vertical: isMobile ? 10 : 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: isMobile ? 12 : 18),

                          // ── KPIs ──────────────────────────────────────────
                          if (isMobile) ...[
                            Row(
                              children: [
                                _kpiCard(
                                  title: 'A RECEBER',
                                  value: _currencyFmt.format(toReceivePending),
                                  color: const Color(0xFF0284C7),
                                  icon: Icons.call_received_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                  compact: true,
                                ),
                                const SizedBox(width: 8),
                                _kpiCard(
                                  title: 'RECEBIDO',
                                  value: _currencyFmt.format(receivedTotal),
                                  color: const Color(0xFF10B981),
                                  icon: Icons.check_circle_outline_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                  compact: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _kpiCard(
                                  title: 'A PAGAR',
                                  value: _currencyFmt.format(toPayPending),
                                  color: const Color(0xFFEF4444),
                                  icon: Icons.call_made_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                  compact: true,
                                ),
                                const SizedBox(width: 8),
                                _kpiCard(
                                  title: 'SALDO PREVISTO',
                                  value: _currencyFmt.format(netProjected),
                                  color: netProjected >= 0
                                      ? const Color(0xFF6366F1)
                                      : const Color(0xFFEF4444),
                                  icon: Icons.account_balance_wallet_outlined,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                  compact: true,
                                ),
                              ],
                            ),
                          ] else
                            Row(
                              children: [
                                _kpiCard(
                                  title: 'A RECEBER (PENDENTE)',
                                  value: _currencyFmt.format(toReceivePending),
                                  color: const Color(0xFF0284C7),
                                  icon: Icons.call_received_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                ),
                                const SizedBox(width: 12),
                                _kpiCard(
                                  title: 'TOTAL RECEBIDO',
                                  value: _currencyFmt.format(receivedTotal),
                                  color: const Color(0xFF10B981),
                                  icon: Icons.check_circle_outline_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                ),
                                const SizedBox(width: 12),
                                _kpiCard(
                                  title: 'A PAGAR (PENDENTE)',
                                  value: _currencyFmt.format(toPayPending),
                                  color: const Color(0xFFEF4444),
                                  icon: Icons.call_made_rounded,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                ),
                                const SizedBox(width: 12),
                                _kpiCard(
                                  title: 'SALDO LÍQUIDO PREVISTO',
                                  value: _currencyFmt.format(netProjected),
                                  color: netProjected >= 0
                                      ? const Color(0xFF6366F1)
                                      : const Color(0xFFEF4444),
                                  icon: Icons.account_balance_wallet_outlined,
                                  cardBg: cardBg,
                                  borderColor: borderColor,
                                  textSecondary: textSecondary,
                                ),
                              ],
                            ),

                          SizedBox(height: isMobile ? 10 : 16),

                          // ── Filtros e Busca ───────────────────────────────
                          TextField(
                            controller: _searchCtrl,
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'Buscar por cliente, fornecedor, proposta, UC...',
                              hintStyle: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: textSecondary,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: textSecondary,
                              ),
                              filled: true,
                              fillColor: cardBg,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _filterChip(
                                  label: 'Todos (${allEntries.length})',
                                  selected: _typeFilter == null,
                                  onTap: () =>
                                      setState(() => _typeFilter = null),
                                ),
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'A Receber',
                                  selected: _typeFilter ==
                                      FinancialEntryType.receivable,
                                  color: const Color(0xFF0284C7),
                                  onTap: () => setState(() => _typeFilter =
                                      FinancialEntryType.receivable),
                                ),
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'A Pagar',
                                  selected:
                                      _typeFilter == FinancialEntryType.payable,
                                  color: const Color(0xFFEF4444),
                                  onTap: () => setState(() =>
                                      _typeFilter = FinancialEntryType.payable),
                                ),
                                const SizedBox(width: 12),
                                _filterChip(
                                  label: 'Todas Origens',
                                  selected: _originFilter == null,
                                  onTap: () =>
                                      setState(() => _originFilter = null),
                                ),
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'Propostas Fechadas',
                                  selected: _originFilter ==
                                      FinancialEntryOrigin.proposal,
                                  color: const Color(0xFF10B981),
                                  onTap: () => setState(() => _originFilter =
                                      FinancialEntryOrigin.proposal),
                                ),
                                if (_canSeeSolarCredits) ...[
                                  const SizedBox(width: 6),
                                  _filterChip(
                                    label: 'Créditos Solar (GD)',
                                    selected: _originFilter ==
                                        FinancialEntryOrigin.solarCredit,
                                    color: const Color(0xFFF59E0B),
                                    onTap: () => setState(() => _originFilter =
                                        FinancialEntryOrigin.solarCredit),
                                  ),
                                ],
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'Manuais',
                                  selected: _originFilter ==
                                      FinancialEntryOrigin.manual,
                                  color: const Color(0xFF6366F1),
                                  onTap: () => setState(() => _originFilter =
                                      FinancialEntryOrigin.manual),
                                ),
                                const SizedBox(width: 12),
                                _filterChip(
                                  label: 'Pendentes',
                                  selected: _statusFilter ==
                                      FinancialEntryStatus.pending,
                                  color: const Color(0xFFF59E0B),
                                  onTap: () => setState(() => _statusFilter =
                                      _statusFilter ==
                                              FinancialEntryStatus.pending
                                          ? null
                                          : FinancialEntryStatus.pending),
                                ),
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'Vencidos',
                                  selected: _statusFilter ==
                                      FinancialEntryStatus.overdue,
                                  color: const Color(0xFFEF4444),
                                  onTap: () => setState(() => _statusFilter =
                                      _statusFilter ==
                                              FinancialEntryStatus.overdue
                                          ? null
                                          : FinancialEntryStatus.overdue),
                                ),
                                const SizedBox(width: 6),
                                _filterChip(
                                  label: 'Pagos / Recebidos',
                                  selected: _statusFilter ==
                                      FinancialEntryStatus.paid,
                                  color: const Color(0xFF10B981),
                                  onTap: () => setState(() => _statusFilter =
                                      _statusFilter == FinancialEntryStatus.paid
                                          ? null
                                          : FinancialEntryStatus.paid),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // ── Lista de Lançamentos ──────────────────────────
                          Expanded(
                            child: filtered.isEmpty
                                ? Center(
                                    child: Text(
                                      'Nenhum lançamento financeiro encontrado.',
                                      style: GoogleFonts.inter(
                                        color: textSecondary,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: EdgeInsets.only(
                                      bottom: isMobile ? 84 : 16,
                                    ),
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (ctx, idx) {
                                      final item = filtered[idx];
                                      return _buildEntryCard(
                                        item: item,
                                        isDark: isDark,
                                        isMobile: isMobile,
                                        cardBg: cardBg,
                                        borderColor: borderColor,
                                        textPrimary: textPrimary,
                                        textSecondary: textSecondary,
                                        onTogglePaid: () =>
                                            _togglePaymentStatus(
                                          item,
                                          proposalById,
                                        ),
                                        onEdit: item.origin ==
                                                FinancialEntryOrigin.manual
                                            ? () => _openEntryForm(editing: item)
                                            : null,
                                        onDelete: item.origin ==
                                                FinancialEntryOrigin.manual
                                            ? () => _confirmDeleteManual(item)
                                            : null,
                                      );
                                    },
                                  ),
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
    required Color cardBg,
    required Color borderColor,
    required Color textSecondary,
    bool compact = false,
  }) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 10 : 13,
        ),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(compact ? 7 : 9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: compact ? 18 : 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: compact ? 9.5 : 10.5,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: compact ? 14 : 17,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color color = AppColors.primary,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : const Color(0xFF64748B).withValues(alpha: 0.4),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }

  Widget _buildEntryCard({
    required FinancialEntryModel item,
    required bool isDark,
    required bool isMobile,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback onTogglePaid,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    final isReceivable = item.type == FinancialEntryType.receivable;
    final st = item.effectiveStatus;
    final statusColor = st == FinancialEntryStatus.paid
        ? const Color(0xFF10B981)
        : (st == FinancialEntryStatus.overdue
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B));

    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isReceivable
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isReceivable
                      ? Icons.call_received_rounded
                      : Icons.call_made_rounded,
                  size: 18,
                  color: isReceivable
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      '${item.counterpartyName.isNotEmpty ? item.counterpartyName : item.category} • Venc: ${_dateFmt.format(item.dueDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${isReceivable ? '+' : '-'} ${_currencyFmt.format(item.amount)}',
                style: GoogleFonts.outfit(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: isReceivable
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        st.label,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.origin.label,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFA5B4FC)
                              : const Color(0xFF4F46E5),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: onTogglePaid,
                      icon: Icon(
                        st == FinancialEntryStatus.paid
                            ? Icons.undo_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: Text(
                        st == FinancialEntryStatus.paid
                            ? 'Estornar'
                            : (isReceivable ? 'Receber' : 'Pagar'),
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: st == FinancialEntryStatus.paid
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF10B981),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    if (onEdit != null)
                      IconButton(
                        icon: const Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: Color(0xFF6366F1),
                        ),
                        onPressed: onEdit,
                        tooltip: 'Editar',
                        visualDensity: VisualDensity.compact,
                      ),
                    if (onDelete != null)
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: Color(0xFFEF4444),
                        ),
                        onPressed: onDelete,
                        tooltip: 'Excluir',
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FinancialEntryFormDialog extends StatefulWidget {
  final String companyId;
  final UserModel? currentUser;
  final FinancialEntryModel? editingEntry;
  final Future<void> Function(FinancialEntryModel entry) onSave;

  const _FinancialEntryFormDialog({
    required this.companyId,
    required this.currentUser,
    this.editingEntry,
    required this.onSave,
  });

  @override
  State<_FinancialEntryFormDialog> createState() =>
      _FinancialEntryFormDialogState();
}

class _FinancialEntryFormDialogState extends State<_FinancialEntryFormDialog> {
  final _titleCtrl = TextEditingController();
  final _counterpartyCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  late FinancialEntryType _type;
  late DateTime _dueDate;
  bool _markAsPaid = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editingEntry;
    if (e != null) {
      _titleCtrl.text = e.title;
      _counterpartyCtrl.text = e.counterpartyName;
      _amountCtrl.text = e.amount.toStringAsFixed(2).replaceAll('.', ',');
      _categoryCtrl.text = e.category;
      _descCtrl.text = e.description ?? '';
      _type = e.type;
      _dueDate = e.dueDate;
      _markAsPaid = e.status == FinancialEntryStatus.paid;
    } else {
      _type = FinancialEntryType.payable;
      _dueDate = DateTime.now();
      _categoryCtrl.text = 'Fornecedor / Kit';
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _counterpartyCtrl.dispose();
    _amountCtrl.dispose();
    _categoryCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final amount =
        double.tryParse(_amountCtrl.text.replaceAll('.', '').replaceAll(',', '.')) ??
            0.0;

    if (title.isEmpty || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe descrição e valor maior que zero.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final entry = FinancialEntryModel(
        id: widget.editingEntry?.id ?? '',
        companyId: widget.companyId,
        title: title,
        description: _descCtrl.text.trim().isNotEmpty ? _descCtrl.text.trim() : null,
        counterpartyName: _counterpartyCtrl.text.trim(),
        category: _categoryCtrl.text.trim().isNotEmpty
            ? _categoryCtrl.text.trim()
            : 'Outros',
        type: _type,
        origin: FinancialEntryOrigin.manual,
        status: _markAsPaid
            ? FinancialEntryStatus.paid
            : FinancialEntryStatus.pending,
        amount: amount,
        dueDate: _dueDate,
        paidAt: _markAsPaid ? now : null,
        createdByUserId: widget.currentUser?.uid,
        createdByUserName: widget.currentUser?.name,
        createdAt: widget.editingEntry?.createdAt ?? now,
        updatedAt: now,
      );

      await widget.onSave(entry);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao salvar: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    return Dialog(
      insetPadding: isMobile
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isMobile ? 0 : 18),
      ),
      child: Container(
        width: isMobile ? double.infinity : 520,
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 12 : 24,
          vertical: isMobile ? 16 : 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.editingEntry == null
                          ? 'Novo Lançamento Financeiro'
                          : 'Editar Lançamento',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Conta a Receber')),
                      selected: _type == FinancialEntryType.receivable,
                      selectedColor: const Color(0xFF10B981),
                      onSelected: (_) => setState(
                          () => _type = FinancialEntryType.receivable),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Conta a Pagar')),
                      selected: _type == FinancialEntryType.payable,
                      selectedColor: const Color(0xFFEF4444),
                      onSelected: (_) =>
                          setState(() => _type = FinancialEntryType.payable),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Descrição / Título *',
                  hintText: 'Ex: Compra de Kit BelEnergy, Comissão, Serviço...',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _counterpartyCtrl,
                decoration: InputDecoration(
                  labelText: _type == FinancialEntryType.receivable
                      ? 'Cliente / Pagador'
                      : 'Fornecedor / Favorecido',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Valor (R\$) *',
                        hintText: '0,00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dueDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setState(() => _dueDate = picked);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Vencimento',
                        ),
                        child: Text(DateFormat('dd/MM/yyyy').format(_dueDate)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _categoryCtrl,
                decoration: const InputDecoration(
                  labelText: 'Categoria',
                  hintText: 'Ex: Fornecedor / Kit, Mão de Obra, Despesa Fixa',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _type == FinancialEntryType.receivable
                      ? 'Já foi recebido?'
                      : 'Já foi pago?',
                ),
                value: _markAsPaid,
                onChanged: (v) => setState(() => _markAsPaid = v),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('SALVAR LANÇAMENTO'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceivablesReportDialog extends StatefulWidget {
  final List<FinancialEntryModel> allReceivables;
  final bool canSeeSolarCredits;

  const _ReceivablesReportDialog({
    required this.allReceivables,
    required this.canSeeSolarCredits,
  });

  @override
  State<_ReceivablesReportDialog> createState() =>
      _ReceivablesReportDialogState();
}

class _ReceivablesReportDialogState extends State<_ReceivablesReportDialog> {
  final _currencyFmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _dateFmt = DateFormat('dd/MM/yyyy');

  late DateTime _startDate;
  late DateTime _endDate;
  FinancialEntryOrigin? _originFilter;
  FinancialEntryStatus? _statusFilter;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month + 1, 0);
  }

  List<FinancialEntryModel> get _filteredEntries {
    final start = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final end =
        DateTime(_endDate.year, _endDate.month, _endDate.day, 23, 59, 59);

    return widget.allReceivables.where((e) {
      if (e.dueDate.isBefore(start) || e.dueDate.isAfter(end)) return false;
      if (_originFilter != null && e.origin != _originFilter) return false;
      if (_statusFilter != null && e.effectiveStatus != _statusFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  String get _originLabel =>
      _originFilter?.label ?? 'Todas as Contas a Receber';
  String get _statusLabel => _statusFilter?.label ?? 'Todos';

  Future<void> _printReport(List<FinancialEntryModel> entries) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      await FinancialReportPdfService.printReceivablesReport(
        entries: entries,
        startDate: _startDate,
        endDate: _endDate,
        originLabel: _originLabel,
        statusLabel: _statusLabel,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao gerar PDF: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final filtered = _filteredEntries;
    double totalAll = 0;
    double totalReceived = 0;
    double totalPending = 0;
    for (final e in filtered) {
      totalAll += e.amount;
      if (e.effectiveStatus == FinancialEntryStatus.paid) {
        totalReceived += e.amount;
      } else {
        totalPending += e.amount;
      }
    }

    return Dialog(
      backgroundColor: bg,
      insetPadding: isMobile
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isMobile ? 0 : 18),
      ),
      child: Container(
        width: isMobile ? double.infinity : 860,
        height: isMobile
            ? double.infinity
            : MediaQuery.of(context).size.height * 0.88,
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 12 : 24,
          vertical: isMobile ? 14 : 22,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.assessment_rounded,
                  color: Color(0xFF0284C7),
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Relatório de Contas a Receber',
                        style: GoogleFonts.outfit(
                          fontSize: isMobile ? 17 : 20,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        'Visualize na tela ou imprima em PDF por data e tipo',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Filtros do Relatório
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _dateButton(
                        label: 'De: ${_dateFmt.format(_startDate)}',
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _startDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _startDate = d);
                        },
                      ),
                      _dateButton(
                        label: 'Até: ${_dateFmt.format(_endDate)}',
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _endDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _endDate = d);
                        },
                      ),
                      ActionChip(
                        label: const Text('Este Mês'),
                        onPressed: () {
                          final now = DateTime.now();
                          setState(() {
                            _startDate = DateTime(now.year, now.month, 1);
                            _endDate = DateTime(now.year, now.month + 1, 0);
                          });
                        },
                      ),
                      ActionChip(
                        label: const Text('Próx. 30 dias'),
                        onPressed: () {
                          final now = DateTime.now();
                          setState(() {
                            _startDate = now;
                            _endDate = now.add(const Duration(days: 30));
                          });
                        },
                      ),
                      ActionChip(
                        label: const Text('Tudo (Ano)'),
                        onPressed: () {
                          final now = DateTime.now();
                          setState(() {
                            _startDate = DateTime(now.year, 1, 1);
                            _endDate = DateTime(now.year, 12, 31);
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Todos os Tipos'),
                        selected: _originFilter == null,
                        onSelected: (_) =>
                            setState(() => _originFilter = null),
                      ),
                      ChoiceChip(
                        label: const Text('Propostas Fechadas'),
                        selected:
                            _originFilter == FinancialEntryOrigin.proposal,
                        onSelected: (_) => setState(() =>
                            _originFilter = FinancialEntryOrigin.proposal),
                      ),
                      if (widget.canSeeSolarCredits)
                        ChoiceChip(
                          label: const Text('Créditos Solar (GD)'),
                          selected:
                              _originFilter == FinancialEntryOrigin.solarCredit,
                          onSelected: (_) => setState(() =>
                              _originFilter = FinancialEntryOrigin.solarCredit),
                        ),
                      ChoiceChip(
                        label: const Text('Contas Manuais'),
                        selected: _originFilter == FinancialEntryOrigin.manual,
                        onSelected: (_) => setState(
                            () => _originFilter = FinancialEntryOrigin.manual),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Todos Status'),
                        selected: _statusFilter == null,
                        onSelected: (_) =>
                            setState(() => _statusFilter = null),
                      ),
                      ChoiceChip(
                        label: const Text('Pendentes'),
                        selected:
                            _statusFilter == FinancialEntryStatus.pending,
                        onSelected: (_) => setState(() =>
                            _statusFilter = FinancialEntryStatus.pending),
                      ),
                      ChoiceChip(
                        label: const Text('Vencidos'),
                        selected:
                            _statusFilter == FinancialEntryStatus.overdue,
                        onSelected: (_) => setState(() =>
                            _statusFilter = FinancialEntryStatus.overdue),
                      ),
                      ChoiceChip(
                        label: const Text('Recebidos'),
                        selected: _statusFilter == FinancialEntryStatus.paid,
                        onSelected: (_) => setState(
                            () => _statusFilter = FinancialEntryStatus.paid),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Totais na tela
            Row(
              children: [
                _summaryPill(
                  'TOTAL (${filtered.length})',
                  _currencyFmt.format(totalAll),
                  const Color(0xFF0284C7),
                ),
                const SizedBox(width: 8),
                _summaryPill(
                  'RECEBIDO',
                  _currencyFmt.format(totalReceived),
                  const Color(0xFF10B981),
                ),
                const SizedBox(width: 8),
                _summaryPill(
                  'A RECEBER',
                  _currencyFmt.format(totalPending),
                  const Color(0xFFF59E0B),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Lista na tela
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'Nenhum título a receber no período/filtro selecionado.',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: textSecondary,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: borderColor,
                      ),
                      itemBuilder: (ctx, i) {
                        final item = filtered[i];
                        final st = item.effectiveStatus;
                        final stColor = st == FinancialEntryStatus.paid
                            ? const Color(0xFF10B981)
                            : (st == FinancialEntryStatus.overdue
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFF59E0B));
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 72,
                                child: Text(
                                  _dateFmt.format(item.dueDate),
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '${item.counterpartyName.isNotEmpty ? item.counterpartyName : item.category} • ${item.origin.label}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    _currencyFmt.format(item.amount),
                                    style: GoogleFonts.outfit(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: stColor,
                                    ),
                                  ),
                                  Text(
                                    st.label,
                                    style: GoogleFonts.inter(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: stColor,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),

            // Rodapé: Fechar + Imprimir PDF
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('FECHAR'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _printing ? null : () => _printReport(filtered),
                  icon: _printing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                    _printing ? 'GERANDO PDF...' : 'IMPRIMIR / PDF',
                    style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateButton({required String label, required VoidCallback onTap}) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.calendar_today_rounded, size: 14),
      label: Text(label, style: GoogleFonts.inter(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
    );
  }

  Widget _summaryPill(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
