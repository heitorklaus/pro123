import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../products/data/services/gemini_solar_vision_service.dart';
import '../../domain/models/solar_designer_models.dart';
import 'module_layout_engine.dart';

/// Uma água / queda individual detectada na planta baixa 2D pela IA
class AiRoofPlane {
  final String id;
  final String name;
  final String azimuthLabel; // ex: 'Norte', 'Sul', 'Leste', 'Oeste', 'Nordeste'
  final double fallAngleRadians; // Direção da queda d'água (para seta arquitetônica)
  final double tiltDegrees;
  final bool isRecommendedForSolar;
  final List<RoofPoint> vertices; // Em metros (relativo ao centro do telhado)
  final List<PlacedModule> modules;
  final ModuleOrientation orientation;
  final SolarModuleSpec moduleSpec;

  const AiRoofPlane({
    required this.id,
    required this.name,
    required this.azimuthLabel,
    required this.fallAngleRadians,
    this.tiltDegrees = 18.0,
    this.isRecommendedForSolar = true,
    required this.vertices,
    this.modules = const [],
    this.orientation = ModuleOrientation.portrait,
    SolarModuleSpec? moduleSpec,
  }) : moduleSpec = moduleSpec ??
            const SolarModuleSpec(
              id: 'mod_615w',
              modelName: 'Módulo TopCon 615W N-Type (2.28m × 1.13m)',
              watts: 615,
              widthMeters: 1.134,
              heightMeters: 2.278,
              weightKg: 31.2,
            );

  RoofPolygon get polygon => RoofPolygon(vertices: vertices);

  double get areaM2 => polygon.areaM2;

  int get activeModuleCount => modules.where((m) => !m.isExcluded).length;

  double get totalKwp => (activeModuleCount * moduleSpec.watts) / 1000.0;

  AiRoofPlane copyWith({
    String? id,
    String? name,
    String? azimuthLabel,
    double? fallAngleRadians,
    double? tiltDegrees,
    bool? isRecommendedForSolar,
    List<RoofPoint>? vertices,
    List<PlacedModule>? modules,
    ModuleOrientation? orientation,
    SolarModuleSpec? moduleSpec,
  }) {
    return AiRoofPlane(
      id: id ?? this.id,
      name: name ?? this.name,
      azimuthLabel: azimuthLabel ?? this.azimuthLabel,
      fallAngleRadians: fallAngleRadians ?? this.fallAngleRadians,
      tiltDegrees: tiltDegrees ?? this.tiltDegrees,
      isRecommendedForSolar:
          isRecommendedForSolar ?? this.isRecommendedForSolar,
      vertices: vertices ?? this.vertices,
      modules: modules ?? this.modules,
      orientation: orientation ?? this.orientation,
      moduleSpec: moduleSpec ?? this.moduleSpec,
    );
  }
}

/// Resultado completo da planta baixa 2D arquitetônica gerada pela IA
class AiRoofBlueprintResult {
  final String typologyName; // Ex: '4 Águas (Pirâmide)', '2 Águas', 'Telhado em L', 'Platibanda'
  final String roofMaterial; // Cerâmica, Metálico, Fibrocimento, Laje
  final bool neighborReferenceUsed;
  final String neighborNote;
  final List<AiRoofPlane> planes;
  final double appliedRotationRadians;
  final RoofPoint originalCentroidMeters;

  const AiRoofBlueprintResult({
    required this.typologyName,
    required this.roofMaterial,
    this.neighborReferenceUsed = false,
    this.neighborNote = '',
    required this.planes,
    this.appliedRotationRadians = 0.0,
    this.originalCentroidMeters = const RoofPoint(0, 0),
  });

  AiRoofBlueprintResult copyWith({
    String? typologyName,
    String? roofMaterial,
    bool? neighborReferenceUsed,
    String? neighborNote,
    List<AiRoofPlane>? planes,
    double? appliedRotationRadians,
    RoofPoint? originalCentroidMeters,
  }) {
    return AiRoofBlueprintResult(
      typologyName: typologyName ?? this.typologyName,
      roofMaterial: roofMaterial ?? this.roofMaterial,
      neighborReferenceUsed:
          neighborReferenceUsed ?? this.neighborReferenceUsed,
      neighborNote: neighborNote ?? this.neighborNote,
      planes: planes ?? this.planes,
      appliedRotationRadians:
          appliedRotationRadians ?? this.appliedRotationRadians,
      originalCentroidMeters:
          originalCentroidMeters ?? this.originalCentroidMeters,
    );
  }
}

