import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// Planos de fundo do painel (menu lateral + miolo), desenhados em código:
/// degradê de base + desenho técnico (CustomPainter) que também some em degradê.
enum AppBackgroundStyle {
  padrao,
  tecnologia,
  solar,
  automacao,
  arquitetura,
  engenharia,
  aurora,
  gradiente,
}

extension AppBackgroundStyleInfo on AppBackgroundStyle {
  String get label {
    switch (this) {
      case AppBackgroundStyle.padrao:
        return 'Padrão';
      case AppBackgroundStyle.tecnologia:
        return 'Tecnologia';
      case AppBackgroundStyle.solar:
        return 'Energia Solar';
      case AppBackgroundStyle.automacao:
        return 'Automação';
      case AppBackgroundStyle.arquitetura:
        return 'Arquitetura';
      case AppBackgroundStyle.engenharia:
        return 'Engenharia';
      case AppBackgroundStyle.aurora:
        return 'Aurora';
      case AppBackgroundStyle.gradiente:
        return 'Degradê';
    }
  }

  IconData get icon {
    switch (this) {
      case AppBackgroundStyle.padrao:
        return Icons.crop_square_rounded;
      case AppBackgroundStyle.tecnologia:
        return Icons.hub_rounded;
      case AppBackgroundStyle.solar:
        return Icons.solar_power_rounded;
      case AppBackgroundStyle.automacao:
        return Icons.settings_suggest_rounded;
      case AppBackgroundStyle.arquitetura:
        return Icons.architecture_rounded;
      case AppBackgroundStyle.engenharia:
        return Icons.precision_manufacturing_rounded;
      case AppBackgroundStyle.aurora:
        return Icons.auto_awesome_rounded;
      case AppBackgroundStyle.gradiente:
        return Icons.gradient_rounded;
    }
  }
}

/// Guarda a escolha do fundo e a intensidade (alpha) — mesmo mecanismo do tema
/// (SharedPreferences), com chave própria por usuário quando ele é conhecido.
abstract class AppBackgroundController {
  static const _styleKey = 'mavis_crm_bg_style';
  static const _opacityKey = 'mavis_crm_bg_opacity';
  static const double defaultOpacity = 0.7;
  static const double minOpacity = 0.1;

  static final ValueNotifier<AppBackgroundStyle> styleNotifier =
      ValueNotifier<AppBackgroundStyle>(AppBackgroundStyle.padrao);
  static final ValueNotifier<double> opacityNotifier =
      ValueNotifier<double>(defaultOpacity);

  static String? _uid;

  static String _k(String base) => _uid == null ? base : '${base}_$_uid';

  static bool get isActive => styleNotifier.value != AppBackgroundStyle.padrao;

  /// Carrega a última escolha feita neste navegador (antes do login).
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _apply(prefs.getString(_styleKey), prefs.getDouble(_opacityKey));
    } catch (_) {}
  }

  /// Carrega a escolha salva do usuário logado (se houver).
  static Future<void> loadForUser(String uid) async {
    if (uid.isEmpty || _uid == uid) return;
    _uid = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      final style = prefs.getString(_k(_styleKey));
      if (style != null) {
        _apply(style, prefs.getDouble(_k(_opacityKey)));
      }
    } catch (_) {}
  }

  static void _apply(String? styleName, double? opacity) {
    styleNotifier.value = AppBackgroundStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => AppBackgroundStyle.padrao,
    );
    opacityNotifier.value =
        (opacity ?? defaultOpacity).clamp(minOpacity, 1.0).toDouble();
  }

  static Future<void> setStyle(AppBackgroundStyle style) async {
    styleNotifier.value = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_styleKey, style.name);
      if (_uid != null) await prefs.setString(_k(_styleKey), style.name);
    } catch (_) {}
  }

  /// Muda só na tela (enquanto arrasta o controle).
  static void previewOpacity(double value) {
    opacityNotifier.value = value.clamp(minOpacity, 1.0).toDouble();
  }

  static Future<void> setOpacity(double value) async {
    previewOpacity(value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_opacityKey, opacityNotifier.value);
      if (_uid != null) {
        await prefs.setDouble(_k(_opacityKey), opacityNotifier.value);
      }
    } catch (_) {}
  }

  /// Cor do menu lateral: translúcida quando há fundo escolhido, para o fundo
  /// aparecer também atrás do menu.
  static Color sidebarColor() {
    const base = Color(0xFF0F172A);
    if (!isActive) return base;
    final o = opacityNotifier.value;
    final alpha = AppTheme.isDarkMode ? 1 - 0.55 * o : 1 - 0.30 * o;
    return base.withValues(alpha: alpha);
  }
}

