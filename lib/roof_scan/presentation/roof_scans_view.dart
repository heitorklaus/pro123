import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taos_roof_ar/taos_roof_ar.dart';

import '../../auth/domain/models/user_model.dart';
import '../data/repositories/roof_scan_repository.dart';
import '../data/services/drone_photo_service.dart';
import '../data/services/roof_photo_ai_service.dart';
import '../domain/models/roof_scan_model.dart';
import 'roof_scan_editor_page.dart';

String _fmt(double v, [int digits = 1]) =>
    v.toStringAsFixed(digits).replaceAll('.', ',');

/// Lista de escaneamentos de telhado + botões para escanear ou desenhar.
class RoofScansView extends StatefulWidget {
  final UserModel? currentUser;

  const RoofScansView({super.key, this.currentUser});

  @override
  State<RoofScansView> createState() => _RoofScansViewState();
}

class _RoofScansViewState extends State<RoofScansView> {
  final _repo = RoofScanRepository();
  late Stream<List<RoofScanModel>> _stream;
  RoofArSupport? _support;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _stream = _repo.watchScans(widget.currentUser);
    TaosRoofAr.checkSupport().then((s) {
      if (mounted) setState(() => _support = s);
    });
  }

  @override
  void didUpdateWidget(covariant RoofScansView old) {
    super.didUpdateWidget(old);
    if (old.currentUser?.uid != widget.currentUser?.uid) {
      _stream = _repo.watchScans(widget.currentUser);
    }
  }

  Future<void> _openEditor(RoofScanModel scan, {Uint8List? photo}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RoofScanEditorPage(
        scan: scan,
        currentUser: widget.currentUser,
        initialPhoto: photo,
      ),
    ));
  }

  /// Foto de drone tirada de cima → escala → IA desenha as águas → editor.
  Future<void> _importDronePhoto() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
    );
    if (files.isEmpty || !mounted) return;
    final Uint8List bytes;
    try {
      bytes = await files.first.readAsBytes();
    } catch (e) {
      _snack('Não foi possível ler o arquivo: $e');
      return;
    }
    if (!mounted) return;

    final status = ValueNotifier<String>('Lendo a foto…');
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(
                child: ValueListenableBuilder<String>(
                  valueListenable: status,
                  builder: (_, v, __) => Text(v),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    PreparedDronePhoto photo;
    try {
      photo = await DronePhotoService.prepare(bytes);
    } catch (e) {
      nav.pop();
      _snack('Não foi possível abrir a foto: $e');
      return;
    }
    nav.pop();
    if (!mounted) return;

    final scale = await _askScale(photo);
    if (scale == null || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Expanded(child: Text('A IA está desenhando o telhado…')),
            ],
          ),
        ),
      ),
    );
    AiRoofPhotoResult? ai;
    String? aiError;
    try {
      ai = await RoofPhotoAiService.detect(photo.jpeg);
    } catch (e) {
      aiError = e.toString().replaceFirst('Exception: ', '');
    }
    nav.pop();
    if (!mounted) return;

    final faces = ai == null
        ? <RoofFace>[]
        : RoofScanRepository.facesFromAiPhoto(
            ai,
            widthPx: photo.width,
            heightPx: photo.height,
            metersPerPixel: scale,
            yawDeg: photo.meta.gimbalYaw ?? 0,
          );
    final notes = [
      if (ai != null && ai.roofType.isNotEmpty) 'Telhado: ${ai.roofType}.',
      if (ai != null && ai.obstacles.isNotEmpty) 'Obstáculos: ${ai.obstacles.join(', ')}.',
      if (photo.meta.gimbalYaw == null)
        'Orientação: a foto não informa o norte; confira o caimento de cada água.',
    ].join(' ');
    final scan = RoofScanRepository.newScan(widget.currentUser, source: 'drone_photo')
        .copyWith(
      faces: faces,
      notes: notes,
      photoMetersPerPixel: scale,
      photoWidthPx: photo.width,
      photoHeightPx: photo.height,
    );
    if (aiError != null) {
      _snack('A IA não desenhou o telhado ($aiError). Use "Desenhar água" sobre a foto.');
    }
    await _openEditor(scan, photo: photo.jpeg);
  }

  /// Mostra a escala lida da foto e pede a altura do telhado. Devolve metros por pixel.
  Future<double?> _askScale(PreparedDronePhoto photo) async {
    final m = photo.meta;
    final roofH = TextEditingController(text: '4');
    return showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        final h = double.tryParse(roofH.text.replaceAll(',', '.')) ?? 4;
        final mpp = photo.metersPerPixel(roofHeight: h);
        return AlertDialog(
          title: const Text('Escala da foto'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!m.isNadir)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Atenção: a câmera não estava apontada reto para baixo. '
                    'As medidas ficam distorcidas; prefira uma foto a 90°.',
                    style: TextStyle(color: Colors.orange),
                  ),
                ),
              if (m.canComputeScale) ...[
                Text('Drone ${m.camera.isEmpty ? '' : '(${m.camera}) '}'
                    'a ${_fmt(m.relativeAltitude!)} m do ponto de decolagem, '
                    'lente ${m.focal35mm!.toStringAsFixed(0)} mm.'),
                const SizedBox(height: 8),
                TextField(
                  controller: roofH,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Altura do telhado em relação à decolagem (m)',
                  ),
                  onChanged: (_) => setD(() {}),
                ),
                const SizedBox(height: 8),
                Text(mpp == null
                    ? 'Altura inválida.'
                    : 'Cada pixel vale ${_fmt(mpp * 100)} cm. A foto cobre '
                        '${_fmt(mpp * photo.width)} × ${_fmt(mpp * photo.height)} m.'),
              ] else
                const Text(
                  'A foto não informa a altura do voo nem a lente. '
                  'Vou usar uma escala provisória: no editor, use "Calibrar escala" '
                  'marcando uma medida que você conhece.',
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                mpp ??
                    RoofScanRepository.fallbackMetersPerPixel(photo.width, photo.height),
              ),
              child: const Text('Continuar'),
            ),
          ],
        );
      }),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _startScan() async {
    final go = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => const _ScanTipsSheet(),
    );
    if (go != true) return;
    try {
      final result = await TaosRoofAr.startScan();
      if (!mounted || result == null) return;
      if (result.faces.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Nenhuma água foi fechada no escaneamento.')));
        return;
      }
      final scan = RoofScanRepository.newScan(
        widget.currentUser,
        source: RoofScanRepository.sourceFromAr(result),
      ).copyWith(
        faces: RoofScanRepository.facesFromAr(result),
        notes: _approxNote(result),
      );
      if (result.approxPoints > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.orange.shade800,
          content: Text(
              '${result.approxPoints} canto(s) com medida aproximada. Confira as medidas no editor.'),
        ));
      }
      await _openEditor(scan);
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Falha no escaneamento.')),
      );
    }
  }

  /// Avisa nas observações quais águas têm cantos sem leitura da superfície.
  static String _approxNote(RoofArScanResult r) {
    if (r.approxPoints == 0) return '';
    final parts = <String>[];
    for (var i = 0; i < r.faces.length; i++) {
      final n = r.faces[i].approxPoints;
      if (n > 0) parts.add('Água ${i + 1}: $n');
    }
    return 'Medida aproximada (sem leitura da superfície) — confira: '
        '${parts.join(', ')}.';
  }

  Future<void> _newManual() =>
      _openEditor(RoofScanRepository.newScan(widget.currentUser));

  Future<void> _delete(RoofScanModel s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir escaneamento?'),
        content: Text('"${s.title}" será apagado. Isso não pode ser desfeito.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Excluir')),
        ],
      ),
    );
    if (ok == true) await _repo.delete(s.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final support = _support;
    final canScan = support?.supported == true;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Escaneamento de Telhado',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            'Caminhe sobre o telhado marcando os cantos de cada água, ou importe uma foto de drone tirada de cima. O app desenha a planta 2D com as medidas, que você pode editar.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: canScan ? _startScan : null,
                icon: const Icon(Icons.view_in_ar_rounded),
                label: Text(support?.lidar == true
                    ? 'Escanear com a câmera (LiDAR)'
                    : 'Escanear com a câmera'),
              ),
              OutlinedButton.icon(
                onPressed: _importDronePhoto,
                icon: const Icon(Icons.flight_rounded),
                label: const Text('Importar foto de drone'),
              ),
              OutlinedButton.icon(
                onPressed: _newManual,
                icon: const Icon(Icons.draw_rounded),
                label: const Text('Desenhar à mão'),
              ),
            ],
          ),
          if (support != null && !support.supported) ...[
            const SizedBox(height: 10),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: Text(support.reason.isEmpty
                    ? 'Este aparelho não tem suporte a realidade aumentada.'
                    : support.reason),
                subtitle: const Text('Você ainda pode desenhar o telhado à mão.'),
              ),
            ),
          ] else if (support != null && support.reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(support.reason, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Buscar por nome ou cliente',
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<RoofScanModel>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Erro ao carregar: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data!
                    .where((s) =>
                        _query.isEmpty ||
                        s.title.toLowerCase().contains(_query) ||
                        s.clientName.toLowerCase().contains(_query))
                    .toList();
                if (list.isEmpty) {
                  return const Center(child: Text('Nenhum telhado escaneado ainda.'));
                }
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final s = list[i];
                    final date =
                        '${s.updatedAt.day.toString().padLeft(2, '0')}/${s.updatedAt.month.toString().padLeft(2, '0')}/${s.updatedAt.year}';
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.roofing_rounded)),
                        title: Text(s.title),
                        subtitle: Text([
                          if (s.clientName.isNotEmpty) s.clientName,
                          '${s.faces.length} água(s) • ${_fmt(s.totalRealArea)} m² • ~${s.estimatedModules} módulos',
                          '${s.sourceLabel} • $date',
                        ].join('\n')),
                        isThreeLine: true,
                        onTap: () => _openEditor(s),
                        trailing: IconButton(
                          tooltip: 'Excluir',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => _delete(s),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanTipsSheet extends StatelessWidget {
  const _ScanTipsSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tip(IconData icon, String text) => ListTile(
          dense: true,
          leading: Icon(icon),
          title: Text(text),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Como escanear', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            tip(Icons.health_and_safety_rounded,
                'Segurança primeiro: use EPI e linha de vida ao andar no telhado.'),
            tip(Icons.slow_motion_video_rounded,
                'Mova o celular devagar por alguns segundos até a mira ficar verde.'),
            tip(Icons.control_point_rounded,
                'Mire em cada canto da água (até 5 m) e toque em "+ Marcar canto".'),
            tip(Icons.check_circle_outline_rounded,
                'Toque em "Fechar água", passe para a próxima e, no fim, em "Concluir".'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Começar'),
            ),
          ],
        ),
      ),
    );
  }
}
