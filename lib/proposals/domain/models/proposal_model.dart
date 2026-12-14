import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../solar_designer/domain/models/roof_study_model.dart';
import 'proposal_item_model.dart';

// ─────────────────────────────────────────────────────────────────────────────
// STATUS DA PROPOSTA COMERCIAL
// ─────────────────────────────────────────────────────────────────────────────
enum ProposalStatus {
  inApproval(
    'Em Aprovação',
    Color(0xFF6366F1), // Indigo 600
    Color(0xFFEEF2FF), // Indigo 50
    Icons.hourglass_top_rounded,
  ),
  negotiating(
    'Negociando',
    Color(0xFF0284C7), // Sky 600
    Color(0xFFE0F2FE), // Sky 50
    Icons.chat_bubble_outline_rounded,
  ),
  closed(
    'Fechadas',
    Color(0xFF059669), // Emerald 600
    Color(0xFFD1FAE5), // Emerald 50
    Icons.check_circle_outline_rounded,
  ),
  rejected(
    'Negadas',
    Color(0xFFDC2626), // Rose 600
    Color(0xFFFEE2E2), // Rose 50
    Icons.cancel_outlined,
  );

  final String label;
  final Color textColor;
  final Color bgColor;
  final IconData icon;

  const ProposalStatus(this.label, this.textColor, this.bgColor, this.icon);

