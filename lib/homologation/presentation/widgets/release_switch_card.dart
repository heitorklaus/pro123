import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../data/homologation_release.dart';
import 'homolog_ui.dart';

/// Switch do superAdmin que libera o módulo para os outros admins.
class ReleaseSwitchCard extends StatefulWidget {
  final UserModel user;
  const ReleaseSwitchCard({super.key, required this.user});

  @override
  State<ReleaseSwitchCard> createState() => _ReleaseSwitchCardState();
}

class _ReleaseSwitchCardState extends State<ReleaseSwitchCard> {
  bool _saving = false;

  Future<void> _change(bool value) async {
    setState(() => _saving = true);
    try {
      await HomologationRelease.setReleased(value, updatedBy: widget.user.uid);
      if (mounted) {
        snack(context, value ? 'Módulo liberado para os admins.' : 'Módulo restrito ao superAdmin.');
      }
    } catch (e) {
      if (mounted) snack(context, 'Não foi possível salvar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return ValueListenableBuilder<bool?>(
      valueListenable: HomologationRelease.released,
      builder: (context, released, _) => HomologCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Icon(released == true ? Icons.lock_open_rounded : Icons.lock_rounded, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Liberar módulo para os admins',
                  style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
              Text(
                released == true
                    ? 'Ligado: os admins veem o módulo e podem adquirir.'
                    : 'Desligado: só o superAdmin vê o módulo.',
                style: AppTheme.font(fontSize: 12, color: p.textSec),
              ),
            ]),
          ),
          Switch(
            value: released == true,
            onChanged: _saving || released == null ? null : _change,
          ),
        ]),
      ),
    );
  }
}
