import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taos_roof_ar/taos_roof_ar.dart';

import '../../../auth/domain/models/user_model.dart';
import '../../domain/models/roof_scan_model.dart';
import '../services/roof_photo_ai_service.dart';

/// Escaneamentos de telhado no Firestore (coleção `roof_scans`).
class RoofScanRepository {
  final FirebaseFirestore _firestore;

  RoofScanRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('roof_scans');

  static bool _isSuper(UserModel? u) =>
      u?.isSuperAdmin == true ||
      u?.role == 'superAdmin' ||
      UserModel.isMasterEmail(u?.email);

  Stream<List<RoofScanModel>> watchScans(UserModel? currentUser) {
    Query<Map<String, dynamic>> query = _collection;
    final company = currentUser?.effectiveCompanyId;
    if (!_isSuper(currentUser)) {
      if (company == null || company.isEmpty) return Stream.value(const []);
      query = query.where('companyId', isEqualTo: company);
    }
    return query.snapshots().map((snap) {
      var list = snap.docs
          .map((d) => RoofScanModel.fromMap(d.data(), d.id))
          .toList();
      if (!_isSuper(currentUser) &&
          currentUser != null &&
          currentUser.permissions.viewAllProposals == false) {
        list = list
            .where((s) =>
                s.createdByUserId == currentUser.uid ||
                s.createdByUserId.isEmpty)
            .toList();
      }
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  /// Salva e devolve o modelo com o id definitivo.
  Future<RoofScanModel> save(RoofScanModel scan) async {
    final now = DateTime.now();
    final toSave = scan.copyWith(updatedAt: now);
    if (scan.id.isEmpty) {
      final ref = await _collection.add(toSave.toMap());
      return toSave.copyWith(id: ref.id);
    }
    await _collection.doc(scan.id).set(toSave.toMap(), SetOptions(merge: true));
    return toSave;
  }

  Future<void> delete(String id) async {
    await _collection.doc(id).collection('photo').doc('main').delete().catchError((_) {});
    await _collection.doc(id).delete();
  }

  /// A foto fica num documento à parte (até ~500 KB em base64) para não pesar a lista.
  Future<void> savePhoto(String scanId, Uint8List jpeg) =>
      _collection.doc(scanId).collection('photo').doc('main').set({
        'mime': 'image/jpeg',
        'base64': base64Encode(jpeg),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<Uint8List?> loadPhoto(String scanId) async {
    final doc = await _collection.doc(scanId).collection('photo').doc('main').get();
    final b64 = doc.data()?['base64']?.toString();
    if (b64 == null || b64.isEmpty) return null;
    return base64Decode(b64);
  }

  /// Converte o desenho da IA (fração da foto) em águas na planta, em metros.
  /// [yawDeg] = para onde aponta o alto da foto (0 = norte), quando o drone informa.
  static List<RoofFace> facesFromAiPhoto(
    AiRoofPhotoResult result, {
    required int widthPx,
    required int heightPx,
    required double metersPerPixel,
    double yawDeg = 0,
  }) {
    final faces = <RoofFace>[];
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var i = 0; i < result.faces.length; i++) {
      final f = result.faces[i];
      final down = f.downslopeImageDeg;
      final pitch = down == null ? 0.0 : (f.pitchDeg ?? 15).clamp(0, 45).toDouble();
      faces.add(RoofFace(
        id: 'f${stamp}_$i',
        name: f.name.isEmpty ? 'Água ${i + 1}' : f.name,
        points: f.points
            .map((p) => Offset(p.dx * widthPx * metersPerPixel,
                p.dy * heightPx * metersPerPixel))
            .toList(),
        pitchDeg: pitch,
        azimuthDeg: down == null ? 0 : ((down + yawDeg) % 360 + 360) % 360,
      ));
    }
    return faces;
  }

  /// Escala padrão quando a foto não informa altura/lente: ~20 m no lado maior.
  static double fallbackMetersPerPixel(int widthPx, int heightPx) =>
      20 / math.max(math.max(widthPx, heightPx), 1);

  /// Novo escaneamento vazio para o usuário logado.
  static RoofScanModel newScan(UserModel? user, {String source = 'manual'}) {
    final now = DateTime.now();
    return RoofScanModel(
      id: '',
      companyId: user?.effectiveCompanyId ?? '',
      createdByUserId: user?.uid ?? '',
      createdByName: user?.name ?? '',
      title: 'Telhado ${now.day.toString().padLeft(2, '0')}/'
          '${now.month.toString().padLeft(2, '0')}',
      source: source,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Converte o resultado do AR em águas na planta, com o desenho começando em (1, 1).
  static List<RoofFace> facesFromAr(RoofArScanResult result) {
    final faces = <RoofFace>[];
    for (var i = 0; i < result.faces.length; i++) {
      faces.add(RoofFace.fromAr3d(
        id: 'f${DateTime.now().microsecondsSinceEpoch}_$i',
        name: 'Água ${i + 1}',
        pts: result.faces[i].points,
      ));
    }
    if (faces.isEmpty) return faces;
    double minX = double.infinity, minY = double.infinity;
    for (final f in faces) {
      for (final p in f.points) {
        if (p.dx < minX) minX = p.dx;
        if (p.dy < minY) minY = p.dy;
      }
    }
    final shift = Offset(1 - minX, 1 - minY);
    return faces
        .map((f) => f.copyWith(points: f.points.map((p) => p + shift).toList()))
        .toList();
  }

  static String sourceFromAr(RoofArScanResult r) {
    if (r.platform == 'arkit') return r.lidar ? 'arkit_lidar' : 'arkit';
    return 'arcore';
  }
}
