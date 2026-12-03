import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/services/ai_roof_architect_service.dart';
import '../../data/services/module_layout_engine.dart';
import '../../data/services/roof_geometry_service.dart';
import '../../domain/models/solar_designer_models.dart';

/// Tipos de cobertura suportados no Preview 2D Arquitetônico.
enum AiRoofMaterial {
  ceramic('Cerâmico', Color(0xFFC2592B)),
  concreteTile('Telha de Concreto', Color(0xFF6B7280)),
  metallic('Metálico', Color(0xFF94A3B8)),
  zinc('Telha de Zinco', Color(0xFFCBD5E1)),
  fibrocement('Fibrocimento', Color(0xFF78716C)),
  slab('Laje / Platibanda', Color(0xFFA8A29E)),
  isothermal('Isotérmico', Color(0xFFE2E8F0)),
  shingle('Shingle', Color(0xFF475569));

  final String label;
  final Color swatchColor;
  const AiRoofMaterial(this.label, this.swatchColor);

  static AiRoofMaterial fromHint(String raw) {
    final s = raw.toLowerCase();
    if (s.contains('zinc')) return AiRoofMaterial.zinc;
    if (s.contains('met')) return AiRoofMaterial.metallic;
    if (s.contains('fibro') || s.contains('amiant')) {
      return AiRoofMaterial.fibrocement;
    }
    if (s.contains('laje') || s.contains('plati')) return AiRoofMaterial.slab;
    if (s.contains('concret')) return AiRoofMaterial.concreteTile;
    if (s.contains('iso') || s.contains('sandu')) {
      return AiRoofMaterial.isothermal;
    }
    if (s.contains('shing')) return AiRoofMaterial.shingle;
    return AiRoofMaterial.ceramic;
  }
}

class _EdgeCota {
  final int planeIndex;
  final int edgeIndex;
  final RoofPoint p1;
  final RoofPoint p2;
  final double lengthM;
  final bool isActivePlane;
  final bool isInternalShared;

  const _EdgeCota({
    required this.planeIndex,
    required this.edgeIndex,
    required this.p1,
    required this.p2,
    required this.lengthM,
    required this.isActivePlane,
    required this.isInternalShared,
  });

  RoofPoint get midMeters =>
      RoofPoint((p1.x + p2.x) / 2, (p1.y + p2.y) / 2);
}

List<_EdgeCota> _collectUniqueEdges(
  List<AiRoofPlane> planes,
  int activePlaneIndex,
) {
  final Map<String, _EdgeCota> unique = {};
  final Map<String, int> counts = {};

  String edgeKey(RoofPoint a, RoofPoint b) {
    final ax = (a.x * 20).round();
    final ay = (a.y * 20).round();
    final bx = (b.x * 20).round();
    final by = (b.y * 20).round();
    if (ax < bx || (ax == bx && ay <= by)) {
      return '$ax,$ay|$bx,$by';
    }
    return '$bx,$by|$ax,$ay';
  }

  for (int pi = 0; pi < planes.length; pi++) {
    final verts = planes[pi].vertices;
    if (verts.length < 3) continue;
    for (int ei = 0; ei < verts.length; ei++) {
      final p1 = verts[ei];
      final p2 = verts[(ei + 1) % verts.length];
      final len = p1.distanceTo(p2);
      if (len < 0.15) continue;
      final key = edgeKey(p1, p2);
      counts[key] = (counts[key] ?? 0) + 1;
      final isActive = pi == activePlaneIndex;
      if (!unique.containsKey(key) || isActive) {
        unique[key] = _EdgeCota(
          planeIndex: pi,
          edgeIndex: ei,
          p1: p1,
          p2: p2,
          lengthM: len,
          isActivePlane: isActive,
          isInternalShared: counts[key]! > 1,
        );
      }
    }
  }

  return unique.entries.map((e) {
    final item = e.value;
    final shared = (counts[e.key] ?? 1) > 1;
    return _EdgeCota(
      planeIndex: item.planeIndex,
      edgeIndex: item.edgeIndex,
      p1: item.p1,
      p2: item.p2,
      lengthM: item.lengthM,
      isActivePlane: item.isActivePlane,
      isInternalShared: shared,
    );
  }).toList();
}

/// Resultado retornado pela Popup I.A. ao clicar em UTILIZAR NO MAPA.
class AiRoofApplyResult {
  final AiRoofBlueprintResult blueprint;
  final AiRoofMaterial material;
  final Uint8List? previewImageBytes;

  const AiRoofApplyResult({
    required this.blueprint,
    required this.material,
    this.previewImageBytes,
  });
}

/// Popup grande e isolada de Planta Baixa 2D Arquitetônica gerada pela I.A.
/// Permite editar arestas/medidas, preencher placas, trocar orientação/modelo,
/// movimentar, adicionar e remover módulos em tempo real.
class AiRoofBlueprintDialog extends StatefulWidget {
  final AiRoofBlueprintResult initialResult;
  final List<SolarModuleSpec> availableModuleSpecs;
  final void Function(
    Uint8List pngBytes,
    AiRoofBlueprintResult blueprint,
    AiRoofMaterial material,
  )? onImageGenerated;

  const AiRoofBlueprintDialog({
    super.key,
    required this.initialResult,
    this.availableModuleSpecs = SolarModuleSpec.presets,
    this.onImageGenerated,
  });

  static Future<AiRoofApplyResult?> show(
    BuildContext context, {
    required AiRoofBlueprintResult result,
    List<SolarModuleSpec> availableModuleSpecs = SolarModuleSpec.presets,
    void Function(
      Uint8List pngBytes,
      AiRoofBlueprintResult blueprint,
      AiRoofMaterial material,
    )? onImageGenerated,
  }) {
    return showDialog<AiRoofApplyResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AiRoofBlueprintDialog(
        initialResult: result,
        availableModuleSpecs: availableModuleSpecs,
        onImageGenerated: onImageGenerated,
      ),
    );
  }

  @override
  State<AiRoofBlueprintDialog> createState() => _AiRoofBlueprintDialogState();
}

class _AiRoofBlueprintDialogState extends State<AiRoofBlueprintDialog> {
  final GlobalKey _blueprintBoundaryKey = GlobalKey();
  late List<AiRoofPlane> _planes;
  late AiRoofMaterial _selectedMaterial;
  int _activePlaneIndex = 0;
  int _selectedModuleIndex = -1;
  int _draggingVertexIndex = -1;
  int _draggingModuleIndex = -1;
  double _zoomPxPerMeter = 28.0;
  Offset _panOffset = Offset.zero;
  bool _isPanning = false;
  bool _moveConnectedVertices = true;
  bool _isPreviewMode = false;
  bool _showDimensions = true;
  bool _isExportingImage = false;
  bool _isApplyingToMap = false;
  Uint8List? _lastGeneratedPngBytes;

