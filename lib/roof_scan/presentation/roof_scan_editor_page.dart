import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/domain/models/user_model.dart';
import '../../clients/data/repositories/client_repository.dart';
import '../../clients/domain/models/client_model.dart';
import '../../proposals/data/repositories/proposal_repository.dart';
import '../../proposals/domain/models/proposal_model.dart';
import '../data/repositories/roof_scan_repository.dart';
import '../domain/models/roof_scan_model.dart';

const _orange = Color(0xFFF59E0B);
const _blue = Color(0xFF2563EB);
const _green = Color(0xFF10B981);

String _fmt(double v, [int digits = 2]) =>
    v.toStringAsFixed(digits).replaceAll('.', ',');

double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

const _azimuths = <String, double>{
  'Norte': 0,
  'Nordeste': 45,
  'Leste': 90,
  'Sudeste': 135,
  'Sul': 180,
  'Sudoeste': 225,
  'Oeste': 270,
  'Noroeste': 315,
};

/// Revisão e edição do telhado em 2D (planta com as medidas reais de cada água).
class RoofScanEditorPage extends StatefulWidget {
  final RoofScanModel scan;
  final UserModel? currentUser;

  /// Foto de drone recém-importada (ainda não salva).
  final Uint8List? initialPhoto;

  const RoofScanEditorPage({
    super.key,
    required this.scan,
    this.currentUser,
    this.initialPhoto,
  });

  @override
  State<RoofScanEditorPage> createState() => _RoofScanEditorPageState();
}

enum _TapMode { none, draw, calibrate }

class _RoofScanEditorPageState extends State<RoofScanEditorPage> {
  final _repo = RoofScanRepository();
  late RoofScanModel _scan;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  String? _selectedFaceId;
  bool _saving = false;
  bool _dirty = false;

  ui.Image? _photo;
  Uint8List? _photoBytes;
  bool _photoDirty = false;
  double _photoOpacity = 0.85;
  _TapMode _mode = _TapMode.none;
  final List<Offset> _pending = [];

  @override
  void initState() {
    super.initState();
    _scan = widget.scan;
    _titleCtrl = TextEditingController(text: _scan.title);
    _notesCtrl = TextEditingController(text: _scan.notes);
    _selectedFaceId = _scan.faces.isNotEmpty ? _scan.faces.first.id : null;
    _dirty = _scan.id.isEmpty;
    if (widget.initialPhoto != null) {
      _photoBytes = widget.initialPhoto;
      _photoDirty = true;
      _decodePhoto(widget.initialPhoto!);
    } else if (_scan.hasPhoto && _scan.id.isNotEmpty) {
      _repo.loadPhoto(_scan.id).then((b) {
        if (b != null && mounted) _decodePhoto(b);
      }).catchError((_) {});
    }
  }

  Future<void> _decodePhoto(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() => _photo = frame.image);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  RoofFace? get _selected {
    for (final f in _scan.faces) {
      if (f.id == _selectedFaceId) return f;
    }
    return null;
  }

  void _update(RoofScanModel s) => setState(() {
        _scan = s;
        _dirty = true;
      });