/// Camada de fundo que cobre a área onde é colocada (use com Positioned.fill).
class AppBackgroundLayer extends StatelessWidget {
  const AppBackgroundLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppBackgroundStyle>(
      valueListenable: AppBackgroundController.styleNotifier,
      builder: (context, style, _) {
        if (style == AppBackgroundStyle.padrao) return const SizedBox.shrink();
        return ValueListenableBuilder<double>(
          valueListenable: AppBackgroundController.opacityNotifier,
          builder: (context, opacity, _) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return IgnorePointer(
              child: Opacity(
                opacity: opacity,
                child: AppBackgroundArt(style: style, isDark: isDark),
              ),
            );
          },
        );
      },
    );
  }
}

/// O desenho em si (também usado nas miniaturas).
class AppBackgroundArt extends StatelessWidget {
  final AppBackgroundStyle style;
  final bool isDark;
  final bool thumbnail;

  const AppBackgroundArt({
    super.key,
    required this.style,
    required this.isDark,
    this.thumbnail = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _BgPalette.of(style, isDark);
    final painter = _painterFor(style, palette.line, thumbnail);

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Degradê de base
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette.gradient,
              ),
            ),
          ),
          // 2. Brilhos radiais (degradê suave)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.85, -0.9),
                radius: 1.1,
                colors: [palette.glowA, palette.glowA.withValues(alpha: 0)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, 0.95),
                radius: 1.0,
                colors: [palette.glowB, palette.glowB.withValues(alpha: 0)],
              ),
            ),
          ),
          // 3. Desenho técnico que some em degradê para o centro
          if (painter != null)
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Colors.white,
                  Color(0x55FFFFFF),
                  Color(0x22FFFFFF),
                  Color(0x88FFFFFF),
                ],
                stops: [0.0, 0.45, 0.65, 1.0],
              ).createShader(rect),
              child: CustomPaint(painter: painter, size: Size.infinite),
            ),
          // 4. Véu para manter a leitura
          if (!thumbnail)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: isDark
                      ? [
                          const Color(0xFF0B1120).withValues(alpha: 0.10),
                          const Color(0xFF0B1120).withValues(alpha: 0.35),
                          const Color(0xFF0B1120).withValues(alpha: 0.15),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.10),
                          Colors.white.withValues(alpha: 0.40),
                          Colors.white.withValues(alpha: 0.15),
                        ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static CustomPainter? _painterFor(
      AppBackgroundStyle style, Color line, bool thumb) {
    switch (style) {
      case AppBackgroundStyle.tecnologia:
        return _TechPainter(line, thumb);
      case AppBackgroundStyle.solar:
        return _SolarPainter(line, thumb);
      case AppBackgroundStyle.automacao:
        return _AutomationPainter(line, thumb);
      case AppBackgroundStyle.arquitetura:
        return _BlueprintPainter(line, thumb);
      case AppBackgroundStyle.engenharia:
        return _EngineeringPainter(line, thumb);
      case AppBackgroundStyle.aurora:
        return _AuroraPainter(line, thumb);
      case AppBackgroundStyle.padrao:
      case AppBackgroundStyle.gradiente:
        return null;
    }
  }
}

class _BgPalette {
  final List<Color> gradient;
  final Color glowA;
  final Color glowB;
  final Color line;

  const _BgPalette(this.gradient, this.glowA, this.glowB, this.line);

