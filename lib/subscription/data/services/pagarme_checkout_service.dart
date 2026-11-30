import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../settings/data/services/company_service.dart';
import 'subscription_service.dart';

class PagarmePixOrderResult {
  final String orderId;
  final String chargeId;
  final String status;
  final String qrCode;
  final String qrCodeUrl;
  final DateTime? expiresAt;

  const PagarmePixOrderResult({
    required this.orderId,
    required this.chargeId,
    required this.status,
    required this.qrCode,
    required this.qrCodeUrl,
    this.expiresAt,
  });
}

class PagarmeCardOrderResult {
  final bool paid;
  final String orderId;
  final String chargeId;
  final String status;
  final String? acquirerMessage;

  const PagarmeCardOrderResult({
    required this.paid,
    required this.orderId,
    required this.chargeId,
    required this.status,
    this.acquirerMessage,
  });
}

class PagarmeOrderStatusResult {
  final String orderId;
  final String status;
  final bool paid;

  const PagarmeOrderStatusResult({
    required this.orderId,
    required this.status,
    required this.paid,
  });
}

/// Serviço client-side para checkout Pagar.me v5.
/// A chave secreta (`sk_...`) fica EXCLUSIVAMENTE no microserviço (`PAGARME_SECRET_KEY`).
/// No app Flutter fica apenas a chave pública (`pk_...`) usada para tokenização de cartão.
class PagarmeCheckoutService {
  static const String publicKey = 'pk_BbEyXQERt3ixXKnx';
  static const String _defaultBaseUrl =
      'https://mavis-ia-taos-pagarme.fpcvyb.easypanel.host';
  static const String _envBaseUrl =
      String.fromEnvironment('MAVIS_API_URL', defaultValue: '');
  static const String _prefsApiUrlKey = 'mavis_microservice_base_url';

  static Future<String> getMicroserviceBaseUrl() async {
    if (_envBaseUrl.trim().isNotEmpty) {
      return _normalizeUrl(_envBaseUrl);
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('system_config')
          .doc('global_settings')
          .get()
          .timeout(const Duration(seconds: 4));
      final data = doc.data();
      final firestoreUrl =
          (data?['microserviceUrl'] ?? data?['pagarmeApiUrl'] ?? '')
              .toString()
              .trim();
      if (firestoreUrl.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsApiUrlKey, _normalizeUrl(firestoreUrl));
        return _normalizeUrl(firestoreUrl);
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsApiUrlKey) ?? '';
    if (saved.trim().isNotEmpty) {
      return _normalizeUrl(saved);
    }

    return _normalizeUrl(_defaultBaseUrl);
  }

