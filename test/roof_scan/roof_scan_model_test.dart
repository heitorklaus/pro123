import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavis/roof_scan/domain/models/roof_scan_model.dart';

void main() {
  // Água de 10 m de beiral x 5 m de comprimento, inclinada 30°, caindo para o sul (+z).
  final c = math.cos(30 * math.pi / 180);
  final s = math.sin(30 * math.pi / 180);
  final pts = <List<double>>[
    [0, 5 * s, 0],
    [10, 5 * s, 0],
    [10, 0, 5 * c],
    [0, 0, 5 * c],
  ];

  test('converte cantos 3D do AR em água com inclinação e caimento', () {
    final f = RoofFace.fromAr3d(id: 'a', name: 'Água 1', pts: pts);
    expect(f.pitchDeg, closeTo(30, 0.2));
    expect(f.azimuthDeg, closeTo(180, 1));
    expect(f.realArea, closeTo(50, 0.1));
    expect(f.planArea, closeTo(50 * c, 0.1));
    expect(f.realEdgeLength(0), closeTo(10, 0.01)); // beiral
    expect(f.realEdgeLength(1), closeTo(5, 0.01)); // ao longo do caimento
  });

  test('editar o lado real move o canto seguinte', () {
    final f = RoofFace.fromAr3d(id: 'a', name: 'Água 1', pts: pts)
        .withRealEdgeLength(1, 6);
    expect(f.realEdgeLength(1), closeTo(6, 0.01));
  });

  test('retângulo manual guarda as medidas reais', () {
    final f = RoofFace.rectangle(
        id: 'r', name: 'R', width: 8, depth: 4, pitchDeg: 20, azimuthDeg: 0);
    expect(f.realEdgeLength(0), closeTo(8, 0.01));
    expect(f.realEdgeLength(1), closeTo(4, 0.01));
    expect(f.realArea, closeTo(32, 0.05));
  });
}
