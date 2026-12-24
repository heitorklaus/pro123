import 'dart:ui' show Offset;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taos_roof_ar/taos_roof_ar.dart';

import '../../../auth/domain/models/user_model.dart';
import '../../domain/models/roof_scan_model.dart';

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

  Future<void> delete(String id) => _collection.doc(id).delete();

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
