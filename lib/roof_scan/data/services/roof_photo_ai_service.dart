import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../products/data/services/gemini_solar_vision_service.dart';
import '../../../settings/data/services/ai_usage_telemetry_service.dart';

/// Água encontrada pela IA na foto. Cantos em fração da foto (0 a 1).
class AiRoofFace {
  final String name;
  final List<Offset> points;

  /// Direção do caimento em relação ao ALTO DA FOTO (0 = para cima, 90 = direita).
  final double? downslopeImageDeg;
  final double? pitchDeg;

  const AiRoofFace({
    required this.name,
    required this.points,
    this.downslopeImageDeg,
    this.pitchDeg,
  });
}

class AiRoofPhotoResult {
  final List<AiRoofFace> faces;
  final String roofType;
  final List<String> obstacles;

  const AiRoofPhotoResult({
    required this.faces,
    required this.roofType,
    required this.obstacles,
  });
}

/// Pede ao Gemini o contorno de cada água do telhado numa foto vista de cima.
class RoofPhotoAiService {
  static const List<String> _models = [
    'gemini-2.5-flash',
    'gemini-2.5-pro',
    'gemini-flash-latest',
  ];

  static const _prompt = '''
Você é especialista em fotogrametria de telhados para energia solar.
A imagem é uma foto aérea (drone) tirada de cima de uma edificação.

Desenhe o telhado da edificação PRINCIPAL (a maior e mais central) dividido em águas
(cada plano inclinado ou laje é uma água).

Regras:
- Coordenadas normalizadas de 0 a 1000: "x" da esquerda para a direita, "y" de cima para baixo.
- Cada água é um polígono com os cantos em sequência (sentido horário).
- Águas vizinhas devem compartilhar exatamente os mesmos cantos nas cumeeiras, espigões e rincões.
- Siga a borda externa do beiral/telha, não a sombra.
- "downslopeDeg": direção para onde a água desce, em graus em relação ao ALTO da foto
  (0 = desce para cima da foto, 90 = para a direita, 180 = para baixo, 270 = para a esquerda).
  Use null para laje plana.
- "pitchDeg": inclinação estimada em graus pelo tipo de telha (cerâmica ~17, fibrocimento ~8,
  metálica ~6, laje 0).

Responda SOMENTE com JSON puro neste formato:
{
  "roofType": "Cerâmica",
  "faces": [
    {"name": "Água 1", "points": [{"x": 120, "y": 200}, {"x": 480, "y": 200}, {"x": 480, "y": 430}, {"x": 120, "y": 430}], "downslopeDeg": 180, "pitchDeg": 17}
  ],
  "obstacles": ["Caixa d'água", "Claraboia"]
}
''';

  static Future<AiRoofPhotoResult> detect(Uint8List jpeg) async {
    final apiKey = await GeminiSolarVisionService.getSavedApiKey();
    if (apiKey.isEmpty) {
      throw Exception('Chave da IA (Google Gemini) não configurada.');
    }
    final headers = apiKey.startsWith('AQ.')
        ? {'Content-Type': 'application/json', 'Authorization': 'Bearer $apiKey'}
        : {'Content-Type': 'application/json', 'x-goog-api-key': apiKey};
    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': _prompt},
            {
              'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(jpeg)}
            },
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.1,
        'response_mime_type': 'application/json',
      },
    });

    String? lastError;
    for (final model in _models) {
      try {
        final res = await http
            .post(
              Uri.parse(
                  'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 60));
        if (res.statusCode != 200) {
          lastError = 'HTTP ${res.statusCode}';
          continue;
        }
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        unawaited(AiUsageTelemetryService.recordGeminiResponse(
          source: 'roof_scan_photo',
          model: model,
          responseJson: json,
        ));
        var text = '';
        final cands = json['candidates'];
        if (cands is List && cands.isNotEmpty) {
          final parts = ((cands.first as Map)['content'] as Map?)?['parts'];
          if (parts is List) {
            text = parts.map((p) => (p as Map)['text']?.toString() ?? '').join();
          }
        }
        final parsed = parseResponse(text);
        if (parsed.faces.isNotEmpty) return parsed;
        lastError = 'A IA não encontrou águas na foto.';
      } catch (e) {
        lastError = e.toString();
        debugPrint('[RoofPhotoAiService] Falha com $model: $e');
      }
    }
    throw Exception(lastError ?? 'Falha na IA.');
  }

  /// Lê o JSON da IA (aceita vir dentro de bloco ```json).
  static AiRoofPhotoResult parseResponse(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'^```(json)?\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```\s*$', multiLine: true), '')
        .trim();
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) {
      return const AiRoofPhotoResult(faces: [], roofType: '', obstacles: []);
    }
    final map = jsonDecode(cleaned.substring(start, end + 1)) as Map<String, dynamic>;
    double? n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v');
    final faces = <AiRoofFace>[];
    var i = 0;
    for (final f in (map['faces'] as List? ?? const [])) {
      if (f is! Map) continue;
      i++;
      final pts = <Offset>[];
      for (final p in (f['points'] as List? ?? const [])) {
        double? x, y;
        if (p is Map) {
          x = n(p['x']);
          y = n(p['y']);
        } else if (p is List && p.length >= 2) {
          x = n(p[0]);
          y = n(p[1]);
        }
        if (x != null && y != null) {
          pts.add(Offset(x.clamp(0, 1000) / 1000, y.clamp(0, 1000) / 1000));
        }
      }
      if (pts.length < 3) continue;
      faces.add(AiRoofFace(
        name: f['name']?.toString() ?? 'Água $i',
        points: pts,
        downslopeImageDeg: n(f['downslopeDeg']),
        pitchDeg: n(f['pitchDeg']),
      ));
    }
    return AiRoofPhotoResult(
      faces: faces,
      roofType: map['roofType']?.toString() ?? '',
      obstacles: (map['obstacles'] as List? ?? const []).map((e) => '$e').toList(),
    );
  }
}