  static _BgPalette of(AppBackgroundStyle style, bool dark) {
    if (dark) {
      switch (style) {
        case AppBackgroundStyle.solar:
          return const _BgPalette(
            [Color(0xFF0B1120), Color(0xFF0F2547), Color(0xFF1E3A5F)],
            Color(0x55F59E0B),
            Color(0x3338BDF8),
            Color(0xFF7DD3FC),
          );
        case AppBackgroundStyle.automacao:
          return const _BgPalette(
            [Color(0xFF020617), Color(0xFF0F1E3D), Color(0xFF134E4A)],
            Color(0x4414B8A6),
            Color(0x336366F1),
            Color(0xFF5EEAD4),
          );
        case AppBackgroundStyle.arquitetura:
          return const _BgPalette(
            [Color(0xFF0A1A3A), Color(0xFF0E2A5C), Color(0xFF0B1E45)],
            Color(0x333B82F6),
            Color(0x2260A5FA),
            Color(0xFF93C5FD),
          );
        case AppBackgroundStyle.engenharia:
          return const _BgPalette(
            [Color(0xFF030712), Color(0xFF111C33), Color(0xFF1E293B)],
            Color(0x3306B6D4),
            Color(0x33818CF8),
            Color(0xFF67E8F9),
          );
        case AppBackgroundStyle.aurora:
          return const _BgPalette(
            [Color(0xFF020617), Color(0xFF0B1A3A), Color(0xFF1E1B4B)],
            Color(0x5522D3EE),
            Color(0x55A855F7),
            Color(0xFF22D3EE),
          );
        case AppBackgroundStyle.gradiente:
          return const _BgPalette(
            [
              Color(0xFF020617),
              Color(0xFF1E3A8A),
              Color(0xFF312E81),
              Color(0xFF0E7490)
            ],
            Color(0x446366F1),
            Color(0x3306B6D4),
            Color(0xFF93C5FD),
          );
        case AppBackgroundStyle.tecnologia:
        case AppBackgroundStyle.padrao:
          return const _BgPalette(
            [Color(0xFF030712), Color(0xFF0B1A3A), Color(0xFF172554)],
            Color(0x443B82F6),
            Color(0x3306B6D4),
            Color(0xFF60A5FA),
          );
      }
    }
    switch (style) {
      case AppBackgroundStyle.solar:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFE0F2FE), Color(0xFFFEF3C7)],
          Color(0x55FBBF24),
          Color(0x3338BDF8),
          Color(0xFF0369A1),
        );
      case AppBackgroundStyle.automacao:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFCCFBF1), Color(0xFFE0E7FF)],
          Color(0x4414B8A6),
          Color(0x336366F1),
          Color(0xFF0F766E),
        );
      case AppBackgroundStyle.arquitetura:
        return const _BgPalette(
          [Color(0xFFEFF6FF), Color(0xFFDBEAFE), Color(0xFFF8FAFC)],
          Color(0x333B82F6),
          Color(0x2260A5FA),
          Color(0xFF1D4ED8),
        );
      case AppBackgroundStyle.engenharia:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFE2E8F0), Color(0xFFCFFAFE)],
          Color(0x3306B6D4),
          Color(0x33818CF8),
          Color(0xFF0E7490),
        );
      case AppBackgroundStyle.aurora:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFE0F2FE), Color(0xFFF3E8FF)],
          Color(0x5522D3EE),
          Color(0x55A855F7),
          Color(0xFF0891B2),
        );
      case AppBackgroundStyle.gradiente:
        return const _BgPalette(
          [
            Color(0xFFF8FAFC),
            Color(0xFFDBEAFE),
            Color(0xFFE0E7FF),
            Color(0xFFCFFAFE)
          ],
          Color(0x446366F1),
          Color(0x3306B6D4),
          Color(0xFF1D4ED8),
        );
      case AppBackgroundStyle.tecnologia:
      case AppBackgroundStyle.padrao:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFDBEAFE), Color(0xFFE0F2FE)],
          Color(0x443B82F6),
          Color(0x3306B6D4),
          Color(0xFF1D4ED8),
        );
    }
  }
}

// ─────────────────────────── DESENHOS ───────────────────────────

abstract class _BasePainter extends CustomPainter {
  final Color color;
  final bool thumb;
  _BasePainter(this.color, this.thumb);

  /// Escala: nas miniaturas o desenho fica menor.
  double get s => thumb ? 0.28 : 1.0;

  Paint stroke(double alpha, [double width = 1]) => Paint()
    ..color = color.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width * (thumb ? 0.6 : 1);