  void _replaceFace(RoofFace face) {
    _update(_scan.copyWith(
      faces: _scan.faces.map((f) => f.id == face.id ? face : f).toList(),
    ));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final saved = await _repo.save(_scan.copyWith(
        title: _titleCtrl.text.trim().isEmpty ? 'Telhado' : _titleCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      ));
      if (_photoDirty && _photoBytes != null) {
        await _repo.savePhoto(saved.id, _photoBytes!);
        _photoDirty = false;
      }
      if (!mounted) return;
      setState(() {
        _scan = saved;
        _dirty = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escaneamento salvo.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair sem salvar?'),
        content: const Text('As alterações deste telhado serão perdidas.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Continuar editando')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sair')),
        ],
      ),
    );
    return r == true;
  }

  // ───────────────────────── Águas ─────────────────────────

  Future<void> _addRectangle() async {
    final w = TextEditingController(text: '6');
    final d = TextEditingController(text: '4');
    final p = TextEditingController(text: '15');
    double az = 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Nova água retangular'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogField(w, 'Comprimento do beiral (m)'),
              _dialogField(d, 'Comprimento da água, beiral até a cumeeira (m)'),
              _dialogField(p, 'Inclinação (graus)'),
              const SizedBox(height: 8),
              DropdownButtonFormField<double>(
                initialValue: az,
                decoration: const InputDecoration(labelText: 'Caimento para'),
                items: _azimuths.entries
                    .map((e) => DropdownMenuItem(value: e.value, child: Text(e.key)))
                    .toList(),
                onChanged: (v) => setD(() => az = v ?? 0),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Adicionar')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final width = _parse(w.text) ?? 0;
    final depth = _parse(d.text) ?? 0;
    if (width <= 0 || depth <= 0) return;
    // Coloca a nova água à direita das existentes.
    double maxX = 0;
    for (final f in _scan.faces) {
      for (final pt in f.points) {
        maxX = math.max(maxX, pt.dx);
      }
    }
    final face = RoofFace.rectangle(
      id: 'f${DateTime.now().microsecondsSinceEpoch}',
      name: 'Água ${_scan.faces.length + 1}',
      width: width,
      depth: depth,
      pitchDeg: (_parse(p.text) ?? 0).clamp(0, 75).toDouble(),
      azimuthDeg: az,
      origin: Offset(_scan.faces.isEmpty ? 1 : maxX + 1, 1),
    );
    final normalized = _shiftIntoView(face);
    _update(_scan.copyWith(faces: [..._scan.faces, normalized]));
    setState(() => _selectedFaceId = normalized.id);
  }

  /// Garante que a água não fique com coordenadas negativas.
  RoofFace _shiftIntoView(RoofFace f) {
    double minX = double.infinity, minY = double.infinity;
    for (final p in f.points) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
    }
    final dx = minX < 0.5 ? 0.5 - minX : 0.0;
    final dy = minY < 0.5 ? 0.5 - minY : 0.0;
    if (dx == 0 && dy == 0) return f;
    return f.copyWith(points: f.points.map((p) => p + Offset(dx, dy)).toList());
  }

  Widget _dialogField(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label),
        ),
      );

  void _deleteSelectedFace() {
    final f = _selected;
    if (f == null) return;
    final faces = _scan.faces.where((x) => x.id != f.id).toList();
    _update(_scan.copyWith(faces: faces));
    setState(() => _selectedFaceId = faces.isNotEmpty ? faces.first.id : null);
  }

  void _splitEdge(RoofFace f, int i) {
    final pts = List<Offset>.from(f.points);
    final a = pts[i];
    final b = pts[(i + 1) % pts.length];
    pts.insert(i + 1, (a + b) / 2);
    _replaceFace(f.copyWith(points: pts));
  }

  void _removeVertex(RoofFace f, int i) {
    if (f.points.length <= 3) return;
    final pts = List<Offset>.from(f.points)..removeAt(i);
    _replaceFace(f.copyWith(points: pts));
  }

  // ───────────────────────── Desenhar / calibrar ─────────────────────────

  void _startMode(_TapMode m) => setState(() {
        _mode = _mode == m ? _TapMode.none : m;
        _pending.clear();
      });

  void _onTapMeters(Offset m) {
    setState(() => _pending.add(m));
    if (_mode == _TapMode.calibrate && _pending.length == 2) _calibrate();
  }

  void _finishDrawing() {
    if (_pending.length < 3) return;
    final face = RoofFace(
      id: 'f${DateTime.now().microsecondsSinceEpoch}',
      name: 'Água ${_scan.faces.length + 1}',
      points: List<Offset>.from(_pending),
      pitchDeg: 15,
      azimuthDeg: 180,
    );
    _update(_scan.copyWith(faces: [..._scan.faces, face]));
    setState(() {
      _selectedFaceId = face.id;
      _pending.clear();
      _mode = _TapMode.none;
    });
  }

  Future<void> _calibrate() async {
    final measured = (_pending[1] - _pending[0]).distance;
    final ctrl = TextEditingController(text: _fmt(measured));
    final real = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Calibrar escala'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('No desenho, essa distância mede ${_fmt(measured)} m. '
                'Qual é a medida real? Use uma medida na horizontal, '
                'como o comprimento do beiral ou de uma parede.'),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Medida real (m)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, _parse(ctrl.text)),
              child: const Text('Aplicar')),
        ],
      ),
    );
    setState(() {
      _pending.clear();
      _mode = _TapMode.none;
    });
    if (real == null || real <= 0 || measured < 1e-6) return;
    _update(_scan.scaled(real / measured));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Escala ajustada em todo o desenho.')),
    );
  }

  Widget _toolbar(ThemeData theme) {
    final drawing = _mode == _TapMode.draw;
    final calibrating = _mode == _TapMode.calibrate;
    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  avatar: const Icon(Icons.polyline_rounded, size: 18),
                  label: const Text('Desenhar água'),
                  selected: drawing,
                  onSelected: (_) => _startMode(_TapMode.draw),
                ),
                FilterChip(
                  avatar: const Icon(Icons.straighten_rounded, size: 18),
                  label: const Text('Calibrar escala'),
                  selected: calibrating,
                  onSelected: (_) => _startMode(_TapMode.calibrate),
                ),
                if (drawing && _pending.length >= 3)
                  FilledButton.icon(
                    onPressed: _finishDrawing,
                    icon: const Icon(Icons.check_rounded),
                    label: Text('Fechar água (${_pending.length})'),
                  ),
                if (drawing && _pending.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _pending.removeLast()),
                    child: const Text('Desfazer ponto'),
                  ),
                if (_photo != null)
                  SizedBox(
                    width: 190,
                    child: Row(
                      children: [
                        const Icon(Icons.photo_rounded, size: 18),
                        Expanded(
                          child: Slider(
                            value: _photoOpacity,
                            onChanged: (v) => setState(() => _photoOpacity = v),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (drawing || calibrating)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  drawing
                      ? 'Toque em cada canto da água, na ordem, e depois em "Fechar água".'
                      : 'Toque nas duas pontas de uma medida que você conhece.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Vínculos ─────────────────────────

  Future<void> _pickClient() async {
    final user = widget.currentUser;
    final picked = await showModalBottomSheet<ClientModel>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SearchPicker<ClientModel>(
        title: 'Escolha o cliente',
        stream: ClientRepository().getClientsStream(
          companyId: user?.effectiveCompanyId,
          isSuperAdmin: user?.isSuperAdmin == true,
        ),
        labelOf: (c) => c.name,
        subtitleOf: (c) => c.phone ?? c.email,
      ),
    );
    if (picked == null) return;
    final changed = picked.id != _scan.clientId;
    _update(_scan.copyWith(
      clientId: picked.id,
      clientName: picked.name,
      clearProposal: changed,
    ));
  }

  Future<void> _pickProposal() async {
    final user = widget.currentUser;
    final clientId = _scan.clientId;
    final picked = await showModalBottomSheet<ProposalModel>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SearchPicker<ProposalModel>(
        title: 'Escolha a proposta',
        stream: ProposalRepository()
            .getProposalsStream(
              companyId: user?.effectiveCompanyId,
              currentUserId: user?.uid,
              isSuperAdmin: user?.isSuperAdmin == true,
            )
            .map((list) => clientId == null
                ? list
                : list.where((p) => p.clientId == clientId).toList()),
        labelOf: (p) => p.title.isNotEmpty ? p.title : 'Proposta ${p.proposalNumber}',
        subtitleOf: (p) => '${p.proposalNumber} • ${p.clientName}',
      ),
    );
    if (picked == null) return;
    _update(_scan.copyWith(
      proposalId: picked.id,
      proposalTitle: picked.title.isNotEmpty
          ? picked.title
          : 'Proposta ${picked.proposalNumber}',
      clientId: _scan.clientId ?? picked.clientId,
      clientName: _scan.clientId == null ? picked.clientName : null,
    ));
  }

  // ───────────────────────── Layout ─────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) {
          _dirty = false;
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Telhado em 2D'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_rounded),
                label: Text(_dirty ? 'Salvar' : 'Salvo'),
              ),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final canvas = Column(
              children: [
                _toolbar(Theme.of(context)),
                const Divider(height: 1),
                Expanded(
                  child: _RoofCanvas(
                    faces: _scan.faces,
                    selectedId: _selectedFaceId,
                    onSelect: (id) => setState(() => _selectedFaceId = id),
                    onFaceChanged: _replaceFace,
                    photo: _photo,
                    photoMpp: _scan.photoMetersPerPixel,
                    photoOpacity: _photoOpacity,
                    tapMode: _mode != _TapMode.none,
                    pending: _pending,
                    onTapMeters: _onTapMeters,
                  ),
                ),
              ],
            );
            final panel = _buildPanel(context);
            if (wide) {
              return Row(
                children: [
                  Expanded(child: canvas),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 380, child: panel),
                ],
              );
            }
            return Column(
              children: [
                SizedBox(height: c.maxHeight * 0.52, child: canvas),
                const Divider(height: 1),
                Expanded(child: panel),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPanel(BuildContext context) {
    final theme = Theme.of(context);
    final f = _selected;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(labelText: 'Nome do telhado'),
          onChanged: (_) => setState(() => _dirty = true),
        ),
        const SizedBox(height: 12),
        _summaryCard(theme),
        const SizedBox(height: 12),
        _linkTile(
          icon: Icons.person_rounded,
          label: 'Cliente',
          value: _scan.clientName,
          onTap: _pickClient,
          onClear: _scan.clientId == null
              ? null
              : () => _update(_scan.copyWith(clearClient: true, clearProposal: true)),
        ),
        _linkTile(
          icon: Icons.description_rounded,
          label: 'Proposta',
          value: _scan.proposalTitle,
          onTap: _pickProposal,
          onClear: _scan.proposalId == null
              ? null
              : () => _update(_scan.copyWith(clearProposal: true)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('Águas', style: theme.textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: _addRectangle,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Água retangular'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final face in _scan.faces)
              ChoiceChip(
                label: Text('${face.name} • ${_fmt(face.realArea, 1)} m²'),
                selected: face.id == _selectedFaceId,
                onSelected: (_) => setState(() => _selectedFaceId = face.id),
              ),
          ],
        ),
        if (_scan.faces.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Nenhuma água ainda. Escaneie com a câmera ou adicione uma água retangular.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (f != null) ...[
          const SizedBox(height: 12),
          _faceEditor(theme, f),
        ],
        const SizedBox(height: 12),
        _paramsCard(theme),
        const SizedBox(height: 12),
        TextField(
          controller: _notesCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Observações',
            alignLabelWithHint: true,
          ),
          onChanged: (_) => setState(() => _dirty = true),
        ),
        const SizedBox(height: 8),
        Text(
          'Origem: ${_scan.sourceLabel}. Medidas de pré-dimensionamento: confira na visita técnica.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _summaryCard(ThemeData theme) {
    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: color, fontWeight: FontWeight.w700)),
            ],
          ),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            stat('Área real', '${_fmt(_scan.totalRealArea, 1)} m²', _orange),
            stat('Em planta', '${_fmt(_scan.totalPlanArea, 1)} m²', _blue),
            stat('Módulos (est.)', '${_scan.estimatedModules}', _green),
          ],
        ),
      ),
    );
  }

  Widget _linkTile({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value.isEmpty ? 'Toque para vincular' : value),
      onTap: onTap,
      trailing: onClear == null
          ? const Icon(Icons.chevron_right_rounded)
          : IconButton(
              tooltip: 'Remover vínculo',
              icon: const Icon(Icons.close_rounded),
              onPressed: onClear,
            ),
    );
  }

  Widget _faceEditor(ThemeData theme, RoofFace f) {
    final azEntry = _azimuths.entries.firstWhere(
      (e) => (e.value - f.azimuthDeg).abs() < 0.5,
      orElse: () => MapEntry('${f.azimuthDeg.toStringAsFixed(0)}°', f.azimuthDeg),
    );
    final azItems = {..._azimuths, azEntry.key: azEntry.value};
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _TextValueField(
                    key: ValueKey('name_${f.id}'),
                    label: 'Nome da água',
                    value: f.name,
                    onSubmit: (v) =>
                        _replaceFace(f.copyWith(name: v.isEmpty ? f.name : v)),
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir água',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: _deleteSelectedFace,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    key: ValueKey('pitch_${f.id}'),
                    label: 'Inclinação (°)',
                    value: f.pitchDeg,
                    digits: 1,
                    onSubmit: (v) =>
                        _replaceFace(f.copyWith(pitchDeg: v.clamp(0, 75).toDouble())),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<double>(
                    key: ValueKey('az_${f.id}_${f.azimuthDeg}'),
                    initialValue: azEntry.value,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Caimento para'),
                    items: azItems.entries
                        .map((e) => DropdownMenuItem(value: e.value, child: Text(e.key)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) _replaceFace(f.copyWith(azimuthDeg: v));
                    },
                  ),
                ),
              ],
            ),
            Slider(
              value: f.pitchDeg.clamp(0, 60).toDouble(),
              min: 0,
              max: 60,
              divisions: 120,
              label: '${_fmt(f.pitchDeg, 1)}°',
              onChanged: (v) => _replaceFace(f.copyWith(pitchDeg: v)),
            ),
            Text(
              'Área real ${_fmt(f.realArea)} m² • em planta ${_fmt(f.planArea)} m²',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Text('Lados (medida real na água)', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            for (var i = 0; i < f.points.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${String.fromCharCode(65 + i % 26)}–'
                        '${String.fromCharCode(65 + (i + 1) % f.points.length % 26)}',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: _NumberField(
                        key: ValueKey('edge_${f.id}_${i}_${f.points.length}'),
                        label: 'metros',
                        value: f.realEdgeLength(i),
                        onSubmit: (v) => _replaceFace(f.withRealEdgeLength(i, v)),
                        dense: true,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dividir lado (novo canto)',
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                      onPressed: () => _splitEdge(f, i),
                    ),
                    IconButton(
                      tooltip: 'Remover canto ${String.fromCharCode(65 + i % 26)}',
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                      onPressed: f.points.length > 3 ? () => _removeVertex(f, i) : null,
                    ),
                  ],
                ),
              ),
            Text(
              'Arraste os cantos no desenho. Ao mudar um lado, o canto seguinte se move.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _paramsCard(ThemeData theme) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Parâmetros da estimativa'),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        _NumberField(
          label: 'Inclinação para todas as águas (°)',
          value: _scan.faces.isEmpty ? 0 : _scan.faces.first.pitchDeg,
          digits: 1,
          onSubmit: (v) => _update(_scan.copyWith(
            faces: _scan.faces
                .map((f) => f.copyWith(pitchDeg: v.clamp(0, 75).toDouble()))
                .toList(),
          )),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'Área do módulo (m²)',
                value: _scan.moduleAreaM2,
                onSubmit: (v) => _update(_scan.copyWith(moduleAreaM2: v)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _NumberField(
                label: 'Aproveitamento (%)',
                value: _scan.usableRatio * 100,
                digits: 0,
                onSubmit: (v) => _update(
                    _scan.copyWith(usableRatio: (v / 100).clamp(0.1, 1).toDouble())),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ───────────────────────── Campos ─────────────────────────

class _NumberField extends StatefulWidget {
  final String label;
  final double value;
  final int digits;
  final bool dense;
  final ValueChanged<double> onSubmit;

  const _NumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onSubmit,
    this.digits = 2,
    this.dense = false,
  });

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _c;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: _fmt(widget.value, widget.digits));
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _NumberField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _c.text = _fmt(widget.value, widget.digits);
  }

  void _commit() {
    final v = _parse(_c.text);
    if (v == null) {
      _c.text = _fmt(widget.value, widget.digits);
      return;
    }
    if ((v - widget.value).abs() > 1e-6) widget.onSubmit(v);
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      focusNode: _focus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(labelText: widget.label, isDense: widget.dense),
      onSubmitted: (_) => _commit(),
    );
  }
}