  static ProposalStatus fromString(String? val) {
    if (val == null) return ProposalStatus.inApproval;
    final lower = val.toLowerCase().trim();
    if (lower == 'inapproval' ||
        lower == 'draft' ||
        lower == 'rascunho' ||
        lower == 'em aprovação' ||
        lower == 'em aprovacao') {
      return ProposalStatus.inApproval;
    }
    if (lower == 'negotiating' ||
        lower == 'sent' ||
        lower == 'enviada' ||
        lower == 'negociando') {
      return ProposalStatus.negotiating;
    }
    if (lower == 'closed' ||
        lower == 'approved' ||
        lower == 'aprovada' ||
        lower == 'fechada' ||
        lower == 'fechadas' ||
        lower == 'ganha') {
      return ProposalStatus.closed;
    }
    if (lower == 'rejected' ||
        lower == 'recusada' ||
        lower == 'negada' ||
        lower == 'negadas' ||
        lower == 'perdida' ||
        lower == 'expired' ||
        lower == 'expirada') {
      return ProposalStatus.rejected;
    }
    return ProposalStatus.values.firstWhere(
      (s) => s.name == val,
      orElse: () => ProposalStatus.inApproval,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TEMAS DE CORES PARA O DOCUMENTO PDF
// ─────────────────────────────────────────────────────────────────────────────
class ProposalPdfThemeOption {
  final String label;
  final int primaryColorValue;
  final int secondaryColorValue;

  const ProposalPdfThemeOption({
    required this.label,
    required this.primaryColorValue,
    required this.secondaryColorValue,
  });

  Color get primaryColor => Color(primaryColorValue);
  Color get secondaryColor => Color(secondaryColorValue);

  static const List<ProposalPdfThemeOption> allThemes = [
    ProposalPdfThemeOption(
      label: 'Indigo Moderno (Padrão)',
      primaryColorValue: 0xFF4F46E5, // Indigo 600
      secondaryColorValue: 0xFF312E81, // Indigo 900
    ),
    ProposalPdfThemeOption(
      label: 'Azul Executivo',
      primaryColorValue: 0xFF0284C7, // Sky 600
      secondaryColorValue: 0xFF0369A1, // Sky 700
    ),
    ProposalPdfThemeOption(
      label: 'Verde Esmeralda',
      primaryColorValue: 0xFF059669, // Emerald 600
      secondaryColorValue: 0xFF065F46, // Emerald 800
    ),
    ProposalPdfThemeOption(
      label: 'Grafite Slate',
      primaryColorValue: 0xFF334155, // Slate 700
      secondaryColorValue: 0xFF0F172A, // Slate 900
    ),
    ProposalPdfThemeOption(
      label: 'Rubi Corporativo',
      primaryColorValue: 0xFFE11D48, // Rose 600
      secondaryColorValue: 0xFF9F1239, // Rose 800
    ),
    ProposalPdfThemeOption(
      label: 'Âmbar Premium',
      primaryColorValue: 0xFFD97706, // Amber 600
      secondaryColorValue: 0xFF92400E, // Amber 800
    ),
  ];

  static ProposalPdfThemeOption get defaultTheme => allThemes.first;

  static ProposalPdfThemeOption fromColorValue(int? val) {
    if (val == null) return defaultTheme;
    return allThemes.firstWhere(
      (t) => t.primaryColorValue == val,
      orElse: () => defaultTheme,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELO PRINCIPAL DA PROPOSTA COMERCIAL
// ─────────────────────────────────────────────────────────────────────────────
class ProposalModel {
  final String id;
  final String proposalNumber;
  final String title;

  // Dados do Cliente (Vinculado ou Avulso)
  final String? clientId;
  final String clientName;
  final String? clientEmail;
  final String? clientPhone;
  final String? clientDocument;
  final String? clientAddress;

  // Itens da Proposta
  final List<ProposalItemModel> items;

  // Valores Financeiros
  final double subtotal;
  final double discount;
  final double shippingFee;
  final double totalAmount;

  // Condições Comerciais
  final String paymentTerms;
  final int validityDays;
  final String? deliveryTime;
  final String? notes;

  // Customização Visual do PDF
  final int themeColorValue;

  // Vínculo opcional com Estudo Solar de Telhado & Sombreamento
  final String? roofStudyId;
  final RoofStudyModel? linkedRoofStudy;

  // Status e Auditoria
  final ProposalStatus status;
  final String? companyId;
  final String? createdByUserId;
  final String? createdByUserName;
  final bool isPublicForCompany;
  final List<String> sharedWithUserIds;
  final String? pdfUrl;
  final String? pdfPath;
  final String? connectionType; // 'Monofásico' | 'Bifásico' | 'Trifásico'
  final double? availabilityKwh; // Override de disponibilidade (30 / 50 / 100 kWh)
  final double? publicLightingValueRs; // Override de Iluminação Pública (R$)
  final bool showSeparatedPricing; // Se true, exibe valores de Equipamento e Serviço separados na proposta
  final bool? ecrEnabled; // null = proposta antiga (OFF); true/false = estado explícito
  final double? ecrValuePerKwh; // Valor efetivo do ECR (R$/kWh) congelado nesta proposta
  final String? ecrSource; // 'auto' | 'manual'
  final double? ecrFactor; // Fator usado no cálculo (ex: 0.524)
  final String? ecrDistributorName; // Distribuidora usada no snapshot ECR
  final String? ecrDistributorCnpj; // CNPJ da distribuidora usada no snapshot ECR
  final double? ecrTaxAdditionPercent; // Adição opcional de tributos (%)
  final bool showProjectionWithoutEcr; // Se true, mostra coluna comparativa COM SOLAR ANTES ECR x COM SOLAR COM ECR
  final DateTime createdAt;
  final DateTime updatedAt;

  const ProposalModel({
    required this.id,
    required this.proposalNumber,
    required this.title,
    this.clientId,
    required this.clientName,
    this.clientEmail,
    this.clientPhone,
    this.clientDocument,
    this.clientAddress,
    this.items = const [],
    required this.subtotal,
    this.discount = 0.0,
    this.shippingFee = 0.0,
    required this.totalAmount,
    this.paymentTerms = 'À vista via PIX',
    this.validityDays = 15,
    this.deliveryTime,
    this.notes,
    this.themeColorValue = 0xFF4F46E5,
    this.roofStudyId,
    this.linkedRoofStudy,
    this.status = ProposalStatus.inApproval,
    this.companyId,
    this.createdByUserId,
    this.createdByUserName,
    this.isPublicForCompany = false,
    this.sharedWithUserIds = const [],
    this.pdfUrl,
    this.pdfPath,
    this.connectionType,
    this.availabilityKwh,
    this.publicLightingValueRs,
    this.showSeparatedPricing = false,
    this.ecrEnabled,
    this.ecrValuePerKwh,
    this.ecrSource,
    this.ecrFactor,
    this.ecrDistributorName,
    this.ecrDistributorCnpj,
    this.ecrTaxAdditionPercent,
    this.showProjectionWithoutEcr = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Retorna a data em que a proposta expira
  DateTime get expirationDate => createdAt.add(Duration(days: validityDays));

  /// Indica se a proposta está vinculada a um cliente cadastrado
  bool get isClientLinked => clientId != null && clientId!.isNotEmpty;

  /// Indica se o cálculo de ECR 2027+ está explicitamente ativado nesta proposta
  bool get isEcrActive => ecrEnabled == true;

  ProposalModel copyWith({
    String? id,
    String? proposalNumber,
    String? title,
    String? clientId,
    String? clientName,
    String? clientEmail,
    String? clientPhone,
    String? clientDocument,
    String? clientAddress,
    List<ProposalItemModel>? items,
    double? subtotal,
    double? discount,
    double? shippingFee,
    double? totalAmount,
    String? paymentTerms,
    int? validityDays,
    String? deliveryTime,
    String? notes,
    int? themeColorValue,
    String? roofStudyId,
    RoofStudyModel? linkedRoofStudy,
    ProposalStatus? status,
    String? companyId,
    String? createdByUserId,
    String? createdByUserName,
    bool? isPublicForCompany,
    List<String>? sharedWithUserIds,
    String? pdfUrl,
    String? pdfPath,
    String? connectionType,
    double? availabilityKwh,
    double? publicLightingValueRs,
    bool? showSeparatedPricing,
    bool? ecrEnabled,
    double? ecrValuePerKwh,
    String? ecrSource,
    double? ecrFactor,
    String? ecrDistributorName,
    String? ecrDistributorCnpj,
    double? ecrTaxAdditionPercent,
    bool? showProjectionWithoutEcr,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ProposalModel(
      id: id ?? this.id,
      proposalNumber: proposalNumber ?? this.proposalNumber,
      title: title ?? this.title,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      clientEmail: clientEmail ?? this.clientEmail,
      clientPhone: clientPhone ?? this.clientPhone,
      clientDocument: clientDocument ?? this.clientDocument,
      clientAddress: clientAddress ?? this.clientAddress,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      discount: discount ?? this.discount,
      shippingFee: shippingFee ?? this.shippingFee,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentTerms: paymentTerms ?? this.paymentTerms,
      validityDays: validityDays ?? this.validityDays,
      deliveryTime: deliveryTime ?? this.deliveryTime,
      notes: notes ?? this.notes,
      themeColorValue: themeColorValue ?? this.themeColorValue,
      roofStudyId: roofStudyId ?? this.roofStudyId,
      linkedRoofStudy: linkedRoofStudy ?? this.linkedRoofStudy,
      status: status ?? this.status,
      companyId: companyId ?? this.companyId,
      createdByUserId: createdByUserId ?? this.createdByUserId,
      createdByUserName: createdByUserName ?? this.createdByUserName,
      isPublicForCompany: isPublicForCompany ?? this.isPublicForCompany,
      sharedWithUserIds: sharedWithUserIds ?? this.sharedWithUserIds,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      pdfPath: pdfPath ?? this.pdfPath,
      connectionType: connectionType ?? this.connectionType,
      availabilityKwh: availabilityKwh ?? this.availabilityKwh,
      publicLightingValueRs: publicLightingValueRs ?? this.publicLightingValueRs,
      showSeparatedPricing: showSeparatedPricing ?? this.showSeparatedPricing,
      ecrEnabled: ecrEnabled ?? this.ecrEnabled,
      ecrValuePerKwh: ecrValuePerKwh ?? this.ecrValuePerKwh,
      ecrSource: ecrSource ?? this.ecrSource,
      ecrFactor: ecrFactor ?? this.ecrFactor,
      ecrDistributorName: ecrDistributorName ?? this.ecrDistributorName,
      ecrDistributorCnpj: ecrDistributorCnpj ?? this.ecrDistributorCnpj,
      ecrTaxAdditionPercent: ecrTaxAdditionPercent ?? this.ecrTaxAdditionPercent,
      showProjectionWithoutEcr: showProjectionWithoutEcr ?? this.showProjectionWithoutEcr,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'proposalNumber': proposalNumber,
      'title': title,
      'clientId': clientId,
      'clientName': clientName,
      'clientEmail': clientEmail,
      'clientPhone': clientPhone,
      'clientDocument': clientDocument,
      'clientAddress': clientAddress,
      'items': items.map((i) => i.toMap()).toList(),
      'subtotal': subtotal,
      'discount': discount,
      'shippingFee': shippingFee,
      'totalAmount': totalAmount,
      'paymentTerms': paymentTerms,
      'validityDays': validityDays,
      'deliveryTime': deliveryTime,
      'notes': notes,
      'themeColorValue': themeColorValue,
      if (roofStudyId != null) 'roofStudyId': roofStudyId,
      'status': status.name,
      'companyId': companyId,
      'createdByUserId': createdByUserId,
      'createdByUserName': createdByUserName,
      'isPublicForCompany': isPublicForCompany,
      'sharedWithUserIds': sharedWithUserIds,
      'pdfUrl': pdfUrl,
      'pdfPath': pdfPath,
      if (connectionType != null) 'connectionType': connectionType,
      if (availabilityKwh != null) 'availabilityKwh': availabilityKwh,
      if (publicLightingValueRs != null) 'publicLightingValueRs': publicLightingValueRs,
      'showSeparatedPricing': showSeparatedPricing,
      if (ecrEnabled != null) 'ecrEnabled': ecrEnabled,
      if (ecrValuePerKwh != null) 'ecrValuePerKwh': ecrValuePerKwh,
      if (ecrSource != null) 'ecrSource': ecrSource,
      if (ecrFactor != null) 'ecrFactor': ecrFactor,
      if (ecrDistributorName != null) 'ecrDistributorName': ecrDistributorName,
      if (ecrDistributorCnpj != null) 'ecrDistributorCnpj': ecrDistributorCnpj,
      if (ecrTaxAdditionPercent != null) 'ecrTaxAdditionPercent': ecrTaxAdditionPercent,
      'showProjectionWithoutEcr': showProjectionWithoutEcr,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory ProposalModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawItems = map['items'] as List<dynamic>? ?? [];
    final itemsList = rawItems
        .map((item) => ProposalItemModel.fromMap(Map<String, dynamic>.from(item as Map)))
        .toList();

    return ProposalModel(
      id: id,
      proposalNumber: map['proposalNumber'] as String? ?? 'PROP-000',
      title: map['title'] as String? ?? 'Proposta Comercial',
      clientId: map['clientId'] as String?,
      clientName: map['clientName'] as String? ?? 'Consumidor Final',
      clientEmail: map['clientEmail'] as String?,
      clientPhone: map['clientPhone'] as String?,
      clientDocument: map['clientDocument'] as String?,
      clientAddress: map['clientAddress'] as String?,
      items: itemsList,
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      discount: (map['discount'] as num?)?.toDouble() ?? 0.0,
      shippingFee: (map['shippingFee'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
      paymentTerms: map['paymentTerms'] as String? ?? 'À vista via PIX',
      validityDays: (map['validityDays'] as num?)?.toInt() ?? 15,
      deliveryTime: map['deliveryTime'] as String?,
      notes: map['notes'] as String?,
      themeColorValue: (map['themeColorValue'] as num?)?.toInt() ?? 0xFF4F46E5,
      roofStudyId: map['roofStudyId'] as String?,
      status: ProposalStatus.fromString(map['status'] as String?),
      companyId: map['companyId'] as String?,
      createdByUserId: map['createdByUserId'] as String?,
      createdByUserName: map['createdByUserName'] as String?,
      isPublicForCompany: map['isPublicForCompany'] as bool? ?? false,
      sharedWithUserIds: List<String>.from(
        map['sharedWithUserIds'] as List? ?? const [],
      ),
      pdfUrl: map['pdfUrl'] as String?,
      pdfPath: map['pdfPath'] as String?,
      connectionType: map['connectionType'] as String?,
      availabilityKwh: (map['availabilityKwh'] as num?)?.toDouble(),
      publicLightingValueRs: (map['publicLightingValueRs'] as num?)?.toDouble(),
      showSeparatedPricing: map['showSeparatedPricing'] == true,
      ecrEnabled: map['ecrEnabled'] as bool?,
      ecrValuePerKwh: (map['ecrValuePerKwh'] as num?)?.toDouble(),
      ecrSource: map['ecrSource'] as String?,
      ecrFactor: (map['ecrFactor'] as num?)?.toDouble(),
      ecrDistributorName: map['ecrDistributorName'] as String?,
      ecrDistributorCnpj: map['ecrDistributorCnpj'] as String?,
      ecrTaxAdditionPercent: (map['ecrTaxAdditionPercent'] as num?)?.toDouble(),
      showProjectionWithoutEcr: map['showProjectionWithoutEcr'] == true,
      createdAt: parseDate(map['createdAt']),
      updatedAt: parseDate(map['updatedAt']),
    );
  }
}

