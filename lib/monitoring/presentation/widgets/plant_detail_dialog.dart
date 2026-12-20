import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../clients/data/repositories/client_repository.dart';
import '../../../clients/domain/models/client_model.dart';
import '../../data/repositories/monitoring_repository.dart';
import '../../domain/models/monitoring_models.dart';
import 'monitoring_ui.dart';

/// Detalhe da usina: indicadores, gráfico dos últimos 30 dias e vínculo com cliente.
class PlantDetailDialog extends StatelessWidget {
  final MonitoringPlant plant;
  final MonitoringRepository repository;
  final String companyId;
  const PlantDetailDialog({super.key, required this.plant, required this.repository, required this.companyId});

  static Future<void> show(BuildContext context, MonitoringPlant plant, MonitoringRepository repo, String companyId) =>
      showDialog(
        context: context,
        builder: (_) => PlantDetailDialog(plant: plant, repository: repo, companyId: companyId),
      );

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Dialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              BrandChip(plant.brand, fallback: plant.brandId),
              const SizedBox(width: 10),
              Expanded(
                child: Text(plant.name,
                    style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w800, color: p.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              StatusChip(plant.status),
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: p.muted)),
            ]),
            const SizedBox(height: 4),
            Text('Potência instalada ${fmtKwp(plant.capacityKwp)} • atualizado ${fmtAgo(plant.syncedAt)}',
                style: AppTheme.font(fontSize: 12, color: p.textSec)),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 600 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                SizedBox(
                    width: w,
                    child: KpiTile(
                        label: 'Agora',
                        value: fmtPower(plant.currentPowerKw),
                        icon: Icons.bolt_rounded,
                        color: AppColors.accent)),
                SizedBox(
                    width: w,
                    child: KpiTile(
                        label: 'Hoje',
                        value: fmtEnergy(plant.todayKwh),
                        icon: Icons.wb_sunny_rounded,
                        color: AppColors.success,
                        sub: plant.todayYield == null
                            ? null
                            : '${plant.todayYield!.toStringAsFixed(2).replaceAll('.', ',')} kWh/kWp')),
                SizedBox(
                    width: w,
                    child: KpiTile(
                        label: 'No mês',
                        value: fmtEnergy(plant.monthKwh),
                        icon: Icons.calendar_month_rounded,
                        color: AppColors.info)),
                SizedBox(
                    width: w,
                    child: KpiTile(
                        label: 'Total',
                        value: fmtEnergy(plant.totalKwh),
                        icon: Icons.all_inclusive_rounded,
                        color: AppColors.primary)),
              ]);
            }),
            const SizedBox(height: 20),
            Text('Geração diária (últimos 30 dias)',
                style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
            const SizedBox(height: 10),
            StreamBuilder<List<DailyGeneration>>(
              stream: repository.dailyStream(plant.id),
              builder: (_, snap) => snap.hasData
                  ? DailyBarsChart(data: snap.data!)
                  : const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
            ),
            const SizedBox(height: 20),
            _ClientLinker(plant: plant, repository: repository, companyId: companyId),
          ]),
        ),
      ),
    );
  }
}

class _ClientLinker extends StatefulWidget {
  final MonitoringPlant plant;
  final MonitoringRepository repository;
  final String companyId;
  const _ClientLinker({required this.plant, required this.repository, required this.companyId});

  @override
  State<_ClientLinker> createState() => _ClientLinkerState();
}

class _ClientLinkerState extends State<_ClientLinker> {
  late String? _clientId = widget.plant.clientId;
  late String? _clientName = widget.plant.clientName;
  bool _saving = false;

  Future<void> _save(ClientModel? c) async {
    setState(() => _saving = true);
    try {
      await widget.repository.linkClient(widget.plant.id, clientId: c?.id, clientName: c?.name);
      setState(() {
        _clientId = c?.id;
        _clientName = c?.name;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erro ao vincular: $e'), backgroundColor: AppColors.error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.input, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cliente do CRM', style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
        const SizedBox(height: 8),
        StreamBuilder<List<ClientModel>>(
          stream: ClientRepository().getClientsStream(companyId: widget.companyId),
          builder: (context, snap) {
            final clients = snap.data ?? const <ClientModel>[];
            return Autocomplete<ClientModel>(
              initialValue: TextEditingValue(text: _clientName ?? ''),
              displayStringForOption: (c) => c.name,
              optionsBuilder: (v) {
                final q = v.text.toLowerCase().trim();
                return clients.where((c) => q.isEmpty || c.name.toLowerCase().contains(q)).take(20);
              },
              onSelected: _save,
              fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
                controller: controller,
                focusNode: focus,
                enabled: !_saving,
                decoration: monInput(
                  context,
                  _clientId == null ? 'Vincular a um cliente (busque pelo nome)' : 'Cliente vinculado',
                  suffix: _clientId == null
                      ? const Icon(Icons.search_rounded)
                      : IconButton(
                          tooltip: 'Desvincular',
                          icon: const Icon(Icons.link_off_rounded),
                          onPressed: () {
                            controller.clear();
                            _save(null);
                          },
                        ),
                ),
              ),
            );
          },
        ),
      ]),
    );
  }
}
