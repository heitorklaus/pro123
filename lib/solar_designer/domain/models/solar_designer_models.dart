import 'dart:math' as math;
import 'dart:ui' as ui;

/// Ponto de coordenada métrica ou pixel no espaço 2D do telhado
class RoofPoint {
  final double x;
  final double y;

  const RoofPoint(this.x, this.y);

  RoofPoint translate(double dx, double dy) => RoofPoint(x + dx, y + dy);

  double distanceTo(RoofPoint other) {
    final dx = other.x - x;
    final dy = other.y - y;
    return math.sqrt(dx * dx + dy * dy);
  }

  ui.Offset toOffset() => ui.Offset(x, y);

  factory RoofPoint.fromOffset(ui.Offset offset) => RoofPoint(offset.dx, offset.dy);

  @override
  String toString() => 'RoofPoint(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

/// Orientação física dos módulos fotovoltaicos no telhado
enum ModuleOrientation {
  portrait, // Retrato (Vertical)
  landscape, // Paisagem (Horizontal)
}

extension ModuleOrientationExt on ModuleOrientation {
  String get label => this == ModuleOrientation.portrait ? 'Retrato (Vertical)' : 'Paisagem (Horizontal)';
}

/// Especificação técnica e dimensões físicas do módulo solar
class SolarModuleSpec {
  final String id;
  final String modelName;
  final int watts;
  final double widthMeters;
  final double heightMeters;
  final double weightKg;

  const SolarModuleSpec({
    required this.id,
    required this.modelName,
    required this.watts,
    required this.widthMeters,
    required this.heightMeters,
    this.weightKg = 28.5,
  });

  /// Área superficial ocupada por uma única placa em m²
  double get areaM2 => widthMeters * heightMeters;

  /// Retorna a largura considerando a orientação
  double getWidth(ModuleOrientation orientation) =>
      orientation == ModuleOrientation.portrait ? widthMeters : heightMeters;

  /// Retorna a altura considerando a orientação
  double getHeight(ModuleOrientation orientation) =>
      orientation == ModuleOrientation.portrait ? heightMeters : widthMeters;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SolarModuleSpec &&
          (id == other.id || (watts == other.watts && (widthMeters - other.widthMeters).abs() < 0.01 && (heightMeters - other.heightMeters).abs() < 0.01));

  @override
  int get hashCode => id.hashCode ^ watts.hashCode;

  /// Lista de módulos comerciais padrão mais utilizados no mercado brasileiro
  static const List<SolarModuleSpec> presets = [
    SolarModuleSpec(
      id: 'mod_615w',
      modelName: 'Módulo TopCon 615W N-Type (2.28m × 1.13m)',
      watts: 615,
      widthMeters: 1.134,
      heightMeters: 2.278,
      weightKg: 31.2,
    ),
    SolarModuleSpec(
      id: 'mod_580w',
      modelName: 'Módulo TopCon 580W N-Type (2.28m × 1.13m)',
      watts: 580,
      widthMeters: 1.134,
      heightMeters: 2.278,
      weightKg: 30.5,
    ),
    SolarModuleSpec(
      id: 'mod_550w',
      modelName: 'Módulo Mono PERC 550W (2.28m × 1.13m)',
      watts: 550,
      widthMeters: 1.134,
      heightMeters: 2.279,
      weightKg: 28.6,
    ),
    SolarModuleSpec(
      id: 'mod_450w',
      modelName: 'Módulo Residencial 450W (2.09m × 1.04m)',
      watts: 450,
      widthMeters: 1.038,
      heightMeters: 2.094,
      weightKg: 24.5,
    ),
  ];
}

/// Placa fotovoltaica individual alocada no telhado
class PlacedModule {
  final String id;
  String? rowId; // Identificador da fileira (para permitir exclusão ou seleção em lote da linha)
  final RoofPoint center;
  final double widthMeters;
  final double heightMeters;
  final double rotationRadians;
  final int watts;
  bool isExcluded; // Se o operador clicou para remover (ex: obstrução de chaminé/sombra)

