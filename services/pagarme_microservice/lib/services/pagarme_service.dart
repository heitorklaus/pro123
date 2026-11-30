import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Serviço backend para integração oficial com a API Pagar.me v5 (PIX, Cartão e Webhook)
/// e ativação automática da assinatura no Cloud Firestore.
class PagarmeService {
  static const String _pagarmeBaseUrl = 'https://api.pagar.me/core/v5';
  static const String _projectId = 'mavis-crm-80885';
  static const String _firestoreBaseUrl =
      'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents';

  static String _requireSecretKey() {
    final key = (Platform.environment['PAGARME_SECRET_KEY'] ?? '').trim();
    if (key.isEmpty) {
      throw Exception(
        'Variável de ambiente PAGARME_SECRET_KEY não configurada no servidor.',
      );
    }
    return key;
  }

  static Map<String, String> _authHeaders() {
    final key = _requireSecretKey();
    final basic = base64Encode(utf8.encode('$key:'));
    return {
      'Authorization': 'Basic $basic',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
  }

  static Map<String, dynamic> _buildCustomer({
    required String name,
    required String email,
    required String document,
    String? phone,
  }) {
    final docDigits = document.replaceAll(RegExp(r'\D'), '');
    final isCnpj = docDigits.length > 11;
    final phoneDigits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    final areaCode =
        phoneDigits.length >= 10 ? phoneDigits.substring(0, 2) : '11';
    final number =
        phoneDigits.length >= 10 ? phoneDigits.substring(2) : '999999999';

    return {
      'name': name.trim().isNotEmpty ? name.trim() : 'Cliente TAOS CRM',
      'email': email.trim().isNotEmpty ? email.trim() : 'contato@taoscrm.com.br',
      'document': docDigits.isNotEmpty ? docDigits : '00000000000',
      'type': isCnpj ? 'company' : 'individual',
      'phones': {
        'mobile_phone': {
          'country_code': '55',
          'area_code': areaCode,
          'number': number,
        },
      },
    };
  }

  /// Cria um pedido PIX na API Pagar.me v5 e retorna QR Code + Copia e Cola reais
  static Future<Map<String, dynamic>> createPixOrder({
    required String planName,
    required String planTitle,
    required double amountBrl,
    required int durationDays,
    required String companyId,
    required String userId,
    required String customerName,
    required String customerEmail,
    required String customerDocument,
    String? customerPhone,
  }) async {
    final amountCents = (amountBrl * 100).round();
    final body = {
      'items': [
        {
          'amount': amountCents,
          'description': 'Assinatura TAOS CRM - $planTitle',
          'quantity': 1,
          'code': 'taos_$planName',
        },
      ],
      'customer': _buildCustomer(
        name: customerName,
        email: customerEmail,
        document: customerDocument,
        phone: customerPhone,
      ),
      'payments': [
        {
          'payment_method': 'pix',
          'pix': {
            'expires_in': 900,
          },
        },
      ],
      'metadata': {
        'companyId': companyId,
        'userId': userId,
        'planName': planName,
        'planPrice': amountBrl.toStringAsFixed(2),
        'durationDays': durationDays.toString(),
      },
    };

    final resp = await http.post(
      Uri.parse('$_pagarmeBaseUrl/orders'),
      headers: _authHeaders(),
      body: jsonEncode(body),
    );

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception(data['message'] ?? resp.body);
    }

    final charges = (data['charges'] as List?) ?? [];
    final firstCharge = charges.isNotEmpty
        ? Map<String, dynamic>.from(charges.first as Map)
        : <String, dynamic>{};
    final lastTx = firstCharge['last_transaction'] is Map
        ? Map<String, dynamic>.from(firstCharge['last_transaction'] as Map)
        : <String, dynamic>{};

    return {
      'success': true,
      'orderId': data['id'],
      'chargeId': firstCharge['id'],
      'status': data['status'] ?? firstCharge['status'] ?? 'pending',
      'qrCode': lastTx['qr_code'] ?? '',
      'qrCodeUrl': lastTx['qr_code_url'] ?? '',
      'expiresAt': lastTx['expires_at'] ?? '',
    };
  }

  /// Cria um pedido de Cartão de Crédito na API Pagar.me v5 usando card_token
  static Future<Map<String, dynamic>> createCardOrder({
    required String planName,
    required String planTitle,
    required double amountBrl,
    required int durationDays,
    required String companyId,
    required String userId,
    required String customerName,
    required String customerEmail,
    required String customerDocument,
    String? customerPhone,
    required String cardToken,
    int installments = 1,
  }) async {
    final amountCents = (amountBrl * 100).round();
    final body = {
      'items': [
        {
          'amount': amountCents,
          'description': 'Assinatura TAOS CRM - $planTitle',
          'quantity': 1,
          'code': 'taos_$planName',
        },
      ],
      'customer': _buildCustomer(
        name: customerName,
        email: customerEmail,
        document: customerDocument,
        phone: customerPhone,
      ),
      'payments': [
        {
          'payment_method': 'credit_card',
          'credit_card': {
            'installments': installments,
            'statement_descriptor': 'TAOS CRM',
            'card_token': cardToken,
          },
        },
      ],
      'metadata': {
        'companyId': companyId,
        'userId': userId,
        'planName': planName,
        'planPrice': amountBrl.toStringAsFixed(2),
        'durationDays': durationDays.toString(),
      },
    };

    final resp = await http.post(
      Uri.parse('$_pagarmeBaseUrl/orders'),
      headers: _authHeaders(),
      body: jsonEncode(body),
    );

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception(data['message'] ?? resp.body);
    }

