import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../auth/domain/models/user_model.dart';

/// Liberação geral do módulo de homologação (`homologation_settings/global.released`).
///
/// Desligado (padrão): só o superAdmin vê o módulo. Ligado: aparece também para os
/// admins, que adquirem o módulo, e para os usuários e solicitantes das contas deles.
class HomologationRelease {
  HomologationRelease._();

  /// `null` enquanto carrega; em erro ou sem documento, vale como desligado.
  static final ValueNotifier<bool?> released = ValueNotifier(null);
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  static DocumentReference<Map<String, dynamic>> get _doc =>
      FirebaseFirestore.instance.collection('homologation_settings').doc('global');

  static bool canAccess(UserModel? user, {required bool? released}) =>
      user != null && (user.isSuperAdmin || released == true);

  static void start() {
    _sub?.cancel();
    _sub = _doc.snapshots().listen(
      (s) => released.value = s.data()?['released'] == true,
      onError: (Object e) {
        debugPrint('[HomologationRelease] $e');
        released.value = false;
      },
    );
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
  }

  static Future<void> setReleased(bool value, {required String updatedBy}) => _doc.set({
        'released': value,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': updatedBy,
      }, SetOptions(merge: true));
}