  PlacedModule({
    required this.id,
    this.rowId,
    required this.center,
    required this.widthMeters,
    required this.heightMeters,
    this.rotationRadians = 0.0,
    required this.watts,
    this.isExcluded = false,
  });

  /// Vértices do retângulo da placa em metros relativos
  List<RoofPoint> getCorners() {
    final hw = widthMeters / 2;
    final hh = heightMeters / 2;
    final cosA = math.cos(rotationRadians);
    final sinA = math.sin(rotationRadians);

    final localPoints = [
      [-hw, -hh],
      [hw, -hh],
      [hw, hh],
      [-hw, hh],
    ];

    return localPoints.map((p) {
      final rx = p[0] * cosA - p[1] * sinA;
      final ry = p[0] * sinA + p[1] * cosA;
      return RoofPoint(center.x + rx, center.y + ry);
    }).toList();
  }

  PlacedModule translate(double dxMeters, double dyMeters) {
    return PlacedModule(
      id: id,
      rowId: rowId,
      center: RoofPoint(center.x + dxMeters, center.y + dyMeters),
      widthMeters: widthMeters,
      heightMeters: heightMeters,
      rotationRadians: rotationRadians,
      watts: watts,
      isExcluded: isExcluded,
    );
  }

  PlacedModule copyWith({
    String? id,
    String? rowId,
    RoofPoint? center,
    double? widthMeters,
    double? heightMeters,
    double? rotationRadians,
    int? watts,
    bool? isExcluded,
  }) {
    return PlacedModule(
      id: id ?? this.id,
      rowId: rowId ?? this.rowId,
      center: center ?? this.center,
      widthMeters: widthMeters ?? this.widthMeters,
      heightMeters: heightMeters ?? this.heightMeters,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      watts: watts ?? this.watts,
      isExcluded: isExcluded ?? this.isExcluded,
    );
  }

