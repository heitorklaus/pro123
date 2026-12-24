import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavis/roof_scan/data/repositories/roof_scan_repository.dart';
import 'package:mavis/roof_scan/data/services/drone_photo_service.dart';
import 'package:mavis/roof_scan/data/services/roof_photo_ai_service.dart';

void main() {
  test('lê altura, inclinação e direção do XMP da DJI', () {
    final xmp = '<x:xmpmeta drone-dji:RelativeAltitude="+40.10" '
        'drone-dji:GimbalPitchDegree="-90.0" drone-dji:GimbalYawDegree="+12.5"/>';
    final bytes = Uint8List.fromList([0xFF, 0xD8, ...latin1.encode(xmp), 0xFF, 0xD9]);
    final m = DronePhotoService.readMetadata(bytes);
    expect(m.relativeAltitude, closeTo(40.1, 1e-9));
    expect(m.gimbalPitch, -90);
    expect(m.gimbalYaw, 12.5);
    expect(m.isNadir, isTrue);
  });

  test('escala (GSD) de um drone a 40 m com lente 24 mm', () {
    // Foto 4032x3024 reduzida para 1600x1200; telhado a 4 m: câmera 36 m acima.
    final p = PreparedDronePhoto(
      jpeg: Uint8List(0),
      width: 1600,
      height: 1200,
      originalLongSide: 4032,
      meta: const DronePhotoMetadata(relativeAltitude: 40, focal35mm: 24),
    );
    final mpp = p.metersPerPixel(roofHeight: 4)!;
    // Lado maior coberto = 36 × 34,6 / 24 ≈ 51,9 m.
    expect(mpp * 1600, closeTo(36 * 43.27 * 0.8 / 24, 0.01));
  });

  test('lê o JSON da IA e converte em metros com o norte do drone', () {
    final ai = RoofPhotoAiService.parseResponse('''```json
{"roofType":"Cerâmica","faces":[
 {"name":"Água 1","points":[{"x":0,"y":0},{"x":500,"y":0},{"x":500,"y":500},{"x":0,"y":500}],"downslopeDeg":180,"pitchDeg":17},
 {"name":"Laje","points":[[500,0],[1000,0],[1000,500]],"downslopeDeg":null}
],"obstacles":["Caixa d'água"]}
```''');
    expect(ai.faces.length, 2);
    final faces = RoofScanRepository.facesFromAiPhoto(ai,
        widthPx: 1000, heightPx: 800, metersPerPixel: 0.02, yawDeg: 90);
    expect(faces[0].planArea, closeTo(10 * 8, 1e-6));
    expect(faces[0].azimuthDeg, 270); // alto da foto aponta para o leste; descer para baixo = oeste
    expect(faces[0].pitchDeg, 17);
    expect(faces[1].pitchDeg, 0);
  });
}
