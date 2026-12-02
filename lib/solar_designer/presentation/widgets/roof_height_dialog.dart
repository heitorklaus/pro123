import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/services/module_layout_engine.dart';
import '../../domain/models/solar_designer_models.dart';

/// Diálogo Modal de Configuração de Altura e Tipo de Telhado
/// Acionado automaticamente ao fechar o polígono ou via botão de edição de propriedades
class RoofHeightDialog extends StatefulWidget {
  final String sectionName;
  final RoofStructureType initialType;
  final double initialBaseHeight;
  final double initialPeakHeight;
  final double initialTiltDegrees;
  final bool initialAutoFillModules;
  final bool isBuildingObstacle;
  final RoofPolygon? roofPolygon;
  final SolarModuleSpec? moduleSpec;
  final ModuleOrientation initialOrientation;
  final double setbackMeters;

  const RoofHeightDialog({
    super.key,
    required this.sectionName,
    this.initialType = RoofStructureType.flatPlatibanda,
    this.initialBaseHeight = 3.50,
    double? initialPeakHeight,
    this.initialTiltDegrees = 12.0,
    this.initialAutoFillModules = true,
    this.isBuildingObstacle = false,
    this.roofPolygon,
    this.moduleSpec,
    this.initialOrientation = ModuleOrientation.portrait,
    this.setbackMeters = 0.05,
  }) : initialPeakHeight = initialPeakHeight ?? initialBaseHeight;

  static Future<RoofHeightResult?> show(
    BuildContext context, {
    required String sectionName,
    RoofStructureType initialType = RoofStructureType.flatPlatibanda,
    double initialBaseHeight = 3.50,
    double? initialPeakHeight,
    double initialTiltDegrees = 12.0,
    bool initialAutoFillModules = true,
    bool isBuildingObstacle = false,
    RoofPolygon? roofPolygon,
    SolarModuleSpec? moduleSpec,
    ModuleOrientation initialOrientation = ModuleOrientation.portrait,
    double setbackMeters = 0.05,
  }) {
    return showDialog<RoofHeightResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => RoofHeightDialog(
        sectionName: sectionName,
        initialType: initialType,
        initialBaseHeight: initialBaseHeight,
        initialPeakHeight: initialPeakHeight,
        initialTiltDegrees: initialTiltDegrees,
        initialAutoFillModules: initialAutoFillModules,
        isBuildingObstacle: isBuildingObstacle,
        roofPolygon: roofPolygon,
        moduleSpec: moduleSpec,
        initialOrientation: initialOrientation,
        setbackMeters: setbackMeters,
      ),
    );
  }

  @override
  State<RoofHeightDialog> createState() => _RoofHeightDialogState();
}

class RoofHeightResult {
  final RoofStructureType roofType;
  final double baseHeightMeters;
  final double peakHeightMeters;
  final double tiltDegrees;
  final bool autoFillModules;
  final ModuleOrientation moduleOrientation;

  const RoofHeightResult({
    required this.roofType,
    required this.baseHeightMeters,
    required this.peakHeightMeters,
    required this.tiltDegrees,
    this.autoFillModules = true,
    this.moduleOrientation = ModuleOrientation.portrait,
  });
}

class _RoofHeightDialogState extends State<RoofHeightDialog> {
  late RoofStructureType _selectedType;
  late final TextEditingController _baseHeightCtrl;
  late final TextEditingController _peakHeightCtrl;
  late final TextEditingController _tiltCtrl;
  late bool _autoFillModules;
  late ModuleOrientation _selectedOrientation;
  ModuleOrientation? _recommendedOrientation;
  int _portraitCount = 0;
  int _landscapeCount = 0;
  bool _hasOrientationAnalysis = false;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    _autoFillModules = widget.isBuildingObstacle ? false : widget.initialAutoFillModules;
    _selectedOrientation = widget.initialOrientation;

