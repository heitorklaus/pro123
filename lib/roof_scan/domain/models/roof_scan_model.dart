import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Uma água (face) do telhado.
///
/// O desenho é uma PLANTA (vista de cima, em metros): X para a direita (leste),
/// Y para baixo (sul); o alto do desenho é o norte. As medidas mostradas são as
/// REAIS, na água inclinada, calculadas a partir da planta + inclinação + orientação.
class RoofFace {
  final String id;
  final String name;
  final List<Offset> points;

  /// Inclinação da água em graus (0 = plana).
  final double pitchDeg;

  /// Para onde a água "desce" (caimento), em graus: 0 = N, 90 = L, 180 = S, 270 = O.
  final double azimuthDeg;

  /// Cantos 3D originais do escaneamento (metros, Y para cima). Vazio se manual.
  final List<List<double>> rawPoints3d;

  const RoofFace({
    required this.id,
    required this.name,
    required this.points,
    this.pitchDeg = 0,
    this.azimuthDeg = 0,
    this.rawPoints3d = const [],
  });

  RoofFace copyWith({
    String? name,
    List<Offset>? points,
    double? pitchDeg,
    double? azimuthDeg,
  }) =>
      RoofFace(
        id: id,
        name: name ?? this.name,
        points: points ?? this.points,
        pitchDeg: pitchDeg ?? this.pitchDeg,
        azimuthDeg: azimuthDeg ?? this.azimuthDeg,
        rawPoints3d: rawPoints3d,
      );

  double get _cosPitch => math.cos(pitchDeg.clamp(0, 85) * math.pi / 180);

  /// Direção do caimento na planta (vetor unitário).
  Offset get downslope {
    final a = azimuthDeg * math.pi / 180;
    return Offset(math.sin(a), -math.cos(a));
  }

  double get planArea {
    double sum = 0;
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      sum += a.dx * b.dy - b.dx * a.dy;
    }
    return sum.abs() / 2;
  }

  /// Área real da água inclinada.
  double get realArea => planArea / _cosPitch;

  double planEdgeLength(int i) =>
      (points[(i + 1) % points.length] - points[i]).distance;

  /// Fator real/planta para um lado nessa direção.
  double _stretch(Offset dirUnit) {
    final u = downslope;
    final along = dirUnit.dx * u.dx + dirUnit.dy * u.dy;
    final across = dirUnit.dx * -u.dy + dirUnit.dy * u.dx;
    return math.sqrt(math.pow(along / _cosPitch, 2) + across * across);
  }

  double realEdgeLength(int i) {
    final d = points[(i + 1) % points.length] - points[i];
    final len = d.distance;
    if (len < 1e-9) return 0;
    return len * _stretch(d / len);
  }

  /// Muda o comprimento REAL do lado i movendo o canto seguinte na mesma direção.
  RoofFace withRealEdgeLength(int i, double meters) {
    final a = points[i];
    final j = (i + 1) % points.length;
    final d = points[j] - a;
    final len = d.distance;
    if (len < 1e-9 || meters <= 0) return this;
    final dir = d / len;
    final planLen = meters / _stretch(dir);
    final pts = List<Offset>.from(points);
    pts[j] = a + dir * planLen;
    return copyWith(points: pts);
  }

  Offset get centroid {
    if (points.isEmpty) return Offset.zero;
    var s = Offset.zero;
    for (final p in points) {
      s += p;
    }
    return s / points.length.toDouble();
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'points': points.map((p) => {'x': p.dx, 'y': p.dy}).toList(),
        'pitchDeg': pitchDeg,
        'azimuthDeg': azimuthDeg,
        'rawPoints3d': rawPoints3d
            .map((p) => {'x': p[0], 'y': p[1], 'z': p[2]})
            .toList(),
        'planArea': planArea,
        'realArea': realArea,
      };

  factory RoofFace.fromMap(Map<String, dynamic> map) {
    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return RoofFace(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Água',
      points: ((map['points'] as List?) ?? const [])
          .map((e) => Offset(n((e as Map)['x']), n(e['y'])))
          .toList(),
      pitchDeg: n(map['pitchDeg']),
      azimuthDeg: n(map['azimuthDeg']),
      rawPoints3d: ((map['rawPoints3d'] as List?) ?? const [])
          .map((e) => [n((e as Map)['x']), n(e['y']), n(e['z'])])
          .toList(),
    );
  }

  /// Retângulo manual (largura x profundidade REAIS na água).
  factory RoofFace.rectangle({
    required String id,
    required String name,
    required double width,
    required double depth,
    double pitchDeg = 0,
    double azimuthDeg = 180,
    Offset origin = Offset.zero,
  }) {
    // A profundidade fica no sentido do caimento; na planta ela encolhe pelo cosseno.
    final planDepth = depth * math.cos(pitchDeg.clamp(0, 85) * math.pi / 180);
    final a = azimuthDeg * math.pi / 180;
    final u = Offset(math.sin(a), -math.cos(a)); // caimento
    final v = Offset(-u.dy, u.dx); // ao longo do beiral
    final p0 = origin;
    final p1 = p0 + v * width;
    final p2 = p1 + u * planDepth;
    final p3 = p0 + u * planDepth;
    return RoofFace(
      id: id,
      name: name,
      points: [p0, p1, p2, p3],
      pitchDeg: pitchDeg,
      azimuthDeg: azimuthDeg,
    );
  }

  /// Converte os cantos 3D do AR (Y para cima) numa água em planta.
  factory RoofFace.fromAr3d({
    required String id,
    required String name,
    required List<List<double>> pts,
  }) {
    // Normal pelo método de Newell.
    double nx = 0, ny = 0, nz = 0;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % pts.length];
      nx += (a[1] - b[1]) * (a[2] + b[2]);
      ny += (a[2] - b[2]) * (a[0] + b[0]);
      nz += (a[0] - b[0]) * (a[1] + b[1]);
    }
    final len = math.sqrt(nx * nx + ny * ny + nz * nz);
    double pitch = 0, az = 180;
    if (len > 1e-9) {
      nx /= len;
      ny /= len;
      nz /= len;
      if (ny < 0) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      pitch = math.acos(ny.clamp(-1.0, 1.0)) * 180 / math.pi;
      // Planta: X = x do AR, Y = z do AR (z aponta para quem começou o escaneamento).
      if (math.sqrt(nx * nx + nz * nz) > 1e-3) {
        az = (math.atan2(nx, -nz) * 180 / math.pi + 360) % 360;
      }
    }
    if (pitch > 75) pitch = 75; // parede ou erro de mira: deixa editável
    return RoofFace(
      id: id,
      name: name,
      points: pts.map((p) => Offset(p[0], p[2])).toList(),
      pitchDeg: double.parse(pitch.toStringAsFixed(1)),
      azimuthDeg: double.parse(az.toStringAsFixed(0)),
      rawPoints3d: pts,
    );
  }
}

