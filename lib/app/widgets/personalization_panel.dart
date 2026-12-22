import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_background.dart';
import '../theme/app_theme.dart';

/// Painel "Personalizar" (botão de paleta no topo): tema Escuro/Claro,
/// plano de fundo em miniaturas e transparência do fundo.
class PersonalizationPanel {
  static Future<void> show(BuildContext context) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, __) => const _PanelShell(),
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -0.03), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child,
        ),
      ),
    );
  }
}

class _PanelShell extends StatelessWidget {
  const _PanelShell();

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: EdgeInsets.only(top: 68, right: w < 500 ? 8 : 16, left: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 400,
              maxHeight: MediaQuery.of(context).size.height - 90,
            ),
            child: const _PanelBody(),
          ),
        ),
      ),
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.themeModeNotifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
        final border =
            isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        final title = isDark ? Colors.white : const Color(0xFF0F172A);
        final muted =
            isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        TextStyle label() => GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: muted,
            );

        return Material(
          color: bg,
          elevation: 16,
          shadowColor: Colors.black54,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.palette_outlined,
                          color: Color(0xFF818CF8), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Personalizar',
                          style: GoogleFonts.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: title,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar',
                        icon: Icon(Icons.close_rounded, color: muted, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('TEMA', style: label()),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeChip(
                          label: 'Escuro',
                          icon: Icons.dark_mode_rounded,
                          selected: isDark,
                          isDarkUi: isDark,
                          onTap: () => AppTheme.setThemeMode(ThemeMode.dark),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeChip(
                          label: 'Claro',
                          icon: Icons.light_mode_rounded,
                          selected: !isDark,
                          isDarkUi: isDark,
                          onTap: () => AppTheme.setThemeMode(ThemeMode.light),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('PLANO DE FUNDO', style: label()),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<AppBackgroundStyle>(
                    valueListenable: AppBackgroundController.styleNotifier,
                    builder: (context, current, _) {
                      return GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.05,
                        children: [
                          for (final style in AppBackgroundStyle.values)
                            _Thumb(
                              style: style,
                              selected: style == current,
                              isDark: isDark,
                              textColor: title,
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  ValueListenableBuilder<AppBackgroundStyle>(
                    valueListenable: AppBackgroundController.styleNotifier,
                    builder: (context, current, _) {
                      final enabled = current != AppBackgroundStyle.padrao;
                      return ValueListenableBuilder<double>(
                        valueListenable:
                            AppBackgroundController.opacityNotifier,
                        builder: (context, opacity, _) {
                          return Opacity(
                            opacity: enabled ? 1 : 0.45,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text('INTENSIDADE DO FUNDO',
                                          style: label()),
                                    ),
                                    Text(
                                      '${(opacity * 100).round()}%',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF818CF8),
                                      ),
                                    ),
                                  ],
                                ),
                                Slider(
                                  value: opacity,
                                  min: AppBackgroundController.minOpacity,
                                  max: 1,
                                  divisions: 18,
                                  activeColor: const Color(0xFF6366F1),
                                  onChanged: enabled
                                      ? AppBackgroundController.previewOpacity
                                      : null,
                                  onChangeEnd: enabled
                                      ? AppBackgroundController.setOpacity
                                      : null,
                                ),
                                Text(
                                  enabled
                                      ? 'Mais à esquerda = fundo mais transparente (suave).'
                                      : 'Escolha um plano de fundo para ajustar.',
                                  style: GoogleFonts.inter(
                                      fontSize: 11.5, color: muted),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool isDarkUi;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDarkUi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final idle = isDarkUi ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final fg = selected
        ? Colors.white
        : (isDarkUi ? const Color(0xFFCBD5E1) : const Color(0xFF334155));
    return Material(
      color: selected ? const Color(0xFF6366F1) : idle,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final AppBackgroundStyle style;
  final bool selected;
  final bool isDark;
  final Color textColor;

  const _Thumb({
    required this.style,
    required this.selected,
    required this.isDark,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final defaultBg =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => AppBackgroundController.setStyle(style),
      child: Column(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected
                      ? const Color(0xFF818CF8)
                      : (isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFCBD5E1)),
                  width: selected ? 2.4 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (style == AppBackgroundStyle.padrao)
                      ColoredBox(
                        color: defaultBg,
                        child: Icon(Icons.block_rounded,
                            color: textColor.withValues(alpha: 0.25), size: 22),
                      )
                    else
                      AppBackgroundArt(
                          style: style, isDark: isDark, thumbnail: true),
                    if (selected)
                      const Positioned(
                        top: 4,
                        right: 4,
                        child: CircleAvatar(
                          radius: 9,
                          backgroundColor: Color(0xFF6366F1),
                          child: Icon(Icons.check_rounded,
                              size: 13, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            style.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
