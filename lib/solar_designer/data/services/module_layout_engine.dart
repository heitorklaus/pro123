import 'dart:math' as math;
import '../../domain/models/solar_designer_models.dart';
import 'roof_geometry_service.dart';

/// Motor de alocação, empacotamento 2D e dimensionamento de placas solares sobre o telhado
class ModuleLayoutEngine {
  /// Gera automaticamente a malha otimizada de módulos fotovoltaicos preenchendo o telhado,
  /// testando deslocamentos de grade e alinhamentos de aresta para maximizar a quantidade de placas.
  static List<PlacedModule> autoFillModules({
    required RoofPolygon roof,
    required SolarModuleSpec moduleSpec,
    required ModuleOrientation orientation,
    double spacingMeters = 0.02, // 2cm de folga entre módulos (presilhas de fixação)
    double rowSpacingMeters = 0.04, // 4cm entre fileiras
    double setbackMeters = 0.05, // 5cm de recuo estreito da borda para máximo aproveitamento
    double? customRotationRadians, // Rotação personalizada ou alinhamento com a cumeeira
  }) {
    if (!roof.isClosed || roof.vertices.length < 3) return [];

    final width = moduleSpec.getWidth(orientation);
    final height = moduleSpec.getHeight(orientation);
    final effectiveSetback = setbackMeters.clamp(0.02, 0.50);

    // Coleta ângulos candidatos (aresta dominante + todas as arestas e perpendiculares se não houver rotação fixa)
    final List<double> candidateAngles = [];
    void addAngle(double angle) {
      final norm = ((angle % math.pi) + math.pi) % math.pi;
      final already = candidateAngles.any((a) {
        final d = (a - norm).abs();
        return d < 0.03 || (math.pi - d) < 0.03;
      });
      if (!already) candidateAngles.add(norm);
    }

    if (customRotationRadians != null) {
      candidateAngles.add(customRotationRadians);
    } else {
      addAngle(roof.dominantEdgeAngleRadians);
      for (int i = 0; i < roof.vertices.length; i++) {
        final p1 = roof.vertices[i];
        final p2 = roof.vertices[(i + 1) % roof.vertices.length];
        final edgeAngle = math.atan2(p2.y - p1.y, p2.x - p1.x);
        addAngle(edgeAngle);
        addAngle(edgeAngle + math.pi / 2);
      }
    }

    List<PlacedModule> bestModules = [];

    for (final angle in candidateAngles) {
      final packed = _packBestForAngle(
        roof: roof,
        moduleSpec: moduleSpec,
        width: width,
        height: height,
        rotation: angle,
        spacingMeters: spacingMeters,
        rowSpacingMeters: rowSpacingMeters,
        setbackMeters: effectiveSetback,
      );
      if (packed.length > bestModules.length) {
        bestModules = packed;
      }
    }

    return bestModules;
  }

  /// Testa múltiplos deslocamentos verticais e empacota cada fileira do início ao fim da faixa útil
  static List<PlacedModule> _packBestForAngle({
    required RoofPolygon roof,
    required SolarModuleSpec moduleSpec,
    required double width,
    required double height,
    required double rotation,
    required double spacingMeters,
    required double rowSpacingMeters,
    required double setbackMeters,
  }) {
    final centroid = roof.centroid;
    final cosA = math.cos(rotation);
    final sinA = math.sin(rotation);

    // Projeta os vértices do polígono no sistema local rotacionado (u, v)
    double minU = double.infinity, maxU = -double.infinity;
    double minV = double.infinity, maxV = -double.infinity;
    for (final p in roof.vertices) {
      final dx = p.x - centroid.x;
      final dy = p.y - centroid.y;
      final u = dx * cosA + dy * sinA;
      final v = -dx * sinA + dy * cosA;
      if (u < minU) minU = u;
      if (u > maxU) maxU = u;
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }

    final stepX = width + spacingMeters;
    final stepY = height + rowSpacingMeters;
    final fineStepU = math.min(0.12, width * 0.12).clamp(0.05, 0.20);

    List<PlacedModule> bestForAngle = [];
    const phases = [0.0, 0.25, 0.50, 0.75];

    for (final vPhase in phases) {
      final List<PlacedModule> current = [];
      int moduleCounter = 1;
      int rowCounter = 1;

      final startV = minV + height * 0.5 + setbackMeters + (vPhase * stepY);
      for (double v = startV; v <= maxV - height * 0.3; v += stepY) {
        final String rowId =
            'auto_row_${rowCounter}_${DateTime.now().microsecondsSinceEpoch}';
        bool placedInRow = false;

        double u = minU + width * 0.5;
        final double limitU = maxU - width * 0.3;

        while (u <= limitU) {
          final rotX = u * cosA - v * sinA;
          final rotY = u * sinA + v * cosA;
          final worldCenter = RoofPoint(centroid.x + rotX, centroid.y + rotY);

          final candidate = PlacedModule(
            id: 'mod_$moduleCounter',
            rowId: rowId,
            center: worldCenter,
            widthMeters: width,
            heightMeters: height,
            rotationRadians: rotation,
            watts: moduleSpec.watts,
            isExcluded: false,
          );

          if (RoofGeometryService.isModuleFullyInsideRoof(
            module: candidate,
            roof: roof,
            setbackMeters: setbackMeters,
          )) {
            current.add(candidate);
            moduleCounter++;
            placedInRow = true;
            u += stepX; // Avança exatamente 1 placa + folga
          } else {
            u += fineStepU; // Desliza fino até encostar na borda inclinada do triângulo
          }
        }

        if (placedInRow) {
          rowCounter++;
        }
      }

      if (current.length > bestForAngle.length) {
        bestForAngle = current;
      }
    }

    return bestForAngle;
  }

  /// Calcula a potência de pico total dos módulos ativos em kWp
  static double calculateTotalKwp(List<PlacedModule> modules, SolarModuleSpec spec) {
    final activeCount = modules.where((m) => !m.isExcluded).length;
    return (activeCount * spec.watts) / 1000.0;
  }

  /// Estima a geração de energia mensal média em kWh (média Brasil: ~125 a 135 kWh/mês por kWp)
  static double estimateMonthlyGenerationKwh(double kwp) {
    return kwp * 128.0;
  }

  /// Encontra se o clique do usuário acertou alguma placa existente para alternar exclusão
  static PlacedModule? findModuleAtPoint(RoofPoint clickPoint, List<PlacedModule> modules) {
    for (final mod in modules.reversed) {
      final corners = mod.getCorners();
      if (RoofGeometryService.isPointInsidePolygon(clickPoint, corners)) {
        return mod;
      }
    }
    return null;
  }
}