    final status = (data['status'] ?? '').toString().toLowerCase();
    final charges = (data['charges'] as List?) ?? [];
    final firstCharge = charges.isNotEmpty
        ? Map<String, dynamic>.from(charges.first as Map)
        : <String, dynamic>{};
    final lastTx = firstCharge['last_transaction'] is Map
        ? Map<String, dynamic>.from(firstCharge['last_transaction'] as Map)
        : <String, dynamic>{};

    final isPaid = status == 'paid' ||
        (firstCharge['status'] ?? '').toString().toLowerCase() == 'paid';

    if (isPaid) {
      await _activateSubscriptionInFirestore(
        companyId: companyId,
        userId: userId,
        planName: planName,
        planPrice: amountBrl,
        durationDays: durationDays,
        orderId: (data['id'] ?? '').toString(),
      );
    }

    return {
      'success': true,
      'paid': isPaid,
      'orderId': data['id'],
      'chargeId': firstCharge['id'],
      'status': isPaid
          ? 'paid'
          : (data['status'] ?? firstCharge['status'] ?? 'failed'),
      'acquirerMessage': lastTx['acquirer_message'] ?? '',
    };
  }

  /// Consulta o status do pedido no Pagar.me v5 e ativa o plano no Firestore se já estiver pago
  static Future<Map<String, dynamic>> getOrderStatus(String orderId) async {
    final resp = await http.get(
      Uri.parse('$_pagarmeBaseUrl/orders/$orderId'),
      headers: _authHeaders(),
    );

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception(data['message'] ?? resp.body);
    }

    final status = (data['status'] ?? '').toString().toLowerCase();
    final isPaid = status == 'paid';

    if (isPaid && data['metadata'] is Map) {
      final meta = Map<String, dynamic>.from(data['metadata'] as Map);
      final companyId = (meta['companyId'] ?? '').toString();
      final userId = (meta['userId'] ?? '').toString();
      final planName = (meta['planName'] ?? 'monthly').toString();
      final planPrice =
          double.tryParse((meta['planPrice'] ?? '99').toString()) ?? 99.0;
      final durationDays =
          int.tryParse((meta['durationDays'] ?? '30').toString()) ?? 30;
      if (companyId.isNotEmpty || userId.isNotEmpty) {
        await _activateSubscriptionInFirestore(
          companyId: companyId,
          userId: userId,
          planName: planName,
          planPrice: planPrice,
          durationDays: durationDays,
          orderId: orderId,
        );
      }
    }

    return {
      'success': true,
      'orderId': orderId,
      'status': status,
      'paid': isPaid,
    };
  }

  /// Processa Webhook oficial da Pagar.me (order.paid / charge.paid)
  static Future<void> handleWebhook(Map<String, dynamic> payload) async {
    final eventType = (payload['type'] ?? '').toString().toLowerCase();
    final data = payload['data'] is Map
        ? Map<String, dynamic>.from(payload['data'] as Map)
        : <String, dynamic>{};

    final status = (data['status'] ?? '').toString().toLowerCase();
    final isPaidEvent = eventType == 'order.paid' ||
        eventType == 'charge.paid' ||
        status == 'paid';

    if (!isPaidEvent) return;

    Map<String, dynamic> meta = {};
    if (data['metadata'] is Map) {
      meta = Map<String, dynamic>.from(data['metadata'] as Map);
    } else if (data['order'] is Map &&
        (data['order'] as Map)['metadata'] is Map) {
      meta = Map<String, dynamic>.from(
        (data['order'] as Map)['metadata'] as Map,
      );
    }

    final companyId = (meta['companyId'] ?? '').toString();
    final userId = (meta['userId'] ?? '').toString();
    final planName = (meta['planName'] ?? 'monthly').toString();
    final planPrice =
        double.tryParse((meta['planPrice'] ?? '99').toString()) ?? 99.0;
    final durationDays =
        int.tryParse((meta['durationDays'] ?? '30').toString()) ?? 30;
    final orderId = (data['id'] ?? '').toString();

    if (companyId.isNotEmpty || userId.isNotEmpty) {
      await _activateSubscriptionInFirestore(
        companyId: companyId,
        userId: userId,
        planName: planName,
        planPrice: planPrice,
        durationDays: durationDays,
        orderId: orderId,
      );
    }
  }

  static Future<void> _activateSubscriptionInFirestore({
    required String companyId,
    required String userId,
    required String planName,
    required double planPrice,
    required int durationDays,
    required String orderId,
  }) async {
    final now = DateTime.now().toUtc();
    final paidUntil = now.add(Duration(days: durationDays));

    final fields = {
      'subscriptionStatus': {'stringValue': 'active'},
      'subscriptionPlan': {'stringValue': planName},
      'planPrice': {'doubleValue': planPrice},
      'pagarmeOrderId': {'stringValue': orderId},
      'paidAt': {'timestampValue': now.toIso8601String()},
      'paidUntil': {'timestampValue': paidUntil.toIso8601String()},
      'updatedAt': {'timestampValue': now.toIso8601String()},
    };

    const mask =
        'updateMask.fieldPaths=subscriptionStatus&updateMask.fieldPaths=subscriptionPlan&updateMask.fieldPaths=planPrice&updateMask.fieldPaths=pagarmeOrderId&updateMask.fieldPaths=paidAt&updateMask.fieldPaths=paidUntil&updateMask.fieldPaths=updatedAt';

    if (companyId.isNotEmpty) {
      await http.patch(
        Uri.parse('$_firestoreBaseUrl/companies/$companyId?$mask'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'fields': fields}),
      );
    }

    if (userId.isNotEmpty) {
      await http.patch(
        Uri.parse('$_firestoreBaseUrl/users/$userId?$mask'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'fields': fields}),
      );
    }
  }
}