  Paint fill(double alpha) => Paint()
    ..color = color.withValues(alpha: alpha)
    ..style = PaintingStyle.fill;

  void grid(Canvas canvas, Size size, double step, Paint p) {
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _BasePainter old) =>
      old.color != color || old.thumb != thumb;
}

/// Tecnologia / TI: rede de nós + trilhas de circuito.
class _TechPainter extends _BasePainter {
  _TechPainter(super.color, super.thumb);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final area = size.width * size.height;
    final n = (area / (thumb ? 900 : 16000)).clamp(12, 150).toInt();
    final pts = List.generate(
      n,
      (_) =>
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
    );
    final maxD = 170.0 * s;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final d = (pts[i] - pts[j]).distance;
        if (d < maxD) {
          canvas.drawLine(pts[i], pts[j], stroke(0.28 * (1 - d / maxD), 0.8));
        }
      }
    }
    for (final p in pts) {
      canvas.drawCircle(p, 4.5 * s + 0.5, fill(0.12));
      canvas.drawCircle(p, 1.8 * s + 0.4, fill(0.7));
    }

    // Trilhas de circuito
    final trace = stroke(0.35, 1.2);
    final step = 46.0 * s;
    for (var k = 0; k < (thumb ? 10 : 26); k++) {
      var p = Offset(
        (rnd.nextDouble() * size.width / step).floorToDouble() * step,
        (rnd.nextDouble() * size.height / step).floorToDouble() * step,
      );
      final path = Path()..moveTo(p.dx, p.dy);
      for (var seg = 0; seg < 4; seg++) {
        final len = step * (1 + rnd.nextInt(3));
        p = seg.isEven
            ? p.translate(len, 0)
            : p.translate(0, len * (rnd.nextBool() ? 1 : -1));
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, trace);
      canvas.drawCircle(p, 3 * s + 0.5, stroke(0.6, 1.2));
    }
  }
}

/// Energia Solar: sol com raios + grade de painéis em perspectiva.
class _SolarPainter extends _BasePainter {
  _SolarPainter(super.color, super.thumb);

  @override
  void paint(Canvas canvas, Size size) {
    final sun = Offset(size.width * 0.86, size.height * 0.14);
    final r = math.min(size.width, size.height) * 0.07 + 6;
    canvas.drawCircle(sun, r * 2.6, fill(0.05));
    canvas.drawCircle(sun, r * 1.6, fill(0.08));
    canvas.drawCircle(sun, r, stroke(0.55, 1.6));
    for (var i = 0; i < 24; i++) {
      final a = i * math.pi / 12;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
          sun + dir * r * 1.3,
          sun + dir * r * (i.isEven ? 4.2 : 2.8),
          stroke(i.isEven ? 0.30 : 0.18, 1));
    }

    // Painéis em perspectiva no terço inferior
    final horizon = size.height * 0.52;
    final vp = Offset(size.width * 0.5, horizon - size.height * 0.35);
    final p = stroke(0.30, 1);
    final cols = thumb ? 10 : 18;
    for (var i = -cols; i <= cols * 2; i++) {
      final x = size.width * i / cols;
      final t = (horizon - vp.dy) / (size.height - vp.dy);
      final top = Offset(vp.dx + (x - vp.dx) * t, horizon);
      canvas.drawLine(top, Offset(x, size.height), p);
    }
    var y = horizon;
    var gap = 10.0 * s + 2;
    while (y < size.height) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      y += gap;
      gap *= 1.22;
    }
    canvas.drawLine(
        Offset(0, horizon), Offset(size.width, horizon), stroke(0.55, 1.4));
  }
}

/// Automação: engrenagens + linhas de controle (ladder).
class _AutomationPainter extends _BasePainter {
  _AutomationPainter(super.color, super.thumb);