class _TextValueField extends StatefulWidget {
  final String label;
  final String value;
  final ValueChanged<String> onSubmit;

  const _TextValueField({
    super.key,
    required this.label,
    required this.value,
    required this.onSubmit,
  });

  @override
  State<_TextValueField> createState() => _TextValueFieldState();
}

class _TextValueFieldState extends State<_TextValueField> {
  late final TextEditingController _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onSubmit(_c.text.trim());
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        focusNode: _focus,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (v) => widget.onSubmit(v.trim()),
      );
}

class _SearchPicker<T> extends StatefulWidget {
  final String title;
  final Stream<List<T>> stream;
  final String Function(T) labelOf;
  final String Function(T) subtitleOf;

  const _SearchPicker({
    required this.title,
    required this.stream,
    required this.labelOf,
    required this.subtitleOf,
  });

  @override
  State<_SearchPicker<T>> createState() => _SearchPickerState<T>();
}

class _SearchPickerState<T> extends State<_SearchPicker<T>> {
  String _q = '';
  late final Stream<List<T>> _stream = widget.stream;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TextField(
                autofocus: false,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Buscar',
                ),
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: StreamBuilder<List<T>>(
                  stream: _stream,
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = snap.data!
                        .where((e) =>
                            _q.isEmpty ||
                            widget.labelOf(e).toLowerCase().contains(_q) ||
                            widget.subtitleOf(e).toLowerCase().contains(_q))
                        .toList();
                    if (items.isEmpty) {
                      return const Center(child: Text('Nada encontrado.'));
                    }
                    return ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(widget.labelOf(items[i])),
                        subtitle: Text(widget.subtitleOf(items[i])),
                        onTap: () => Navigator.pop(context, items[i]),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Desenho 2D ─────────────────────────

class _RoofCanvas extends StatefulWidget {
  final List<RoofFace> faces;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final ValueChanged<RoofFace> onFaceChanged;
  final ui.Image? photo;
  final double? photoMpp;
  final double photoOpacity;

  /// Modo de toque (desenhar água / calibrar escala): toques viram pontos.
  final bool tapMode;
  final List<Offset> pending;
  final ValueChanged<Offset>? onTapMeters;

  const _RoofCanvas({
    required this.faces,
    required this.selectedId,
    required this.onSelect,
    required this.onFaceChanged,
    this.photo,
    this.photoMpp,
    this.photoOpacity = 0.85,
    this.tapMode = false,
    this.pending = const [],
    this.onTapMeters,
  });

  Rect? get photoRect {
    final p = photo, m = photoMpp;
    if (p == null || m == null) return null;
    return Rect.fromLTWH(0, 0, p.width * m, p.height * m);
  }

  @override
  State<_RoofCanvas> createState() => _RoofCanvasState();
}

class _Viewport {
  final Rect bounds; // em metros
  final double scale; // px por metro
  final Offset origin; // px

  const _Viewport(this.bounds, this.scale, this.origin);

  Offset toScreen(Offset m) => origin + (m - bounds.topLeft) * scale;
  Offset toMeters(Offset px) => (px - origin) / scale + bounds.topLeft;

  static _Viewport fit(List<RoofFace> faces, Size size, {Rect? photoRect}) {
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    for (final f in faces) {
      for (final p in f.points) {
        minX = math.min(minX, p.dx);
        minY = math.min(minY, p.dy);
        maxX = math.max(maxX, p.dx);
        maxY = math.max(maxY, p.dy);
      }
    }
    if (!minX.isFinite && photoRect != null) {
      minX = photoRect.left;
      minY = photoRect.top;
      maxX = photoRect.right;
      maxY = photoRect.bottom;
    }
    if (!minX.isFinite) {
      minX = 0;
      minY = 0;
      maxX = 10;
      maxY = 10;
    }
    final bounds = Rect.fromLTRB(minX - 1.2, minY - 1.2, maxX + 1.2, maxY + 1.2);
    final scale = math.min(
      size.width / math.max(bounds.width, 1),
      size.height / math.max(bounds.height, 1),
    );
    final used = Size(bounds.width * scale, bounds.height * scale);
    final origin = Offset((size.width - used.width) / 2, (size.height - used.height) / 2);
    return _Viewport(bounds, scale, origin);
  }
}

class _RoofCanvasState extends State<_RoofCanvas> {
  _Viewport? _frozen; // viewport travado durante o arraste
  String? _dragFaceId;
  int? _dragIndex;

  bool _inside(List<Offset> poly, Offset p) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Canto mais perto do toque (prioridade para a água selecionada).
  (String, int)? _vertexAt(_Viewport vp, Offset px) {
    (String, int)? best;
    double bestD = 26;
    final ordered = [
      ...widget.faces.where((f) => f.id == widget.selectedId),
      ...widget.faces.where((f) => f.id != widget.selectedId),
    ];
    for (final f in ordered) {
      for (var i = 0; i < f.points.length; i++) {
        final d = (vp.toScreen(f.points[i]) - px).distance;
        if (d < bestD - (f.id == widget.selectedId ? 0 : 6)) {
          bestD = d;
          best = (f.id, i);
        }
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      final vp = _frozen ?? _Viewport.fit(widget.faces, size, photoRect: widget.photoRect);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final m = vp.toMeters(d.localPosition);
          if (widget.tapMode) {
            widget.onTapMeters?.call(m);
            return;
          }
          for (final f in widget.faces.reversed) {
            if (_inside(f.points, m)) {
              widget.onSelect(f.id);
              return;
            }
          }
        },
        onPanStart: (d) {
          if (widget.tapMode) return;
          final hit = _vertexAt(vp, d.localPosition);
          if (hit == null) return;
          setState(() {
            _frozen = vp;
            _dragFaceId = hit.$1;
            _dragIndex = hit.$2;
          });
          widget.onSelect(hit.$1);
        },
        onPanUpdate: (d) {
          final id = _dragFaceId, idx = _dragIndex, v = _frozen;
          if (id == null || idx == null || v == null) return;
          final face = widget.faces.firstWhere((f) => f.id == id);
          var m = v.toMeters(d.localPosition);
          // Ímã: gruda em cantos de outras águas (para juntar cumeeiras e espigões).
          for (final other in widget.faces) {
            if (other.id == id) continue;
            for (final p in other.points) {
              if ((v.toScreen(p) - d.localPosition).distance < 14) m = p;
            }
          }
          final pts = List<Offset>.from(face.points);
          pts[idx] = m;
          widget.onFaceChanged(face.copyWith(points: pts));
        },
        onPanEnd: (_) => setState(() {
          _frozen = null;
          _dragFaceId = null;
          _dragIndex = null;
        }),
        child: CustomPaint(
          size: size,
          painter: _RoofPainter(
            faces: widget.faces,
            selectedId: widget.selectedId,
            vp: vp,
            isDark: isDark,
            dragFaceId: _dragFaceId,
            dragIndex: _dragIndex,
            photo: widget.photo,
            photoRect: widget.photoRect,
            photoOpacity: widget.photoOpacity,
            pending: widget.pending,
          ),
        ),
      );
    });
  }
}