/// Escaneamento de telhado salvo em `roof_scans`.
class RoofScanModel {
  final String id;
  final String companyId;
  final String createdByUserId;
  final String createdByName;
  final String title;
  final String? clientId;
  final String clientName;
  final String? proposalId;
  final String proposalTitle;
  final List<RoofFace> faces;

  /// arcore | arkit | arkit_lidar | drone_photo | manual
  final String source;
  final String notes;

  /// Área útil considerada para módulos (0 a 1).
  final double usableRatio;

  /// Área de um módulo em m² (ex.: 2,28 x 1,13 ≈ 2,58).
  final double moduleAreaM2;

  /// Foto de drone de fundo (o canto de cima à esquerda fica em (0, 0) na planta).
  final double? photoMetersPerPixel;
  final int photoWidthPx;
  final int photoHeightPx;
  final DateTime createdAt;
  final DateTime updatedAt;

  const RoofScanModel({
    required this.id,
    required this.companyId,
    required this.createdByUserId,
    required this.createdByName,
    required this.title,
    this.clientId,
    this.clientName = '',
    this.proposalId,
    this.proposalTitle = '',
    this.faces = const [],
    this.source = 'manual',
    this.notes = '',
    this.usableRatio = 0.8,
    this.moduleAreaM2 = 2.58,
    this.photoMetersPerPixel,
    this.photoWidthPx = 0,
    this.photoHeightPx = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get hasPhoto =>
      photoMetersPerPixel != null && photoWidthPx > 0 && photoHeightPx > 0;

  double get totalRealArea => faces.fold(0.0, (s, f) => s + f.realArea);
  double get totalPlanArea => faces.fold(0.0, (s, f) => s + f.planArea);

  int get estimatedModules => moduleAreaM2 <= 0
      ? 0
      : (totalRealArea * usableRatio / moduleAreaM2).floor();

  String get sourceLabel {
    switch (source) {
      case 'arkit_lidar':
        return 'iPhone com LiDAR';
      case 'arkit':
        return 'iPhone (ARKit)';
      case 'arcore':
        return 'Android (ARCore)';
      case 'drone_photo':
        return 'Foto de drone + IA';
      default:
        return 'Desenho manual';
    }
  }

  RoofScanModel copyWith({
    String? id,
    String? title,
    String? clientId,
    String? clientName,
    String? proposalId,
    String? proposalTitle,
    bool clearClient = false,
    bool clearProposal = false,
    List<RoofFace>? faces,
    String? source,
    String? notes,
    double? usableRatio,
    double? moduleAreaM2,
    double? photoMetersPerPixel,
    int? photoWidthPx,
    int? photoHeightPx,
    DateTime? updatedAt,
  }) =>
      RoofScanModel(
        id: id ?? this.id,
        companyId: companyId,
        createdByUserId: createdByUserId,
        createdByName: createdByName,
        title: title ?? this.title,
        clientId: clearClient ? null : (clientId ?? this.clientId),
        clientName: clearClient ? '' : (clientName ?? this.clientName),
        proposalId: clearProposal ? null : (proposalId ?? this.proposalId),
        proposalTitle:
            clearProposal ? '' : (proposalTitle ?? this.proposalTitle),
        faces: faces ?? this.faces,
        source: source ?? this.source,
        notes: notes ?? this.notes,
        usableRatio: usableRatio ?? this.usableRatio,
        moduleAreaM2: moduleAreaM2 ?? this.moduleAreaM2,
        photoMetersPerPixel: photoMetersPerPixel ?? this.photoMetersPerPixel,
        photoWidthPx: photoWidthPx ?? this.photoWidthPx,
        photoHeightPx: photoHeightPx ?? this.photoHeightPx,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  /// Multiplica todas as medidas por [k] (calibração de escala).
  RoofScanModel scaled(double k) => copyWith(
        faces: faces
            .map((f) => f.copyWith(points: f.points.map((p) => p * k).toList()))
            .toList(),
        photoMetersPerPixel:
            photoMetersPerPixel == null ? null : photoMetersPerPixel! * k,
      );

  Map<String, dynamic> toMap() => {
        'companyId': companyId,
        'createdByUserId': createdByUserId,
        'createdByName': createdByName,
        'title': title,
        'clientId': clientId,
        'clientName': clientName,
        'proposalId': proposalId,
        'proposalTitle': proposalTitle,
        'faces': faces.map((f) => f.toMap()).toList(),
        'source': source,
        'notes': notes,
        'usableRatio': usableRatio,
        'moduleAreaM2': moduleAreaM2,
        'totalRealArea': totalRealArea,
        'totalPlanArea': totalPlanArea,
        'estimatedModules': estimatedModules,
        'photoMetersPerPixel': photoMetersPerPixel,
        'photoWidthPx': photoWidthPx,
        'photoHeightPx': photoHeightPx,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  factory RoofScanModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime date(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    return RoofScanModel(
      id: id,
      companyId: map['companyId']?.toString() ?? '',
      createdByUserId: map['createdByUserId']?.toString() ?? '',
      createdByName: map['createdByName']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Telhado',
      clientId: map['clientId']?.toString(),
      clientName: map['clientName']?.toString() ?? '',
      proposalId: map['proposalId']?.toString(),
      proposalTitle: map['proposalTitle']?.toString() ?? '',
      faces: ((map['faces'] as List?) ?? const [])
          .map((e) => RoofFace.fromMap(Map<String, dynamic>.from(e as Map)))
          .where((f) => f.points.length >= 3)
          .toList(),
      source: map['source']?.toString() ?? 'manual',
      notes: map['notes']?.toString() ?? '',
      usableRatio: (map['usableRatio'] as num?)?.toDouble() ?? 0.8,
      moduleAreaM2: (map['moduleAreaM2'] as num?)?.toDouble() ?? 2.58,
      photoMetersPerPixel: (map['photoMetersPerPixel'] as num?)?.toDouble(),
      photoWidthPx: (map['photoWidthPx'] as num?)?.toInt() ?? 0,
      photoHeightPx: (map['photoHeightPx'] as num?)?.toInt() ?? 0,
      createdAt: date(map['createdAt']),
      updatedAt: date(map['updatedAt']),
    );
  }
}

/// Rótulo curto da orientação do caimento.
String azimuthLabel(double deg) {
  const names = ['N', 'NE', 'L', 'SE', 'S', 'SO', 'O', 'NO'];
  final i = (((deg % 360) + 22.5) ~/ 45) % 8;
  return names[i];
}
