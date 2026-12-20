import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../data/repositories/monitoring_repository.dart';
import '../../domain/models/monitoring_models.dart';
import 'add_inverter_account_dialog.dart';
import 'monitoring_ui.dart';

/// Lista das contas de portais conectadas pela empresa, com sincronizar/remover.
class InverterAccountsDialog extends StatefulWidget {
  final MonitoringRepository repository;
  final String companyId;
  const InverterAccountsDialog({super.key, required this.repository, required this.companyId});

  static Future<void> show(BuildContext context, MonitoringRepository repo, String companyId) => showDialog(
        context: context,
        builder: (_) => InverterAccountsDialog(repository: repo, companyId: companyId),
      );

  @override
  State<InverterAccountsDialog> createState() => _InverterAccountsDialogState();
}

class _InverterAccountsDialogState extends State<InverterAccountsDialog> {
  final Set<String> _busy = {};

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AppColors.error : AppColors.success,
    ));
  }

  Future<void> _sync(MonitoringAccount a) async {
    setState(() => _busy.add(a.id));
    try {
      await widget.repository.syncAccount(a.id);
      _toast('${a.label}: sincronizado.');
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  Future<void> _delete(MonitoringAccount a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover conta?'),
        content: Text(
            'A conta "${a.label}" e as ${a.plantsCount} usinas dela saem do monitoramento, junto com o histórico salvo. '
            'Nada é apagado no portal do fabricante.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCELAR')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('REMOVER'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy.add(a.id));
    try {
      await widget.repository.deleteAccount(a.id);
      _toast('Conta removida.');
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Dialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.vpn_key_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Contas dos portais de inversores',
                    style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w800, color: p.text)),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: p.muted)),
            ]),
            const SizedBox(height: 14),
            Expanded(
              child: StreamBuilder<List<MonitoringAccount>>(
                stream: widget.repository.accountsStream(widget.companyId),
                builder: (context, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final accounts = snap.data!;
                  if (accounts.isEmpty) {
                    return Center(
                      child: Text('Nenhuma conta conectada ainda.', style: AppTheme.font(color: p.muted)),
                    );
                  }
                  return ListView.separated(
                    itemCount: accounts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _AccountTile(
                      account: accounts[i],
                      busy: _busy.contains(accounts[i].id),
                      onSync: () => _sync(accounts[i]),
                      onDelete: () => _delete(accounts[i]),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () async {
                  final n = await AddInverterAccountDialog.show(context, widget.repository);
                  if (n != null) _toast('Conta conectada: $n usina(s) importada(s).');
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('ADICIONAR CONTA'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  final MonitoringAccount account;
  final bool busy;
  final VoidCallback onSync;
  final VoidCallback onDelete;
  const _AccountTile({required this.account, required this.busy, required this.onSync, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final ok = account.status == 'ok';
    final statusColor = ok ? AppColors.success : AppColors.error;
    final statusText = ok
        ? 'Sincronizado ${fmtAgo(account.lastSyncAt)}'
        : account.status == 'invalid_credentials'
            ? 'Login recusado: atualize a senha (remova e adicione de novo)'
            : 'Erro na última sincronização';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.input,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Row(children: [
        BrandChip(account.brand, fallback: account.brandId),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(account.label,
                style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            Text('${account.username} • ${account.plantsCount} usina(s)',
                style: AppTheme.font(fontSize: 12, color: p.textSec), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Tooltip(
              message: account.errorMessage ?? '',
              child: Text(statusText,
                  style: AppTheme.font(fontSize: 11, color: statusColor), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else ...[
          IconButton(tooltip: 'Sincronizar agora', onPressed: onSync, icon: const Icon(Icons.sync_rounded)),
          IconButton(
            tooltip: 'Remover conta',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
          ),
        ],
      ]),
    );
  }
}