class _RoofPainter extends CustomPainter {
  final List<RoofFace> faces;
  final String? selectedId;
  final _Viewport vp;
  final bool isDark;
  final String? dragFaceId;
  final int? dragIndex;
  final ui.Image? photo;
  final Rect? photoRect;
  final double photoOpacity;
  final List<Offset> pending;

  _RoofPainter({
    required this.faces,
    required this.selectedId,
    required this.vp,
    required this.isDark,
    this.dragFaceId,
    this.dragIndex,
    this.photo,
    this.photoRect,
    this.photoOpacity = 0.85,
    this.pending = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bg = isDark ? const Color(0xFF0B1220) : const Color(0xFFF8FAFC);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    // Foto do drone por baixo do desenho.
    final ph = photo, pr = photoRect;
    if (ph != null && pr != null && photoOpacity > 0) {
      canvas.drawImageRect(
        ph,
        Rect.fromLTWH(0, 0, ph.width.toDouble(), ph.height.toDouble()),
        Rect.fromPoints(vp.toScreen(pr.topLeft), vp.toScreen(pr.bottomRight)),
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, photoOpacity)
          ..filterQuality = FilterQuality.medium,
      );
    }

    // Grade de 1 m.
    final grid = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06)
      ..strokeWidth = 1;
    final step = vp.scale < 12 ? 5.0 : 1.0;
    final tl = vp.toMeters(Offset.zero);
    final br = vp.toMeters(Offset(size.width, size.height));
    for (var x = (tl.dx / step).floor() * step; x <= br.dx; x += step) {
      final sx = vp.toScreen(Offset(x, 0)).dx;
      canvas.drawLine(Offset(sx, 0), Offset(sx, size.height), grid);
    }
    for (var y = (tl.dy / step).floor() * step; y <= br.dy; y += step) {
      final sy = vp.toScreen(Offset(0, y)).dy;
      canvas.drawLine(Offset(0, sy), Offset(size.width, sy), grid);
    }

    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    for (final f in faces) {
      if (f.points.length < 3) continue;
      final sel = f.id == selectedId;
      final path = Path()..addPolygon(f.points.map(vp.toScreen).toList(), true);
      canvas.drawPath(
          path, Paint()..color = (sel ? _orange : _blue).withValues(alpha: sel ? 0.28 : 0.16));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sel ? 3 : 2
          ..color = sel ? _orange : _blue,
      );

