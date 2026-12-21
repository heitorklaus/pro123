import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../data/repositories/monitoring_repository.dart';
import '../../domain/models/monitoring_models.dart';
import 'monitoring_ui.dart';

/// 🔔 Avisos da usina no WhatsApp do ADMIN da conta (o cliente nunca recebe).
/// Verificação de problema em horários fixos + resumo diário opcional + teste.
class PlantNotifyDialog extends StatefulWidget {
  final MonitoringPlant plant;
  final MonitoringRepository repository;
  final String companyId;
  final String userId;

  const PlantNotifyDialog({
    super.key,
    required this.plant,
    required this.repository,
    required this.companyId,
    required this.userId,
  });

  static Future<void> show(
    BuildContext context, {
    required MonitoringPlant plant,
    required MonitoringRepository repository,
    required String companyId,
    required String userId,
  }) =>
      showDialog(
        context: context,
        builder: (_) => PlantNotifyDialog(plant: plant, repository: repository, companyId: companyId, userId: userId),
      );

  @override
  State<PlantNotifyDialog> createState() => _PlantNotifyDialogState();
}

class _PlantNotifyDialogState extends State<PlantNotifyDialog> {
  late bool _enabled;
  late int _interval;
  late int _start;
  late int _end;
  late bool _summary;
  late int _summaryHour;
  bool _saving = false;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final n = widget.plant.notify;
    _enabled = n.enabled;
    _interval = const [2, 4, 6, 24].contains(n.intervalHours) ? n.intervalHours : 4;
    _start = n.startHour.clamp(5, 12);
    _end = n.endHour.clamp(12, 20);
    _summary = n.dailySummary;
    _summaryHour = n.summaryHour.clamp(15, 21);
  }

  PlantAdminNotify get _preview => PlantAdminNotify(
        enabled: _enabled,
        intervalHours: _interval,
        startHour: _start,
        endHour: _interval >= 24 ? _start : _end,
        dailySummary: _summary,
        summaryHour: _summaryHour,
      );

  Map<String, dynamic> get _values => {
        'enabled': _enabled,
        'intervalHours': _interval,
        'startHour': _start,
        'endHour': _interval >= 24 ? _start : _end,
        'dailySummary': _summary,
        'summaryHour': _summaryHour,
      };

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.repository.setAdminNotify(widget.plant.id, _values);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _snack('Erro ao salvar: $e', AppColors.error);
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    final r = await widget.repository.requestNotifyTest(
      plantId: widget.plant.id,
      companyId: widget.companyId,
      requestedBy: widget.userId,
    );
    if (!mounted) return;
    setState(() => _testing = false);
    if (r == null) {
      _snack('O bot não respondeu. Tente de novo em instantes.', AppColors.warning);
    } else {
      _snack((r['message'] ?? '').toString(), r['status'] == 'done' ? AppColors.success : AppColors.error);
    }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    TextStyle t(double s, {Color? c, FontWeight w = FontWeight.w500}) =>
        AppTheme.font(fontSize: s, color: c ?? p.text, fontWeight: w);
    Widget hourDrop(int value, List<int> hours, ValueChanged<int> onChanged) => DropdownButton<int>(
          value: value,
          underline: const SizedBox(),
          dropdownColor: p.card,
          style: t(13),
          items: [for (final h in hours) DropdownMenuItem(value: h, child: Text('${h}h'))],
          onChanged: (v) => v == null ? null : setState(() => onChanged(v)),
        );

    return Dialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Icon(Icons.notifications_active_rounded, color: AppColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Avisos no WhatsApp', style: t(18, w: FontWeight.w800)),
                  Text(widget.plant.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t(13, c: p.textSec)),
                ]),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: p.muted)),
            ]),
            const SizedBox(height: 6),
            Text('Só os admins da conta recebem. O cliente nunca recebe estes avisos.', style: t(12, c: p.muted)),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
              title: Text('Avisar problemas desta usina', style: t(14, w: FontWeight.w700)),
              subtitle: Text('Sem comunicação, alarme do inversor ou sem geração no dia.', style: t(12, c: p.textSec)),
            ),
            if (_enabled) ...[
              const SizedBox(height: 6),
              Text('Verificar', style: t(12.5, c: p.muted)),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final h in const [2, 4, 6, 24])
                  ChoiceChip(
                    label: Text(h == 24 ? '1x por dia' : 'a cada $h h'),
                    selected: _interval == h,
                    onSelected: (_) => setState(() => _interval = h),
                  ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Text(_interval >= 24 ? 'Às ' : 'Das ', style: t(13)),
                hourDrop(_start, const [5, 6, 7, 8, 9, 10, 11, 12], (v) => _start = v),
                if (_interval < 24) ...[
                  Text(' às ', style: t(13)),
                  hourDrop(_end, const [12, 13, 14, 15, 16, 17, 18, 19, 20], (v) => _end = v),
                ],
              ]),
              Text('Horários: ${_preview.checkHoursLabel}. Se continuar com problema, avisa de novo a cada verificação.',
                  style: t(12, c: p.textSec)),
              Text('Inversor offline antes das 8h e depois das 17h é normal (sem sol) e não gera aviso.',
                  style: t(11.5, c: p.muted)),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _summary,
                onChanged: (v) => setState(() => _summary = v),
                title: Text('Resumo diário da usina', style: t(14, w: FontWeight.w700)),
                subtitle: Text('Geração do dia, comparação com ontem, mês, status e clima.', style: t(12, c: p.textSec)),
              ),
              if (_summary)
                Row(children: [
                  Text('Enviar às ', style: t(13)),
                  hourDrop(_summaryHour, const [15, 16, 17, 18, 19, 20, 21], (v) => _summaryHour = v),
                  Text(' (fuso do estado do cliente)', style: t(12, c: p.muted)),
                ]),
            ],
            const SizedBox(height: 18),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: [
              OutlinedButton.icon(
                onPressed: _testing ? null : _test,
                icon: _testing
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded, size: 16),
                label: const Text('TESTAR NO MEU WHATSAPP'),
              ),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'SALVANDO...' : 'SALVAR'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
