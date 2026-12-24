import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Resultado da checagem de suporte a realidade aumentada no aparelho.
class RoofArSupport {
  final bool supported;
  final bool lidar;
  final String platform;
  final String reason;

  const RoofArSupport({
    required this.supported,
    required this.lidar,
    required this.platform,
    required this.reason,
  });

  static const unsupportedWeb = RoofArSupport(
    supported: false,
    lidar: false,
    platform: 'web',
    reason: 'O escaneamento em realidade aumentada só funciona no app do celular.',
  );
}

/// Uma água (face) marcada no escaneamento: cantos em metros no mundo AR
/// (eixo Y para cima).
class RoofArFace {
  final List<List<double>> points;

  /// Cantos marcados sem leitura da superfície (distância aproximada).
  final int approxPoints;
  const RoofArFace(this.points, {this.approxPoints = 0});
}

class RoofArScanResult {
  final String platform;
  final bool lidar;
  final bool depth;
  final List<RoofArFace> faces;

  /// Total de cantos aproximados nas águas fechadas.
  final int approxPoints;

  const RoofArScanResult({
    required this.platform,
    required this.lidar,
    required this.depth,
    required this.faces,
    this.approxPoints = 0,
  });

  factory RoofArScanResult.fromJson(Map<String, dynamic> map) {
    final faces = <RoofArFace>[];
    for (final f in (map['faces'] as List? ?? const [])) {
      final pts = <List<double>>[];
      for (final p in ((f as Map)['points'] as List? ?? const [])) {
        final l = (p as List).map((e) => (e as num).toDouble()).toList();
        if (l.length == 3) pts.add(l);
      }
      if (pts.length >= 3) {
        faces.add(RoofArFace(pts,
            approxPoints: (f['approx'] as num?)?.toInt() ?? 0));
      }
    }
    return RoofArScanResult(
      platform: map['platform']?.toString() ?? '',
      lidar: map['lidar'] == true,
      depth: map['depth'] == true,
      faces: faces,
      approxPoints: (map['approxPoints'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Acesso à tela nativa de escaneamento (ARCore / ARKit).
class TaosRoofAr {
  static const MethodChannel _channel = MethodChannel('taos_roof_ar');

  static bool get isPlatformAvailable =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<RoofArSupport> checkSupport() async {
    if (!isPlatformAvailable) return RoofArSupport.unsupportedWeb;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('checkSupport');
      return RoofArSupport(
        supported: res?['supported'] == true,
        lidar: res?['lidar'] == true,
        platform: res?['platform']?.toString() ?? '',
        reason: res?['reason']?.toString() ?? '',
      );
    } on MissingPluginException {
      return RoofArSupport.unsupportedWeb;
    }
  }

  /// Abre a câmera. Devolve null se a pessoa cancelar.
  /// Lança [PlatformException] em caso de erro.
  static Future<RoofArScanResult?> startScan() async {
    final json = await _channel.invokeMethod<String>('startScan');
    if (json == null || json.isEmpty) return null;
    return RoofArScanResult.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }
}
