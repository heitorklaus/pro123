import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../products/data/services/gemini_solar_vision_service.dart';
import '../../settings/data/services/ai_usage_telemetry_service.dart';

/// Leitura de documentos com o Gemini para preencher o projeto de homologação.
/// Cada função devolve um mapa com os campos do [HomologationProject] já no formato do modelo.
class HomologationAiService {
  static const _models = ['gemini-3.6-flash', 'gemini-3.5-flash', 'gemini-flash-latest'];

  static String _mime(String ext) {
    switch (ext.toLowerCase().replaceAll('.', '')) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      default:
        return 'application/pdf';
    }
  }

  static Future<Map<String, dynamic>> _ask(Uint8List bytes, String ext, String prompt, String source) async {
    final apiKey = await GeminiSolarVisionService.getSavedApiKey();
    if (apiKey.isEmpty) throw Exception('Chave da IA (Gemini) não configurada.');
    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'inlineData': {'mimeType': _mime(ext), 'data': base64Encode(bytes)}},
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.1},
    });
    var lastError = '';
    for (final model in _models) {
      try {
        final res = await http.post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
          body: body,
        );
        if (res.statusCode != 200) {
          if (res.statusCode == 429) {
            unawaited(AiUsageTelemetryService.recordGeminiResponse(source: source, model: model, isQuotaError429: true));
          }
          lastError = '$model ${res.statusCode}';
          continue;
        }
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        unawaited(AiUsageTelemetryService.recordGeminiResponse(source: source, model: model, responseJson: data));
        final parts = ((data['candidates'] as List?)?.first as Map?)?['content']?['parts'] as List?;
        var text = (parts?.first as Map?)?['text'] as String? ?? '';
        text = text.trim().replaceAll(RegExp(r'^```(json)?'), '').replaceAll(RegExp(r'```$'), '').trim();
        final json = jsonDecode(text);
        if (json is Map<String, dynamic>) return json;
        throw Exception('Resposta fora do formato.');
      } catch (e) {
        lastError = '$model: $e';
      }
    }
    throw Exception('A IA não conseguiu ler o arquivo ($lastError).');
  }

  static String? _str(dynamic v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty || s == 'null') ? null : s;
  }

  static double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().replaceAll(',', '.').replaceAll(RegExp(r'[^0-9\.\-]'), ''));
  }

  static Map<String, dynamic> _clean(Map<String, dynamic> m) => m..removeWhere((_, v) => v == null);

  // ───────────────────────── RG / CNH / Cartão CNPJ / Contrato social

  /// Descobre o que é o arquivo: 'documento' (RG/CNH/CNPJ/contrato social), 'fatura',
  /// 'cotacao' (orçamento/pedido/datasheet do kit), 'imovel' (escritura, contrato, IPTU) ou 'outro'.
  static Future<String> classify(Uint8List bytes, String ext) async {
    const prompt = 'Classifique este arquivo de um projeto de energia solar. Responda JSON {"tipo": X} onde X é um de: '
        '"documento" (RG, CNH, CIN, CPF, cartão CNPJ ou contrato social), '
        '"fatura" (conta de energia elétrica), '
        '"cotacao" (orçamento, pedido, proposta ou nota do kit solar, datasheet de módulo ou inversor), '
        '"imovel" (escritura, matrícula, contrato de compra/aluguel, IPTU, CCIR, ITR), '
        '"outro".';
    final j = await _ask(bytes, ext, prompt, 'homolog_classify');
    final t = (j['tipo'] ?? '').toString().toLowerCase().trim();
    return const ['documento', 'fatura', 'cotacao', 'imovel'].contains(t) ? t : 'outro';
  }

  static Future<Map<String, dynamic>> readHolderDocument(Uint8List bytes, String ext) async {
    const prompt = '''
Você lê documentos brasileiros de identificação: RG, CNH, CIN (nova identidade), cartão CNPJ ou contrato social.
Extraia do documento enviado e responda SOMENTE um JSON:
{
  "documentKind": "RG" | "CNH" | "CIN" | "CNPJ" | "CONTRATO_SOCIAL",
  "name": "nome completo da pessoa ou razão social",
  "cpf": "000.000.000-00 ou null",
  "cnpj": "00.000.000/0000-00 ou null",
  "rg": "número do RG com órgão e UF, ex.: 12345678-9 SSP/MT (na CNH use o campo 'Doc. Identidade/Órg. Emissor/UF') ou null",
  "birthDate": "dd/mm/aaaa ou null",
  "legalRepName": "nome do sócio administrador (só para CNPJ/contrato) ou null",
  "legalRepCpf": "CPF do sócio administrador ou null",
  "street": null, "number": null, "neighborhood": null, "city": null, "state": null, "zipCode": null
}
Endereço só se aparecer no documento (cartão CNPJ costuma ter). Não invente dados.
''';
    final j = await _ask(bytes, ext, prompt, 'homolog_document');
    final cnpj = _str(j['cnpj']);
    return _clean({
      'holderName': _str(j['name'])?.toUpperCase(),
      'holderDocument': cnpj ?? _str(j['cpf']),
      'holderType': cnpj != null ? 'company' : 'person',
      'holderRg': _str(j['rg']),
      'legalRepName': _str(j['legalRepName'])?.toUpperCase(),
      'legalRepCpf': _str(j['legalRepCpf']),
      'street': _str(j['street']),
      'number': _str(j['number']),
      'neighborhood': _str(j['neighborhood']),
      'city': _str(j['city']),
      'state': _str(j['state'])?.toUpperCase(),
      'zipCode': _str(j['zipCode']),
    });
  }

  // ───────────────────────── Fatura de energia (UC)

  static Future<Map<String, dynamic>> readEnergyBill(Uint8List bytes, String ext) async {
    const prompt = '''
Você lê faturas de energia brasileiras (Energisa e outras). Responda SOMENTE um JSON:
{
  "holderName": "titular da UC",
  "document": "CPF ou CNPJ do titular",
  "ucNumber": "número da Unidade Consumidora / Instalação / Código do cliente, como aparece",
  "distributor": "ex.: ENERGISA MATO GROSSO",
  "street": "", "number": "", "neighborhood": "", "city": "", "state": "UF", "zipCode": "00000-000",
  "connectionType": "monofasica" | "bifasica" | "trifasica",
  "voltage": "tensão nominal, ex.: 220/127 ou 380/220 (null se não constar)",
  "tariffClass": "residencial" | "comercial" | "rural" | "industrial" | "servico_publico",
  "averageKwh": número (média do histórico de consumo),
  "phone": null, "email": null
}
Não invente: use null quando não houver.
''';
    final j = await _ask(bytes, ext, prompt, 'homolog_bill');
    final doc = _str(j['document']);
    final digits = doc?.replaceAll(RegExp(r'\D'), '') ?? '';
    String? conn = _str(j['connectionType'])?.toLowerCase();
    if (conn != null) {
      if (conn.contains('tri')) {
        conn = 'trifasica';
      } else if (conn.contains('bi')) {
        conn = 'bifasica';
      } else if (conn.contains('mono')) {
        conn = 'monofasica';
      } else {
        conn = null;
      }
    }
    return _clean({
      'holderName': _str(j['holderName'])?.toUpperCase(),
      'holderDocument': doc,
      if (digits.isNotEmpty) 'holderType': digits.length > 11 ? 'company' : 'person',
      'ucNumber': _str(j['ucNumber']),
      'distributor': _str(j['distributor'])?.toUpperCase(),
      'street': _str(j['street'])?.toUpperCase(),
      'number': _str(j['number']),
      'neighborhood': _str(j['neighborhood'])?.toUpperCase(),
      'city': _str(j['city'])?.toUpperCase(),
      'state': _str(j['state'])?.toUpperCase(),
      'zipCode': _str(j['zipCode']),
      'connectionType': conn,
      'voltage': _str(j['voltage']),
      'tariffClass': _str(j['tariffClass']),
      'phone': _str(j['phone']),
      'email': _str(j['email']),
    });
  }

  // ───────────────────────── Cotação do kit (módulos e inversor)

  static Future<Map<String, dynamic>> readKitQuote(Uint8List bytes, String ext) async {
    const prompt = '''
Você é engenheiro de sistemas fotovoltaicos. Leia a cotação/pedido de kit solar enviado e responda SOMENTE um JSON:
{
  "supplier": "distribuidor que emitiu (ex.: ALDO SOLAR, BelEnergy, Edeltec)",
  "moduleBrand": "", "moduleModel": "", "modulePowerW": número, "moduleQty": número,
  "moduleVmp": número, "moduleImp": número, "moduleVoc": número, "moduleIsc": número,
  "inverterBrand": "", "inverterModel": "", "inverterPowerKw": número, "inverterQty": número,
  "inverterMaxCurrentA": número (corrente máxima de saída CA),
  "inverterVoltageV": número (tensão CA nominal, ex.: 220),
  "inverterMppts": número, "inverterMaxDcVoltage": número (tensão CC máxima de entrada),
  "isMicroinverter": true|false, "hasBattery": true|false, "hasStringBox": true|false,
  "roofType": "Cerâmico | Metálico | Fibrocimento | Laje | Solo | Carport | null",
  "specsFromDatasheet": true|false
}
Se a cotação não trouxer os dados elétricos (Vmp, Imp, Voc, Isc, corrente, MPPTs, tensão CC máxima),
preencha com os valores do datasheet oficial desse modelo que você conhece e marque "specsFromDatasheet": true.
Use ponto como separador decimal. Não invente modelo: use exatamente o que está na cotação.
''';
    final j = await _ask(bytes, ext, prompt, 'homolog_kit');
    final roof = _str(j['roofType']);
    return _clean({
      'kitSupplier': _str(j['supplier'])?.toUpperCase(),
      'moduleBrand': _str(j['moduleBrand'])?.toUpperCase(),
      'moduleModel': _str(j['moduleModel']),
      'modulePowerW': _num(j['modulePowerW']),
      'moduleQty': _num(j['moduleQty'])?.round(),
      'moduleVmp': _num(j['moduleVmp']),
      'moduleImp': _num(j['moduleImp']),
      'moduleVoc': _num(j['moduleVoc']),
      'moduleIsc': _num(j['moduleIsc']),
      'inverterBrand': _str(j['inverterBrand'])?.toUpperCase(),
      'inverterModel': _str(j['inverterModel']),
      'inverterPowerKw': _num(j['inverterPowerKw']),
      'inverterQty': _num(j['inverterQty'])?.round(),
      'inverterMaxCurrentA': _num(j['inverterMaxCurrentA']),
      'inverterVoltageV': _num(j['inverterVoltageV']),
      'inverterMppts': _num(j['inverterMppts'])?.round(),
      'inverterMaxDcVoltage': _num(j['inverterMaxDcVoltage']),
      'isMicroinverter': j['isMicroinverter'] == true,
      'hasBattery': j['hasBattery'] == true,
      'hasStringBox': j['hasStringBox'] == true,
      'roofType': roof,
      if (roof != null && roof.toLowerCase().contains('solo')) 'installationType': 'solo',
      if (roof != null && roof.toLowerCase().contains('carport')) 'installationType': 'carport',
      '_specsFromDatasheet': j['specsFromDatasheet'] == true,
    });
  }
}