      // Medidas reais nos lados.
      for (var i = 0; i < f.points.length; i++) {
        final a = vp.toScreen(f.points[i]);
        final b = vp.toScreen(f.points[(i + 1) % f.points.length]);
        final mid = (a + b) / 2;
        final d = b - a;
        final len = d.distance;
        if (len < 28) continue;
        // Empurra o rótulo para fora da água.
        var normal = Offset(-d.dy, d.dx) / len;
        final c = vp.toScreen(f.centroid);
        if (((mid + normal * 10) - c).distance < (mid - c).distance) normal = -normal;
        _label(canvas, mid + normal * 14, '${_fmt(f.realEdgeLength(i))} m',
            textColor, bg, 11, sel);
      }

      // Seta do caimento + nome e área.
      final c = vp.toScreen(f.centroid);
      if (f.pitchDeg > 0.5) {
        final u = f.downslope;
        final arrow = Paint()
          ..color = textColor.withValues(alpha: 0.5)
          ..strokeWidth = 2;
        final start = c - u * 26;
        final end = c + u * 26 + const Offset(0, 0);
        canvas.drawLine(start + const Offset(0, 22), end + const Offset(0, 22), arrow);
        final tip = end + const Offset(0, 22);
        final side = Offset(-u.dy, u.dx);
        canvas.drawLine(tip, tip - u * 8 + side * 5, arrow);
        canvas.drawLine(tip, tip - u * 8 - side * 5, arrow);
      }
      _label(canvas, c - const Offset(0, 8), f.name, textColor, bg, 12, true);
      _label(canvas, c + const Offset(0, 8),
          '${_fmt(f.realArea, 1)} m² • ${_fmt(f.pitchDeg, 0)}° ${azimuthLabel(f.azimuthDeg)}',
          textColor, bg, 11, false);

