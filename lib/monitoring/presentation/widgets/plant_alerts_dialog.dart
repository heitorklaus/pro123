import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../data/repositories/monitoring_repository.dart';
import '../../domain/models/monitoring_models.dart';
import 'brand_logo.dart';
import 'monitoring_ui.dart';

/// Alertas de usina (parada, sem comunicação, alarme, conta com erro).
/// Usado pelo sino do Monitoramento e pelo popup do Dashboard.
class PlantAlertsDialog extends StatefulWidget {
  final MonitoringRepository repository;
  final String companyId;
  final String userName;

  /// Popup do Dashboard: mostra só o que precisa de atenção e o botão de abrir o módulo.
  final VoidCallback? onOpenMonitoring;

  const PlantAlertsDialog({
    super.key,
    required this.repository,
    required this.companyId,
    required this.userName,
    this.onOpenMonitoring,
  });

  static Future<void> show(
    BuildContext context, {
    required MonitoringRepository repository,
    required String companyId,
    required String userName,
    VoidCallback? onOpenMonitoring,
  }) =>
      showDialog(
        context: context,
        builder: (_) => PlantAlertsDialog(
          repository: repository,
          companyId: companyId,
          userName: userName,
          onOpenMonitoring: onOpenMonitoring,
        ),
      );

  @override
  State<PlantAlertsDialog> createState() => _PlantAlertsDialogState();
}

class _PlantAlertsDialogState extends State<PlantAlertsDialog> {
  late final Stream<List<MonitoringAlert>> _stream = widget.repository.alertsStream(widget.companyId);
  final Set<String> _busy = {};
  bool _checking = false;
  static final _fmt = DateFormat('dd/MM HH:mm');

  bool get _isPopup => widget.onOpenMonitoring != null;

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AppColors.error : AppColors.success,
    ));
  }

  Future<void> _ack(List<MonitoringAlert> alerts) async {
    if (alerts.isEmpty) return;
    setState(() => _busy.addAll(alerts.map((a) => a.id)));
    try {
      await widget.repository.ackAlerts(alerts.map((a) => a.id).toList(), byName: widget.userName);
      _toast(alerts.length == 1
          ? 'Ciente. Você só será avisado de novo se surgir um problema novo.'
          : '${alerts.length} alertas confirmados.');
    } catch (e) {
      _toast('Não foi possível confirmar: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy.removeAll(alerts.map((a) => a.id)));
    }
  }

  Future<void> _checkNow() async {
    setState(() => _checking = true);
    try {
      final r = await widget.repository.checkAlertsNow();
      if (r['ok'] == false) throw Exception(r['error']);
      _toast('Verificação feita: ${r['open'] ?? 0} problema(s) aberto(s), ${r['opened'] ?? 0} novo(s). '
          'Os avisos por WhatsApp e push saem em instantes.');
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Dialog(
      backgroundColor: p.card,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 640),
        child: StreamBuilder<List<MonitoringAlert>>(
          stream: _stream,
          builder: (context, snap) {
            var alerts = snap.data ?? const <MonitoringAlert>[];
            if (_isPopup) alerts = alerts.where((a) => a.needsAttention).toList();
            final pending = alerts.where((a) => a.needsAttention).toList();
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.notifications_active_rounded, color: Color(0xFFEF4444)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_isPopup ? 'Alerta de Usinas — Monitoramento' : 'Alertas das usinas',
                          style: AppTheme.font(fontSize: 17, fontWeight: FontWeight.w800, color: p.text)),
                      Text(
                        pending.isEmpty
                            ? 'Nenhum problema esperando confirmação.'
                            : '${pending.length} problema(s) esperando confirmação. Até alguém dar "ciente", '
                                'o aviso se repete todo dia às 10h.',
                        style: AppTheme.font(fontSize: 12, color: p.textSec),
                      ),
                    ]),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: p.muted)),
                ]),
                const SizedBox(height: 14),
                if (snap.connectionState == ConnectionState.waiting && !snap.hasData)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else if (alerts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Column(children: [
                        const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 40),
                        const SizedBox(height: 8),
                        Text('Tudo certo com as usinas.', style: AppTheme.font(fontSize: 14, color: p.textSec)),
                      ]),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: alerts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _tile(p, alerts[i]),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                  if (!_isPopup)
                    OutlinedButton.icon(
                      onPressed: _checking ? null : _checkNow,
                      icon: _checking
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.radar_rounded, size: 18),
                      label: const Text('VERIFICAR AGORA'),
                    ),
                  if (_isPopup)
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onOpenMonitoring!();
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('ABRIR MONITORAMENTO'),
                    ),
                  if (pending.length > 1)
                    FilledButton.icon(
                      onPressed: _busy.isNotEmpty ? null : () => _ack(pending),
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: const Text('ESTOU CIENTE DE TODOS'),
                    ),
                  if (_isPopup)
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: p.input, foregroundColor: p.text),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('FECHAR'),
                    ),
                ]),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _tile(MonPalette p, MonitoringAlert a) {
    final busy = _busy.contains(a.id);
    final String state;
    final Color stateColor;
    if (!a.isOpen) {
      state = 'Voltou ao normal ${a.resolvedAt != null ? _fmt.format(a.resolvedAt!) : ''}';
      stateColor = AppColors.success;
    } else if (a.acked) {
      state = 'Ciente: ${a.ackedBy ?? '—'}${a.ackedVia == 'whatsapp' ? ' (WhatsApp)' : ''}'
          '${a.ackedAt != null ? ' • ${_fmt.format(a.ackedAt!)}' : ''}';
      stateColor = p.muted;
    } else {
      state = 'Desde ${a.openedAt != null ? _fmt.format(a.openedAt!) : '—'}';
      stateColor = a.color;
    }
    return Opacity(
      opacity: a.needsAttention ? 1 : 0.7,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: a.needsAttention ? a.color.withValues(alpha: 0.5) : p.border),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(a.isOpen ? a.icon : Icons.check_circle_rounded, color: a.isOpen ? a.color : AppColors.success, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(a.plantName, style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                if (a.brand != null) BrandLogo(a.brand!, size: 14),
                Text(a.title.toUpperCase(),
                    style: AppTheme.font(fontSize: 10, fontWeight: FontWeight.w800, color: a.color, letterSpacing: 0.5)),
              ]),
              if ((a.clientName ?? '').isNotEmpty)
                Text('Cliente: ${a.clientName}', style: AppTheme.font(fontSize: 11, color: p.textSec)),
              const SizedBox(height: 2),
              Text(a.detail, style: AppTheme.font(fontSize: 12, color: p.textSec)),
              const SizedBox(height: 4),
              Text(state, style: AppTheme.font(fontSize: 11, fontWeight: FontWeight.w600, color: stateColor)),
            ]),
          ),
          if (a.needsAttention) ...[
            const SizedBox(width: 8),
            busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : OutlinedButton(
                    onPressed: () => _ack([a]),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('ESTOU CIENTE', style: TextStyle(fontSize: 11)),
                  ),
          ],
        ]),
      ),
    );
  }
}