    if (!widget.isBuildingObstacle &&
        widget.roofPolygon != null &&
        widget.roofPolygon!.isClosed &&
        widget.roofPolygon!.vertices.length >= 3 &&
        widget.moduleSpec != null) {
      _portraitCount = ModuleLayoutEngine.autoFillModules(
        roof: widget.roofPolygon!,
        moduleSpec: widget.moduleSpec!,
        orientation: ModuleOrientation.portrait,
        setbackMeters: widget.setbackMeters,
      ).length;
      _landscapeCount = ModuleLayoutEngine.autoFillModules(
        roof: widget.roofPolygon!,
        moduleSpec: widget.moduleSpec!,
        orientation: ModuleOrientation.landscape,
        setbackMeters: widget.setbackMeters,
      ).length;
      _hasOrientationAnalysis = true;

      if (_portraitCount > _landscapeCount) {
        _recommendedOrientation = ModuleOrientation.portrait;
      } else if (_landscapeCount > _portraitCount) {
        _recommendedOrientation = ModuleOrientation.landscape;
      } else {
        _recommendedOrientation = widget.initialOrientation;
      }
      _selectedOrientation = _recommendedOrientation!;
    }

    _baseHeightCtrl = TextEditingController(
      text: widget.initialBaseHeight.toStringAsFixed(2),
    );
    _peakHeightCtrl = TextEditingController(
      text: widget.initialPeakHeight.toStringAsFixed(2),
    );
    _tiltCtrl = TextEditingController(
      text: widget.initialTiltDegrees.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _baseHeightCtrl.dispose();
    _peakHeightCtrl.dispose();
    _tiltCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final baseH = double.tryParse(_baseHeightCtrl.text.replaceAll(',', '.')) ?? 3.50;
    double peakH = double.tryParse(_peakHeightCtrl.text.replaceAll(',', '.')) ?? baseH;
    final tilt = double.tryParse(_tiltCtrl.text.replaceAll(',', '.')) ?? 12.0;

    // Para platibanda/plano, o topo é igual à base da platibanda
    if (_selectedType == RoofStructureType.flatPlatibanda) {
      peakH = baseH;
    } else if (peakH < baseH) {
      peakH = baseH + 1.20; // Fallback coerente se cumeeira for menor que beiral
    }

    Navigator.of(context).pop(
      RoofHeightResult(
        roofType: _selectedType,
        baseHeightMeters: baseH,
        peakHeightMeters: peakH,
        tiltDegrees: tilt,
        autoFillModules: _autoFillModules,
        moduleOrientation: _selectedOrientation,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFlat = _selectedType == RoofStructureType.flatPlatibanda;
    final isCeramic = _selectedType == RoofStructureType.gabledCeramic;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Container(
          width: 540,
          decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.35), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.60),
              blurRadius: 36,
              offset: const Offset(0, 16),
            ),
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.15),
              blurRadius: 48,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── CABEÇALHO DO DIÁLOGO ─────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
                gradient: LinearGradient(
                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
                    ),
                    child: Icon(
                      widget.isBuildingObstacle ? Icons.apartment_rounded : Icons.height_rounded,
                      color: const Color(0xFF38BDF8),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isBuildingObstacle
                              ? 'Altura da Edificação / Obstáculo'
                              : 'Altura & Perfil do Telhado',
                          style: GoogleFonts.outfit(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.isBuildingObstacle
                              ? 'Volume 3D delimitado • ${widget.sectionName} (Simulação de Sombras)'
                              : 'Polígono delimitado • ${widget.sectionName}',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── CORPO DO FORMULÁRIO (ROLÁVEL PARA EVITAR OVERFLOW) ──────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.isBuildingObstacle) ...[
                      Text(
                        'QUAL ORIENTAÇÃO DOS MÓDULOS DESEJA INSERIR?',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF94A3B8),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildOrientationCard(
                              orientation: ModuleOrientation.portrait,
                              title: 'Retrato (Vertical)',
                              icon: Icons.crop_portrait_rounded,
                              count: _portraitCount,
                              otherCount: _landscapeCount,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildOrientationCard(
                              orientation: ModuleOrientation.landscape,
                              title: 'Paisagem (Horizontal)',
                              icon: Icons.crop_landscape_rounded,
                              count: _landscapeCount,
                              otherCount: _portraitCount,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                    Text(
                      'QUAL É A TIPOLOGIA DESTE TELHADO?',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF94A3B8),
                        letterSpacing: 0.8,
                      ),
                    ),
                  const SizedBox(height: 12),

                  // ── SELETOR DE TIPO (Platibanda vs Cerâmico) ────────────────
                  Row(
                    children: [
                      Expanded(
                        child: _buildTypeCard(
                          type: RoofStructureType.flatPlatibanda,
                          title: 'Casa Quadrada / Platibanda',
                          subtitle: 'Laje plana com paredes verticais',
                          icon: Icons.crop_square_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTypeCard(
                          type: RoofStructureType.gabledCeramic,
                          title: 'Telhado Cerâmico / Águas',
                          subtitle: 'Com desnível e cumeeira',
                          icon: Icons.roofing_rounded,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  // ── CAMPOS DE ALTURA CONFORME O TIPO SELECIONADO ───────────
                  if (isFlat) ...[
                    // MODO PLATIBANDA / CASA QUADRADA
                    _buildInputField(
                      controller: _baseHeightCtrl,
                      label: 'Altura da Platibanda / Pé-direito (m)',
                      helperText: 'Distância do solo até o topo da laje/parede (ex: 3.50m, 6.00m)',
                      icon: Icons.straighten_rounded,
                      accentColor: const Color(0xFF38BDF8),
                    ),
                  ] else if (isCeramic) ...[
                    // MODO CERÂMICO / ÁGUAS
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildInputField(
                            controller: _baseHeightCtrl,
                            label: 'Altura Base / Beiral (m)',
                            helperText: 'Apoio inferior do telhado',
                            icon: Icons.vertical_align_bottom_rounded,
                            accentColor: const Color(0xFF38BDF8),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _buildInputField(
                            controller: _peakHeightCtrl,
                            label: 'Altura Cumeeira (Topo) (m)',
                            helperText: 'Ponto mais alto da água',
                            icon: Icons.vertical_align_top_rounded,
                            accentColor: const Color(0xFFF59E0B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildInputField(
                      controller: _tiltCtrl,
                      label: 'Inclinação Estimada (°)',
                      helperText: 'Inclinação da telha cerâmica (padrão 15° a 30°)',
                      icon: Icons.change_history_rounded,
                      accentColor: const Color(0xFF10B981),
                    ),
                  ] else ...[
                    // MODO INCLINADO / MEIA ÁGUA
                    Row(
                      children: [
                        Expanded(
                          child: _buildInputField(
                            controller: _baseHeightCtrl,
                            label: 'Altura Menor (m)',
                            helperText: 'Pé-direito inferior',
                            icon: Icons.vertical_align_bottom_rounded,
                            accentColor: const Color(0xFF38BDF8),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _buildInputField(
                            controller: _peakHeightCtrl,
                            label: 'Altura Maior (m)',
                            helperText: 'Pé-direito superior',
                            icon: Icons.vertical_align_top_rounded,
                            accentColor: const Color(0xFFF59E0B),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B).withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.wb_sunny_outlined, color: Color(0xFFF59E0B), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Estas alturas serão usadas para calcular o sombreamento tridimensional do sol sobre os outros telhados e para construir o modelo 3D da casa.',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFFCBD5E1),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── OPÇÃO DE AUTOPREENCHIMENTO COM MÓDULOS ────────────────
                  Container(
                    decoration: BoxDecoration(
                      color: _autoFillModules
                          ? const Color(0xFF10B981).withValues(alpha: 0.10)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _autoFillModules
                            ? const Color(0xFF10B981).withValues(alpha: 0.45)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.45),
                        width: 1.5,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => setState(() => _autoFillModules = !_autoFillModules),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: Checkbox(
                                      value: _autoFillModules,
                                      onChanged: (val) => setState(() => _autoFillModules = val ?? true),
                                      activeColor: const Color(0xFF10B981),
                                      checkColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                                      side: BorderSide(
                                        color: _autoFillModules
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFF59E0B),
                                        width: 1.8,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'AUTOPREENCHER COM MÓDULOS DISPONÍVEIS...',
                                      style: GoogleFonts.outfit(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: _autoFillModules ? Colors.white : const Color(0xFFF8FAFC),
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _autoFillModules
                                          ? const Color(0xFF10B981).withValues(alpha: 0.20)
                                          : const Color(0xFFF59E0B).withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      _autoFillModules ? 'COM PLACAS' : 'SEM PLACAS',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: _autoFillModules
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFFFBBF24),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!_autoFillModules) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F172A).withValues(alpha: 0.70),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFF59E0B).withValues(alpha: 0.30),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.wb_twilight_rounded,
                                        size: 16,
                                        color: Color(0xFFF59E0B),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '* Não marque esta opção se você quer simular sombras influenciando na sua simulação.',
                                          style: GoogleFonts.inter(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFFFDE68A),
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),

            // ── BOTÕES DE AÇÃO ───────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1E293B))),
                color: Color(0xFF0B1120),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF94A3B8),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    child: Text(
                      'Pular Altura',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _confirm,
                    icon: Icon(
                      _autoFillModules ? Icons.solar_power_rounded : Icons.check_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _autoFillModules ? 'APLICAR & PREENCHER PLACAS' : 'APLICAR ALTURA (SEM PLACAS)',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _autoFillModules
                          ? const Color(0xFF0284C7)
                          : const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      elevation: 4,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildOrientationCard({
    required ModuleOrientation orientation,
    required String title,
    required IconData icon,
    required int count,
    required int otherCount,
  }) {
    final isSelected = _selectedOrientation == orientation;
    final isRecommended = _hasOrientationAnalysis &&
        _recommendedOrientation == orientation &&
        count > otherCount;
    final watts = widget.moduleSpec?.watts ?? 615;
    final kwp = (count * watts) / 1000.0;
    final diff = count - otherCount;

    String comparisonText;
    if (!_hasOrientationAnalysis) {
      comparisonText = orientation == ModuleOrientation.portrait
          ? 'Módulos em pé'
          : 'Módulos deitados';
    } else if (diff > 0) {
      comparisonText = '+$diff placa${diff == 1 ? '' : 's'} que a outra';
    } else if (diff < 0) {
      comparisonText = '${diff.abs()} a menos que a outra';
    } else {
      comparisonText = 'Mesma capacidade';
    }

    return InkWell(
      onTap: () => setState(() => _selectedOrientation = orientation),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0284C7).withValues(alpha: 0.16)
              : const Color(0xFF1E293B).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF38BDF8)
                : (isRecommended
                    ? const Color(0xFF10B981).withValues(alpha: 0.6)
                    : const Color(0xFF334155)),
            width: isSelected ? 2.0 : 1.1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: isSelected
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFF94A3B8),
                ),
                const SizedBox(width: 6),
                if (isRecommended)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.7),
                      ),
                    ),
                    child: Text(
                      'RECOMENDADO',
                      style: GoogleFonts.inter(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF34D399),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                const Spacer(),
                if (isSelected)
                  const Icon(Icons.check_circle_rounded,
                      size: 17, color: Color(0xFF38BDF8)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : const Color(0xFFE2E8F0),
              ),
            ),
            const SizedBox(height: 4),
            if (_hasOrientationAnalysis) ...[
              Text(
                '$count placa${count == 1 ? '' : 's'} • ${kwp.toStringAsFixed(2)} kWp',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isRecommended
                      ? const Color(0xFF34D399)
                      : (isSelected
                          ? const Color(0xFFBAE6FD)
                          : const Color(0xFFCBD5E1)),
                ),
              ),
              const SizedBox(height: 2),
            ],
            Text(
              comparisonText,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                color: isRecommended
                    ? const Color(0xFF6EE7B7)
                    : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeCard({
    required RoofStructureType type,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedType == type;

    return InkWell(
      onTap: () => setState(() => _selectedType = type),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0284C7).withValues(alpha: 0.15)
              : const Color(0xFF1E293B).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? const Color(0xFF38BDF8) : const Color(0xFF334155),
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: isSelected ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
                ),
                const Spacer(),
                if (isSelected)
                  const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF38BDF8)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : const Color(0xFFE2E8F0),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: isSelected ? const Color(0xFFBAE6FD) : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String helperText,
    required IconData icon,
    required Color accentColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: accentColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFCBD5E1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: const Color(0xFF1E293B),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            suffixText: 'm',
            suffixStyle: GoogleFonts.inter(
              color: const Color(0xFF94A3B8),
              fontWeight: FontWeight.bold,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF334155)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF334155)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: accentColor, width: 1.8),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          helperText,
          style: GoogleFonts.inter(
            fontSize: 11,
            color: const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}
