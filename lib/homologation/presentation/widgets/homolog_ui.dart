import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../invoices/presentation/widgets/file_download.dart';
import '../../../monitoring/presentation/widgets/monitoring_ui.dart' show MonPalette;
import '../../domain/homologation_models.dart';

export '../../../monitoring/presentation/widgets/monitoring_ui.dart' show MonPalette;

/// Baixa (web) ou compartilha (app) um arquivo gerado.
Future<void> saveOrShareBytes(BuildContext context, Uint8List bytes, String fileName, String mime) async {
  if (downloadBytes(bytes, fileName, mime)) return;
  await Printing.sharePdf(bytes: bytes, filename: fileName);
}

Future<void> openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}

void snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? AppColors.error : AppColors.success,
    behavior: SnackBarBehavior.floating,
  ));
}

Color statusColor(HomologationStatus s) {
  switch (s) {
    case HomologationStatus.rascunho:
      return AppColors.textMuted;
    case HomologationStatus.enviado:
    case HomologationStatus.emElaboracao:
      return AppColors.info;
    case HomologationStatus.pendencia:
      return AppColors.warning;
    case HomologationStatus.cancelado:
      return AppColors.error;
    case HomologationStatus.ligado:
    case HomologationStatus.deferido:
      return AppColors.success;
    default:
      return AppColors.primary;
  }
}

Widget statusChip(HomologationStatus s) {
  final c = statusColor(s);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
    child: Text(s.label, style: AppTheme.font(fontSize: 12, fontWeight: FontWeight.w700, color: c)),
  );
}

class HomologCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const HomologCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  const SectionTitle(this.title, {super.key, this.subtitle, this.icon});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        if (icon != null) ...[
          Icon(icon, color: AppColors.primary, size: 20),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
            if (subtitle != null)
              Text(subtitle!, style: AppTheme.font(fontSize: 12, color: p.textSec)),
          ]),
        ),
      ]),
    );
  }
}