      // Cantos.
      for (var i = 0; i < f.points.length; i++) {
        final p = vp.toScreen(f.points[i]);
        final dragging = f.id == dragFaceId && i == dragIndex;
        canvas.drawCircle(p, dragging ? 9 : (sel ? 7 : 4), Paint()..color = Colors.white);
        canvas.drawCircle(
          p,
          dragging ? 9 : (sel ? 7 : 4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = sel ? _orange : _blue,
        );
        if (sel) {
          _label(canvas, p + const Offset(0, -16), String.fromCharCode(65 + i % 26),
              textColor, bg, 10, true);
        }
      }
    }

    // Pontos do modo desenhar/calibrar.
    if (pending.isNotEmpty) {
      final pts = pending.map(vp.toScreen).toList();
      final lp = Paint()
        ..color = _green
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke;
      if (pts.length >= 2) canvas.drawPath(Path()..addPolygon(pts, false), lp);
      for (final p in pts) {
        canvas.drawCircle(p, 7, Paint()..color = Colors.white);
        canvas.drawCircle(p, 7, lp);
      }
    }

    // Norte e escala.
    final n = Offset(size.width - 28, 30);
    final np = Paint()..color = textColor.withValues(alpha: 0.7);
    canvas.drawPath(
        Path()
          ..moveTo(n.dx, n.dy - 14)
          ..lineTo(n.dx - 7, n.dy + 6)
          ..lineTo(n.dx + 7, n.dy + 6)
          ..close(),
        np);
    _label(canvas, n + const Offset(0, 18), 'N', textColor, bg, 11, true);

