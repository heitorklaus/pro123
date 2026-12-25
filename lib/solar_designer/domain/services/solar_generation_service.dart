import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/solar_designer_models.dart';
import 'brazil_solar_irradiation_service.dart';
import 'solar_shading_engine.dart';

/// Geração mensal estimada, já com orientação (Norte x queda) e sombra.
class SolarGenerationEstimate {
  final double monthlyKwh;

  /// Geração com a mesma orientação, mas sem nenhuma sombra.
  final double unshadedMonthlyKwh;

  /// Fator médio de orientação, ponderado pela potência (1.0 = melhor caso).
  final double orientationFactor;

  /// Fração média de sol nas placas ao longo do ano (1.0 = sem sombra).
  final double shadingFactor;

  /// Quantas águas com placas ainda não têm queda conhecida.
  final int sectionsWithoutFall;

  /// Fator de sombra de cada água, por ID.
  final Map<String, double> sectionShadingFactors;

  const SolarGenerationEstimate({
    required this.monthlyKwh,
    required this.unshadedMonthlyKwh,
    required this.orientationFactor,
    required this.shadingFactor,
    required this.sectionsWithoutFall,
    required this.sectionShadingFactors,
  });

  double get shadingLossPercentage => (1.0 - shadingFactor) * 100.0;
  double get totalFactor => orientationFactor * shadingFactor;
}

class SolarGenerationService {
  /// Equinócios e solstícios: a geração mensal é uma média do ano e não deve
  /// mudar com o dia que está sendo simulado na tela.
  static const List<int> _sampleDays = [80, 172, 264, 355];

  /// Direção da queda na tela (0 = direita, pi/2 = para baixo).
  /// A seta do usuário vale primeiro; nas águas da I.A. a queda já é conhecida,
  /// pois as placas são giradas 90° em relação a ela. Fora isso, retorna null.
  static double? fallAngleRadians(
    RoofSection section,
    List<DroneRoofArrow> arrows,
  ) {
    for (final arrow in arrows) {
      if (arrow.sectionId == section.id) return arrow.rotationRadians;
    }
    if (section.isAiGenerated && section.tiltDegrees > 3.0) {
      return (section.rotationDegrees - 90.0) * math.pi / 180.0;
    }
    return null;
  }

  /// Fração média anual de sol nas placas de cada água, por ID da água.
  static Map<String, double> annualShadingFactors({
    required List<RoofSection> sections,
    required double latitude,
    required double northRotationRadians,
  }) {
    final receivers = <RoofSection, List<PlacedModule>>{};
    for (final section in sections) {
      if (section.isBuildingObstacle) continue;
      final active = section.modules.where((m) => !m.isExcluded).toList();
      if (active.isNotEmpty) receivers[section] = active;
    }

    final factors = <String, double>{};
    receivers.forEach((receiver, modules) {
      final casters = sections
          .where((s) =>
              !identical(s, receiver) &&
              s.vertices.length >= 3 &&
              s.peakHeightMeters - receiver.baseHeightMeters > 0.20)
          .toList();
      if (casters.isEmpty) {
        factors[receiver.id] = 1.0;
        return;
      }

      final points = [
        for (final m in modules) [m.center, m.center, ...m.getCorners()],
      ];
      double ideal = 0.0;
      double actual = 0.0;

      for (final day in _sampleDays) {
        for (double hour = 6.0; hour <= 18.0; hour += 0.5) {
          final sun = SolarShadingEngine.calculateSunPosition(
            hourOfDay: hour,
            latitude: latitude,
            dayOfYear: day,
          );
          if (!sun.isSunUp || sun.elevationDegrees <= 2.0) continue;

          final shadows = <RoofPolygon>[];
          for (final caster in casters) {
            final polygon = SolarShadingEngine.projectShadowPolygon(
              casterVertices: caster.vertices,
              deltaHeightMeters:
                  caster.peakHeightMeters - receiver.baseHeightMeters,
              sun: sun,
              northRotationRadians: northRotationRadians,
            );
            if (polygon.length >= 3) shadows.add(RoofPolygon(vertices: polygon));
          }

          double sunnyModules = 0.0;
          for (final modulePoints in points) {
            final shaded = modulePoints
                .where((p) => shadows.any((s) => s.containsPoint(p)))
                .length;
            sunnyModules += 1.0 - shaded / modulePoints.length;
          }

          final weight = math.sin(sun.elevationDegrees * math.pi / 180.0);
          ideal += weight;
          actual += weight * sunnyModules / modules.length;
        }
      }
      factors[receiver.id] =
          ideal > 0 ? (actual / ideal).clamp(0.0, 1.0).toDouble() : 1.0;
    });
    return factors;
  }

  static SolarGenerationEstimate estimate({
    required List<RoofSection> sections,
    required List<DroneRoofArrow> arrows,
    required double dailyHsp,
    required double latitude,
    required double northRotationRadians,
    String? uf,
    String? cep,
  }) {
    final shading = annualShadingFactors(
      sections: sections,
      latitude: latitude,
      northRotationRadians: northRotationRadians,
    );
    final north = Offset(
      math.sin(northRotationRadians),
      -math.cos(northRotationRadians),
    );

    double total = 0.0;
    double unshaded = 0.0;
    double ideal = 0.0;
    int withoutFall = 0;

    for (final section in sections) {
      final shadingFactor = shading[section.id];
      if (shadingFactor == null || section.isBuildingObstacle) continue;

      final fall = fallAngleRadians(section, arrows);
      double orientation = 1.0;
      if (fall == null) {
        withoutFall++;
      } else {
        orientation =
            BrazilSolarIrradiationService.evaluateOrientationFromVectors(
          roofArrowDir: Offset(math.cos(fall), math.sin(fall)),
          northNeedleDir: north,
          uf: uf,
          cep: cep,
        ).efficiencyFactor;
      }

      final base = BrazilSolarIrradiationService.calculateMonthlyGenerationKwh(
        dailyHsp: dailyHsp,
        totalKwp: section.totalKwp,
      );
      ideal += base;
      unshaded += base * orientation;
      total += base * orientation * shadingFactor;
    }

    return SolarGenerationEstimate(
      monthlyKwh: total,
      unshadedMonthlyKwh: unshaded,
      orientationFactor: ideal > 0 ? unshaded / ideal : 1.0,
      shadingFactor: unshaded > 0 ? total / unshaded : 1.0,
      sectionsWithoutFall: withoutFall,
      sectionShadingFactors: shading,
    );
  }
}
