import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../auth/domain/models/user_model.dart';
import '../../firebase_options.dart';
import '../domain/homologation_models.dart';

/// Acesso ao Firestore/Storage do módulo de homologação.
///
/// Coleções:
/// - `companies/{cid}.homologation` → {enabled, trialStartedAt, paid}
/// - `homologation_projects/{id}` → projeto (o solicitante vê o dele)
/// - `homologation_projects/{id}/private/release` → links dos arquivos gerados (só após liberar)
/// - `homologation_engineers/{cid}` → dados do responsável técnico (carimbo)
class HomologationRepository {
  HomologationRepository._();
  static final instance = HomologationRepository._();

  static const solicitanteRole = 'solicitante';
  static const _bucket = 'solardino-aea02.appspot.com';

  final _db = FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _projects => _db.collection('homologation_projects');

  FirebaseStorage get _storage => FirebaseStorage.instanceFor(app: Firebase.app(), bucket: _bucket);

  // ───────────────────────── Acesso ao módulo (teste 30 dias)

  Stream<HomologationAccess> accessStream(String companyId) => _db
      .collection('companies')
      .doc(companyId)
      .snapshots()
      .map((s) => HomologationAccess.fromCompany(s.data()));

  Future<void> startTrial(String companyId) async {
    await _db.collection('companies').doc(companyId).set({
      'homologation': {
        'enabled': true,
        'trialStartedAt': FieldValue.serverTimestamp(),
        'paid': false,
      },
    }, SetOptions(merge: true));
  }

  // ───────────────────────── Responsável técnico

  Stream<EngineerProfile> engineerStream(String companyId) => _db
      .collection('homologation_engineers')
      .doc(companyId)
      .snapshots()
      .map((s) => EngineerProfile.fromMap(s.data()));

  Future<EngineerProfile> getEngineer(String companyId) async =>
      EngineerProfile.fromMap((await _db.collection('homologation_engineers').doc(companyId).get()).data());

  Future<void> saveEngineer(String companyId, EngineerProfile e) =>
      _db.collection('homologation_engineers').doc(companyId).set(e.toMap(), SetOptions(merge: true));

  Future<String> uploadEngineerLogo(String companyId, Uint8List bytes, String ext) async {
    final ref = _storage.ref('homologacao/$companyId/_engenheiro/logo.$ext');
    await ref.putData(bytes, SettableMetadata(contentType: ext == 'png' ? 'image/png' : 'image/jpeg'));
    return ref.getDownloadURL();
  }

  // ───────────────────────── Projetos

  /// Engenheiro: todos os projetos da conta. Solicitante: só os dele.
  Stream<List<HomologationProject>> projectsStream({required UserModel user, required bool asEngineer}) {
    Query<Map<String, dynamic>> q = asEngineer
        ? _projects.where('companyId', isEqualTo: user.effectiveCompanyId)
        : _projects.where('requesterUid', isEqualTo: user.uid);
    return q.snapshots().map((s) {
      final list = s.docs.map((d) => HomologationProject.fromMap(d.data(), d.id)).toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return asEngineer ? list.where((p) => p.status != HomologationStatus.rascunho || p.requesterUid == user.uid).toList() : list;
    });
  }

  Stream<HomologationProject?> projectStream(String id) =>
      _projects.doc(id).snapshots().map((s) => s.exists ? HomologationProject.fromMap(s.data()!, s.id) : null);

  Future<String> saveProject(HomologationProject p) async {
    final data = p.toMap()..['updatedAt'] = Timestamp.now();
    if (p.id.isEmpty) {
      final ref = await _projects.add(data);
      return ref.id;
    }
    await _projects.doc(p.id).set(data, SetOptions(merge: true));
    return p.id;
  }