    final barMeters = vp.scale < 12 ? 10.0 : (vp.scale < 40 ? 5.0 : 1.0);
    final bar = barMeters * vp.scale;
    final y = size.height - 18;
    final sp = Paint()
      ..color = textColor.withValues(alpha: 0.7)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(16, y), Offset(16 + bar, y), sp);
    canvas.drawLine(Offset(16, y - 5), Offset(16, y + 5), sp);
    canvas.drawLine(Offset(16 + bar, y - 5), Offset(16 + bar, y + 5), sp);
    _label(canvas, Offset(16 + bar / 2, y - 12), '${barMeters.toStringAsFixed(0)} m',
        textColor, bg, 10, false);

    if (faces.isEmpty) {
      _label(canvas, Offset(size.width / 2, size.height / 2),
          'O desenho do telhado aparece aqui', textColor, bg, 13, false);
    }
  }

  void _label(Canvas canvas, Offset center, String text, Color color, Color bg,
      double fontSize, bool bold) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(
        center: center, width: tp.width + 8, height: tp.height + 4);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)),
        Paint()..color = bg.withValues(alpha: 0.85));
    tp.paint(canvas, Offset(r.left + 4, r.top + 2));
  }

  @override
  bool shouldRepaint(covariant _RoofPainter old) => true;
}
