import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../auth/domain/models/user_model.dart';
import '../data/repositories/monitoring_repository.dart';
import '../domain/models/monitoring_models.dart';
import 'widgets/add_inverter_account_dialog.dart';
import 'widgets/inverter_accounts_dialog.dart';
import 'widgets/monitoring_ui.dart';
import 'widgets/plant_alerts_dialog.dart';
import 'widgets/plant_detail_dialog.dart';
import 'widgets/plant_notify_dialog.dart';

/// ☀️ Monitoramento de Inversores — miolo do SPA (Dashboard).
/// Cada ADMIN conecta as contas dos portais (Growatt, GoodWe, Huawei, Deye...)
/// e acompanha a geração de todas as usinas que administra.
class MonitoringView extends StatefulWidget {
  final UserModel? currentUser;
  const MonitoringView({super.key, this.currentUser});

  @override
  State<MonitoringView> createState() => _MonitoringViewState();
}

enum _Filter { all, online, problem, unlinked, notifying }

class _MonitoringViewState extends State<MonitoringView> {
  final _repo = MonitoringRepository();
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;
  InverterBrand? _brand;
  late final Stream<List<MonitoringPlant>> _plants;
  late final Stream<List<MonitoringAlert>> _alerts;

  String get _companyId => widget.currentUser?.effectiveCompanyId ?? '';