  Future<void> submitProject(String id) => _projects.doc(id).update({
        'status': HomologationStatus.enviado.name,
        'submittedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> updateStatus(String id, HomologationStatus status, {String? note, String? protocol}) =>
      _projects.doc(id).update({
        'status': status.name,
        if (note != null) 'statusNote': note,
        if (protocol != null) 'energisaProtocol': protocol,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteProject(String id) => _projects.doc(id).delete();

  Future<HomologationFile> uploadFile({
    required String companyId,
    required String projectId,
    required String kind,
    required String fileName,
    required Uint8List bytes,
    required String uploadedBy,
  }) async {
    final safe = fileName.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    final path = 'homologacao/$companyId/$projectId/${kind}_${DateTime.now().millisecondsSinceEpoch}_$safe';
    final ref = _storage.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: _mime(safe)));
    final url = await ref.getDownloadURL();
    final file = HomologationFile(
      kind: kind,
      name: fileName,
      url: url,
      path: path,
      uploadedAt: DateTime.now(),
      uploadedBy: uploadedBy,
    );
    await _projects.doc(projectId).update({
      'files': FieldValue.arrayUnion([file.toMap()]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return file;
  }

  Future<void> removeFile(String projectId, HomologationFile f) async {
    await _projects.doc(projectId).update({'files': FieldValue.arrayRemove([f.toMap()])});
    try {
      await _storage.ref(f.path).delete();
    } catch (_) {}
  }

  // ───────────────────────── Liberação dos arquivos gerados

  DocumentReference<Map<String, dynamic>> _releaseRef(String projectId) =>
      _projects.doc(projectId).collection('private').doc('release');

  /// Engenheiro sobe o ZIP gerado e libera para o solicitante.
  Future<void> releaseFiles({
    required String companyId,
    required String projectId,
    required Uint8List zipBytes,
    required String zipName,
  }) async {
    final ref = _storage.ref('homologacao/$companyId/$projectId/liberados/$zipName');
    await ref.putData(zipBytes, SettableMetadata(contentType: 'application/zip'));
    final url = await ref.getDownloadURL();
    await _releaseRef(projectId).set({
      'zipUrl': url,
      'zipName': zipName,
      'releasedAt': FieldValue.serverTimestamp(),
    });
    await _projects.doc(projectId).update({'filesReleased': true, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> revokeRelease(String projectId) async {
    await _projects.doc(projectId).update({'filesReleased': false});
    await _releaseRef(projectId).delete();
  }

  Stream<Map<String, dynamic>?> releaseStream(String projectId) =>
      _releaseRef(projectId).snapshots().map((s) => s.data());

  // ───────────────────────── Solicitantes

  Stream<List<UserModel>> requestersStream(String companyId) => _db
      .collection('users')
      .where('companyId', isEqualTo: companyId)
      .snapshots()
      .map((s) => s.docs
          .where((d) => isRequester(d.data()))
          .map((d) => UserModel.fromMap(d.data(), d.id))
          .toList());

  /// Solicitante atual ou que já teve o CRM liberado (e não virou admin).
  static bool isRequester(Map<String, dynamic> user) {
    final u = UserModel.fromMap(user, '');
    return u.isHomologationRequester || (user['homologationRequester'] == true && !u.isAdmin);
  }

  /// Cria o login do solicitante sem desconectar o engenheiro (usa um app Firebase secundário).
  Future<void> createRequester({
    required String companyId,
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    FirebaseApp app;
    try {
      app = Firebase.app('homologation_secondary');
    } catch (_) {
      app = await Firebase.initializeApp(
        name: 'homologation_secondary',
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    final auth = FirebaseAuth.instanceFor(app: app);
    try {
      final cred = await auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      final uid = cred.user!.uid;
      await cred.user!.updateDisplayName(name.trim());
      final now = DateTime.now();
      final user = UserModel(
        uid: uid,
        name: name.trim(),
        email: email.trim(),
        phone: phone?.trim(),
        role: solicitanteRole,
        companyId: companyId,
        permissions: solicitantePermissions,
        createdAt: now,
        updatedAt: now,
      );
      // O próprio solicitante grava o perfil (regra: isOwner), pelo app secundário.
      await FirebaseFirestore.instanceFor(app: app).collection('users').doc(uid).set({
        ...user.toMap(),
        'onboardingCompleted': true,
        'createdByUid': FirebaseAuth.instance.currentUser?.uid,
      });
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          throw Exception('Este e-mail já tem conta no TAOS.');
        case 'weak-password':
          throw Exception('A senha precisa ter pelo menos 6 caracteres.');
        case 'invalid-email':
          throw Exception('E-mail inválido.');
        default:
          throw Exception('Não foi possível criar o login: ${e.message}');
      }
    } finally {
      await auth.signOut();
    }
  }

  /// Libera (ou tira) o CRM completo de um solicitante.
  Future<void> setRequesterCrmAccess(UserModel u, bool crm) => _db.collection('users').doc(u.uid).update({
        'role': crm ? 'user' : solicitanteRole,
        'permissions': (crm ? UserPermissions.defaultForRole('user') : solicitantePermissions).toMap(),
        'homologationRequester': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> setRequesterStatus(UserModel u, bool active) =>
      _db.collection('users').doc(u.uid).update({'status': active ? 'active' : 'blocked'});

  static const solicitantePermissions = UserPermissions(
    viewClients: false,
    createClients: false,
    viewProducts: false,
    createProducts: false,
    viewProposals: false,
    createProposals: false,
    viewContracts: false,
    createContracts: false,
    viewSuppliers: false,
    createSuppliers: false,
    useAi: true,
    manageSettings: false,
    manageUsers: false,
  );

  static String _mime(String name) {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'zip':
        return 'application/zip';
      default:
        return 'application/octet-stream';
    }
  }
}
