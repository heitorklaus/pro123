import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_background.dart';
import '../theme/app_theme.dart';
import 'face_login_dialogs.dart';

/// Painel "Personalizar" (botão de paleta no topo): tema Escuro/Claro,
/// efeito do fundo, cores e tipo do degradê, intensidade e destaque.
class PersonalizationPanel {
  static Future<void> show(BuildContext context) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black.withValues(alpha: 0.15),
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
    final mq = MediaQuery.of(context).size;
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding:
              EdgeInsets.only(top: 68, right: mq.width < 500 ? 8 : 16, left: 8),
          child: ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: 460, maxHeight: mq.height - 90),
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
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppTheme.themeModeNotifier,
        AppBackgroundController.listenable,
      ]),
      builder: (context, _) {
        final isDark = AppTheme.themeModeNotifier.value == ThemeMode.dark;
        final style = AppBackgroundController.styleNotifier.value;
        final palette = AppBackgroundController.paletteNotifier.value;
        final gType = AppBackgroundController.gradientTypeNotifier.value;
        final opacity = AppBackgroundController.opacityNotifier.value;
        final strength = AppBackgroundController.strengthNotifier.value;
        final enabled = style != AppBackgroundStyle.padrao;

        final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
        final border =
            isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        final title = isDark ? Colors.white : const Color(0xFF0F172A);
        final muted =
            isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final chipIdle =
            isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);

        Widget label(String t) => Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 8),
              child: Text(
                t,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: muted,
                ),
              ),
            );

        Widget slider({
          required String name,
          required double value,
          required double min,
          required double max,
          required String shown,
          required ValueChanged<double> onPreview,
          required ValueChanged<double> onSave,
          required String hint,
        }) {
          return Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: muted,
                          ),
                        ),
                      ),
                      Text(
                        shown,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF818CF8),
                        ),
                      ),
                    ],
                  ),
                ),
                Slider(
                  value: value,
                  min: min,
                  max: max,
                  activeColor: const Color(0xFF6366F1),
                  onChanged: enabled ? onPreview : null,
                  onChangeEnd: enabled ? onSave : null,
                ),
                Text(hint,
                    style: GoogleFonts.inter(fontSize: 11.5, color: muted)),
              ],
            ),
          );
        }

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
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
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
                  label('ACESSO'),
                  _Chip(
                    label: 'Login por rosto (sem senha)',
                    icon: Icons.face_retouching_natural_rounded,
                    selected: false,
                    idle: chipIdle,
                    isDarkUi: isDark,
                    onTap: () {
                      final uid = FirebaseAuth.instance.currentUser?.uid;
                      if (uid == null) return;
                      final nav = Navigator.of(context, rootNavigator: true);
                      nav.pop();
                      FaceLoginManageDialog.show(nav.context, uid);
                    },
                  ),
                  label('TEMA'),
                  Row(
                    children: [
                      Expanded(
                        child: _Chip(
                          label: 'Escuro',
                          icon: Icons.dark_mode_rounded,
                          selected: isDark,
                          idle: chipIdle,
                          isDarkUi: isDark,
                          onTap: () => AppTheme.setThemeMode(ThemeMode.dark),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Chip(
                          label: 'Claro',
                          icon: Icons.light_mode_rounded,
                          selected: !isDark,
                          idle: chipIdle,
                          isDarkUi: isDark,
                          onTap: () => AppTheme.setThemeMode(ThemeMode.light),
                        ),
                      ),
                    ],
                  ),
                  label('EFEITO DO FUNDO'),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 9,
                    childAspectRatio: 0.95,
                    children: [
                      for (final s in AppBackgroundStyle.values)
                        _Thumb(
                          style: s,
                          selected: s == style,
                          isDark: isDark,
                          textColor: title,
                          palette: palette,
                          gradientType: gType,
                          strength: strength,
                        ),
                    ],
                  ),
                  label('CORES DO DEGRADÊ'),
                  Opacity(
                    opacity: enabled ? 1 : 0.45,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        for (final p in AppGradientPalette.values)
                          _Swatch(
                            palette: p,
                            selected: p == palette,
                            isDark: isDark,
                            textColor: title,
                            onTap: enabled
                                ? () => AppBackgroundController.setPalette(p)
                                : null,
                          ),
                      ],
                    ),
                  ),
                  label('TIPO DE DEGRADÊ'),
                  Opacity(
                    opacity: enabled ? 1 : 0.45,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in AppGradientType.values)
                          _Chip(
                            label: t.label,
                            icon: t.icon,
                            selected: t == gType,
                            idle: chipIdle,
                            isDarkUi: isDark,
                            compact: true,
                            onTap: enabled
                                ? () =>
                                    AppBackgroundController.setGradientType(t)
                                : null,
                          ),
                      ],
                    ),
                  ),
                  slider(
                    name: 'INTENSIDADE DO FUNDO',
                    value: opacity,
                    min: AppBackgroundController.minOpacity,
                    max: 1,
                    shown: '${(opacity * 100).round()}%',
                    onPreview: AppBackgroundController.previewOpacity,
                    onSave: AppBackgroundController.setOpacity,
                    hint: enabled
                        ? 'Mais à direita = o fundo aparece mais (menu e topo mais transparentes).'
                        : 'Escolha um efeito para ajustar.',
                  ),
                  slider(
                    name: 'DESTAQUE DO DESENHO',
                    value: strength,
                    min: AppBackgroundController.minStrength,
                    max: AppBackgroundController.maxStrength,
                    shown: '${(strength * 100).round()}%',
                    onPreview: AppBackgroundController.previewStrength,
                    onSave: AppBackgroundController.setStrength,
                    hint:
                        'Deixa as linhas do efeito mais fortes ou mais suaves.',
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

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color idle;
  final bool isDarkUi;
  final bool compact;
  final VoidCallback? onTap;

  const _Chip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.idle,
    required this.isDarkUi,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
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
          padding: EdgeInsets.symmetric(
            vertical: compact ? 8 : 11,
            horizontal: compact ? 11 : 0,
          ),
          child: Row(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: compact ? 15 : 18, color: fg),
              const SizedBox(width: 7),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: compact ? 12 : 13,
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

class _Swatch extends StatelessWidget {
  final AppGradientPalette palette;
  final bool selected;
  final bool isDark;
  final Color textColor;
  final VoidCallback? onTap;

  const _Swatch({
    required this.palette,
    required this.selected,
    required this.isDark,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: SizedBox(
        width: 74,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: appGradientSwatch(palette, isDark),
                ),
                border: Border.all(
                  color: selected
                      ? const Color(0xFF818CF8)
                      : (isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFCBD5E1)),
                  width: selected ? 2.4 : 1,
                ),
              ),
              child: palette == AppGradientPalette.automatico
                  ? const Center(
                      child: Icon(Icons.auto_fix_high_rounded,
                          size: 16, color: Colors.white),
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              palette.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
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
  final AppGradientPalette palette;
  final AppGradientType gradientType;
  final double strength;

  const _Thumb({
    required this.style,
    required this.selected,
    required this.isDark,
    required this.textColor,
    required this.palette,
    required this.gradientType,
    required this.strength,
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
                            color: textColor.withValues(alpha: 0.25), size: 20),
                      )
                    else
                      AppBackgroundArt(
                        style: style,
                        isDark: isDark,
                        thumbnail: true,
                        palette: palette,
                        gradientType: gradientType,
                        strength: strength,
                      ),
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
          const SizedBox(height: 4),
          Text(
            style.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
