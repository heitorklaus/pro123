import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import 'package:monitoring_microservice/adapters/adapter.dart';
import 'package:monitoring_microservice/alert_service.dart';
import 'package:monitoring_microservice/auth.dart';
import 'package:monitoring_microservice/crypto_box.dart';
import 'package:monitoring_microservice/firestore_admin.dart';
import 'package:monitoring_microservice/sync_service.dart';

const _cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization',
};

Response _json(int status, Object body) => Response(
      status,
      body: jsonEncode(body),
      headers: {'Content-Type': 'application/json; charset=utf-8', ..._cors},
    );

Middleware _corsMiddleware() => (inner) => (req) async {
      if (req.method == 'OPTIONS') return Response.ok('', headers: _cors);
      final resp = await inner(req);
      return resp.change(headers: _cors);
    };

Future<Map<String, dynamic>> _body(Request req) async {
  final text = await req.readAsString();
  if (text.trim().isEmpty) return {};
  return Map<String, dynamic>.from(jsonDecode(text) as Map);
}

/// Garante que a conta pertence à empresa do admin (super admin vê todas).
Future<void> _ensureOwnership(CallerUser user, String accountId) async {
  final acc = await FirestoreAdmin.get('monitoring_accounts/$accountId');
  if (acc == null) throw AuthException(404, 'Conta de inversor nao encontrada.');
  if (!user.isSuperAdmin && acc['companyId'] != user.companyId) {
    throw AuthException(403, 'Essa conta pertence a outra empresa.');
  }
}

Future<Response> _guard(Future<Response> Function() fn) async {
  try {
    return await fn();
  } on AuthException catch (e) {
    return _json(e.status, {'error': e.message});
  } on CredentialError catch (e) {
    print('⚠️ [monitoring] credencial recusada: ${e.message}');
    return _json(422, {'error': e.message, 'code': 'invalid_credentials'});
  } on ProviderError catch (e) {
    print('⚠️ [monitoring] erro do fabricante: ${e.message}');
    return _json(424, {'error': e.message, 'code': 'provider_error'});
  } catch (e, st) {
    print('❌ [monitoring] $e\n$st');
    return _json(422, {'error': 'Erro interno: $e', 'code': 'internal_error'});
  }
}

void main(List<String> args) async {
  final app = Router();

  app.get('/health', (Request r) => _json(200, {
        'status': 'online',
        'service': 'TAOS Monitoring Microservice',
        'firebaseConfigured': FirestoreAdmin.isConfigured,
        'encryptionConfigured': CryptoBox.isConfigured,
        'brands': SyncService.brandsAvailability(),
        'timestamp': DateTime.now().toIso8601String(),
      }));

  app.get('/monitoring/brands', (Request r) => _json(200, SyncService.brandsAvailability()));

  // Cadastra conta: valida login no portal, salva criptografado e importa usinas.
  app.post('/monitoring/accounts', (Request r) => _guard(() async {
        final user = await Auth.requireAdmin(r.headers['authorization']);
        final b = await _body(r);
        final brand = (b['brand'] ?? '').toString().trim().toLowerCase();
        print('🔌 [monitoring] nova conta: marca=$brand empresa=${user.companyId}');
        final username = (b['username'] ?? '').toString().trim();
        final password = (b['password'] ?? '').toString();
        if (brand.isEmpty || username.isEmpty || password.isEmpty) {
          return _json(400, {'error': 'Informe marca, usuario e senha.'});
        }
        final result = await SyncService.createAccount(
          companyId: user.companyId,
          createdByUserId: user.uid,
          createdByUserName: user.name,
          brand: brand,
          label: (b['label'] ?? '').toString().trim(),
          username: username,
          password: password,
          extra: Map<String, dynamic>.from(b['extra'] as Map? ?? const {})
            ..removeWhere((k, v) => v == null || v.toString().trim().isEmpty),
        );
        return _json(200, {'success': true, ...result});
      }));

  app.post('/monitoring/accounts/sync', (Request r) => _guard(() async {
        final user = await Auth.requireAdmin(r.headers['authorization']);
        final id = ((await _body(r))['accountId'] ?? '').toString();
        await _ensureOwnership(user, id);
        return _json(200, await SyncService.syncAccount(id));
      }));

  app.post('/monitoring/accounts/delete', (Request r) => _guard(() async {
        final user = await Auth.requireAdmin(r.headers['authorization']);
        final id = ((await _body(r))['accountId'] ?? '').toString();
        await _ensureOwnership(user, id);
        await SyncService.deleteAccount(id);
        return _json(200, {'success': true});
      }));

  // Verificação de alertas na hora (botão "Verificar agora" do app).
  // Usa os dados da última sincronização (feita a cada 15 minutos).
  app.post('/monitoring/alerts/check', (Request r) => _guard(() async {
        final user = await Auth.requireAdmin(r.headers['authorization']);
        final all = user.isSuperAdmin && (await _body(r))['all'] == true;
        final cid = all ? null : user.companyId;
        print('🚨 [alerts] verificação manual por ${user.email} (empresa ${cid ?? 'todas'})');
        return _json(200, await AlertService.runCheck(daily: true, companyId: cid));
      }));

  final handler = const Pipeline().addMiddleware(_corsMiddleware()).addHandler(app.call);
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  await io.serve(handler, InternetAddress.anyIPv4, port);
  print('☀️ [monitoring] servidor na porta $port');

  // Loop de sincronização em segundo plano.
  final minutes = int.tryParse(Platform.environment['MONITORING_SYNC_MINUTES'] ?? '') ?? 15;
  if (FirestoreAdmin.isConfigured && CryptoBox.isConfigured) {
    Timer(const Duration(seconds: 30), SyncService.syncAll);
    Timer.periodic(Duration(minutes: minutes), (_) => SyncService.syncAll());
    print('⏱️ [monitoring] sincronizacao automatica a cada $minutes min');
  } else {
    print('⚠️ [monitoring] FIREBASE_SERVICE_ACCOUNT_JSON / MONITORING_ENCRYPTION_KEY ausentes: sync desligado');
  }
}