  void gear(Canvas canvas, Offset c, double r, int teeth, double alpha) {
    final path = Path();
    final inner = r * 0.82;
    for (var i = 0; i < teeth * 4; i++) {
      final a = i * 2 * math.pi / (teeth * 4);
      final rr = (i % 4 == 1 || i % 4 == 2) ? r : inner;
      final pt = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, fill(alpha * 0.15));
    canvas.drawPath(path, stroke(alpha, 1.3));
    canvas.drawCircle(c, r * 0.35, stroke(alpha, 1.2));
    canvas.drawCircle(c, r * 0.12, fill(alpha));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final u = math.min(size.width, size.height);
    gear(canvas, Offset(size.width * 0.82, size.height * 0.18), u * 0.16, 14,
        0.45);
    gear(
        canvas,
        Offset(size.width * 0.82 + u * 0.245, size.height * 0.18 + u * 0.13),
        u * 0.10,
        10,
        0.40);
    gear(canvas, Offset(size.width * 0.12, size.height * 0.85), u * 0.13, 12,
        0.40);
    gear(
        canvas,
        Offset(size.width * 0.12 + u * 0.19, size.height * 0.85 - u * 0.11),
        u * 0.075,
        8,
        0.35);

    // Diagrama de controle: trilhos verticais e degraus com contatos
    final rail = stroke(0.30, 1.2);
    final xL = size.width * 0.04, xR = size.width * 0.96;
    canvas.drawLine(Offset(xL, 0), Offset(xL, size.height), rail);
    canvas.drawLine(Offset(xR, 0), Offset(xR, size.height), rail);
    final step = 70.0 * s + 8;
    final rnd = math.Random(3);
    for (double y = step; y < size.height; y += step) {
      final p = stroke(0.20, 1);
      final c1 = xL + (xR - xL) * (0.15 + rnd.nextDouble() * 0.2);
      final c2 = xL + (xR - xL) * (0.55 + rnd.nextDouble() * 0.2);
      final w = 10.0 * s + 2;
      canvas.drawLine(Offset(xL, y), Offset(c1, y), p);
      canvas.drawLine(Offset(c1, y - w), Offset(c1, y + w), stroke(0.45, 1.4));
      canvas.drawLine(
          Offset(c1 + w, y - w), Offset(c1 + w, y + w), stroke(0.45, 1.4));
      canvas.drawLine(Offset(c1 + w, y), Offset(c2, y), p);
      canvas.drawCircle(Offset(c2 + w, y), w, stroke(0.45, 1.4));
      canvas.drawLine(Offset(c2 + 2 * w, y), Offset(xR, y), p);
    }
  }
}

/// Arquitetura: planta baixa estilo blueprint.
class _BlueprintPainter extends _BasePainter {
  _BlueprintPainter(super.color, super.thumb);

  @override
  void paint(Canvas canvas, Size size) {
    grid(canvas, size, 16 * s + 2, stroke(0.07, 0.6));
    grid(canvas, size, 80 * s + 10, stroke(0.16, 0.8));

    final w = size.width, h = size.height;
    final wall = stroke(0.55, 2.4);
    final thin = stroke(0.35, 1);
    // Planta no canto superior direito
    final r = Rect.fromLTWH(w * 0.56, h * 0.08, w * 0.38, h * 0.42);
    canvas.drawRect(r, wall);
    canvas.drawLine(Offset(r.left + r.width * 0.45, r.top),
        Offset(r.left + r.width * 0.45, r.top + r.height * 0.6), wall);
    canvas.drawLine(Offset(r.left, r.top + r.height * 0.6),
        Offset(r.right, r.top + r.height * 0.6), wall);
    canvas.drawLine(Offset(r.left + r.width * 0.75, r.top + r.height * 0.6),
        Offset(r.left + r.width * 0.75, r.bottom), wall);
    // Portas (arcos)
    final d = r.height * 0.14;
    canvas.drawArc(
        Rect.fromCircle(
            center: Offset(r.left + r.width * 0.45, r.top + r.height * 0.6),
            radius: d),
        -math.pi / 2,
        math.pi / 2,
        false,
        thin);
    canvas.drawArc(
        Rect.fromCircle(
            center: Offset(r.left + r.width * 0.2, r.top + r.height * 0.6),
            radius: d),
        0,
        math.pi / 2,
        false,
        thin);
    // Cotas
    final dim = stroke(0.40, 0.9);
    final yDim = r.top - 14 * s - 4;
    canvas.drawLine(Offset(r.left, yDim), Offset(r.right, yDim), dim);
    for (final x in [r.left, r.left + r.width * 0.45, r.right]) {
      canvas.drawLine(Offset(x, yDim - 5), Offset(x, yDim + 5), dim);
    }
    final xDim = r.right + 14 * s + 4;
    canvas.drawLine(Offset(xDim, r.top), Offset(xDim, r.bottom), dim);
    // Planta menor no canto inferior esquerdo
    final r2 = Rect.fromLTWH(w * 0.04, h * 0.66, w * 0.26, h * 0.28);
    canvas.drawRect(r2, wall);
    canvas.drawLine(
        Offset(r2.center.dx, r2.top), Offset(r2.center.dx, r2.bottom), wall);
    canvas.drawCircle(
        r2.center.translate(r2.width * 0.25, 0), r2.height * 0.18, thin);
  }
}

