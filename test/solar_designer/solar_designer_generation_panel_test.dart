import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavis/solar_designer/domain/models/roof_study_model.dart';
import 'package:mavis/solar_designer/domain/models/solar_designer_models.dart';
import 'package:mavis/solar_designer/presentation/solar_roof_designer_dialog.dart';
import 'package:mavis/solar_designer/presentation/widgets/satellite_roof_canvas.dart';

const _spec = SolarModuleSpec(
  id: 'teste',
  modelName: 'Teste 615W',
  watts: 615,
  widthMeters: 1,
  heightMeters: 1.5,
);

List<RoofPoint> _rect(double x, double y, double w, double h) => [
      RoofPoint(x, y),
      RoofPoint(x + w, y),
      RoofPoint(x + w, y + h),
      RoofPoint(x, y + h),
    ];

/// Água da I.A. com 56 placas e queda para o topo da tela.
final _water = RoofSection(
  id: 'agua',
  name: 'Água 1 (I.A.)',
  vertices: _rect(0, 0, 14, 8),
  isClosed: true,
  moduleSpec: _spec,
  isAiGenerated: true,
  aiGroupId: 'g',
  tiltDegrees: 18,
  modules: [
    for (int i = 0; i < 56; i++)
      PlacedModule(
        id: 'm$i',
        center: RoofPoint(0.5 + i % 14, 1 + (i ~/ 14) * 1.8),
        widthMeters: 1,
        heightMeters: 1.5,
        watts: 615,
      ),
  ],
);

final _building = RoofSection(
  id: 'predio',
  name: 'Edificação 1',
  vertices: _rect(-25, -5, 15, 20),
  isClosed: true,
  modules: const [],
  moduleSpec: _spec,
  baseHeightMeters: 45,
  isBuildingObstacle: true,
);

RoofStudyModel _study(List<RoofSection> sections) => RoofStudyModel(
      id: 'e1',
      name: 'Estudo',
      latitude: -15.6,
      longitude: -56.1,
      formattedAddress: 'Cuiabá, Mato Grosso, Brasil',
      sections: sections,
      mapsSections: sections,
      northCompass: const DroneNorthCompass(center: RoofPoint(0, 0)),
      mapsNorthCompass: const DroneNorthCompass(center: RoofPoint(0, 0)),
      stateUf: 'MT',
      region: 'Centro-Oeste',
      dailyHsp: 5,
      totalModulesCount: 56,
      totalKwp: 34.44,
      estimatedMonthlyKwh: 0,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> open(WidgetTester tester, List<RoofSection> sections) async {
    tester.view.physicalSize = const Size(1600, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: SolarRoofDesignerDialog(
          key: UniqueKey(), initialStudy: _study(sections)),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  double panelKwh(WidgetTester tester) {
    final row = find.ancestor(of: find.text('kWh / mês'), matching: find.byType(Row));
    final texts = tester.widgetList<Text>(
        find.descendant(of: row.first, matching: find.byType(Text)));
    return double.parse(texts.first.data!);
  }

  testWidgets('painel recalcula com o prédio e com o giro do Norte',
      (tester) async {
    // A fonte padrão dos testes é mais larga que a real e estoura linhas.
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('overflowed')) {
        onError?.call(details);
      }
    };
    addTearDown(() => FlutterError.onError = onError);

    await open(tester, [_water]);
    final open_ = panelKwh(tester);
    expect(open_, closeTo(3875, 1));
    expect(find.textContaining('Sombra: -'), findsNothing);

    await open(tester, [_water, _building]);
    final shaded = panelKwh(tester);
    expect(shaded, lessThan(open_ * 0.97));
    expect(find.textContaining('Sombra: -'), findsOneWidget);

    // Gira o Norte pela mesma chamada que o arraste da bússola usa.
    final canvas =
        tester.widget<SatelliteRoofCanvas>(find.byType(SatelliteRoofCanvas));
    final watch = Stopwatch()..start();
    canvas.onUpdateDroneCompass!(const DroneNorthCompass(
        center: RoofPoint(0, 0), rotationRadians: math.pi));
    await tester.pump();
    final rotated = panelKwh(tester);
    debugPrint('kWh: $open_ | prédio: $shaded | Norte 180°: $rotated | '
        'quadro com recálculo: ${watch.elapsedMilliseconds} ms');
    expect(rotated, lessThan(shaded * 0.8));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    FlutterError.onError = onError;
  });
}
