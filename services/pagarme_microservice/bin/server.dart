import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import 'package:pagarme_microservice/services/fcm_service.dart';
import 'package:pagarme_microservice/services/pagarme_service.dart';

void main() async {
  final app = Router();

  app.get('/health', (Request request) {
    return Response.ok(
      jsonEncode({
        'status': 'ok',
        'service': 'pagarme-microservice',
        'timestamp': DateTime.now().toIso8601String(),
      }),
      headers: {'Content-Type': 'application/json'},
    );
  });

  app.post('/pagarme/pix-order', (Request request) async {
    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      final result = await PagarmeService.createPixOrder(
        planName: (data['planName'] ?? 'monthly').toString(),
        planTitle: (data['planTitle'] ?? 'Plano Mensal').toString(),
        amountBrl: (data['amountBrl'] as num?)?.toDouble() ?? 99.0,
        durationDays: (data['durationDays'] as num?)?.toInt() ?? 30,
        companyId: (data['companyId'] ?? '').toString(),
        userId: (data['userId'] ?? '').toString(),
        customerName: (data['customerName'] ?? 'Cliente TAOS CRM').toString(),
        customerEmail:
            (data['customerEmail'] ?? 'contato@taoscrm.com.br').toString(),
        customerDocument: (data['customerDocument'] ?? '').toString(),
        customerPhone: data['customerPhone']?.toString(),
      );

      return Response.ok(
        jsonEncode(result),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e, st) {
      print('Erro /pagarme/pix-order: $e\n$st');
      return Response.internalServerError(
        body: jsonEncode({'success': false, 'error': e.toString()}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  });

  app.post('/pagarme/card-order', (Request request) async {
    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      final cardToken = (data['cardToken'] ?? '').toString().trim();
      if (cardToken.isEmpty) {
        return Response.badRequest(
          body: jsonEncode({'success': false, 'error': 'cardToken ausente.'}),
          headers: {'Content-Type': 'application/json'},
        );
      }

      final result = await PagarmeService.createCardOrder(
        planName: (data['planName'] ?? 'monthly').toString(),
        planTitle: (data['planTitle'] ?? 'Plano Mensal').toString(),
        amountBrl: (data['amountBrl'] as num?)?.toDouble() ?? 99.0,
        durationDays: (data['durationDays'] as num?)?.toInt() ?? 30,
        companyId: (data['companyId'] ?? '').toString(),
        userId: (data['userId'] ?? '').toString(),
        customerName: (data['customerName'] ?? 'Cliente TAOS CRM').toString(),
        customerEmail:
            (data['customerEmail'] ?? 'contato@taoscrm.com.br').toString(),
        customerDocument: (data['customerDocument'] ?? '').toString(),
        customerPhone: data['customerPhone']?.toString(),
        cardToken: cardToken,
        installments: (data['installments'] as num?)?.toInt() ?? 1,
      );

      return Response.ok(
        jsonEncode(result),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e, st) {
      print('Erro /pagarme/card-order: $e\n$st');
      return Response.internalServerError(
        body: jsonEncode({'success': false, 'error': e.toString()}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  });

  app.get('/pagarme/order/<orderId>', (Request request, String orderId) async {
    try {
      final result = await PagarmeService.getOrderStatus(orderId);
      return Response.ok(
        jsonEncode(result),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e, st) {
      print('Erro /pagarme/order/$orderId: $e\n$st');
      return Response.internalServerError(
        body: jsonEncode({'success': false, 'error': e.toString()}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  });

  app.post('/pagarme/webhook', (Request request) async {
    try {
      final body = await request.readAsString();
      final payload = jsonDecode(body) as Map<String, dynamic>;
      await PagarmeService.handleWebhook(payload);
      return Response.ok(
        jsonEncode({'received': true}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e, st) {
      print('Erro /pagarme/webhook: $e\n$st');
      return Response.internalServerError(
        body: jsonEncode({'received': false, 'error': e.toString()}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  });

  app.post('/fcm/send-campaign', (Request request) async {
    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final result = await FcmService.sendCampaignPush(
        campaignId: (data['campaignId'] ?? '').toString(),
        pushTitle: (data['pushTitle'] ?? 'TAOS CRM').toString(),
        pushBody: (data['pushBody'] ?? '').toString(),
        audience: (data['audience'] ?? 'all').toString(),
        targetUserIds: (data['targetUserIds'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
      return Response.ok(
        jsonEncode(result),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e, st) {
      print('Erro /fcm/send-campaign: $e\n$st');
      return Response.internalServerError(
        body: jsonEncode({'success': false, 'error': e.toString()}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  });

  Middleware corsMiddleware() {
    const corsHeaders = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Origin, Content-Type, Accept, Authorization',
    };
    return (Handler innerHandler) {
      return (Request request) async {
        if (request.method == 'OPTIONS') {
          return Response.ok('', headers: corsHeaders);
        }
        final response = await innerHandler(request);
        return response.change(headers: corsHeaders);
      };
    };
  }

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(corsMiddleware())
      .addHandler(app.call);

  final portStr = Platform.environment['PORT'] ?? '8080';
  final port = int.tryParse(portStr) ?? 8080;

  final server = await io.serve(handler, InternetAddress.anyIPv4, port);
  print('Pagar.me Microservice rodando em http://${server.address.host}:${server.port}');
}