  static Future<void> saveMicroserviceBaseUrl(String url) async {
    final normalized = _normalizeUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsApiUrlKey, normalized);
    try {
      await FirebaseFirestore.instance
          .collection('system_config')
          .doc('global_settings')
          .set({
        'microserviceUrl': normalized,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  static String _normalizeUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static Future<Map<String, dynamic>> _loadCustomerPayload({
    String? customerName,
    String? customerEmail,
    String? customerDocument,
    String? customerPhone,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    var name = (customerName ?? user?.displayName ?? '').trim();
    var email = (customerEmail ?? user?.email ?? '').trim();
    var doc = (customerDocument ?? '').trim();
    var phone = (customerPhone ?? '').trim();
    String companyId =
        await CompanyService.getEffectiveCompanyId(null) ?? (user?.uid ?? '');
    final String userId = user?.uid ?? '';

    if (user != null) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get()
            .timeout(const Duration(seconds: 4));
        final data = userDoc.data();
        if (data != null) {
          if (name.isEmpty) name = (data['name'] ?? '').toString().trim();
          if (email.isEmpty) email = (data['email'] ?? '').toString().trim();
          if (phone.isEmpty) phone = (data['phone'] ?? '').toString().trim();
          if (doc.isEmpty) {
            doc = (data['document'] ?? data['cpf'] ?? data['cnpj'] ?? '')
                .toString()
                .trim();
          }
          final cId = (data['companyId'] ?? '').toString().trim();
          if (cId.isNotEmpty) companyId = cId;
        }
      } catch (_) {}
    }

    if (companyId.isNotEmpty) {
      try {
        final compDoc = await FirebaseFirestore.instance
            .collection('companies')
            .doc(companyId)
            .get()
            .timeout(const Duration(seconds: 4));
        final comp = compDoc.data();
        if (comp != null) {
          if (doc.isEmpty) {
            doc = (comp['document'] ?? comp['cnpj'] ?? comp['cpf'] ?? '')
                .toString()
                .trim();
          }
          if (name.isEmpty) {
            name = (comp['name'] ?? comp['tradeName'] ?? '').toString().trim();
          }
          if (email.isEmpty) email = (comp['email'] ?? '').toString().trim();
          if (phone.isEmpty) phone = (comp['phone'] ?? '').toString().trim();
        }
      } catch (_) {}
    }

    if (name.isEmpty) name = 'Cliente TAOS CRM';
    if (email.isEmpty) email = 'contato@taoscrm.com.br';

    return {
      'companyId': companyId,
      'userId': userId,
      'customerName': name,
      'customerEmail': email,
      'customerDocument': doc,
      'customerPhone': phone,
    };
  }

  static Future<String> getSavedCustomerDocument() async {
    final payload = await _loadCustomerPayload();
    return (payload['customerDocument'] ?? '').toString().trim();
  }

  static Future<PagarmePixOrderResult> createPixOrder({
    required SubscriptionPlan plan,
    double? customAmountBrl,
    String? customPlanTitle,
    String? customerName,
    String? customerEmail,
    String? customerDocument,
    String? customerPhone,
  }) async {
    final baseUrl = await getMicroserviceBaseUrl();
    if (baseUrl.isEmpty) {
      throw Exception(
        'URL do microserviço não configurada. Informe a URL do servidor no Easypanel.',
      );
    }

    final customer = await _loadCustomerPayload(
      customerName: customerName,
      customerEmail: customerEmail,
      customerDocument: customerDocument,
      customerPhone: customerPhone,
    );

    final response = await http
        .post(
          Uri.parse('$baseUrl/pagarme/pix-order'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'planName': plan.name,
            'planTitle': customPlanTitle ?? plan.title,
            'amountBrl': customAmountBrl ?? plan.price,
            'durationDays': plan.durationDays,
            ...customer,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data['success'] != true) {
      throw Exception(
        data['error']?.toString() ?? 'Falha ao gerar cobrança PIX no Pagar.me.',
      );
    }

    final qrCode = (data['qrCode'] ?? '').toString().trim();
    final qrCodeUrl = (data['qrCodeUrl'] ?? '').toString().trim();
    final status = (data['status'] ?? 'pending').toString().trim().toLowerCase();

    if (qrCode.isEmpty || status == 'failed') {
      throw Exception(
        'O Pagar.me não conseguiu gerar o QR Code PIX (verifique se o CPF/CNPJ informado é válido).',
      );
    }

    return PagarmePixOrderResult(
      orderId: (data['orderId'] ?? '').toString(),
      chargeId: (data['chargeId'] ?? '').toString(),
      status: status,
      qrCode: qrCode,
      qrCodeUrl: qrCodeUrl,
      expiresAt: DateTime.tryParse((data['expiresAt'] ?? '').toString()),
    );
  }

  static Future<PagarmeOrderStatusResult> checkOrderStatus(
    String orderId,
  ) async {
    final baseUrl = await getMicroserviceBaseUrl();
    if (baseUrl.isEmpty) {
      throw Exception('URL do microserviço não configurada.');
    }

    final response = await http
        .get(Uri.parse('$baseUrl/pagarme/order/$orderId'))
        .timeout(const Duration(seconds: 15));

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data['success'] != true) {
      throw Exception(
        data['error']?.toString() ?? 'Erro ao consultar status do pedido.',
      );
    }

    return PagarmeOrderStatusResult(
      orderId: (data['orderId'] ?? orderId).toString(),
      status: (data['status'] ?? '').toString(),
      paid: data['paid'] == true,
    );
  }

  /// Tokeniza o cartão diretamente na API pública do Pagar.me (v5) usando `publicKey`.
  /// Os dados sensíveis do cartão nunca trafegam para o nosso backend.
  static Future<String> tokenizeCard({
    required String number,
    required String holderName,
    required int expMonth,
    required int expYear,
    required String cvv,
  }) async {
    final cleanNumber = number.replaceAll(RegExp(r'\D'), '');
    final cleanCvv = cvv.replaceAll(RegExp(r'\D'), '');
    final normalizedYear = expYear < 100 ? 2000 + expYear : expYear;

    final response = await http
        .post(
          Uri.parse('https://api.pagar.me/core/v5/tokens?appId=$publicKey'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'type': 'card',
            'card': {
              'number': cleanNumber,
              'holder_name': holderName.trim().toUpperCase(),
              'exp_month': expMonth,
              'exp_year': normalizedYear,
              'cvv': cleanCvv,
            },
          }),
        )
        .timeout(const Duration(seconds: 20));

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data['message']?.toString() ??
            'Não foi possível validar os dados do cartão no Pagar.me.',
      );
    }

    final token = (data['id'] ?? '').toString();
    if (token.isEmpty) {
      throw Exception('Token do cartão não retornado pelo Pagar.me.');
    }
    return token;
  }

  static Future<PagarmeCardOrderResult> createCardOrder({
    required SubscriptionPlan plan,
    required String cardToken,
    double? customAmountBrl,
    String? customPlanTitle,
    int installments = 1,
    String? customerName,
    String? customerEmail,
    String? customerDocument,
    String? customerPhone,
  }) async {
    final baseUrl = await getMicroserviceBaseUrl();
    if (baseUrl.isEmpty) {
      throw Exception(
        'URL do microserviço não configurada. Informe a URL do servidor no Easypanel.',
      );
    }

    final customer = await _loadCustomerPayload(
      customerName: customerName,
      customerEmail: customerEmail,
      customerDocument: customerDocument,
      customerPhone: customerPhone,
    );

    final response = await http
        .post(
          Uri.parse('$baseUrl/pagarme/card-order'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'planName': plan.name,
            'planTitle': customPlanTitle ?? plan.title,
            'amountBrl': customAmountBrl ?? plan.price,
            'durationDays': plan.durationDays,
            'cardToken': cardToken,
            'installments': installments,
            ...customer,
          }),
        )
        .timeout(const Duration(seconds: 30));

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data['success'] != true) {
      throw Exception(
        data['error']?.toString() ??
            'Pagamento com cartão recusado ou indisponível.',
      );
    }

    return PagarmeCardOrderResult(
      paid: data['paid'] == true,
      orderId: (data['orderId'] ?? '').toString(),
      chargeId: (data['chargeId'] ?? '').toString(),
      status: (data['status'] ?? '').toString(),
      acquirerMessage: data['acquirerMessage']?.toString(),
    );
  }
}