/// Engenharia: grade técnica, círculos com mira e linhas de projeto.
class _EngineeringPainter extends _BasePainter {
  _EngineeringPainter(super.color, super.thumb);

  @override
  void paint(Canvas canvas, Size size) {
    final step = 40.0 * s + 6;
    // Grade isométrica leve
    final iso = stroke(0.08, 0.6);
    final tan = math.tan(math.pi / 6);
    for (double x = -size.height; x < size.width + size.height; x += step * 2) {
      canvas.drawLine(
          Offset(x, 0), Offset(x + size.height / tan, size.height), iso);
      canvas.drawLine(
          Offset(x, size.height), Offset(x + size.height / tan, 0), iso);
    }
    grid(canvas, size, step * 2, stroke(0.10, 0.7));

    final u = math.min(size.width, size.height);
    void target(Offset c, double r) {
      canvas.drawCircle(c, r, stroke(0.45, 1.3));
      canvas.drawCircle(c, r * 0.6, stroke(0.30, 1));
      canvas.drawLine(
          c.translate(-r * 1.3, 0), c.translate(r * 1.3, 0), stroke(0.35, 0.9));
      canvas.drawLine(
          c.translate(0, -r * 1.3), c.translate(0, r * 1.3), stroke(0.35, 0.9));
    }

    target(Offset(size.width * 0.84, size.height * 0.2), u * 0.12);
    target(Offset(size.width * 0.1, size.height * 0.82), u * 0.09);

    // Peça técnica (perfil) com cota
    final p = Path()
      ..moveTo(size.width * 0.55, size.height * 0.08)
      ..lineTo(size.width * 0.70, size.height * 0.08)
      ..lineTo(size.width * 0.70, size.height * 0.16)
      ..lineTo(size.width * 0.64, size.height * 0.16)
      ..lineTo(size.width * 0.64, size.height * 0.30)
      ..lineTo(size.width * 0.55, size.height * 0.30)
      ..close();
    canvas.drawPath(p, stroke(0.45, 1.4));
    final y = size.height * 0.34;
    final dim = stroke(0.35, 0.9);
    canvas.drawLine(
        Offset(size.width * 0.55, y), Offset(size.width * 0.70, y), dim);
    for (final x in [size.width * 0.55, size.width * 0.70]) {
      canvas.drawLine(Offset(x, y - 5), Offset(x, y + 5), dim);
    }
    // Curva de projeto
    final curve = Path()..moveTo(0, size.height * 0.62);
    for (double x = 0; x <= size.width; x += 8) {
      curve.lineTo(
          x, size.height * 0.62 + math.sin(x / (size.width / 6)) * u * 0.05);
    }
    canvas.drawPath(curve, stroke(0.25, 1.2));
  }
}

/// Aurora: faixas de luz onduladas.
class _AuroraPainter extends _BasePainter {
  _AuroraPainter(super.color, super.thumb);

  @override
  void paint(Canvas canvas, Size size) {
    for (var band = 0; band < 5; band++) {
      final path = Path();
      final baseY = size.height * (0.15 + band * 0.08);
      path.moveTo(0, baseY);
      for (double x = 0; x <= size.width; x += 6) {
        path.lineTo(
          x,
          baseY +
              math.sin(x / size.width * math.pi * 2 + band) *
                  size.height *
                  0.06,
        );
      }
      canvas.drawPath(
          path,
          stroke(0.22 - band * 0.03, 10.0 * s + 1)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * s + 1));
      canvas.drawPath(path, stroke(0.35 - band * 0.05, 1));
    }
  }
}
