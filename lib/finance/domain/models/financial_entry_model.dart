import 'package:cloud_firestore/cloud_firestore.dart';

enum FinancialEntryType {
  receivable,
  payable;

  String get label =>
      this == FinancialEntryType.receivable ? 'A Receber' : 'A Pagar';
}

enum FinancialEntryStatus {
  pending,
  paid,
  overdue;

  String get label {
    switch (this) {
      case FinancialEntryStatus.pending:
        return 'Pendente';
      case FinancialEntryStatus.paid:
        return 'Pago / Recebido';
      case FinancialEntryStatus.overdue:
        return 'Vencido';
    }
  }
}

enum FinancialEntryOrigin {
  manual,
  proposal,
  solarCredit;

  String get label {
    switch (this) {
      case FinancialEntryOrigin.manual:
        return 'Lançamento Manual';
      case FinancialEntryOrigin.proposal:
        return 'Proposta Fechada';
      case FinancialEntryOrigin.solarCredit:
        return 'Créditos Solar (GD)';
    }
  }
}

/// Lançamento financeiro (Contas a Receber ou Contas a Pagar).
class FinancialEntryModel {
  final String id;
  final String companyId;
  final String title;
  final String? description;
  final String counterpartyName; // Cliente ou Fornecedor
  final String category;
  final FinancialEntryType type;
  final FinancialEntryOrigin origin;
  final FinancialEntryStatus status;
  final double amount;
  final DateTime dueDate;
  final DateTime? paidAt;
  final String? referenceId; // proposalId ou solarCreditBillId
  final String? referenceLabel; // número da proposta ou UC/mês
  final String? createdByUserId;
  final String? createdByUserName;
  final DateTime createdAt;
  final DateTime updatedAt;

  const FinancialEntryModel({
    required this.id,
    required this.companyId,
    required this.title,
    this.description,
    required this.counterpartyName,
    required this.category,
    required this.type,
    this.origin = FinancialEntryOrigin.manual,
    this.status = FinancialEntryStatus.pending,
    required this.amount,
    required this.dueDate,
    this.paidAt,
    this.referenceId,
    this.referenceLabel,
    this.createdByUserId,
    this.createdByUserName,
    required this.createdAt,
    required this.updatedAt,
  });

  FinancialEntryStatus get effectiveStatus {
    if (status == FinancialEntryStatus.paid) return FinancialEntryStatus.paid;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    if (due.isBefore(today)) return FinancialEntryStatus.overdue;
    return FinancialEntryStatus.pending;
  }

  factory FinancialEntryModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    final now = DateTime.now();
    return FinancialEntryModel(
      id: id,
      companyId: map['companyId'] as String? ?? '',
      title: map['title'] as String? ?? 'Lançamento Financeiro',
      description: map['description'] as String?,
      counterpartyName: map['counterpartyName'] as String? ?? '',
      category: map['category'] as String? ?? 'Outros',
      type: (map['type'] as String?) == 'payable'
          ? FinancialEntryType.payable
          : FinancialEntryType.receivable,
      origin: FinancialEntryOrigin.values.firstWhere(
        (e) => e.name == (map['origin'] as String? ?? 'manual'),
        orElse: () => FinancialEntryOrigin.manual,
      ),
      status: FinancialEntryStatus.values.firstWhere(
        (e) => e.name == (map['status'] as String? ?? 'pending'),
        orElse: () => FinancialEntryStatus.pending,
      ),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      dueDate: parseDate(map['dueDate'], now),
      paidAt: map['paidAt'] != null ? parseDate(map['paidAt'], now) : null,
      referenceId: map['referenceId'] as String?,
      referenceLabel: map['referenceLabel'] as String?,
      createdByUserId: map['createdByUserId'] as String?,
      createdByUserName: map['createdByUserName'] as String?,
      createdAt: parseDate(map['createdAt'], now),
      updatedAt: parseDate(map['updatedAt'], now),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'title': title,
      'description': description,
      'counterpartyName': counterpartyName,
      'category': category,
      'type': type.name,
      'origin': origin.name,
      'status': status.name,
      'amount': amount,
      'dueDate': Timestamp.fromDate(dueDate),
      'paidAt': paidAt != null ? Timestamp.fromDate(paidAt!) : null,
      'referenceId': referenceId,
      'referenceLabel': referenceLabel,
      'createdByUserId': createdByUserId,
      'createdByUserName': createdByUserName,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  FinancialEntryModel copyWith({
    String? id,
    String? companyId,
    String? title,
    String? description,
    String? counterpartyName,
    String? category,
    FinancialEntryType? type,
    FinancialEntryOrigin? origin,
    FinancialEntryStatus? status,
    double? amount,
    DateTime? dueDate,
    DateTime? paidAt,
    bool clearPaidAt = false,
    String? referenceId,
    String? referenceLabel,
  }) {
    return FinancialEntryModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      title: title ?? this.title,
      description: description ?? this.description,
      counterpartyName: counterpartyName ?? this.counterpartyName,
      category: category ?? this.category,
      type: type ?? this.type,
      origin: origin ?? this.origin,
      status: status ?? this.status,
      amount: amount ?? this.amount,
      dueDate: dueDate ?? this.dueDate,
      paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
      referenceId: referenceId ?? this.referenceId,
      referenceLabel: referenceLabel ?? this.referenceLabel,
      createdByUserId: createdByUserId,
      createdByUserName: createdByUserName,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}