  @override
  void initState() {
    super.initState();
    _selectedMaterial = AiRoofMaterial.fromHint(widget.initialResult.roofMaterial);
    _planes = widget.initialResult.planes
        .map((p) => p.copyWith(
              vertices: List<RoofPoint>.from(p.vertices),
              modules: List<PlacedModule>.from(p.modules),
            ))
        .toList();
    if (_planes.isEmpty) {
      _activePlaneIndex = -1;
    }
  }

  AiRoofBlueprintResult _buildCurrentBlueprintResult() {
    return widget.initialResult.copyWith(
      roofMaterial: _selectedMaterial.label,
      planes: _planes
          .map((p) => p.copyWith(
                vertices: List<RoofPoint>.from(p.vertices),
                modules: List<PlacedModule>.from(p.modules),
              ))
          .toList(),
    );
  }

  Future<Uint8List?> _captureCanvasPng({bool forcePreviewMode = false}) async {
    final prevPreview = _isPreviewMode;
    if (forcePreviewMode && !_isPreviewMode) {
      setState(() => _isPreviewMode = true);
      await Future.delayed(const Duration(milliseconds: 90));
    } else {
      await Future.delayed(const Duration(milliseconds: 60));
    }

    try {
      final boundary = _blueprintBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final uiImage = await boundary.toImage(pixelRatio: 2.5);
      final byteData =
          await uiImage.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      if (forcePreviewMode && !prevPreview && mounted) {
        setState(() => _isPreviewMode = prevPreview);
      }
    }
  }

  Future<void> _exportBlueprintImage() async {
    if (_isExportingImage) return;
    setState(() => _isExportingImage = true);
    try {
      final pngBytes = await _captureCanvasPng();
      if (pngBytes == null) {
        throw Exception('Canvas não disponível para captura.');
      }
      _lastGeneratedPngBytes = pngBytes;
      widget.onImageGenerated?.call(
        pngBytes,
        _buildCurrentBlueprintResult(),
        _selectedMaterial,
      );

      final fileName =
          'telhado_2d_${_selectedMaterial.name}_${DateTime.now().millisecondsSinceEpoch}.png';

      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Salvar Planta / Render 2D do Telhado',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['png'],
        bytes: pngBytes,
      );

      if (!mounted) return;
      if (savedPath != null || pngBytes.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF059669),
            content: Text(
              savedPath != null
                  ? 'Imagem salva e enviada para Fotos do Estudo: $savedPath'
                  : 'Imagem gerada ($fileName) e enviada para Fotos do Estudo!',
              style: GoogleFonts.inter(color: Colors.white),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(
            'Não foi possível gerar a imagem: $e',
            style: GoogleFonts.inter(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingImage = false);
      }
    }
  }

  Future<void> _applyToMap() async {
    if (_isApplyingToMap) return;
    setState(() => _isApplyingToMap = true);
    try {
      final pngBytes = _lastGeneratedPngBytes ??
          await _captureCanvasPng(forcePreviewMode: true);
      if (!mounted) return;
      Navigator.of(context).pop(
        AiRoofApplyResult(
          blueprint: _buildCurrentBlueprintResult(),
          material: _selectedMaterial,
          previewImageBytes: pngBytes,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isApplyingToMap = false);
      }
    }
  }

  AiRoofPlane? get _activePlane =>
      (_activePlaneIndex >= 0 && _activePlaneIndex < _planes.length)
          ? _planes[_activePlaneIndex]
          : null;

  int get _totalModules =>
      _planes.fold<int>(0, (sum, p) => sum + p.activeModuleCount);

  double get _totalKwp =>
      _planes.fold<double>(0.0, (sum, p) => sum + p.totalKwp);

  double get _totalAreaM2 =>
      _planes.fold<double>(0.0, (sum, p) => sum + p.areaM2);

  void _refillActivePlane() {
    final plane = _activePlane;
    if (plane == null) return;
    final filled = ModuleLayoutEngine.autoFillModules(
      roof: plane.polygon,
      moduleSpec: plane.moduleSpec,
      orientation: plane.orientation,
      setbackMeters: 0.05,
      customRotationRadians: plane.fallAngleRadians + (math.pi / 2),
      alignGridColumns: true,
    );
    setState(() {
      _planes[_activePlaneIndex] = plane.copyWith(modules: filled);
      _selectedModuleIndex = -1;
    });
  }

  void _refillAllPlanes() {
    setState(() {
      for (int i = 0; i < _planes.length; i++) {
        final p = _planes[i];
        final filled = ModuleLayoutEngine.autoFillModules(
          roof: p.polygon,
          moduleSpec: p.moduleSpec,
          orientation: p.orientation,
          setbackMeters: 0.05,
          customRotationRadians: p.fallAngleRadians + (math.pi / 2),
          alignGridColumns: true,
        );
        _planes[i] = p.copyWith(modules: filled);
      }
      _selectedModuleIndex = -1;
    });
  }

  void _clearActivePlaneModules() {
    final plane = _activePlane;
    if (plane == null) return;
    setState(() {
      _planes[_activePlaneIndex] = plane.copyWith(modules: const []);
      _selectedModuleIndex = -1;
    });
  }

  void _addModuleToActivePlane() {
    final plane = _activePlane;
    if (plane == null || plane.vertices.length < 3) return;
    final spec = plane.moduleSpec;
    final w = spec.getWidth(plane.orientation);
    final h = spec.getHeight(plane.orientation);
    final rot = plane.modules.isNotEmpty
        ? plane.modules.last.rotationRadians
        : plane.polygon.dominantEdgeAngleRadians;

    RoofPoint center = plane.polygon.centroid;
    if (_selectedModuleIndex >= 0 &&
        _selectedModuleIndex < plane.modules.length) {
      final ref = plane.modules[_selectedModuleIndex];
      final dx = (w + 0.04) * math.cos(rot);
      final dy = (w + 0.04) * math.sin(rot);
      center = RoofPoint(ref.center.x + dx, ref.center.y + dy);
    } else if (plane.modules.isNotEmpty) {
      final ref = plane.modules.last;
      final dx = (w + 0.04) * math.cos(rot);
      final dy = (w + 0.04) * math.sin(rot);
      center = RoofPoint(ref.center.x + dx, ref.center.y + dy);
    }

    final newMod = PlacedModule(
      id: 'ai_mod_${DateTime.now().microsecondsSinceEpoch}',
      center: center,
      widthMeters: w,
      heightMeters: h,
      rotationRadians: rot,
      watts: spec.watts,
    );

    final updatedMods = List<PlacedModule>.from(plane.modules)..add(newMod);
    setState(() {
      _planes[_activePlaneIndex] = plane.copyWith(modules: updatedMods);
      _selectedModuleIndex = updatedMods.length - 1;
    });
  }

  void _removeSelectedModule() {
    final plane = _activePlane;
    if (plane == null ||
        _selectedModuleIndex < 0 ||
        _selectedModuleIndex >= plane.modules.length) {
      return;
    }
    final updatedMods = List<PlacedModule>.from(plane.modules)
      ..removeAt(_selectedModuleIndex);
    setState(() {
      _planes[_activePlaneIndex] = plane.copyWith(modules: updatedMods);
      _selectedModuleIndex = -1;
    });
  }

