import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../domain/models/promo_campaign_model.dart';

class PromoCampaignRepository {
  static const String _collection = 'marketing_campaigns';
  static const String _templatesCollection = 'marketing_templates';

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Stream<List<PromoCampaignModel>> watchAllCampaigns() {
    return _firestore
        .collection(_collection)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PromoCampaignModel.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Stream<List<PromoCampaignModel>> watchActiveCampaigns() {
    return _firestore
        .collection(_collection)
        .where('isActive', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PromoCampaignModel.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<PromoCampaignModel?> getCampaignById(String id) async {
    final doc = await _firestore.collection(_collection).doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return PromoCampaignModel.fromMap(doc.id, doc.data()!);
  }

  Future<String> createAndSendCampaign(PromoCampaignModel campaign) async {
    final ref = await _firestore.collection(_collection).add(campaign.toMap());
    return ref.id;
  }

  Future<void> toggleActive(String id, bool isActive) async {
    await _firestore
        .collection(_collection)
        .doc(id)
        .update({'isActive': isActive});
  }

  Future<void> deleteCampaign(String id) async {
    await _firestore.collection(_collection).doc(id).delete();
  }

  Future<void> markAsViewed(String campaignId, String userId) async {
    if (campaignId.isEmpty || userId.isEmpty) return;
    try {
      await _firestore.collection(_collection).doc(campaignId).update({
        'viewedByUserIds': FieldValue.arrayUnion([userId]),
      });
    } catch (_) {}
  }

  Future<String> uploadMediaBytes(
    Uint8List bytes,
    String fileName, {
    required bool isVideo,
  }) async {
    final cleanName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        'marketing_media/${DateTime.now().millisecondsSinceEpoch}_$cleanName';
    final ref = _storage.ref().child(path);
    final lower = cleanName.toLowerCase();
    final contentType = isVideo
        ? (lower.endsWith('.webm') ? 'video/webm' : 'video/mp4')
        : (lower.endsWith('.png')
            ? 'image/png'
            : lower.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg');

    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return await ref.getDownloadURL();
  }

  Stream<List<PromoCampaignModel>> watchSavedTemplates() {
    return _firestore
        .collection(_templatesCollection)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PromoCampaignModel.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<void> saveTemplate(PromoCampaignModel template) async {
    await _firestore.collection(_templatesCollection).add(template.toMap());
  }
}