  /// Verifica se um ponto (em metros) está contido dentro desta placa
  bool containsPoint(RoofPoint point) {
    final corners = getCorners();
    bool inside = false;
    int j = corners.length - 1;
    for (int i = 0; i < corners.length; i++) {
      final vi = corners[i];
      final vj = corners[j];
      if (((vi.y > point.y) != (vj.y > point.y)) &&
          (point.x < (vj.x - vi.x) * (point.y - vi.y) / (vj.y - vi.y) + vi.x)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  /// Rotaciona a placa em torno de um ponto pivô (ex: centróide do arranjo)
  PlacedModule rotateAround(RoofPoint pivot, double angleRadians) {
    final dx = center.x - pivot.x;
    final dy = center.y - pivot.y;
    final cosA = math.cos(angleRadians);
    final sinA = math.sin(angleRadians);
    final newCenterX = pivot.x + dx * cosA - dy * sinA;
    final newCenterY = pivot.y + dx * sinA + dy * cosA;

    return PlacedModule(
      id: id,
      rowId: rowId,
      center: RoofPoint(newCenterX, newCenterY),
      widthMeters: widthMeters,
      heightMeters: heightMeters,
      rotationRadians: (rotationRadians + angleRadians) % (2 * math.pi),
      watts: watts,
      isExcluded: isExcluded,
    );
  }
}

/// Modo da camada visual de fundo
enum BackgroundLayerMode {
  satellite,
  dronePhoto,
}

/// Marcador do Norte personalizado para foto de drone
class DroneNorthCompass {
  final RoofPoint center;
  final double rotationRadians; // 0 rad = aponta para cima (-Y)
  final bool showCardinals; // se exibe N, S, L, O
  final double sizeMeters;

  const DroneNorthCompass({
    required this.center,
    this.rotationRadians = 0.0,
    this.showCardinals = true,
    this.sizeMeters = 3.2,
  });

  DroneNorthCompass copyWith({
    RoofPoint? center,
    double? rotationRadians,
    bool? showCardinals,
    double? sizeMeters,
  }) {
    return DroneNorthCompass(
      center: center ?? this.center,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      showCardinals: showCardinals ?? this.showCardinals,
      sizeMeters: sizeMeters ?? this.sizeMeters,
    );
  }

  Map<String, dynamic> toMap() => {
        'centerX': center.x,
        'centerY': center.y,
        'rotationRadians': rotationRadians,
        'showCardinals': showCardinals,
        'sizeMeters': sizeMeters,
      };

  factory DroneNorthCompass.fromMap(Map<String, dynamic> map) {
    return DroneNorthCompass(
      center: RoofPoint(
        (map['centerX'] as num?)?.toDouble() ?? 0.0,
        (map['centerY'] as num?)?.toDouble() ?? 0.0,
      ),
      rotationRadians: (map['rotationRadians'] as num?)?.toDouble() ?? 0.0,
      showCardinals: map['showCardinals'] as bool? ?? true,
      sizeMeters: (map['sizeMeters'] as num?)?.toDouble() ?? 3.2,
    );
  }
}

/// Mostrador circular arrastável/redimensionável da trajetória solar do dia
/// (o "arco" que o sol percorre na simulação, ancorado num ponto do mapa)
class SolarPathDial {
  final RoofPoint center;
  final double radiusMeters;

  const SolarPathDial({
    required this.center,
    this.radiusMeters = 5.0,
  });

  SolarPathDial copyWith({
    RoofPoint? center,
    double? radiusMeters,
  }) {
    return SolarPathDial(
      center: center ?? this.center,
      radiusMeters: radiusMeters ?? this.radiusMeters,
    );
  }

  Map<String, dynamic> toMap() => {
        'centerX': center.x,
        'centerY': center.y,
        'radiusMeters': radiusMeters,
      };

  factory SolarPathDial.fromMap(Map<String, dynamic> map) {
    return SolarPathDial(
      center: RoofPoint(
        (map['centerX'] as num?)?.toDouble() ?? 0.0,
        (map['centerY'] as num?)?.toDouble() ?? 0.0,
      ),
      radiusMeters: (map['radiusMeters'] as num?)?.toDouble() ?? 5.0,
    );
  }
}

/// Seta de indicação da orientação de queda d'água do telhado
class DroneRoofArrow {
  final String id;
  final RoofPoint center;
  final double rotationRadians; // 0 = aponta para a direita (+X), pi/2 = para baixo (+Y), etc.
  final double lengthMeters;
  final String label; // ex: "Leste", "Queda 15°"
  final ui.Color color;
  final String? sectionId;

  const DroneRoofArrow({
    required this.id,
    required this.center,
    this.rotationRadians = 0.0,
    this.lengthMeters = 3.5,
    this.label = '',
    this.color = const ui.Color(0xFF38BDF8),
    this.sectionId,
  });

  DroneRoofArrow copyWith({
    String? id,
    RoofPoint? center,
    double? rotationRadians,
    double? lengthMeters,
    String? label,
    ui.Color? color,
    String? sectionId,
  }) {
    return DroneRoofArrow(
      id: id ?? this.id,
      center: center ?? this.center,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      lengthMeters: lengthMeters ?? this.lengthMeters,
      label: label ?? this.label,
      color: color ?? this.color,
      sectionId: sectionId ?? this.sectionId,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'centerX': center.x,
        'centerY': center.y,
        'rotationRadians': rotationRadians,
        'lengthMeters': lengthMeters,
        'label': label,
        'color': color.toARGB32(),
        if (sectionId != null) 'sectionId': sectionId,
      };

  factory DroneRoofArrow.fromMap(Map<String, dynamic> map) {
    return DroneRoofArrow(
      id: map['id'] as String? ?? 'arrow_1',
      center: RoofPoint(
        (map['centerX'] as num?)?.toDouble() ?? 0.0,
        (map['centerY'] as num?)?.toDouble() ?? 0.0,
      ),
      rotationRadians: (map['rotationRadians'] as num?)?.toDouble() ?? 0.0,
      lengthMeters: (map['lengthMeters'] as num?)?.toDouble() ?? 3.5,
      label: map['label'] as String? ?? '',
      color: map['color'] != null ? ui.Color(map['color'] as int) : const ui.Color(0xFF38BDF8),
      sectionId: map['sectionId'] as String?,
    );
  }
}


/// Aresta delimitadora do telhado com índice e ponto médio
class RoofEdge {
  final int index;
  final RoofPoint start;
  final RoofPoint end;
  final double lengthMeters;
  final RoofPoint midpoint;

  const RoofEdge({
    required this.index,
    required this.start,
    required this.end,
    required this.lengthMeters,
    required this.midpoint,
  });
}

/// Polígono delimitador da água do telhado
class RoofPolygon {
  final List<RoofPoint> vertices;

  const RoofPolygon({required this.vertices});

  bool get isClosed => vertices.length >= 3;

  /// Algoritmo de Ray Casting para verificar se um ponto métrico está dentro do polígono
  bool containsPoint(RoofPoint p) {
    if (vertices.length < 3) return false;
    bool inside = false;
    int j = vertices.length - 1;
    for (int i = 0; i < vertices.length; i++) {
      final vi = vertices[i];
      final vj = vertices[j];
      if (((vi.y > p.y) != (vj.y > p.y)) &&
          (p.x < (vj.x - vi.x) * (p.y - vi.y) / (vj.y - vi.y) + vi.x)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  /// Retorna as arestas numeradas do telhado com seus pontos médios
  List<RoofEdge> get edges {
    if (vertices.length < 2) return [];
    final list = <RoofEdge>[];
    for (int i = 0; i < vertices.length; i++) {
      final v1 = vertices[i];
      final v2 = vertices[(i + 1) % vertices.length];
      list.add(RoofEdge(
        index: i,
        start: v1,
        end: v2,
        lengthMeters: v1.distanceTo(v2),
        midpoint: RoofPoint((v1.x + v2.x) / 2.0, (v1.y + v2.y) / 2.0),
      ));
    }
    return list;
  }

  /// Escala o polígono por um fator proporcional a partir do seu centróide
  RoofPolygon scale(double factor) {
    if (factor <= 0 || vertices.isEmpty) return this;
    final c = centroid;
    final scaled = vertices.map((v) {
      final dx = v.x - c.x;
      final dy = v.y - c.y;
      return RoofPoint(c.x + dx * factor, c.y + dy * factor);
    }).toList();
    return RoofPolygon(vertices: scaled);
  }

  /// Escala o polígono para que uma aresta específica passe a ter exatamente targetLengthMeters
  RoofPolygon scaleEdge(int edgeIndex, double targetLengthMeters) {
    if (vertices.length < 2 || edgeIndex < 0 || edgeIndex >= vertices.length) return this;
    final v1 = vertices[edgeIndex];
    final v2 = vertices[(edgeIndex + 1) % vertices.length];
    final currentLength = v1.distanceTo(v2);
    if (currentLength <= 0.001 || targetLengthMeters <= 0.001) return this;
    final factor = targetLengthMeters / currentLength;
    return scale(factor);
  }

  /// Calcula a área em m² utilizando a Shoelace Formula (Fórmula de Gauss)
  double get areaM2 {
    if (vertices.length < 3) return 0.0;
    double sum = 0.0;
    for (int i = 0; i < vertices.length; i++) {
      final current = vertices[i];
      final next = vertices[(i + 1) % vertices.length];
      sum += (current.x * next.y) - (next.x * current.y);
    }
    return (sum.abs()) / 2.0;
  }

  /// Calcula o perímetro total do telhado em metros
  double get perimeterMeters {
    if (vertices.length < 2) return 0.0;
    double sum = 0.0;
    for (int i = 0; i < vertices.length; i++) {
      final current = vertices[i];
      final next = vertices[(i + 1) % vertices.length];
      sum += current.distanceTo(next);
    }
    return sum;
  }

  /// Ponto central (Centróide) do polígono
  RoofPoint get centroid {
    if (vertices.isEmpty) return const RoofPoint(0, 0);
    double sx = 0;
    double sy = 0;
    for (final v in vertices) {
      sx += v.x;
      sy += v.y;
    }
    return RoofPoint(sx / vertices.length, sy / vertices.length);
  }

  /// Ângulo da borda mais longa (usado para alinhar o grid de placas com a cumeeira)
  double get dominantEdgeAngleRadians {
    if (vertices.length < 2) return 0.0;
    double maxLength = 0.0;
    double bestAngle = 0.0;

    for (int i = 0; i < vertices.length; i++) {
      final current = vertices[i];
      final next = vertices[(i + 1) % vertices.length];
      final len = current.distanceTo(next);
      if (len > maxLength) {
        maxLength = len;
        bestAngle = math.atan2(next.y - current.y, next.x - current.x);
      }
    }
    return bestAngle;
  }
}

/// Tipo estrutural do telhado / volume da edificação
enum RoofStructureType {
  flatPlatibanda, // Casa quadrada, platibanda ou laje plana
  gabledCeramic, // Telhado cerâmico de várias águas com cumeeira
  monoPitch, // Telhado de uma água / meia-água inclinada
}

extension RoofStructureTypeExt on RoofStructureType {
  String get label {
    switch (this) {
      case RoofStructureType.flatPlatibanda:
        return 'Platibanda / Laje Plana';
      case RoofStructureType.gabledCeramic:
        return 'Cerâmico com Cumeeira (Águas)';
      case RoofStructureType.monoPitch:
        return 'Meia-água / Inclinado';
    }
  }
}

/// Seção individual de telhado (Água / Queda / Conjunto) com seu próprio polígono e arranjo de placas
class RoofSection {
  final String id;
  final String name; // ex: "Água 1", "Água 2 (Superior)", "Garagem"
  final List<RoofPoint> vertices;
  final bool isClosed;
  final List<PlacedModule> modules;
  final SolarModuleSpec moduleSpec;
  final ModuleOrientation orientation;
  final double rotationDegrees;
  final double setbackMeters;
  final ui.Color themeColor;

  // ── Altura e Características 3D ──────────────────────────────────────────
  final RoofStructureType roofType;
  final double baseHeightMeters; // Pé-direito da parede ou altura do beiral (ex: 3.50m)
  final double peakHeightMeters; // Altura máxima da platibanda ou cumeeira (ex: 4.50m)
  final double tiltDegrees; // Inclinação da água em graus (ex: 15°)
  final bool isBuildingObstacle; // Se é uma edificação/prédio/obstáculo (sem placas, apenas simulação de sombra)
  final double? customExtrudeDxMeters; // Deslocamento X da perspectiva 3D customizada
  final double? customExtrudeDyMeters; // Deslocamento Y da perspectiva 3D customizada
  final bool isAiGenerated; // Se foi gerado pela ferramenta I.A. Telhado (edição exclusiva na popup I.A.)
  final String? aiGroupId; // Identificador do conjunto de águas gerado pela I.A.

  RoofSection({
    required this.id,
    required this.name,
    required this.vertices,
    this.isClosed = false,
    required this.modules,
    required this.moduleSpec,
    this.orientation = ModuleOrientation.portrait,
    this.rotationDegrees = 0.0,
    this.setbackMeters = 0.05,
    this.themeColor = const ui.Color(0xFFF59E0B),
    this.roofType = RoofStructureType.flatPlatibanda,
    this.baseHeightMeters = 3.50,
    double? peakHeightMeters,
    this.tiltDegrees = 12.0,
    this.isBuildingObstacle = false,
    this.customExtrudeDxMeters,
    this.customExtrudeDyMeters,
    this.isAiGenerated = false,
    this.aiGroupId,
  }) : peakHeightMeters = peakHeightMeters ?? baseHeightMeters;

  RoofPolygon get polygon => RoofPolygon(vertices: vertices);
  double get areaM2 => polygon.areaM2;
  int get activeModuleCount => isBuildingObstacle ? 0 : modules.where((m) => !m.isExcluded).length;
  double get totalKwp => isBuildingObstacle ? 0.0 : (activeModuleCount * moduleSpec.watts) / 1000.0;
  double get estimatedMonthlyKwh => isBuildingObstacle ? 0.0 : totalKwp * 130.0;

  /// Altura média da seção (para cálculo rápido de sombreamento)
  double get averageHeightMeters => (baseHeightMeters + peakHeightMeters) / 2.0;

  /// Deslocamento X efetivo da extrusão 3D (ajustável pelo usuário)
  double get effectiveExtrudeDxMeters =>
      customExtrudeDxMeters ?? (-peakHeightMeters * 0.25);

  /// Deslocamento Y efetivo da extrusão 3D (ajustável pelo usuário)
  double get effectiveExtrudeDyMeters =>
      customExtrudeDyMeters ?? (-peakHeightMeters * 0.45);

  RoofSection copyWith({
    String? id,
    String? name,
    List<RoofPoint>? vertices,
    bool? isClosed,
    List<PlacedModule>? modules,
    SolarModuleSpec? moduleSpec,
    ModuleOrientation? orientation,
    double? rotationDegrees,
    double? setbackMeters,
    ui.Color? themeColor,
    RoofStructureType? roofType,
    double? baseHeightMeters,
    double? peakHeightMeters,
    double? tiltDegrees,
    bool? isBuildingObstacle,
    double? customExtrudeDxMeters,
    double? customExtrudeDyMeters,
    bool? isAiGenerated,
    String? aiGroupId,
  }) {
    return RoofSection(
      id: id ?? this.id,
      name: name ?? this.name,
      vertices: vertices ?? List.from(this.vertices),
      isClosed: isClosed ?? this.isClosed,
      modules: modules ?? List.from(this.modules),
      moduleSpec: moduleSpec ?? this.moduleSpec,
      orientation: orientation ?? this.orientation,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      setbackMeters: setbackMeters ?? this.setbackMeters,
      themeColor: themeColor ?? this.themeColor,
      roofType: roofType ?? this.roofType,
      baseHeightMeters: baseHeightMeters ?? this.baseHeightMeters,
      peakHeightMeters: peakHeightMeters ?? this.peakHeightMeters,
      tiltDegrees: tiltDegrees ?? this.tiltDegrees,
      isBuildingObstacle: isBuildingObstacle ?? this.isBuildingObstacle,
      customExtrudeDxMeters: customExtrudeDxMeters ?? this.customExtrudeDxMeters,
      customExtrudeDyMeters: customExtrudeDyMeters ?? this.customExtrudeDyMeters,
      isAiGenerated: isAiGenerated ?? this.isAiGenerated,
      aiGroupId: aiGroupId ?? this.aiGroupId,
    );
  }
}

/// Resultado completo do estudo de telhado solar
class RoofStudyResult {
  final String? snapshotImageBase64;
  final int totalModules;
  final int totalWatts;
  final double totalKwp;
  final double roofAreaM2;
  final double moduleAreaM2;
  final double estimatedMonthlyKwh;
  final String address;
  final SolarModuleSpec selectedModule;
  final List<RoofSection>? sections;
  final DroneNorthCompass? droneNorthCompass;
  final List<DroneRoofArrow>? droneArrows;
  final DateTime createdAt;

  RoofStudyResult({
    this.snapshotImageBase64,
    required this.totalModules,
    required this.totalWatts,
    required this.totalKwp,
    required this.roofAreaM2,
    required this.moduleAreaM2,
    required this.estimatedMonthlyKwh,
    required this.address,
    required this.selectedModule,
    this.sections,
    this.droneNorthCompass,
    this.droneArrows,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Percentual de aproveitamento do telhado
  double get utilizationPercentage =>
      roofAreaM2 > 0 ? ((moduleAreaM2 / roofAreaM2) * 100).clamp(0, 100) : 0.0;
}
