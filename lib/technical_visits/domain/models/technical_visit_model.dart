import 'package:cloud_firestore/cloud_firestore.dart';

enum TechnicalVisitStatus {
  scheduled('Agendada'),
  completed('Realizada'),
  quoted('Orçada');

  final String label;
  const TechnicalVisitStatus(this.label);

  static TechnicalVisitStatus fromString(String? value) {
    return TechnicalVisitStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TechnicalVisitStatus.completed,
    );
  }
}

class TechnicalVisitAttachment {
  final String name;
  final String url;
  final String type; // 'image' | 'pdf' | 'zip'
  final int sizeBytes;
  final String? storagePath;
  final DateTime? uploadedAt;

  const TechnicalVisitAttachment({
    required this.name,
    required this.url,
    required this.type,
    this.sizeBytes = 0,
    this.storagePath,
    this.uploadedAt,
  });

  bool get isImage => type == 'image';
  bool get isPdf => type == 'pdf';
  bool get isZip => type == 'zip';
  bool get isVideo => type == 'video';

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'url': url,
      'type': type,
      'sizeBytes': sizeBytes,
      if (storagePath != null) 'storagePath': storagePath,
      'uploadedAt': uploadedAt != null ? Timestamp.fromDate(uploadedAt!) : FieldValue.serverTimestamp(),
    };
  }

  factory TechnicalVisitAttachment.fromMap(Map<String, dynamic> map) {
    DateTime? parsedDate;
    final rawDate = map['uploadedAt'];
    if (rawDate is Timestamp) parsedDate = rawDate.toDate();

    return TechnicalVisitAttachment(
      name: (map['name'] ?? 'arquivo').toString(),
      url: (map['url'] ?? '').toString(),
      type: (map['type'] ?? 'pdf').toString(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      storagePath: map['storagePath']?.toString(),
      uploadedAt: parsedDate,
    );
  }
}

class TechnicalVisitModel {
  final String id;
  final String companyId;
  final String? clientId;
  final String clientName;
  final String? clientPhone;
  final String? clientEmail;
  final String? clientAddress;
  final String? clientUc;
  final String title;
  final String notes;
  final TechnicalVisitStatus status;
  final String source; // 'panel' | 'whatsapp'
  final String? createdByUserId;
  final String? createdByUserName;
  final List<TechnicalVisitAttachment> attachments;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TechnicalVisitModel({
    required this.id,
    required this.companyId,
    this.clientId,
    required this.clientName,
    this.clientPhone,
    this.clientEmail,
    this.clientAddress,
    this.clientUc,
    required this.title,
    this.notes = '',
    this.status = TechnicalVisitStatus.completed,
    this.source = 'panel',
    this.createdByUserId,
    this.createdByUserName,
    this.attachments = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  int get totalBytes => attachments.fold(0, (acc, a) => acc + a.sizeBytes);

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      if (clientId != null && clientId!.isNotEmpty) 'clientId': clientId,
      'clientName': clientName,
      if (clientPhone != null && clientPhone!.isNotEmpty) 'clientPhone': clientPhone,
      if (clientEmail != null && clientEmail!.isNotEmpty) 'clientEmail': clientEmail,
      if (clientAddress != null && clientAddress!.isNotEmpty) 'clientAddress': clientAddress,
      if (clientUc != null && clientUc!.isNotEmpty) 'clientUc': clientUc,
      'title': title,
      'notes': notes,
      'status': status.name,
      'source': source,
      if (createdByUserId != null) 'createdByUserId': createdByUserId,
      if (createdByUserName != null) 'createdByUserName': createdByUserName,
      'attachments': attachments.map((a) => a.toMap()).toList(),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory TechnicalVisitModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parseDt(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawList = map['attachments'] as List<dynamic>? ?? const [];
    final attachments = rawList
        .whereType<Map>()
        .map((e) => TechnicalVisitAttachment.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    return TechnicalVisitModel(
      id: docId,
      companyId: (map['companyId'] ?? '').toString(),
      clientId: map['clientId']?.toString(),
      clientName: (map['clientName'] ?? 'Cliente').toString(),
      clientPhone: map['clientPhone']?.toString(),
      clientEmail: map['clientEmail']?.toString(),
      clientAddress: map['clientAddress']?.toString(),
      clientUc: map['clientUc']?.toString(),
      title: (map['title'] ?? 'Visita Técnica').toString(),
      notes: (map['notes'] ?? '').toString(),
      status: TechnicalVisitStatus.fromString(map['status']?.toString()),
      source: (map['source'] ?? 'panel').toString(),
      createdByUserId: map['createdByUserId']?.toString(),
      createdByUserName: map['createdByUserName']?.toString(),
      attachments: attachments,
      createdAt: parseDt(map['createdAt']),
      updatedAt: parseDt(map['updatedAt']),
    );
  }
}
