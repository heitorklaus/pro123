import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../../settings/data/services/ai_usage_telemetry_service.dart';
import '../../domain/models/technical_visit_model.dart';

class TechnicalVisitRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('technical_visits');

  Stream<List<TechnicalVisitModel>> watchVisits({required String companyId}) {
    if (companyId.isEmpty) return const Stream.empty();
    return _col
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => TechnicalVisitModel.fromMap(d.data(), d.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<String> createVisit(TechnicalVisitModel visit) async {
    final doc = _col.doc();
    await doc.set(visit.toMap());
    return doc.id;
  }

  Future<void> updateVisit(TechnicalVisitModel visit) async {
    await _col.doc(visit.id).update({
      'clientId': visit.clientId,
      'clientName': visit.clientName,
      'clientPhone': visit.clientPhone,
      'clientEmail': visit.clientEmail,
      'clientAddress': visit.clientAddress,
      'clientUc': visit.clientUc,
      'title': visit.title,
      'notes': visit.notes,
      'status': visit.status.name,
      'attachments': visit.attachments.map((a) => a.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateStatus(String visitId, TechnicalVisitStatus status) async {
    await _col.doc(visitId).update({
      'status': status.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteVisit(String visitId) async {
    await _col.doc(visitId).delete();
  }

  Future<TechnicalVisitAttachment> uploadAttachment({
    required String companyId,
    required String visitId,
    required String fileName,
    required String extension,
    required Uint8List bytes,
    String? userId,
    String? userName,
  }) async {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath =
        'technical_visits/$companyId/$visitId/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ext = extension.toLowerCase().replaceAll('.', '');
    final isImg = ['png', 'jpg', 'jpeg', 'webp'].contains(ext);
    final isZip = ext == 'zip';
    final isVideo = ['mp4', 'mov', 'avi', 'mkv', 'webm'].contains(ext);
    final contentType = isImg
        ? (ext == 'png'
            ? 'image/png'
            : (ext == 'webp' ? 'image/webp' : 'image/jpeg'))
        : (isVideo
            ? (ext == 'webm' ? 'video/webm' : (ext == 'mov' ? 'video/quicktime' : 'video/mp4'))
            : (isZip ? 'application/zip' : 'application/pdf'));

    final ref = _storage.ref().child(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    final url = await ref.getDownloadURL();

    // Contabiliza o tamanho do upload na cota de espaço/custo da empresa
    await AiUsageTelemetryService.recordUploadOrAgentCost(
      actionType: 'technical_visit_upload',
      bytes: bytes.lengthInBytes,
      companyId: companyId,
      userId: userId,
      userName: userName,
    );

    return TechnicalVisitAttachment(
      name: fileName,
      url: url,
      type: isImg ? 'image' : (isVideo ? 'video' : (isZip ? 'zip' : 'pdf')),
      sizeBytes: bytes.lengthInBytes,
      storagePath: storagePath,
      uploadedAt: DateTime.now(),
    );
  }
}
