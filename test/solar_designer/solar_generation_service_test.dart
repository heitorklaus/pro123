import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavis/solar_designer/domain/models/solar_designer_models.dart';
import 'package:mavis/solar_designer/domain/services/brazil_solar_irradiation_service.dart';
import 'package:mavis/solar_designer/domain/services/solar_generation_service.dart';

const _cuiaba = -15.6;

List<RoofPoint> _rect(double x, double y, double w, double h) => [
      RoofPoint(x, y),
      RoofPoint(x + w, y),
      RoofPoint(x + w, y + h),
      RoofPoint(x, y + h),
    ];

/// Água de 6 x 4 m com 6 placas. [fallDegrees]: 0 = direita, -90 = para cima.
RoofSection _water(String id, double x, double y, {double? fallDegrees}) =>
    RoofSection(
      id: id,
      name: id,
      vertices: _rect(x, y, 6, 4),
      isClosed: true,
      moduleSpec: _spec,
      rotationDegrees: ((fallDegrees ?? 0) + 90) % 360,
      tiltDegrees: 18,
      isAiGenerated: fallDegrees != null,
      modules: [
        for (int i = 0; i < 6; i++)
          PlacedModule(
            // IDs repetidos entre águas, como acontece ao duplicar.
            id: 'm$i',
            center: RoofPoint(x + 1 + (i % 3) * 2, y + 1 + (i ~/ 3) * 2),
            widthMeters: 1,
            heightMeters: 1.5,
            watts: 615,
          ),
      ],
    );

const _spec = SolarModuleSpec(
  id: 'teste',
  modelName: 'Teste 615W',
  watts: 615,
  widthMeters: 1,
  heightMeters: 1.5,
);

RoofSection _building(double x, double y) => RoofSection(
      id: 'predio',
      name: 'Edificação 1',
      vertices: _rect(x, y, 15, 15),
      isClosed: true,
      modules: const [],
      moduleSpec: _spec,
      baseHeightMeters: 45,
      isBuildingObstacle: true,
    );

SolarGenerationEstimate _estimate(
  List<RoofSection> sections, {
  double northDegrees = 0,
  List<DroneRoofArrow> arrows = const [],
}) =>
    SolarGenerationService.estimate(
      sections: sections,
      arrows: arrows,
      dailyHsp: 5,
      latitude: _cuiaba,
      northRotationRadians: northDegrees * math.pi / 180,
      uf: 'MT',
    );

void main() {
  test('sem sombra e sem queda conhecida mantém a fórmula base', () {
    final water = _water('a', 0, 0);
    final result = _estimate([water]);
    expect(result.monthlyKwh, closeTo(5 * water.totalKwp * 30 * 0.75, 1e-6));
    expect(result.shadingFactor, 1);
    expect(result.sectionsWithoutFall, 1);
  });

  test('colocar o prédio reduz a geração, mesmo sem seta de queda', () {
    final water = _water('a', 0, 0);
    final open = _estimate([water]);
    final shaded = _estimate([water, _building(-20, -5)]);
    expect(shaded.monthlyKwh, lessThan(open.monthlyKwh * 0.95));
    expect(shaded.unshadedMonthlyKwh, closeTo(open.monthlyKwh, 1e-6));
  });

  test('girar o Norte muda a sombra: prédio ao norte pesa mais que ao sul', () {
    final sections = [_water('a', 0, 0), _building(-5, -20)];
    final buildingNorth = _estimate(sections);
    final buildingSouth = _estimate(sections, northDegrees: 180);
    expect(buildingNorth.monthlyKwh, lessThan(buildingSouth.monthlyKwh));
  });

  test('girar o Norte muda a geração pela queda da água da I.A.', () {
    final sections = [_water('a', 0, 0, fallDegrees: -90)];
    final results = [
      for (final n in [0.0, 10.0, 45.0, 90.0, 180.0])
        _estimate(sections, northDegrees: n).monthlyKwh,
    ];
    for (int i = 1; i < results.length; i++) {
      expect(results[i], lessThan(results[i - 1]));
    }
    expect(_estimate(sections).orientationFactor, closeTo(1, 1e-6));
    expect(_estimate(sections).sectionsWithoutFall, 0);
  });

  test('a seta do usuário vale mais que a queda da I.A.', () {
    final sections = [_water('a', 0, 0, fallDegrees: -90)];
    final result = _estimate(sections, arrows: const [
      DroneRoofArrow(
        id: 's',
        sectionId: 'a',
        center: RoofPoint(0, 0),
        rotationRadians: math.pi / 2,
      ),
    ]);
    expect(result.orientationFactor, closeTo(0.58, 1e-6));
  });

  test('cada água usa a própria sombra, mesmo com IDs de placa repetidos', () {
    final factors = SolarGenerationService.annualShadingFactors(
      sections: [
        _water('perto', 0, 0),
        _water('longe', 900, 0),
        _building(-20, -5),
      ],
      latitude: _cuiaba,
      northRotationRadians: 0,
    );
    expect(factors['perto'], lessThan(0.95));
    expect(factors['longe'], 1);
  });

  test('fator de orientação mantém os valores de referência', () {
    double f(double a) =>
        BrazilSolarIrradiationService.orientationFactor(a, isTropical: false);
    expect([f(0), f(45), f(90), f(135), f(180)], [1.0, 0.95, 0.82, 0.70, 0.58]);
  });

  test('CEP e endereço da busca levam ao estado certo', () {
    const address = 'Avenida Antártica, Santa Rosa, Cuiabá, Mato Grosso, '
        'Região Centro-Oeste, 78040-000, Brasil';
    expect(BrazilSolarIrradiationService.extractCep('78040000'), '78040000');
    expect(BrazilSolarIrradiationService.extractCep(address), '78040-000');
    expect(BrazilSolarIrradiationService.extractUfFromAddress(address), 'MT');
    expect(
        BrazilSolarIrradiationService.extractUfFromAddress(
            'Campo Grande, Mato Grosso do Sul, Brasil'),
        'MS');
    expect(BrazilSolarIrradiationService.extractUfFromAddress('Rua X, 10'),
        isNull);
  });
}