  void _rotateSelectedModule90() {
    final plane = _activePlane;
    if (plane == null ||
        _selectedModuleIndex < 0 ||
        _selectedModuleIndex >= plane.modules.length) {
      return;
    }
    final updatedMods = List<PlacedModule>.from(plane.modules);
    final m = updatedMods[_selectedModuleIndex];
    updatedMods[_selectedModuleIndex] = m.copyWith(
      rotationRadians: m.rotationRadians + math.pi / 2,
    );
    setState(() {
      _planes[_activePlaneIndex] = plane.copyWith(modules: updatedMods);
    });
  }

  Future<void> _editEdgeLengthDialog(int planeIndex, int edgeIndex) async {
    final plane = _planes[planeIndex];
    final p1 = plane.vertices[edgeIndex];
    final nextIdx = (edgeIndex + 1) % plane.vertices.length;
    final p2 = plane.vertices[nextIdx];
    final currentLen = p1.distanceTo(p2);

    final ctrl = TextEditingController(text: currentLen.toStringAsFixed(2));
    final newLen = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF38BDF8), width: 1.2),
        ),
        title: Text(
          'Editar Medida da Aresta (${plane.name})',
          style: GoogleFonts.outfit(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: GoogleFonts.inter(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            labelText: 'Comprimento (metros)',
            labelStyle: GoogleFonts.inter(color: const Color(0xFF94A3B8)),
            suffixText: 'm',
            suffixStyle: GoogleFonts.inter(color: const Color(0xFF38BDF8)),
            filled: true,
            fillColor: const Color(0xFF1E293B),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final parsed =
                  double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
              if (parsed != null && parsed >= 0.5 && parsed <= 150.0) {
                Navigator.pop(ctx, parsed);
              }
            },
            child: const Text('Aplicar Medida'),
          ),
        ],
      ),
    );

    if (newLen == null || currentLen <= 0.001) return;

    final dx = p2.x - p1.x;
    final dy = p2.y - p1.y;
    final scale = newLen / currentLen;
    final newP2 = RoofPoint(p1.x + dx * scale, p1.y + dy * scale);

    _updateVertexPosition(planeIndex, nextIdx, p2, newP2);
  }

  void _updateVertexPosition(
    int planeIndex,
    int vertexIdx,
    RoofPoint oldPos,
    RoofPoint newPos,
  ) {
    setState(() {
      if (_moveConnectedVertices) {
        // Atualiza também vértices compartilhados por águas vizinhas na mesma coordenada
        for (int pi = 0; pi < _planes.length; pi++) {
          final verts = List<RoofPoint>.from(_planes[pi].vertices);
          bool changed = false;
          for (int vi = 0; vi < verts.length; vi++) {
            if ((pi == planeIndex && vi == vertexIdx) ||
                verts[vi].distanceTo(oldPos) <= 0.15) {
              verts[vi] = newPos;
              changed = true;
            }
          }
          if (changed) {
            _planes[pi] = _planes[pi].copyWith(vertices: verts);
          }
        }
      } else {
        final verts = List<RoofPoint>.from(_planes[planeIndex].vertices);
        verts[vertexIdx] = newPos;
        _planes[planeIndex] = _planes[planeIndex].copyWith(vertices: verts);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final plane = _activePlane;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Container(
        width: (screenSize.width * 0.94).clamp(720.0, 1440.0),
        height: (screenSize.height * 0.92).clamp(540.0, 920.0),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1120),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 36,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _buildBlueprintCanvas()),
                  Container(
                    width: 340,
                    decoration: const BoxDecoration(
                      color: Color(0xFF0F172A),
                      border: Border(
                        left: BorderSide(color: Color(0xFF1E293B), width: 1.2),
                      ),
                      borderRadius: BorderRadius.only(
                        bottomRight: Radius.circular(20),
                      ),
                    ),
                    child: _buildSideInspector(plane),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF06B6D4)],
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.architecture_rounded,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Planta Baixa 2D I.A. • ${widget.initialResult.typologyName}',
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: const Color(0xFF38BDF8)
                                .withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        _selectedMaterial.label,
                        style: GoogleFonts.inter(
                          color: const Color(0xFF38BDF8),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.initialResult.neighborReferenceUsed) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: widget.initialResult.neighborNote,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF10B981).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.6)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.solar_power_rounded,
                                  size: 12, color: Color(0xFF34D399)),
                              const SizedBox(width: 4),
                              Text(
                                'Ref. Vizinho com Placas',
                                style: GoogleFonts.inter(
                                  color: const Color(0xFF34D399),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${_planes.length} águas detectadas • ${_totalAreaM2.toStringAsFixed(1)} m² • $_totalModules placas (${_totalKwp.toStringAsFixed(2)} kWp)',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF94A3B8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          // Alternar entre Planta CAD e Preview 2D Realista
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _modeToggleBtn(
                  label: 'Planta CAD',
                  icon: Icons.architecture_rounded,
                  selected: !_isPreviewMode,
                  onTap: () => setState(() => _isPreviewMode = false),
                ),
                const SizedBox(width: 2),
                _modeToggleBtn(
                  label: 'Preview 2D',
                  icon: Icons.visibility_rounded,
                  selected: _isPreviewMode,
                  onTap: () => setState(() => _isPreviewMode = true),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: _isExportingImage ? null : _exportBlueprintImage,
            icon: _isExportingImage
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, size: 17),
            label: Text(
              _isExportingImage ? 'Gerando...' : 'Gerar Imagem',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: _isApplyingToMap ? null : _applyToMap,
            icon: _isApplyingToMap
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.map_rounded, size: 17),
            label: Text(
              _isApplyingToMap ? 'Aplicando...' : 'UTILIZAR NO MAPA',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Fechar Planta Baixa 2D',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }

  Widget _modeToggleBtn({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0284C7) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                color: selected ? Colors.white : const Color(0xFF94A3B8),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBlueprintCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final center = Offset(size.width / 2 + _panOffset.dx,
            size.height / 2 + _panOffset.dy);

        return Stack(
          children: [
            Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent) {
                  setState(() {
                    if (signal.scrollDelta.dy < 0) {
                      _zoomPxPerMeter = (_zoomPxPerMeter * 1.12).clamp(8.0, 90.0);
                    } else {
                      _zoomPxPerMeter = (_zoomPxPerMeter / 1.12).clamp(8.0, 90.0);
                    }
                  });
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) =>
                    _handleCanvasTap(details.localPosition, center),
                onPanStart: (details) =>
                    _handlePanStart(details.localPosition, center),
                onPanUpdate: (details) =>
                    _handlePanUpdate(details),
                onPanEnd: (_) {
                  setState(() {
                    _draggingVertexIndex = -1;
                    _draggingModuleIndex = -1;
                    _isPanning = false;
                  });
                },
                child: RepaintBoundary(
                  key: _blueprintBoundaryKey,
                  child: CustomPaint(
                    size: size,
                    painter: _BlueprintPainter(
                      planes: _planes,
                      activePlaneIndex: _activePlaneIndex,
                      selectedModuleIndex: _selectedModuleIndex,
                      pxPerMeter: _zoomPxPerMeter,
                      center: center,
                      material: _selectedMaterial,
                      isPreviewMode: _isPreviewMode,
                      showDimensions: _showDimensions,
                    ),
                  ),
                ),
              ),
            ),

            // Controles flutuantes de zoom e legenda no rodapé esquerdo
            Positioned(
              left: 16,
              bottom: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.touch_app_rounded,
                        size: 14, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 6),
                    Text(
                      'Arraste vértices ou clique na medida (m) para redimensionar • Arraste placas para mover',
                      style: GoogleFonts.inter(
                        color: const Color(0xFFCBD5E1),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Aumentar Zoom',
                      icon: const Icon(Icons.add_rounded,
                          color: Colors.white, size: 18),
                      onPressed: () => setState(() => _zoomPxPerMeter =
                          (_zoomPxPerMeter * 1.18).clamp(8.0, 90.0)),
                    ),
                    IconButton(
                      tooltip: 'Diminuir Zoom',
                      icon: const Icon(Icons.remove_rounded,
                          color: Colors.white, size: 18),
                      onPressed: () => setState(() => _zoomPxPerMeter =
                          (_zoomPxPerMeter / 1.18).clamp(8.0, 90.0)),
                    ),
                    IconButton(
                      tooltip: 'Centralizar',
                      icon: const Icon(Icons.center_focus_strong_rounded,
                          color: Color(0xFF38BDF8), size: 18),
                      onPressed: () => setState(() {
                        _panOffset = Offset.zero;
                        _zoomPxPerMeter = 28.0;
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _handleCanvasTap(Offset localPos, Offset center) {
    final tapMeters = RoofPoint(
      (localPos.dx - center.dx) / _zoomPxPerMeter,
      (localPos.dy - center.dy) / _zoomPxPerMeter,
    );

    // 1. Verifica se clicou em alguma etiqueta de medida de QUALQUER aresta
    if (_showDimensions) {
      final uniqueEdges = _collectUniqueEdges(_planes, _activePlaneIndex);
      for (final cota in uniqueEdges) {
        final midMeters = cota.midMeters;
        final mid = Offset(
          center.dx + midMeters.x * _zoomPxPerMeter,
          center.dy + midMeters.y * _zoomPxPerMeter,
        );
        if ((localPos - mid).distance <= 24.0) {
          setState(() {
            _activePlaneIndex = cota.planeIndex;
            _selectedModuleIndex = -1;
          });
          _editEdgeLengthDialog(cota.planeIndex, cota.edgeIndex);
          return;
        }
      }
    }

    // 2. Verifica se clicou em alguma placa da água ativa
    if (_activePlane != null) {
      for (int m = _activePlane!.modules.length - 1; m >= 0; m--) {
        if (_activePlane!.modules[m].containsPoint(tapMeters)) {
          setState(() => _selectedModuleIndex = m);
          return;
        }
      }
    }

    // 3. Verifica se clicou dentro de alguma outra água
    for (int pi = 0; pi < _planes.length; pi++) {
      if (_planes[pi].polygon.containsPoint(tapMeters)) {
        setState(() {
          _activePlaneIndex = pi;
          _selectedModuleIndex = -1;
        });
        return;
      }
    }

    setState(() => _selectedModuleIndex = -1);
  }

  void _handlePanStart(Offset localPos, Offset center) {
    final tapMeters = RoofPoint(
      (localPos.dx - center.dx) / _zoomPxPerMeter,
      (localPos.dy - center.dy) / _zoomPxPerMeter,
    );

    // 1. Vértice da água ativa
    if (_activePlane != null) {
      for (int vi = 0; vi < _activePlane!.vertices.length; vi++) {
        final v = _activePlane!.vertices[vi];
        final vScreen = Offset(
          center.dx + v.x * _zoomPxPerMeter,
          center.dy + v.y * _zoomPxPerMeter,
        );
        if ((localPos - vScreen).distance <= 16.0) {
          setState(() {
            _draggingVertexIndex = vi;
            _draggingModuleIndex = -1;
            _isPanning = false;
          });
          return;
        }
      }

      // 2. Módulo da água ativa
      for (int m = _activePlane!.modules.length - 1; m >= 0; m--) {
        if (_activePlane!.modules[m].containsPoint(tapMeters)) {
          setState(() {
            _selectedModuleIndex = m;
            _draggingModuleIndex = m;
            _draggingVertexIndex = -1;
            _isPanning = false;
          });
          return;
        }
      }
    }

    setState(() {
      _isPanning = true;
      _draggingVertexIndex = -1;
      _draggingModuleIndex = -1;
    });
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final dxM = details.delta.dx / _zoomPxPerMeter;
    final dyM = details.delta.dy / _zoomPxPerMeter;

    if (_draggingVertexIndex != -1 && _activePlane != null) {
      final oldPos = _activePlane!.vertices[_draggingVertexIndex];
      final newPos = RoofPoint(oldPos.x + dxM, oldPos.y + dyM);
      _updateVertexPosition(_activePlaneIndex, _draggingVertexIndex, oldPos, newPos);
    } else if (_draggingModuleIndex != -1 && _activePlane != null) {
      final mods = List<PlacedModule>.from(_activePlane!.modules);
      mods[_draggingModuleIndex] =
          mods[_draggingModuleIndex].translate(dxM, dyM);
      setState(() {
        _planes[_activePlaneIndex] = _activePlane!.copyWith(modules: mods);
      });
    } else if (_isPanning) {
      setState(() {
        _panOffset += details.delta;
      });
    }
  }

  Widget _buildSideInspector(AiRoofPlane? plane) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'TIPO DE TELHADO (ACABAMENTO 2D)',
          style: GoogleFonts.inter(
            color: const Color(0xFF94A3B8),
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<AiRoofMaterial>(
          value: _selectedMaterial,
          dropdownColor: const Color(0xFF1E293B),
          style: GoogleFonts.inter(color: Colors.white, fontSize: 12.5),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFF1E293B),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF334155)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF334155)),
            ),
          ),
          items: AiRoofMaterial.values
              .map(
                (m) => DropdownMenuItem(
                  value: m,
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: m.swatchColor,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(m.label),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (mat) {
            if (mat == null) return;
            setState(() => _selectedMaterial = mat);
          },
        ),
        const SizedBox(height: 6),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _showDimensions,
          activeColor: const Color(0xFF38BDF8),
          onChanged: (v) => setState(() => _showDimensions = v),
          title: Text(
            'Exibir cotas (medidas em m)',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Divider(color: Color(0xFF1E293B), height: 18),
        Text(
          'QUEDAS / ÁGUAS DETECTADAS',
          style: GoogleFonts.inter(
            color: const Color(0xFF94A3B8),
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8),
        ...List.generate(_planes.length, (i) {
          final p = _planes[i];
          final isSel = i == _activePlaneIndex;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: () => setState(() {
                _activePlaneIndex = i;
                _selectedModuleIndex = -1;
              }),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel
                      ? const Color(0xFF0284C7).withValues(alpha: 0.18)
                      : const Color(0xFF1E293B).withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSel
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF334155),
                    width: isSel ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.roofing_rounded,
                      size: 16,
                      color: isSel
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${p.azimuthLabel} • ${p.areaM2.toStringAsFixed(1)} m² • ${p.activeModuleCount} pl',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF94A3B8),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (p.isRecommendedForSolar)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'SOL',
                          style: GoogleFonts.inter(
                            color: const Color(0xFF34D399),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }),

        const Divider(color: Color(0xFF1E293B), height: 22),

        // Controle de Edição de Vértices Conectados
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _moveConnectedVertices,
          activeColor: const Color(0xFF38BDF8),
          onChanged: (v) => setState(() => _moveConnectedVertices = v),
          title: Text(
            'Mover vértices conectados',
            style: GoogleFonts.inter(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Mantém águas vizinhas unidas ao editar medidas',
            style: GoogleFonts.inter(
                color: const Color(0xFF64748B), fontSize: 10.5),
          ),
        ),

        if (plane != null) ...[
          const Divider(color: Color(0xFF1E293B), height: 20),
          Text(
            'MÓDULOS DA ÁGUA SELECIONADA',
            style: GoogleFonts.inter(
              color: const Color(0xFF94A3B8),
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 10),

          // Seletor de Modelo da Placa
          DropdownButtonFormField<String>(
            value: widget.availableModuleSpecs
                    .any((s) => s.id == plane.moduleSpec.id)
                ? plane.moduleSpec.id
                : widget.availableModuleSpecs.first.id,
            dropdownColor: const Color(0xFF1E293B),
            style: GoogleFonts.inter(color: Colors.white, fontSize: 12),
            decoration: InputDecoration(
              labelText: 'Modelo do Módulo',
              labelStyle: GoogleFonts.inter(
                  color: const Color(0xFF94A3B8), fontSize: 11.5),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: widget.availableModuleSpecs
                .map((s) => DropdownMenuItem(
                      value: s.id,
                      child: Text(
                        '${s.watts}W (${s.widthMeters.toStringAsFixed(2)}×${s.heightMeters.toStringAsFixed(2)}m)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
            onChanged: (id) {
              if (id == null) return;
              final spec = widget.availableModuleSpecs
                  .firstWhere((s) => s.id == id);
              _planes[_activePlaneIndex] = plane.copyWith(moduleSpec: spec);
              _refillActivePlane();
            },
          ),
          const SizedBox(height: 10),

          // Orientação Retrato / Paisagem
          Row(
            children: [
              Expanded(
                child: _orientationBtn(
                  label: 'Retrato',
                  icon: Icons.crop_portrait_rounded,
                  selected: plane.orientation == ModuleOrientation.portrait,
                  onTap: () {
                    _planes[_activePlaneIndex] = plane.copyWith(
                        orientation: ModuleOrientation.portrait);
                    _refillActivePlane();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _orientationBtn(
                  label: 'Paisagem',
                  icon: Icons.crop_landscape_rounded,
                  selected: plane.orientation == ModuleOrientation.landscape,
                  onTap: () {
                    _planes[_activePlaneIndex] = plane.copyWith(
                        orientation: ModuleOrientation.landscape);
                    _refillActivePlane();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Botões de Preencher & Manipular Placas
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _refillActivePlane,
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Preencher Água'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _refillAllPlanes,
                  icon: const Icon(Icons.grid_view_rounded, size: 15),
                  label: const Text('Todas'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF38BDF8),
                    side: const BorderSide(color: Color(0xFF38BDF8)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addModuleToActivePlane,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('+ Placa'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF34D399),
                    side: const BorderSide(color: Color(0xFF10B981)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _selectedModuleIndex >= 0
                      ? _removeSelectedModule
                      : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Remover'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF87171),
                    side: BorderSide(
                      color: _selectedModuleIndex >= 0
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF334155),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_selectedModuleIndex >= 0)
            OutlinedButton.icon(
              onPressed: _rotateSelectedModule90,
              icon: const Icon(Icons.rotate_90_degrees_cw_rounded, size: 16),
              label: const Text('Girar Placa Selecionada 90°'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFA5B4FC),
                side: const BorderSide(color: Color(0xFF6366F1)),
              ),
            ),

          if (plane.modules.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _clearActivePlaneModules,
              icon: const Icon(Icons.layers_clear_rounded,
                  size: 15, color: Color(0xFF94A3B8)),
              label: Text(
                'Limpar placas desta água',
                style: GoogleFonts.inter(
                    color: const Color(0xFF94A3B8), fontSize: 11.5),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _orientationBtn({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF6366F1).withValues(alpha: 0.25)
              : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? const Color(0xFF818CF8)
                : const Color(0xFF334155),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 15,
                color: selected ? Colors.white : const Color(0xFF94A3B8)),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                color: selected ? Colors.white : const Color(0xFF94A3B8),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlueprintPainter extends CustomPainter {
  final List<AiRoofPlane> planes;
  final int activePlaneIndex;
  final int selectedModuleIndex;
  final double pxPerMeter;
  final Offset center;
  final AiRoofMaterial material;
  final bool isPreviewMode;
  final bool showDimensions;

  _BlueprintPainter({
    required this.planes,
    required this.activePlaneIndex,
    required this.selectedModuleIndex,
    required this.pxPerMeter,
    required this.center,
    required this.material,
    required this.isPreviewMode,
    required this.showDimensions,
  });

  Offset _toScreen(RoofPoint p) =>
      Offset(center.dx + p.x * pxPerMeter, center.dy + p.y * pxPerMeter);

  @override
  void paint(Canvas canvas, Size size) {
    if (isPreviewMode) {
      _paintArchitecturalPreview(canvas, size);
      return;
    }
    _paintCadBlueprint(canvas, size);
  }

  void _paintCadBlueprint(Canvas canvas, Size size) {
    // 1. Fundo CAD Azul Arquitetônico
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF071124),
    );

    final gridPaint = Paint()
      ..color = const Color(0xFF1E3A5F).withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    final step = pxPerMeter;
    if (step >= 8) {
      for (double x = center.dx % step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (double y = center.dy % step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }

    // 2. Desenha todas as águas / quedas do telhado
    for (int pi = 0; pi < planes.length; pi++) {
      final plane = planes[pi];
      if (plane.vertices.length < 3) continue;
      final isActive = pi == activePlaneIndex;

      final path = _buildPlanePath(plane);

      canvas.drawPath(
        path,
        Paint()
          ..color = isActive
              ? const Color(0xFF0284C7).withValues(alpha: 0.22)
              : const Color(0xFF1E293B).withValues(alpha: 0.45)
          ..style = PaintingStyle.fill,
      );

      canvas.drawPath(
        path,
        Paint()
          ..color = isActive
              ? const Color(0xFF38BDF8)
              : const Color(0xFF64748B)
          ..strokeWidth = isActive ? 2.2 : 1.3
          ..style = PaintingStyle.stroke,
      );

      // Seta arquitetônica de direção de queda d'água no centróide da água
      final c = _toScreen(plane.polygon.centroid);
      const arrowLen = 18.0;
      final tip = Offset(
        c.dx + math.cos(plane.fallAngleRadians) * arrowLen,
        c.dy + math.sin(plane.fallAngleRadians) * arrowLen,
      );
      final arrowPaint = Paint()
        ..color = isActive
            ? const Color(0xFFFBBF24)
            : const Color(0xFF94A3B8).withValues(alpha: 0.65)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c, tip, arrowPaint);
      final headAngle1 = plane.fallAngleRadians + math.pi * 0.80;
      final headAngle2 = plane.fallAngleRadians - math.pi * 0.80;
      canvas.drawLine(
        tip,
        Offset(tip.dx + math.cos(headAngle1) * 7,
            tip.dy + math.sin(headAngle1) * 7),
        arrowPaint,
      );
      canvas.drawLine(
        tip,
        Offset(tip.dx + math.cos(headAngle2) * 7,
            tip.dy + math.sin(headAngle2) * 7),
        arrowPaint,
      );

      // Módulos solares da água
      for (int mi = 0; mi < plane.modules.length; mi++) {
        final mod = plane.modules[mi];
        if (mod.isExcluded) continue;
        final corners = mod.getCorners().map(_toScreen).toList();
        final mPath = Path()..moveTo(corners.first.dx, corners.first.dy);
        for (int k = 1; k < corners.length; k++) {
          mPath.lineTo(corners[k].dx, corners[k].dy);
        }
        mPath.close();

        final isModSel = isActive && mi == selectedModuleIndex;
        canvas.drawPath(
          mPath,
          Paint()
            ..color = isModSel
                ? const Color(0xFF2563EB)
                : const Color(0xFF1E3A8A).withValues(alpha: 0.92),
        );
        canvas.drawPath(
          mPath,
          Paint()
            ..color = isModSel
                ? const Color(0xFFFBBF24)
                : const Color(0xFF93C5FD)
            ..strokeWidth = isModSel ? 2.2 : 1.0
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // 3. Cotas métricas em TODAS as arestas únicas
    if (showDimensions) {
      _paintAllEdgeDimensions(canvas, isPreview: false);
    }

    // 4. Alças de vértices na água ativa
    if (activePlaneIndex >= 0 && activePlaneIndex < planes.length) {
      final active = planes[activePlaneIndex];
      final screenVerts = active.vertices.map(_toScreen).toList();
      for (final sv in screenVerts) {
        canvas.drawCircle(sv, 6.0, Paint()..color = const Color(0xFF38BDF8));
        canvas.drawCircle(
          sv,
          6.0,
          Paint()
            ..color = Colors.white
            ..strokeWidth = 1.6
            ..style = PaintingStyle.stroke,
        );
      }
    }
  }

  void _paintArchitecturalPreview(Canvas canvas, Size size) {
    // 1. Fundo estúdio branco/gelo limpo
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF8FAFC),
    );

    final edges = _collectUniqueEdges(planes, activePlaneIndex);

    // 2. Sombra externa da edificação vista de cima
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    for (final plane in planes) {
      if (plane.vertices.length < 3) continue;
      final path = _buildPlanePath(plane).shift(const Offset(5, 8));
      canvas.drawPath(path, shadowPaint);
    }

    // 3. Paredes / Platibanda / Beiral externo (arestas perimetrais)
    final outerWallWidth =
        (material == AiRoofMaterial.slab ? 0.26 : 0.18) * pxPerMeter;
    final wallOuterPaint = Paint()
      ..color = material == AiRoofMaterial.slab
          ? const Color(0xFF94A3B8)
          : const Color(0xFF334155)
      ..strokeWidth = outerWallWidth.clamp(4.0, 16.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final e in edges) {
      if (!e.isInternalShared) {
        canvas.drawLine(_toScreen(e.p1), _toScreen(e.p2), wallOuterPaint);
      }
    }

    // 4. Preenchimento texturizado por água (orientado pela queda)
    for (int pi = 0; pi < planes.length; pi++) {
      final plane = planes[pi];
      if (plane.vertices.length < 3) continue;
      final path = _buildPlanePath(plane);
      _paintMaterialTextureForPlane(canvas, plane, path);
    }

    // 5. Filete interno da calha / platibanda nas bordas externas
    final innerTrimPaint = Paint()
      ..color = material == AiRoofMaterial.slab
          ? const Color(0xFFE2E8F0)
          : const Color(0xFF64748B)
      ..strokeWidth = (outerWallWidth * 0.48).clamp(2.0, 8.0)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final e in edges) {
      if (!e.isInternalShared) {
        canvas.drawLine(_toScreen(e.p1), _toScreen(e.p2), innerTrimPaint);
      }
    }

    // 6. Cumeeiras e Espigões 3D (arestas internas compartilhadas)
    if (material != AiRoofMaterial.slab) {
      final ridgeWidth = (0.20 * pxPerMeter).clamp(4.5, 11.0);
      final ridgeColors = _ridgeColorsForMaterial(material);
      for (final e in edges) {
        if (!e.isInternalShared) continue;
        final s1 = _toScreen(e.p1);
        final s2 = _toScreen(e.p2);
        // Sombra da cumeeira
        canvas.drawLine(
          s1,
          s2,
          Paint()
            ..color = ridgeColors.$1
            ..strokeWidth = ridgeWidth + 2.5
            ..strokeCap = StrokeCap.round,
        );
        // Corpo da cumeeira
        canvas.drawLine(
          s1,
          s2,
          Paint()
            ..color = ridgeColors.$2
            ..strokeWidth = ridgeWidth
            ..strokeCap = StrokeCap.round,
        );
        // Brilho central da cumeeira
        canvas.drawLine(
          s1,
          s2,
          Paint()
            ..color = ridgeColors.$3
            ..strokeWidth = (ridgeWidth * 0.34).clamp(1.2, 3.5)
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 7. Módulos solares realistas com moldura de alumínio, grade de células e sombra
    for (int pi = 0; pi < planes.length; pi++) {
      final plane = planes[pi];
      final isActive = pi == activePlaneIndex;
      for (int mi = 0; mi < plane.modules.length; mi++) {
        final mod = plane.modules[mi];
        if (mod.isExcluded) continue;
        final isModSel = isActive && mi == selectedModuleIndex;
        _paintRealisticModule(canvas, mod, isSelected: isModSel);
      }
    }

    // 8. Cotas opcionais no Preview
    if (showDimensions) {
      _paintAllEdgeDimensions(canvas, isPreview: true);
    }
  }

  Path _buildPlanePath(AiRoofPlane plane) {
    final screenVerts = plane.vertices.map(_toScreen).toList();
    final path = Path()..moveTo(screenVerts.first.dx, screenVerts.first.dy);
    for (int i = 1; i < screenVerts.length; i++) {
      path.lineTo(screenVerts[i].dx, screenVerts[i].dy);
    }
    path.close();
    return path;
  }

  void _paintMaterialTextureForPlane(
    Canvas canvas,
    AiRoofPlane plane,
    Path clipPath,
  ) {
    final bounds = clipPath.getBounds();
    final diag = math.sqrt(bounds.width * bounds.width + bounds.height * bounds.height);
    final cScreen = _toScreen(plane.polygon.centroid);
    final eaveAngle = plane.fallAngleRadians + (math.pi / 2);

    canvas.save();
    canvas.clipPath(clipPath);

    // Base color + gradiente direcional sutil de inclinação
    final baseColors = _baseGradientForMaterial(material);
    final fallDir = Offset(
      math.cos(plane.fallAngleRadians),
      math.sin(plane.fallAngleRadians),
    );
    final gradStart = cScreen - fallDir * (diag * 0.45);
    final gradEnd = cScreen + fallDir * (diag * 0.45);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          gradStart,
          gradEnd,
          [baseColors.$1, baseColors.$2],
        ),
    );

    // Rotaciona para alinhar a textura perpendicularmente ao beiral (eixo Y = queda)
    canvas.translate(cScreen.dx, cScreen.dy);
    canvas.rotate(eaveAngle);

    final half = diag * 0.75;
    switch (material) {
      case AiRoofMaterial.ceramic:
        _drawTileGrid(
          canvas,
          half: half,
          colSpacingPx: (0.24 * pxPerMeter).clamp(4.0, 14.0),
          rowSpacingPx: (0.34 * pxPerMeter).clamp(5.5, 20.0),
          shadowColor: const Color(0xFF6E240E).withValues(alpha: 0.55),
          highlightColor: const Color(0xFFE58552).withValues(alpha: 0.42),
          rowShadowColor: const Color(0xFF4A1506).withValues(alpha: 0.45),
        );
        break;
      case AiRoofMaterial.concreteTile:
        _drawTileGrid(
          canvas,
          half: half,
          colSpacingPx: (0.30 * pxPerMeter).clamp(5.0, 16.0),
          rowSpacingPx: (0.38 * pxPerMeter).clamp(6.0, 22.0),
          shadowColor: const Color(0xFF1F2937).withValues(alpha: 0.55),
          highlightColor: const Color(0xFF9CA3AF).withValues(alpha: 0.35),
          rowShadowColor: const Color(0xFF111827).withValues(alpha: 0.48),
        );
        break;
      case AiRoofMaterial.metallic:
        _drawRibbedSheet(
          canvas,
          half: half,
          ribSpacingPx: (0.26 * pxPerMeter).clamp(4.5, 16.0),
          ribShadow: const Color(0xFF475569).withValues(alpha: 0.48),
          ribHighlight: const Color(0xFFF8FAFC).withValues(alpha: 0.50),
          seamSpacingPx: (2.8 * pxPerMeter).clamp(24.0, 120.0),
        );
        break;
      case AiRoofMaterial.zinc:
        _drawRibbedSheet(
          canvas,
          half: half,
          ribSpacingPx: (0.14 * pxPerMeter).clamp(3.0, 10.0),
          ribShadow: const Color(0xFF64748B).withValues(alpha: 0.42),
          ribHighlight: Colors.white.withValues(alpha: 0.58),
          seamSpacingPx: (2.4 * pxPerMeter).clamp(22.0, 110.0),
        );
        break;
      case AiRoofMaterial.fibrocement:
        _drawRibbedSheet(
          canvas,
          half: half,
          ribSpacingPx: (0.19 * pxPerMeter).clamp(3.8, 12.0),
          ribShadow: const Color(0xFF44403C).withValues(alpha: 0.45),
          ribHighlight: const Color(0xFFA8A29E).withValues(alpha: 0.38),
          seamSpacingPx: (2.44 * pxPerMeter).clamp(22.0, 110.0),
        );
        break;
      case AiRoofMaterial.isothermal:
        _drawRibbedSheet(
          canvas,
          half: half,
          ribSpacingPx: (0.32 * pxPerMeter).clamp(5.5, 18.0),
          ribShadow: const Color(0xFF94A3B8).withValues(alpha: 0.45),
          ribHighlight: Colors.white.withValues(alpha: 0.72),
          seamSpacingPx: (3.2 * pxPerMeter).clamp(28.0, 140.0),
        );
        break;
      case AiRoofMaterial.slab:
        final stepPx = (2.0 * pxPerMeter).clamp(18.0, 90.0);
        final jointPaint = Paint()
          ..color = const Color(0xFF78716C).withValues(alpha: 0.32)
          ..strokeWidth = 1.0;
        for (double x = -half; x <= half; x += stepPx) {
          canvas.drawLine(Offset(x, -half), Offset(x, half), jointPaint);
        }
        for (double y = -half; y <= half; y += stepPx) {
          canvas.drawLine(Offset(-half, y), Offset(half, y), jointPaint);
        }
        break;
      case AiRoofMaterial.shingle:
        _drawShingleBrick(
          canvas,
          half: half,
          colSpacingPx: (0.34 * pxPerMeter).clamp(5.5, 18.0),
          rowSpacingPx: (0.18 * pxPerMeter).clamp(3.5, 11.0),
        );
        break;
    }

    canvas.restore();
  }

  void _drawTileGrid(
    Canvas canvas, {
    required double half,
    required double colSpacingPx,
    required double rowSpacingPx,
    required Color shadowColor,
    required Color highlightColor,
    required Color rowShadowColor,
  }) {
    final colShadow = Paint()
      ..color = shadowColor
      ..strokeWidth = 1.25;
    final colHigh = Paint()
      ..color = highlightColor
      ..strokeWidth = 1.4;
    final rowPaint = Paint()
      ..color = rowShadowColor
      ..strokeWidth = 1.1;

    for (double x = -half; x <= half; x += colSpacingPx) {
      canvas.drawLine(Offset(x, -half), Offset(x, half), colShadow);
      canvas.drawLine(
        Offset(x + colSpacingPx * 0.36, -half),
        Offset(x + colSpacingPx * 0.36, half),
        colHigh,
      );
    }
    for (double y = -half; y <= half; y += rowSpacingPx) {
      canvas.drawLine(Offset(-half, y), Offset(half, y), rowPaint);
    }
  }

  void _drawRibbedSheet(
    Canvas canvas, {
    required double half,
    required double ribSpacingPx,
    required Color ribShadow,
    required Color ribHighlight,
    required double seamSpacingPx,
  }) {
    final sPaint = Paint()
      ..color = ribShadow
      ..strokeWidth = 1.2;
    final hPaint = Paint()
      ..color = ribHighlight
      ..strokeWidth = 1.4;
    final seamPaint = Paint()
      ..color = ribShadow.withValues(alpha: 0.32)
      ..strokeWidth = 0.9;

    for (double x = -half; x <= half; x += ribSpacingPx) {
      canvas.drawLine(Offset(x, -half), Offset(x, half), sPaint);
      canvas.drawLine(
        Offset(x + ribSpacingPx * 0.42, -half),
        Offset(x + ribSpacingPx * 0.42, half),
        hPaint,
      );
    }
    for (double y = -half; y <= half; y += seamSpacingPx) {
      canvas.drawLine(Offset(-half, y), Offset(half, y), seamPaint);
    }
  }

  void _drawShingleBrick(
    Canvas canvas, {
    required double half,
    required double colSpacingPx,
    required double rowSpacingPx,
  }) {
    final linePaint = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.52)
      ..strokeWidth = 1.0;
    int row = 0;
    for (double y = -half; y <= half; y += rowSpacingPx) {
      canvas.drawLine(Offset(-half, y), Offset(half, y), linePaint);
      final offset = (row % 2 == 0) ? 0.0 : colSpacingPx * 0.5;
      for (double x = -half + offset; x <= half; x += colSpacingPx) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y + rowSpacingPx),
          linePaint,
        );
      }
      row++;
    }
  }

  (Color, Color) _baseGradientForMaterial(AiRoofMaterial mat) {
    switch (mat) {
      case AiRoofMaterial.ceramic:
        return (const Color(0xFFD16638), const Color(0xFFAD411D));
      case AiRoofMaterial.concreteTile:
        return (const Color(0xFF6B7280), const Color(0xFF4B5563));
      case AiRoofMaterial.metallic:
        return (const Color(0xFFCBD5E1), const Color(0xFF94A3B8));
      case AiRoofMaterial.zinc:
        return (const Color(0xFFE2E8F0), const Color(0xFFAAB7C4));
      case AiRoofMaterial.fibrocement:
        return (const Color(0xFF8C8580), const Color(0xFF6E6762));
      case AiRoofMaterial.slab:
        return (const Color(0xFFC2BCB7), const Color(0xFFA8A29E));
      case AiRoofMaterial.isothermal:
        return (const Color(0xFFF8FAFC), const Color(0xFFDDE5EE));
      case AiRoofMaterial.shingle:
        return (const Color(0xFF475569), const Color(0xFF334155));
    }
  }

  (Color, Color, Color) _ridgeColorsForMaterial(AiRoofMaterial mat) {
    switch (mat) {
      case AiRoofMaterial.ceramic:
        return (
          const Color(0xFF4A1506),
          const Color(0xFFAE3F1C),
          const Color(0xFFE97F4E),
        );
      case AiRoofMaterial.concreteTile:
        return (
          const Color(0xFF1F2937),
          const Color(0xFF4B5563),
          const Color(0xFF9CA3AF),
        );
      case AiRoofMaterial.metallic:
      case AiRoofMaterial.zinc:
      case AiRoofMaterial.isothermal:
        return (
          const Color(0xFF334155),
          const Color(0xFF64748B),
          const Color(0xFFE2E8F0),
        );
      case AiRoofMaterial.fibrocement:
        return (
          const Color(0xFF292524),
          const Color(0xFF57534E),
          const Color(0xFFA8A29E),
        );
      case AiRoofMaterial.shingle:
      case AiRoofMaterial.slab:
        return (
          const Color(0xFF0F172A),
          const Color(0xFF334155),
          const Color(0xFF64748B),
        );
    }
  }

  void _paintRealisticModule(
    Canvas canvas,
    PlacedModule mod, {
    required bool isSelected,
  }) {
    final c = _toScreen(mod.center);
    final wPx = mod.widthMeters * pxPerMeter;
    final hPx = mod.heightMeters * pxPerMeter;

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(mod.rotationRadians);

    final rect = Rect.fromCenter(center: Offset.zero, width: wPx, height: hPx);

    // Sombra projetada da placa
    canvas.drawRect(
      rect.shift(const Offset(2.0, 3.0)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    // Corpo fotovoltaico azul profundo com leve reflexo diagonal
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          const [Color(0xFF1E3A8A), Color(0xFF0F172A)],
        ),
    );

    // Grade fina de células solares
    if (wPx >= 10 && hPx >= 10) {
      final cellPaint = Paint()
        ..color = const Color(0xFF60A5FA).withValues(alpha: 0.24)
        ..strokeWidth = 0.6;
      const cols = 4;
      const rows = 6;
      for (int i = 1; i < cols; i++) {
        final x = rect.left + (wPx * i / cols);
        canvas.drawLine(Offset(x, rect.top + 1), Offset(x, rect.bottom - 1), cellPaint);
      }
      for (int j = 1; j < rows; j++) {
        final y = rect.top + (hPx * j / rows);
        canvas.drawLine(Offset(rect.left + 1, y), Offset(rect.right - 1, y), cellPaint);
      }
    }

    // Moldura de alumínio (ou destaque dourado se selecionada)
    canvas.drawRect(
      rect,
      Paint()
        ..color = isSelected ? const Color(0xFFFBBF24) : const Color(0xFFCBD5E1)
        ..strokeWidth = isSelected ? 2.2 : 1.15
        ..style = PaintingStyle.stroke,
    );

    canvas.restore();
  }

  void _paintAllEdgeDimensions(Canvas canvas, {required bool isPreview}) {
    final uniqueEdges = _collectUniqueEdges(planes, activePlaneIndex);
    for (final cota in uniqueEdges) {
      final s1 = _toScreen(cota.p1);
      final s2 = _toScreen(cota.p2);
      final mid = Offset((s1.dx + s2.dx) / 2, (s1.dy + s2.dy) / 2);

      final tp = TextPainter(
        text: TextSpan(
          text: '${cota.lengthM.toStringAsFixed(2)} m',
          style: TextStyle(
            color: cota.isActivePlane
                ? const Color(0xFF0F172A)
                : (isPreview ? const Color(0xFF0F172A) : Colors.white),
            fontSize: cota.isActivePlane ? 10.5 : 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final rect = Rect.fromCenter(
        center: mid,
        width: tp.width + 10,
        height: tp.height + 5,
      );
      final bgColor = cota.isActivePlane
          ? const Color(0xFFFDE68A)
          : (isPreview
              ? Colors.white.withValues(alpha: 0.92)
              : const Color(0xFF1E293B).withValues(alpha: 0.90));
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()..color = bgColor,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()
          ..color = cota.isActivePlane
              ? const Color(0xFFF59E0B)
              : const Color(0xFF64748B).withValues(alpha: 0.7)
          ..strokeWidth = 0.9
          ..style = PaintingStyle.stroke,
      );
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _BlueprintPainter oldDelegate) => true;
}
