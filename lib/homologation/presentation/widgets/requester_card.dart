import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../auth/domain/models/user_model.dart';
import 'homolog_ui.dart';

/// Solicitante na lista do engenheiro, com as ações de acesso.
/// Liberar o CRM e voltar a solicitante pedem confirmação antes de chamar [onSetCrmAccess].
class RequesterCard extends StatelessWidget {
  final UserModel requester;
  final Future<void> Function(bool crm) onSetCrmAccess;
  final Future<void> Function() onToggleBlocked;
  const RequesterCard({
    super.key,
    required this.requester,
    required this.onSetCrmAccess,
    required this.onToggleBlocked,
  });

  Future<bool> _confirm(BuildContext context, {required bool crm}) async {
    final name = requester.name.isEmpty ? requester.email : requester.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(crm ? 'Liberar o CRM para $name?' : 'Voltar $name a solicitante?'),
        content: Text(crm
            ? 'Além da homologação, a pessoa passa a usar clientes, propostas e contratos com as permissões '
                'padrão de usuário, e ocupa uma vaga de vendedor do seu plano.'
            : 'A pessoa deixa de acessar o CRM e vê só a homologação. O que ela cadastrou continua salvo, mas as '
                'permissões personalizadas são perdidas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(crm ? 'Liberar' : 'Voltar a solicitante'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _onSelected(BuildContext context, String action) async {
    try {
      if (action == 'block') {
        await onToggleBlocked();
        return;
      }
      final crm = action == 'crm';
      if (await _confirm(context, crm: crm)) await onSetCrmAccess(crm);
    } catch (e) {
      if (context.mounted) snack(context, 'Erro: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final u = requester;
    final hasCrm = !u.isHomologationRequester;
    return HomologCard(
      child: Row(children: [
        CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase())),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.name, style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
            Text('${u.email}${u.isActive ? '' : ' • bloqueado'}',
                style: AppTheme.font(fontSize: 12, color: p.textSec)),
          ]),
        ),
        if (hasCrm)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('CRM liberado',
                style: AppTheme.font(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.success)),
          ),
        PopupMenuButton<String>(
          onSelected: (v) => _onSelected(context, v),
          itemBuilder: (_) => [
            if (hasCrm)
              const PopupMenuItem(value: 'requester', child: Text('Voltar a ser só solicitante'))
            else
              const PopupMenuItem(value: 'crm', child: Text('Liberar o CRM completo')),
            PopupMenuItem(value: 'block', child: Text(u.isActive ? 'Bloquear acesso' : 'Desbloquear')),
          ],
        ),
      ]),
    );
  }
}
