import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taos_roof_ar/taos_roof_ar.dart';

import '../../auth/domain/models/user_model.dart';
import '../data/repositories/roof_scan_repository.dart';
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

  Future<void> _openEditor(RoofScanModel scan) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RoofScanEditorPage(scan: scan, currentUser: widget.currentUser),
    ));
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
      ).copyWith(faces: RoofScanRepository.facesFromAr(result));
      await _openEditor(scan);
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Falha no escaneamento.')),
      );
    }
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
            'Caminhe sobre o telhado marcando os cantos de cada água. O app desenha a planta 2D com as medidas, que você pode editar.',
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