/// Serviço isolado de Visão Computacional (Gemini) especializado em telhados brasileiros
/// para geração de planta baixa arquitetônica 2D editável com todas as quedas d'água.
class AiRoofArchitectService {
  static const List<String> _preferredModels = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
    'gemini-flash-latest',
  ];

  static Future<AiRoofBlueprintResult> analyzeRoofBlueprint({
    required Uint8List imageBytes,
    required List<RoofPoint> polygonMeters,
    required SolarModuleSpec defaultModuleSpec,
    String mimeType = 'image/png',
    String? customApiKey,
  }) async {
    if (polygonMeters.length < 3) {
      return _buildGeometricFallback(polygonMeters, defaultModuleSpec);
    }

    // Calcula bounding box métrico da poligonal selecionada
    double minX = double.infinity, maxX = -double.infinity;
    double minY = double.infinity, maxY = -double.infinity;
    for (final p in polygonMeters) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final cx = (minX + maxX) / 2.0;
    final cy = (minY + maxY) / 2.0;
    final widthM = (maxX - minX).clamp(1.0, 200.0);
    final heightM = (maxY - minY).clamp(1.0, 200.0);

    // Converte vértices da poligonal para sistema normalizado [0..1] no bbox
    final normPoly = polygonMeters
        .map((p) => {
              'x': double.parse(((p.x - minX) / widthM).toStringAsFixed(3)),
              'y': double.parse(((p.y - minY) / heightM).toStringAsFixed(3)),
            })
        .toList();

    final apiKey = (customApiKey != null && customApiKey.trim().isNotEmpty)
        ? customApiKey.trim()
        : await GeminiSolarVisionService.getSavedApiKey();

    if (apiKey.isEmpty) {
      return _buildGeometricFallback(polygonMeters, defaultModuleSpec);
    }

    final base64Img = base64Encode(imageBytes);

    final prompt = '''
Você é um Arquiteto e Engenheiro Fotovoltaico Sênior especialista em telhados residenciais, comerciais, galpões e casas de condomínio do Brasil.

Analise a imagem de satélite/aérea enviada. O usuário desenhou um polígono envolvendo a casa/edificação alvo.
Dimensões reais aproximadas da caixa do polígono: ${widthM.toStringAsFixed(2)} m (largura X) × ${heightM.toStringAsFixed(2)} m (altura Y).
Vértices normalizados [0..1] do polígono alvo (x=0 esquerda -> x=1 direita, y=0 topo -> y=1 baixo):
${jsonEncode(normPoly)}

REGRAS DE ANÁLISE ARQUITETÔNICA:
1. Identifique a tipologia exata do telhado brasileiro dentro do polígono:
   - "1 Água" (somente se for telhado plano/inclinado único sem nenhuma cumeeira visível)
   - "2 Águas" (duas quedas separadas por cumeeira central)
   - "4 Águas (Cumeeira / Espigão)" (quatro quedas com cumeeira central e 4 espigões diagonais nos cantos)
   - "Telhado em L / T / U" (múltiplas águas conectadas com cumeeiras, espigões e água-furtada/rincão nos cantos internos)
   - "Platibanda / Laje Plana" (telhado embutido plano)
   - "Galpão / Duas Águas Metálico"
   ATENÇÃO: Se você enxergar cumeeiras, espigões ou água-furtada (rincão em L) na foto, NUNCA retorne apenas 1 água. Divida em TODAS as águas reais (ex.: 4 águas para retângulo, 5 a 7 águas para telhado em L).
2. REGRA DE VIZINHANÇA (CONDICIONAL ESTRITA):
   - Observe as casas ao redor APENAS se houver uma casa vizinha com formato/tipologia claramente parecida (ex: casas padrão de condomínio) E que JÁ TENHA PLACAS SOLARES instaladas visíveis.
   - Se existir esse vizinho parecido com placas, use-o para confirmar a divisão das quedas e marcar quais águas são melhores para instalar módulos (`neighborReferenceUsed: true` e explique em `neighborNote`).
   - Se os vizinhos NÃO forem parecidos OU NÃO tiverem placas solares, IGNORE completamente os vizinhos (`neighborReferenceUsed: false`, `neighborNote: ""`).
3. Divida o telhado alvo em suas águas/quedas reais (`planes`), retornando os vértices de cada água no mesmo sistema normalizado [0..1] dentro da caixa do polígono (onde cada água é um polígono fechado de 3 ou mais vértices — ex: 2 triângulos e 2 trapézios num telhado de 4 águas com cumeeira, ou 4 triângulos numa pirâmide, ou 2 retângulos num 2 águas).
4. Para cada água, informe:
   - `name`: ex: "Água Norte", "Água Oeste", "Água 1"
   - `azimuthLabel`: "Norte", "Sul", "Leste", "Oeste", "Nordeste", "Noroeste", "Sudeste", "Sudoeste", "Plano"
   - `fallAngleDegrees`: direção da queda d'água em graus (0 = Leste/direita, 90 = Sul/baixo, 180 = Oeste/esquerda, 270 = Norte/cima)
   - `tiltDegrees`: inclinação estimada em graus (ex: 18 para cerâmica, 8 para fibrocimento/metálico, 2 para laje)
   - `isRecommendedForSolar`: true/false (evite recomendar queda Sul se houver melhores, ou baseie-se no vizinho com placas se aplicável)
   - `vertices`: lista de `{"x": 0..1, "y": 0..1}` fechando perfeitamente a água sem deixar buracos entre as águas adjacentes.

Responda EXCLUSIVAMENTE com um JSON válido neste formato (sem markdown):
{
  "typologyName": "string",
  "roofMaterial": "string",
  "neighborReferenceUsed": false,
  "neighborNote": "",
  "planes": [
    {
      "name": "Água 1 (Norte)",
      "azimuthLabel": "Norte",
      "fallAngleDegrees": 270,
      "tiltDegrees": 20,
      "isRecommendedForSolar": true,
      "vertices": [{"x": 0.0, "y": 0.0}, {"x": 1.0, "y": 0.0}, {"x": 0.75, "y": 0.5}, {"x": 0.25, "y": 0.5}]
    }
  ]
}
''';

    for (final model in _preferredModels) {
      try {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final payload = {
          'contents': [
            {
              'parts': [
                {'text': prompt},
                {
                  'inlineData': {'mimeType': mimeType, 'data': base64Img}
                }
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.15,
            'responseMimeType': 'application/json',
          },
        };

        final resp = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 40));

        if (resp.statusCode != 200) {
          debugPrint('[AiRoofArchitectService] $model HTTP ${resp.statusCode}');
          continue;
        }

        final decoded = jsonDecode(resp.body);
        final text = decoded['candidates']?[0]?['content']?['parts']?[0]?['text']
            ?.toString();
        if (text == null || text.trim().isEmpty) continue;

        final parsed = _parseJsonSafely(text);
        if (parsed == null) continue;

        final planesRaw = parsed['planes'] as List<dynamic>? ?? [];
        if (planesRaw.isEmpty) continue;

        final List<AiRoofPlane> planes = [];
        for (int i = 0; i < planesRaw.length; i++) {
          final pMap = planesRaw[i] as Map<String, dynamic>;
          final vertsRaw = pMap['vertices'] as List<dynamic>? ?? [];
          if (vertsRaw.length < 3) continue;

          final pts = vertsRaw.map((v) {
            final vm = v as Map<String, dynamic>;
            final nx = (double.tryParse(vm['x']?.toString() ?? '') ?? 0.5)
                .clamp(-0.05, 1.05);
            final ny = (double.tryParse(vm['y']?.toString() ?? '') ?? 0.5)
                .clamp(-0.05, 1.05);
            // Converte de [0..1] para metros relativos ao centro do telhado (0,0)
            return RoofPoint(
              (minX + nx * widthM) - cx,
              (minY + ny * heightM) - cy,
            );
          }).toList();

          final fallDeg =
              double.tryParse(pMap['fallAngleDegrees']?.toString() ?? '') ??
                  270.0;
          final tiltDeg =
              double.tryParse(pMap['tiltDegrees']?.toString() ?? '') ?? 18.0;

          final basePlane = AiRoofPlane(
            id: 'plane_${i + 1}',
            name: pMap['name']?.toString().trim().isNotEmpty == true
                ? pMap['name'].toString().trim()
                : 'Água ${i + 1}',
            azimuthLabel: pMap['azimuthLabel']?.toString() ?? 'Norte',
            fallAngleRadians: fallDeg * math.pi / 180.0,
            tiltDegrees: tiltDeg,
            isRecommendedForSolar:
                pMap['isRecommendedForSolar'] as bool? ?? true,
            vertices: pts,
            moduleSpec: defaultModuleSpec,
          );

          planes.add(basePlane);
        }

        if (planes.isEmpty) continue;

        // Se o Gemini devolveu apenas 1 plano para um polígono complexo/L (>4 vértices)
        // que não seja explicitamente laje/1 água, usa o esqueleto geométrico multi-águas.
        final typologyLower =
            (parsed['typologyName']?.toString() ?? '').toLowerCase();
        final isExplicitFlat = typologyLower.contains('laje') ||
            typologyLower.contains('platibanda') ||
            typologyLower.contains('1 água') ||
            typologyLower.contains('plano');
        if (planes.length == 1 && polygonMeters.length >= 4 && !isExplicitFlat) {
          debugPrint(
              '[AiRoofArchitectService] Gemini retornou 1 água para polígono complexo; aplicando esqueleto multi-águas.');
          return _buildGeometricFallback(polygonMeters, defaultModuleSpec);
        }

        final alignedPlanes = _rectifyAndAlignPlanes(planes, polygonMeters);
        final appliedRot = _computeOrthogonalSnapRotation(polygonMeters);

        return AiRoofBlueprintResult(
          typologyName:
              parsed['typologyName']?.toString() ?? 'Telhado Identificado',
          roofMaterial: parsed['roofMaterial']?.toString() ?? 'Cerâmica',
          neighborReferenceUsed:
              parsed['neighborReferenceUsed'] as bool? ?? false,
          neighborNote: parsed['neighborNote']?.toString() ?? '',
          planes: alignedPlanes,
          appliedRotationRadians: appliedRot,
          originalCentroidMeters: RoofPoint(cx, cy),
        );
      } catch (e) {
        debugPrint('[AiRoofArchitectService] Erro no modelo $model: $e');
      }
    }

    return _buildGeometricFallback(polygonMeters, defaultModuleSpec);
  }

  /// Preenche automaticamente uma água alinhada ao beiral (perpendicular à queda d'água)
  /// com grade ortogonal reta e escolhendo entre Retrato e Paisagem a que couber mais placas.
  static AiRoofPlane _autoPackPlaneBestOrientation(AiRoofPlane plane) {
    final eaveAngle = plane.fallAngleRadians + (math.pi / 2);
    final portraitMods = ModuleLayoutEngine.autoFillModules(
      roof: plane.polygon,
      moduleSpec: plane.moduleSpec,
      orientation: ModuleOrientation.portrait,
      setbackMeters: 0.05,
      customRotationRadians: eaveAngle,
      alignGridColumns: true,
    );
    final landscapeMods = ModuleLayoutEngine.autoFillModules(
      roof: plane.polygon,
      moduleSpec: plane.moduleSpec,
      orientation: ModuleOrientation.landscape,
      setbackMeters: 0.05,
      customRotationRadians: eaveAngle,
      alignGridColumns: true,
    );

    if (landscapeMods.length > portraitMods.length) {
      return plane.copyWith(
        orientation: ModuleOrientation.landscape,
        modules: landscapeMods,
      );
    }
    return plane.copyWith(
      orientation: ModuleOrientation.portrait,
      modules: portraitMods,
    );
  }

  static Map<String, dynamic>? _parseJsonSafely(String raw) {
    try {
      var clean = raw.trim();
      if (clean.startsWith('```')) {
        clean = clean
            .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
            .replaceFirst(RegExp(r'\s*```$'), '');
      }
      final decoded = jsonDecode(clean);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  /// Fallback geométrico inteligente (Esqueleto Reto para 4 Águas e Telhado em L
  /// com cumeeiras, espigões e água-furtada/rincão).
  static AiRoofBlueprintResult _buildGeometricFallback(
    List<RoofPoint> polygonMeters,
    SolarModuleSpec spec,
  ) {
    if (polygonMeters.length < 3) {
      return const AiRoofBlueprintResult(
        typologyName: 'Polígono Inválido',
        roofMaterial: 'Cerâmica',
        planes: [],
      );
    }

    // 1. Centraliza e rotaciona pela aresta dominante
    double sumX = 0, sumY = 0;
    for (final p in polygonMeters) {
      sumX += p.x;
      sumY += p.y;
    }
    final cx0 = sumX / polygonMeters.length;
    final cy0 = sumY / polygonMeters.length;
    final centeredRaw =
        polygonMeters.map((p) => RoofPoint(p.x - cx0, p.y - cy0)).toList();

    double theta =
        RoofPolygon(vertices: centeredRaw).dominantEdgeAngleRadians;
    while (theta > math.pi / 4) {
      theta -= math.pi / 2;
    }
    while (theta < -math.pi / 4) {
      theta += math.pi / 2;
    }
    final rot = -theta;
    final cosA = math.cos(rot);
    final sinA = math.sin(rot);
    final aligned = centeredRaw
        .map((v) => RoofPoint(v.x * cosA - v.y * sinA, v.x * sinA + v.y * cosA))
        .toList();

    // 2. Simplifica vértices quase colineares e esquadreja em 90°
    final simplified = _simplifyCollinear(aligned);

    double minX = double.infinity, maxX = -double.infinity;
    double minY = double.infinity, maxY = -double.infinity;
    for (final p in simplified) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final width = maxX - minX;
    final height = maxY - minY;
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;

    // 3. Detecta se o polígono tem formato em L (vértice côncavo significativo)
    final concavePt = _findMainConcaveVertex(simplified);
    if (concavePt != null && simplified.length >= 5) {
      final lPlanes = _buildLShapedRoofPlanes(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        concavePt: concavePt,
        spec: spec,
      );
      if (lPlanes.isNotEmpty) {
        return AiRoofBlueprintResult(
          typologyName: 'Telhado em L (6 Águas + Rincão)',
          roofMaterial: 'Cerâmica',
          planes: lPlanes
              .map((p) => _autoPackPlaneBestOrientation(p))
              .toList(),
          appliedRotationRadians: rot,
          originalCentroidMeters: RoofPoint(cx0, cy0),
        );
      }
    }

    // 4. Telhado Retangular de 4 Águas com Cumeeira Central (ou Pirâmide)
    if (simplified.length <= 5 || concavePt == null) {
      final tl = RoofPoint(minX, minY);
      final tr = RoofPoint(maxX, minY);
      final br = RoofPoint(maxX, maxY);
      final bl = RoofPoint(minX, maxY);

      final List<AiRoofPlane> planes = [];
      if (width > height * 1.15) {
        final inset = height / 2;
        final rLeft = RoofPoint(minX + inset, cy);
        final rRight = RoofPoint(maxX - inset, cy);
        planes.addAll([
          AiRoofPlane(
            id: 'plane_1',
            name: 'Água Norte',
            azimuthLabel: 'Norte',
            fallAngleRadians: -math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tl, tr, rRight, rLeft],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_2',
            name: 'Água Leste',
            azimuthLabel: 'Leste',
            fallAngleRadians: 0,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tr, br, rRight],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_3',
            name: 'Água Sul',
            azimuthLabel: 'Sul',
            fallAngleRadians: math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [br, bl, rLeft, rRight],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_4',
            name: 'Água Oeste',
            azimuthLabel: 'Oeste',
            fallAngleRadians: math.pi,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [bl, tl, rLeft],
            moduleSpec: spec,
          ),
        ]);
      } else if (height > width * 1.15) {
        final inset = width / 2;
        final rTop = RoofPoint(cx, minY + inset);
        final rBot = RoofPoint(cx, maxY - inset);
        planes.addAll([
          AiRoofPlane(
            id: 'plane_1',
            name: 'Água Norte',
            azimuthLabel: 'Norte',
            fallAngleRadians: -math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tl, tr, rTop],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_2',
            name: 'Água Leste',
            azimuthLabel: 'Leste',
            fallAngleRadians: 0,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tr, br, rBot, rTop],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_3',
            name: 'Água Sul',
            azimuthLabel: 'Sul',
            fallAngleRadians: math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [br, bl, rBot],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_4',
            name: 'Água Oeste',
            azimuthLabel: 'Oeste',
            fallAngleRadians: math.pi,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [bl, tl, rTop, rBot],
            moduleSpec: spec,
          ),
        ]);
      } else {
        final center = RoofPoint(cx, cy);
        planes.addAll([
          AiRoofPlane(
            id: 'plane_1',
            name: 'Água Norte',
            azimuthLabel: 'Norte',
            fallAngleRadians: -math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tl, tr, center],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_2',
            name: 'Água Leste',
            azimuthLabel: 'Leste',
            fallAngleRadians: 0,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [tr, br, center],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_3',
            name: 'Água Sul',
            azimuthLabel: 'Sul',
            fallAngleRadians: math.pi / 2,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [br, bl, center],
            moduleSpec: spec,
          ),
          AiRoofPlane(
            id: 'plane_4',
            name: 'Água Oeste',
            azimuthLabel: 'Oeste',
            fallAngleRadians: math.pi,
            tiltDegrees: 18,
            isRecommendedForSolar: true,
            vertices: [bl, tl, center],
            moduleSpec: spec,
          ),
        ]);
      }

      return AiRoofBlueprintResult(
        typologyName: '4 Águas (Cumeeira e Espigões)',
        roofMaterial: 'Cerâmica',
        planes: planes.map((p) => _autoPackPlaneBestOrientation(p)).toList(),
        appliedRotationRadians: rot,
        originalCentroidMeters: RoofPoint(cx0, cy0),
      );
    }

    final single = AiRoofPlane(
      id: 'plane_1',
      name: 'Água Principal',
      azimuthLabel: 'Norte',
      fallAngleRadians: -math.pi / 2,
      tiltDegrees: 15.0,
      isRecommendedForSolar: true,
      vertices: aligned,
      moduleSpec: spec,
    );
    return AiRoofBlueprintResult(
      typologyName: 'Plano Único',
      roofMaterial: 'Cerâmica',
      planes: _rectifyAndAlignPlanes([single], polygonMeters),
      appliedRotationRadians: rot,
      originalCentroidMeters: RoofPoint(cx0, cy0),
    );
  }

  static double _computeOrthogonalSnapRotation(List<RoofPoint> poly) {
    if (poly.length < 2) return 0.0;
    double theta = RoofPolygon(vertices: poly).dominantEdgeAngleRadians;
    while (theta > math.pi / 4) {
      theta -= math.pi / 2;
    }
    while (theta < -math.pi / 4) {
      theta += math.pi / 2;
    }
    return -theta;
  }

  static List<RoofPoint> _simplifyCollinear(List<RoofPoint> pts) {
    if (pts.length <= 4) return pts;
    final List<RoofPoint> out = [];
    for (int i = 0; i < pts.length; i++) {
      final prev = pts[(i - 1 + pts.length) % pts.length];
      final curr = pts[i];
      final next = pts[(i + 1) % pts.length];
      final v1x = curr.x - prev.x;
      final v1y = curr.y - prev.y;
      final v2x = next.x - curr.x;
      final v2y = next.y - curr.y;
      final len1 = math.sqrt(v1x * v1x + v1y * v1y);
      final len2 = math.sqrt(v2x * v2x + v2y * v2y);
      if (len1 < 0.4 || len2 < 0.4) continue;
      final dot = (v1x * v2x + v1y * v2y) / (len1 * len2);
      if (dot < 0.94) {
        out.add(curr);
      }
    }
    return out.length >= 3 ? out : pts;
  }

  static RoofPoint? _findMainConcaveVertex(List<RoofPoint> pts) {
    if (pts.length < 5) return null;
    double signedArea = 0;
    for (int i = 0; i < pts.length; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % pts.length];
      signedArea += (a.x * b.y - b.x * a.y);
    }
    final sign = signedArea >= 0 ? 1.0 : -1.0;

    RoofPoint? best;
    double bestCross = 0;
    for (int i = 0; i < pts.length; i++) {
      final prev = pts[(i - 1 + pts.length) % pts.length];
      final curr = pts[i];
      final next = pts[(i + 1) % pts.length];
      final cross = ((curr.x - prev.x) * (next.y - curr.y) -
              (curr.y - prev.y) * (next.x - curr.x)) *
          sign;
      if (cross < -1.5 && cross < bestCross) {
        bestCross = cross;
        best = curr;
      }
    }
    return best;
  }

  /// Constrói as 6 águas reais de um telhado em L ortogonal com 2 cumeeiras,
  /// espigões e água-furtada (rincão) ligando o vértice côncavo ao encontro.
  static List<AiRoofPlane> _buildLShapedRoofPlanes({
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
    required RoofPoint concavePt,
    required SolarModuleSpec spec,
  }) {
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final ix = concavePt.x.clamp(minX + 1.5, maxX - 1.5);
    final iy = concavePt.y.clamp(minY + 1.5, maxY - 1.5);

    // Determina qual dos 4 quadrantes está recortado (reentrância do L)
    // Trabalha sempre no quadrante superior-esquerdo como canônico e espelha se necessário.
    final cutLeft = ix < cx || (ix - minX) < (maxX - ix);
    final cutTop = iy < cy || (iy - minY) < (maxY - iy);

    // Espelha para o caso canônico (recorte no topo-esquerdo)
    double tx(double x) => cutLeft ? x : (minX + maxX - x);
    double ty(double y) => cutTop ? y : (minY + maxY - y);

    final cIx = cutLeft ? ix : (minX + maxX - ix);
    final cIy = cutTop ? iy : (minY + maxY - iy);

    final hBot = maxY - cIy;
    final wRight = maxX - cIx;
    final yRidgeH = (cIy + maxY) / 2;
    final xRidgeV = (cIx + maxX) / 2;

    final pMeeting = RoofPoint(xRidgeV, yRidgeH);
    final pTipLeft =
        RoofPoint((minX + hBot / 2).clamp(minX + 0.8, xRidgeV - 0.5), yRidgeH);
    final pTipTop =
        RoofPoint(xRidgeV, (minY + wRight / 2).clamp(minY + 0.8, yRidgeH - 0.5));

    final pTopLeftCut = RoofPoint(cIx, minY);
    final pTopRight = RoofPoint(maxX, minY);
    final pBotRight = RoofPoint(maxX, maxY);
    final pBotLeft = RoofPoint(minX, maxY);
    final pMidLeft = RoofPoint(minX, cIy);
    final pConcave = RoofPoint(cIx, cIy);

    final canonical = <(String, String, List<RoofPoint>, double)>[
      (
        'Água 1 (Asa Superior)',
        'Oeste',
        [pTopLeftCut, pTopRight, pTipTop],
        -math.pi / 2,
      ),
      (
        'Água 2 (Lateral Externa)',
        'Leste',
        [pTopRight, pBotRight, pMeeting, pTipTop],
        0.0,
      ),
      (
        'Água 3 (Base Principal)',
        'Sul',
        [pBotRight, pBotLeft, pTipLeft, pMeeting],
        math.pi / 2,
      ),
      (
        'Água 4 (Ponta Esquerda)',
        'Oeste',
        [pBotLeft, pMidLeft, pTipLeft],
        math.pi,
      ),
      (
        'Água 5 (Rincão Inferior)',
        'Norte',
        [pMidLeft, pConcave, pMeeting, pTipLeft],
        -math.pi / 2,
      ),
      (
        'Água 6 (Rincão Direito)',
        'Oeste',
        [pConcave, pTopLeftCut, pTipTop, pMeeting],
        math.pi,
      ),
    ];

    final List<AiRoofPlane> planes = [];
    for (int i = 0; i < canonical.length; i++) {
      final item = canonical[i];
      final mappedVerts = item.$3.map((p) => RoofPoint(tx(p.x), ty(p.y))).toList();
      var fall = item.$4;
      if (!cutLeft && (fall == 0.0 || fall == math.pi)) {
        fall = fall == 0.0 ? math.pi : 0.0;
      }
      if (!cutTop && (fall == math.pi / 2 || fall == -math.pi / 2)) {
        fall = -fall;
      }
      planes.add(
        AiRoofPlane(
          id: 'plane_${i + 1}',
          name: item.$1,
          azimuthLabel: item.$2,
          fallAngleRadians: fall,
          tiltDegrees: 18.0,
          isRecommendedForSolar: true,
          vertices: mappedVerts,
          moduleSpec: spec,
        ),
      );
    }
    return planes;
  }

  /// Rotaciona o telhado pela aresta dominante, esquadreja as arestas externas
  /// para 90° perfeitos, trava as quedas d'água em 0°/90°/180°/270° e
  /// preenche as placas perfeitamente alinhadas em Retrato ou Paisagem.
  static List<AiRoofPlane> _rectifyAndAlignPlanes(
    List<AiRoofPlane> planes,
    List<RoofPoint> outerPolygon,
  ) {
    if (planes.isEmpty) return planes;

    // 1. Rotaciona pelo ângulo da aresta dominante do polígono externo
    double rot = 0.0;
    if (outerPolygon.length >= 2) {
      double theta =
          RoofPolygon(vertices: outerPolygon).dominantEdgeAngleRadians;
      while (theta > math.pi / 4) {
        theta -= math.pi / 2;
      }
      while (theta < -math.pi / 4) {
        theta += math.pi / 2;
      }
      rot = -theta;
    }

    final cosA = math.cos(rot);
    final sinA = math.sin(rot);

    final List<List<RoofPoint>> allVerts = planes
        .map(
          (p) => p.vertices
              .map(
                (v) => RoofPoint(
                  v.x * cosA - v.y * sinA,
                  v.x * sinA + v.y * cosA,
                ),
              )
              .toList(),
        )
        .toList();

    // 2. Esquadreja (ortogonaliza para 90°) arestas quase horizontais/verticais
    // mantendo vértices compartilhados entre águas conectados.
    for (int pass = 0; pass < 3; pass++) {
      for (int pi = 0; pi < allVerts.length; pi++) {
        final verts = allVerts[pi];
        if (verts.length < 3) continue;
        for (int ei = 0; ei < verts.length; ei++) {
          final nextIdx = (ei + 1) % verts.length;
          final p1 = verts[ei];
          final p2 = verts[nextIdx];
          final dx = p2.x - p1.x;
          final dy = p2.y - p1.y;
          final len = math.sqrt(dx * dx + dy * dy);
          if (len < 0.3) continue;

          // Se estiver dentro de ~24° da horizontal, nivela Y exatamente igual
          if (dy.abs() <= dx.abs() * 0.45) {
            final avgY = (p1.y + p2.y) / 2;
            _snapSharedCoordinate(allVerts, p1, newY: avgY);
            _snapSharedCoordinate(allVerts, p2, newY: avgY);
          } else if (dx.abs() <= dy.abs() * 0.45) {
            // Se estiver dentro de ~24° da vertical, alinha X exatamente igual
            final avgX = (p1.x + p2.x) / 2;
            _snapSharedCoordinate(allVerts, p1, newX: avgX);
            _snapSharedCoordinate(allVerts, p2, newX: avgX);
          }
        }
      }
    }

    // 3. Recentraliza todo o conjunto em (0, 0)
    double minX = double.infinity;
    double maxX = double.negativeInfinity;
    double minY = double.infinity;
    double maxY = double.negativeInfinity;
    for (final verts in allVerts) {
      for (final v in verts) {
        if (v.x < minX) minX = v.x;
        if (v.x > maxX) maxX = v.x;
        if (v.y < minY) minY = v.y;
        if (v.y > maxY) maxY = v.y;
      }
    }
    final offsetX = (minX + maxX) / 2;
    final offsetY = (minY + maxY) / 2;

    // 4. Trava fallAngleRadians para 0° / 90° / 180° / 270° e re-empacota placas
    final List<AiRoofPlane> result = [];
    for (int i = 0; i < planes.length; i++) {
      final centeredVerts = allVerts[i]
          .map((v) => RoofPoint(v.x - offsetX, v.y - offsetY))
          .toList();

      final rotatedFall = planes[i].fallAngleRadians + rot;
      final snappedFall =
          (rotatedFall / (math.pi / 2)).round() * (math.pi / 2);

      final rectifiedPlane = planes[i].copyWith(
        vertices: centeredVerts,
        fallAngleRadians: snappedFall,
        modules: const [],
      );
      result.add(_autoPackPlaneBestOrientation(rectifiedPlane));
    }
    return result;
  }

  static void _snapSharedCoordinate(
    List<List<RoofPoint>> allVerts,
    RoofPoint target, {
    double? newX,
    double? newY,
  }) {
    for (int pi = 0; pi < allVerts.length; pi++) {
      for (int vi = 0; vi < allVerts[pi].length; vi++) {
        final v = allVerts[pi][vi];
        if (v.distanceTo(target) <= 0.18) {
          allVerts[pi][vi] = RoofPoint(newX ?? v.x, newY ?? v.y);
        }
      }
    }
  }
}
