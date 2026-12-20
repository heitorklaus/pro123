import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'firestore_admin.dart';

/// Usuário autenticado que chamou o serviço.
class CallerUser {
  final String uid;
  final String email;
  final String role;
  final String companyId;
  final String name;
  CallerUser(this.uid, this.email, this.role, this.companyId, this.name);

  bool get isSuperAdmin => Auth.masterEmails.contains(email.toLowerCase());
  bool get isAdmin => isSuperAdmin || role.toLowerCase() == 'admin';
}

class AuthException implements Exception {
  final int status;
  final String message;
  AuthException(this.status, this.message);
  @override
  String toString() => message;
}

/// Valida o ID Token do Firebase enviado pelo app (header `Authorization: Bearer`)
/// usando o endpoint oficial `accounts:lookup` do Identity Toolkit.
class Auth {
  static const masterEmails = {'admin@admin.com.br', 'heitorklaus@hotmail.com'};

  // Chave pública Web do Firebase (a mesma que vai no app). Pode ser trocada por env.
  static String get _webApiKey =>
      (Platform.environment['FIREBASE_WEB_API_KEY'] ?? 'AIzaSyCivcacxMkIVXRi5gSdL1aAOVr5T-huOpQ')
          .trim();

  static final Map<String, (CallerUser, DateTime)> _cache = {};

  static Future<CallerUser> requireAdmin(String? authHeader) async {
    final user = await verify(authHeader);
    if (!user.isAdmin) {
      throw AuthException(403, 'Apenas o ADMIN da conta pode gerenciar o monitoramento.');
    }
    return user;
  }

  static Future<CallerUser> verify(String? authHeader) async {
    final token = (authHeader ?? '').replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
    if (token.isEmpty) throw AuthException(401, 'Token de autenticacao ausente.');

    final cached = _cache[token];
    if (cached != null && DateTime.now().isBefore(cached.$2)) return cached.$1;

    final resp = await http.post(
      Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$_webApiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'idToken': token}),
    );
    if (resp.statusCode != 200) throw AuthException(401, 'Sessao invalida ou expirada.');
    final users = (jsonDecode(resp.body) as Map)['users'] as List? ?? const [];
    if (users.isEmpty) throw AuthException(401, 'Usuario nao encontrado.');
    final authUser = users.first as Map;
    final uid = authUser['localId'].toString();
    final email = (authUser['email'] ?? '').toString();

    final profile = await FirestoreAdmin.get('users/$uid') ?? const {};
    final companyId = (profile['companyId'] ?? '').toString().trim();
    final user = CallerUser(
      uid,
      email,
      (profile['role'] ?? 'user').toString(),
      companyId.isEmpty ? uid : companyId,
      (profile['name'] ?? email).toString(),
    );
    _cache[token] = (user, DateTime.now().add(const Duration(minutes: 5)));
    if (_cache.length > 500) _cache.clear();
    return user;
  }
}