  @override
  void initState() {
    super.initState();
    _plants = _repo.plantsStream(_companyId);
    _alerts = _repo.alertsStream(_companyId);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _addAccount() async {
    final n = await AddInverterAccountDialog.show(context, _repo);
    if (n != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Conta conectada: $n usina(s) importada(s). Vincule cada uma ao cliente.'),
        backgroundColor: AppColors.success,
      ));
    }
  }

  List<MonitoringPlant> _apply(List<MonitoringPlant> all) {
    final q = _search.text.toLowerCase().trim();
    return all.where((pl) {
      if (_brand != null && pl.brand != _brand) return false;
      switch (_filter) {
        case _Filter.online:
          if (pl.status != PlantStatus.online) return false;
          break;
        case _Filter.problem:
          if (pl.status != PlantStatus.offline && pl.status != PlantStatus.alarm) return false;
          break;
        case _Filter.unlinked:
          if (pl.isLinked) return false;
          break;
        case _Filter.notifying:
          if (!pl.notify.enabled) return false;
          break;
        case _Filter.all:
          break;
      }
      if (q.isEmpty) return true;
      return pl.name.toLowerCase().contains(q) || (pl.clientName ?? '').toLowerCase().contains(q);
    }).toList()
      // Problemas primeiro, depois por nome.
      ..sort((a, b) {
        int rank(MonitoringPlant x) =>
            x.status == PlantStatus.offline || x.status == PlantStatus.alarm ? 0 : 1;
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 768;
      if (!(widget.currentUser?.isAdmin ?? false)) {
        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          child: Center(
            child: Text('O monitoramento de inversores é exclusivo do ADMIN da conta.',
                style: AppTheme.font(color: p.textSec)),
          ),
        );
      }
      return SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: StreamBuilder<List<MonitoringPlant>>(
          stream: _plants,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Erro ao carregar usinas: ${snap.error}', style: AppTheme.font(color: AppColors.error)));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!;
            final visible = _apply(all);
            return Padding(
              padding: EdgeInsets.all(isMobile ? 14 : 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(p, isMobile),
                const SizedBox(height: 18),
                if (all.isEmpty)
                  Expanded(child: _emptyState(p))
                else ...[
                  _kpis(all, constraints.maxWidth - (isMobile ? 28 : 48)),
                  const SizedBox(height: 16),
                  _filters(p, all),
                  const SizedBox(height: 12),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(child: Text('Nenhuma usina com esse filtro.', style: AppTheme.font(color: p.muted)))
                        : isMobile
                            ? _cards(visible)
                            : _table(p, visible),
                  ),
                ],
              ]),
            );
          },
        ),
      );
    });
  }

  Widget _header(MonPalette p, bool isMobile) {
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Monitoramento de Inversores',
          style: AppTheme.font(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.w800, color: p.text)),
      const SizedBox(height: 2),
      Text('Geração das usinas dos seus clientes, atualizada a cada 15 minutos.',
          style: AppTheme.font(fontSize: 13, color: p.textSec)),
    ]);
    final actions = Wrap(spacing: 8, runSpacing: 8, children: [
      StreamBuilder<List<MonitoringAlert>>(
        stream: _alerts,
        builder: (context, snap) {
          final n = (snap.data ?? const []).where((a) => a.needsAttention).length;
          return OutlinedButton.icon(
            onPressed: () => PlantAlertsDialog.show(
              context,
              repository: _repo,
              companyId: _companyId,
              userName: widget.currentUser?.name ?? 'Admin',
            ),
            style: n > 0
                ? OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: const BorderSide(color: Color(0xFFEF4444)),
                  )
                : null,
            icon: Icon(n > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18),
            label: Text(n > 0 ? 'ALERTAS ($n)' : 'ALERTAS'),
          );
        },
      ),
      OutlinedButton.icon(
        onPressed: () => InverterAccountsDialog.show(context, _repo, _companyId),
        icon: const Icon(Icons.vpn_key_rounded, size: 18),
        label: const Text('CONTAS'),
      ),
      FilledButton.icon(
        onPressed: _addAccount,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('CONECTAR INVERSOR'),
      ),
    ]);
    if (isMobile) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: 10), actions]);
    }
    return Row(children: [Expanded(child: title), actions]);
  }

  Widget _emptyState(MonPalette p) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.solar_power_rounded, color: AppColors.accent, size: 36),
            ),
            const SizedBox(height: 16),
            Text('Conecte o primeiro inversor',
                style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w800, color: p.text)),
            const SizedBox(height: 6),
            Text(
              'Informe o login do portal da marca (Growatt, GoodWe, Huawei ou Deye). Com a sua conta de instalador, '
              'todas as usinas que você administra entram de uma vez.',
              textAlign: TextAlign.center,
              style: AppTheme.font(fontSize: 13, color: p.textSec),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _addAccount,
              icon: const Icon(Icons.add_rounded),
              label: const Text('CONECTAR INVERSOR'),
            ),
          ]),
        ),
      );

  Widget _kpis(List<MonitoringPlant> all, double width) {
    double sum(double? Function(MonitoringPlant) f) => all.fold(0, (a, pl) => a + (f(pl) ?? 0));
    final online = all.where((p) => p.status == PlantStatus.online).length;
    final problems = all.where((p) => p.status == PlantStatus.offline || p.status == PlantStatus.alarm).length;
    final tiles = [
      KpiTile(
          label: 'Usinas',
          value: '${all.length}',
          icon: Icons.solar_power_rounded,
          color: AppColors.primary,
          sub: fmtKwp(sum((p) => p.capacityKwp))),
      KpiTile(
          label: 'Com problema',
          value: '$problems',
          icon: Icons.warning_amber_rounded,
          color: problems > 0 ? AppColors.error : AppColors.success,
          sub: '$online online agora'),
      KpiTile(
          label: 'Potência agora',
          value: fmtPower(sum((p) => p.currentPowerKw)),
          icon: Icons.bolt_rounded,
          color: AppColors.accent),
      KpiTile(
          label: 'Geração hoje',
          value: fmtEnergy(sum((p) => p.todayKwh)),
          icon: Icons.wb_sunny_rounded,
          color: AppColors.success),
      KpiTile(
          label: 'Geração no mês',
          value: fmtEnergy(sum((p) => p.monthKwh)),
          icon: Icons.calendar_month_rounded,
          color: AppColors.info),
    ];
    final cols = width > 1100 ? 5 : (width > 700 ? 3 : 2);
    final w = (width - (cols - 1) * 12) / cols;
    return Wrap(spacing: 12, runSpacing: 12, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
  }

  Widget _filters(MonPalette p, List<MonitoringPlant> all) {
    final brands = all.map((e) => e.brand).whereType<InverterBrand>().toSet().toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    ChoiceChip chip(String label, _Filter f) => ChoiceChip(
          label: Text(label),
          selected: _filter == f,
          onSelected: (_) => setState(() => _filter = f),
        );
    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(
        width: 260,
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: monInput(context, 'Buscar usina ou cliente', suffix: const Icon(Icons.search_rounded)),
        ),
      ),
      chip('Todas', _Filter.all),
      chip('Online', _Filter.online),
      chip('Com problema', _Filter.problem),
      chip('Sem cliente', _Filter.unlinked),
      ChoiceChip(
        avatar: Icon(Icons.notifications_active_rounded,
            size: 16, color: _filter == _Filter.notifying ? null : AppColors.accent),
        label: Text('Avisando no WhatsApp (${all.where((e) => e.notify.enabled).length})'),
        selected: _filter == _Filter.notifying,
        onSelected: (_) => setState(() => _filter = _Filter.notifying),
      ),
      if (brands.length > 1)
        DropdownButton<InverterBrand?>(
          value: _brand,
          hint: const Text('Marca'),
          underline: const SizedBox(),
          items: [
            const DropdownMenuItem(value: null, child: Text('Todas as marcas')),
            for (final b in brands) DropdownMenuItem(value: b, child: Text(b.label)),
          ],
          onChanged: (b) => setState(() => _brand = b),
        ),
    ]);
  }

  void _open(MonitoringPlant pl) => PlantDetailDialog.show(context, pl, _repo, _companyId);

  /// Liga/desliga rápido o aviso no WhatsApp do admin (mantém os horários escolhidos).
  Future<void> _toggleNotify(MonitoringPlant pl) async {
    final n = pl.notify;
    final on = !n.enabled;
    try {
      await _repo.setAdminNotify(pl.id, {
        'enabled': on,
        'intervalHours': n.intervalHours,
        'startHour': n.startHour,
        'endHour': n.endHour,
        'dailySummary': n.dailySummary,
        'summaryHour': n.summaryHour,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(on
            ? '🔔 ${pl.name}: avisos ligados (${n.checkHoursLabel})'
            : '🔕 ${pl.name}: avisos desligados'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: AppColors.error));
    }
  }

  void _openNotify(MonitoringPlant pl) => PlantNotifyDialog.show(
        context,
        plant: pl,
        repository: _repo,
        companyId: _companyId,
        userId: widget.currentUser?.uid ?? '',
      );

  Widget _notifyButtons(MonitoringPlant pl) {
    final n = pl.notify;
    final tip = !n.enabled
        ? 'Avisos no WhatsApp desligados (clique para ligar)'
        : 'Avisando no WhatsApp: ${n.checkHoursLabel}${n.dailySummary ? ' + resumo às ${n.summaryHour}h' : ''}'
            '${n.lastProblem != null ? '\nÚltimo problema: ${n.lastProblem}' : ''}';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Tooltip(
        message: tip,
        child: IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => _toggleNotify(pl),
          icon: Icon(
            n.enabled ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
            color: n.enabled ? AppColors.accent : MonPalette(context).muted,
            size: 20,
          ),
        ),
      ),
      Tooltip(
        message: 'Configurar avisos e testar',
        child: IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => _openNotify(pl),
          icon: Icon(Icons.tune_rounded, color: MonPalette(context).muted, size: 18),
        ),
      ),
    ]);
  }

  Widget _table(MonPalette p, List<MonitoringPlant> plants) {
    TextStyle head = AppTheme.font(fontSize: 11, fontWeight: FontWeight.w700, color: p.muted, letterSpacing: 0.5);
    Widget cell(String text, {int flex = 1, bool bold = false, TextAlign align = TextAlign.right}) => Expanded(
          flex: flex,
          child: Text(text,
              textAlign: align,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.font(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: p.text)),
        );
    return Container(
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Expanded(flex: 3, child: Text('USINA', style: head)),
            Expanded(flex: 2, child: Text('CLIENTE', style: head)),
            Expanded(flex: 2, child: Text('STATUS', style: head)),
            Expanded(child: Text('AGORA', style: head, textAlign: TextAlign.right)),
            Expanded(child: Text('HOJE', style: head, textAlign: TextAlign.right)),
            Expanded(child: Text('MÊS', style: head, textAlign: TextAlign.right)),
            Expanded(child: Text('ATUALIZADO', style: head, textAlign: TextAlign.right)),
            SizedBox(width: 92, child: Text('WHATSAPP', style: head, textAlign: TextAlign.center)),
          ]),
        ),
        Divider(height: 1, color: p.border),
        Expanded(
          child: ListView.separated(
            itemCount: plants.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
            itemBuilder: (_, i) {
              final pl = plants[i];
              return InkWell(
                onTap: () => _open(pl),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    Expanded(
                      flex: 3,
                      child: Row(children: [
                        BrandChip(pl.brand, fallback: pl.brandId),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(pl.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
                            Text(fmtKwp(pl.capacityKwp), style: AppTheme.font(fontSize: 11, color: p.muted)),
                          ]),
                        ),
                      ]),
                    ),
                    Expanded(
                      flex: 2,
                      child: pl.isLinked
                          ? Text(pl.clientName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.font(fontSize: 13, color: p.text))
                          : Text('+ vincular cliente',
                              style: AppTheme.font(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
                    ),
                    Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: StatusChip(pl.status))),
                    cell(fmtPower(pl.currentPowerKw), bold: true),
                    cell(fmtEnergy(pl.todayKwh)),
                    cell(fmtEnergy(pl.monthKwh)),
                    Expanded(
                      child: Text(fmtAgo(pl.syncedAt),
                          textAlign: TextAlign.right, style: AppTheme.font(fontSize: 12, color: p.muted)),
                    ),
                    SizedBox(width: 92, child: Center(child: _notifyButtons(pl))),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _cards(List<MonitoringPlant> plants) => ListView.separated(
        itemCount: plants.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final p = MonPalette(context);
          final pl = plants[i];
          return InkWell(
            onTap: () => _open(pl),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration:
                  BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  BrandChip(pl.brand, fallback: pl.brandId),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(pl.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                  ),
                  StatusChip(pl.status),
                  _notifyButtons(pl),
                ]),
                const SizedBox(height: 6),
                Text(pl.isLinked ? pl.clientName! : 'Sem cliente vinculado',
                    style: AppTheme.font(fontSize: 12, color: pl.isLinked ? p.textSec : AppColors.primary)),
                const SizedBox(height: 10),
                Row(children: [
                  _mini(p, 'Agora', fmtPower(pl.currentPowerKw)),
                  _mini(p, 'Hoje', fmtEnergy(pl.todayKwh)),
                  _mini(p, 'Mês', fmtEnergy(pl.monthKwh)),
                ]),
              ]),
            ),
          );
        },
      );

  Widget _mini(MonPalette p, String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppTheme.font(fontSize: 11, color: p.muted)),
          Text(value, style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
        ]),
      );
}
