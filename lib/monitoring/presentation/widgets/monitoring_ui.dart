import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../domain/models/monitoring_models.dart';
import 'brand_logo.dart';

/// Cores do tema atual (claro/escuro) usadas no módulo.
class MonPalette {
  final bool isDark;
  MonPalette(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  Color get bg => isDark ? AppColors.darkBackground : AppColors.background;
  Color get card => isDark ? AppColors.darkCard : AppColors.card;
  Color get border => isDark ? AppColors.darkBorder : AppColors.border;
  Color get text => isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
  Color get textSec => isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
  Color get muted => isDark ? AppColors.darkTextMuted : AppColors.textMuted;
  Color get input => isDark ? AppColors.darkInputFill : AppColors.inputFill;
}

final _num1 = NumberFormat('#,##0.0', 'pt_BR');
final _num0 = NumberFormat('#,##0', 'pt_BR');

/// Formata kWh/kW: 1.234,5 kWh — ou MWh acima de 10.000 kWh.
String fmtEnergy(double? kwh) {
  if (kwh == null) return '—';
  if (kwh >= 10000) return '${_num1.format(kwh / 1000)} MWh';
  return '${kwh >= 1000 ? _num0.format(kwh) : _num1.format(kwh)} kWh';
}

String fmtPower(double? kw) => kw == null ? '—' : '${_num1.format(kw)} kW';
String fmtKwp(double? kwp) => kwp == null ? '—' : '${_num1.format(kwp)} kWp';

String fmtAgo(DateTime? t) {
  if (t == null) return 'nunca';
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'agora';
  if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'há ${diff.inHours} h';
  return 'há ${diff.inDays} d';
}

(String, Color, IconData) statusInfo(PlantStatus s) {
  switch (s) {
    case PlantStatus.online:
      return ('Online', AppColors.success, Icons.check_circle_rounded);
    case PlantStatus.offline:
      return ('Offline', AppColors.error, Icons.cloud_off_rounded);
    case PlantStatus.alarm:
      return ('Alarme', AppColors.warning, Icons.warning_amber_rounded);
    case PlantStatus.unknown:
      return ('Sem geração agora', AppColors.textMuted, Icons.nightlight_round);
  }
}

class StatusChip extends StatelessWidget {
  final PlantStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = statusInfo(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(label, style: AppTheme.font(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

class BrandChip extends StatelessWidget {
  final InverterBrand? brand;
  final String fallback;
  const BrandChip(this.brand, {super.key, this.fallback = '?'});

  @override
  Widget build(BuildContext context) {
    final color = brand?.color ?? AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (brand != null) ...[BrandLogo(brand!, size: 13), const SizedBox(width: 5)],
        Text(
          (brand?.label ?? fallback).toUpperCase(),
          style: AppTheme.font(fontSize: 10, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.6),
        ),
      ]),
    );
  }
}

class KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? sub;
  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: AppTheme.font(fontSize: 12, color: p.textSec), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(value,
                style: AppTheme.font(fontSize: 20, fontWeight: FontWeight.w800, color: p.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            if (sub != null)
              Text(sub!, style: AppTheme.font(fontSize: 11, color: p.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}

/// Gráfico de barras simples da geração diária.
class DailyBarsChart extends StatelessWidget {
  final List<DailyGeneration> data;
  final double height;
  const DailyBarsChart({super.key, required this.data, this.height = 180});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    if (data.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text('O histórico diário aparece aqui conforme as sincronizações acontecem.',
              textAlign: TextAlign.center, style: AppTheme.font(fontSize: 12, color: p.muted)),
        ),
      );
    }
    final maxKwh = data.map((d) => d.kwh).fold<double>(0, (a, b) => b > a ? b : a);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in data)
            Expanded(
              child: Tooltip(
                message: '${d.date.day.toString().padLeft(2, '0')}/${d.date.month.toString().padLeft(2, '0')}: ${fmtEnergy(d.kwh)}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: maxKwh <= 0 ? 2 : ((d.kwh / maxKwh) * (height - 22)).clamp(2, height - 22),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 14,
                        child: FittedBox(
                          child: Text('${d.date.day}', style: AppTheme.font(fontSize: 9, color: p.muted)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

InputDecoration monInput(BuildContext context, String label, {String? hint, Widget? suffix}) {
  final p = MonPalette(context);
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixIcon: suffix,
    filled: true,
    fillColor: p.input,
    isDense: true,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
    enabledBorder:
        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
  );
}
