import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// Efeito (desenho) do plano de fundo do painel. O desenho fica por cima de um
/// degradê e também some em degradê para o centro da tela.
enum AppBackgroundStyle {
  padrao,
  gradiente,
  tecnologia,
  solar,
  automacao,
  arquitetura,
  engenharia,
  aurora,
  hexagonos,
  pontos,
  ondas,
  topografia,
  estrelas,
  perspectiva,
  bokeh,
}

extension AppBackgroundStyleInfo on AppBackgroundStyle {
  String get label {
    switch (this) {
      case AppBackgroundStyle.padrao:
        return 'Padrão';
      case AppBackgroundStyle.gradiente:
        return 'Só degradê';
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
      case AppBackgroundStyle.hexagonos:
        return 'Hexágonos';
      case AppBackgroundStyle.pontos:
        return 'Pontos';
      case AppBackgroundStyle.ondas:
        return 'Ondas';
      case AppBackgroundStyle.topografia:
        return 'Topografia';
      case AppBackgroundStyle.estrelas:
        return 'Constelação';
      case AppBackgroundStyle.perspectiva:
        return 'Grade 3D';
      case AppBackgroundStyle.bokeh:
        return 'Luzes';
    }
  }
}

/// Combinações de cores do degradê (tons de azul).
enum AppGradientPalette {
  automatico,
  profundo,
  oceano,
  meiaNoite,
  safira,
  cianoNeon,
  ceu,
  eletrico,
  petroleo,
  aco,
}

extension AppGradientPaletteInfo on AppGradientPalette {
  String get label {
    switch (this) {
      case AppGradientPalette.automatico:
        return 'Automático';
      case AppGradientPalette.profundo:
        return 'Azul profundo';
      case AppGradientPalette.oceano:
        return 'Oceano';
      case AppGradientPalette.meiaNoite:
        return 'Meia-noite';
      case AppGradientPalette.safira:
        return 'Safira';
      case AppGradientPalette.cianoNeon:
        return 'Ciano neon';
      case AppGradientPalette.ceu:
        return 'Céu';
      case AppGradientPalette.eletrico:
        return 'Elétrico';
      case AppGradientPalette.petroleo:
        return 'Petróleo';
      case AppGradientPalette.aco:
        return 'Aço';
    }
  }
}

/// Formato do degradê.
enum AppGradientType { diagonal, vertical, horizontal, radial, canto }

extension AppGradientTypeInfo on AppGradientType {
  String get label {
    switch (this) {
      case AppGradientType.diagonal:
        return 'Diagonal';
      case AppGradientType.vertical:
        return 'Vertical';
      case AppGradientType.horizontal:
        return 'Horizontal';
      case AppGradientType.radial:
        return 'Radial';
      case AppGradientType.canto:
        return 'Do canto';
    }
  }

  IconData get icon {
    switch (this) {
      case AppGradientType.diagonal:
        return Icons.north_east_rounded;
      case AppGradientType.vertical:
        return Icons.south_rounded;
      case AppGradientType.horizontal:
        return Icons.east_rounded;
      case AppGradientType.radial:
        return Icons.radio_button_checked_rounded;
      case AppGradientType.canto:
        return Icons.blur_on_rounded;
    }
  }
}

/// Guarda as escolhas do fundo (mesmo mecanismo do tema: SharedPreferences),
/// com chave própria por usuário quando ele é conhecido.
abstract class AppBackgroundController {
  static const _key = 'mavis_crm_bg_v2';
  static const double defaultOpacity = 0.8;
  static const double minOpacity = 0.1;
  static const double defaultStrength = 1.0;
  static const double minStrength = 0.3;
  static const double maxStrength = 2.5;

  static final ValueNotifier<AppBackgroundStyle> styleNotifier =
      ValueNotifier<AppBackgroundStyle>(AppBackgroundStyle.padrao);
  static final ValueNotifier<AppGradientPalette> paletteNotifier =
      ValueNotifier<AppGradientPalette>(AppGradientPalette.automatico);
  static final ValueNotifier<AppGradientType> gradientTypeNotifier =
      ValueNotifier<AppGradientType>(AppGradientType.diagonal);

  /// Intensidade do fundo (alpha de toda a camada).
  static final ValueNotifier<double> opacityNotifier =
      ValueNotifier<double>(defaultOpacity);

  /// Destaque do desenho (multiplica a força das linhas).
  static final ValueNotifier<double> strengthNotifier =
      ValueNotifier<double>(defaultStrength);

  static Listenable get listenable => Listenable.merge([
        styleNotifier,
        paletteNotifier,
        gradientTypeNotifier,
        opacityNotifier,
        strengthNotifier,
      ]);

  static String? _uid;

  static bool get isActive => styleNotifier.value != AppBackgroundStyle.padrao;

  /// Carrega a última escolha feita neste navegador (antes do login).
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _decode(prefs.getString(_key));
    } catch (_) {}
  }

  /// Carrega a escolha salva do usuário logado (se houver).
  static Future<void> loadForUser(String uid) async {
    if (uid.isEmpty || _uid == uid) return;
    _uid = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('${_key}_$uid');
      if (saved != null) _decode(saved);
    } catch (_) {}
  }

  static T _byName<T extends Enum>(List<T> values, String? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);

  static void _decode(String? raw) {
    if (raw == null) return;
    final p = raw.split('|');
    String? at(int i) => i < p.length ? p[i] : null;
    styleNotifier.value =
        _byName(AppBackgroundStyle.values, at(0), AppBackgroundStyle.padrao);
    paletteNotifier.value = _byName(
        AppGradientPalette.values, at(1), AppGradientPalette.automatico);
    gradientTypeNotifier.value =
        _byName(AppGradientType.values, at(2), AppGradientType.diagonal);
    opacityNotifier.value = (double.tryParse(at(3) ?? '') ?? defaultOpacity)
        .clamp(minOpacity, 1.0)
        .toDouble();
    strengthNotifier.value = (double.tryParse(at(4) ?? '') ?? defaultStrength)
        .clamp(minStrength, maxStrength)
        .toDouble();
  }

  static String _encode() => [
        styleNotifier.value.name,
        paletteNotifier.value.name,
        gradientTypeNotifier.value.name,
        opacityNotifier.value.toStringAsFixed(2),
        strengthNotifier.value.toStringAsFixed(2),
      ].join('|');

  static Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = _encode();
      await prefs.setString(_key, v);
      if (_uid != null) await prefs.setString('${_key}_$_uid', v);
    } catch (_) {}
  }

  static Future<void> setStyle(AppBackgroundStyle v) {
    styleNotifier.value = v;
    return save();
  }

  static Future<void> setPalette(AppGradientPalette v) {
    paletteNotifier.value = v;
    return save();
  }

  static Future<void> setGradientType(AppGradientType v) {
    gradientTypeNotifier.value = v;
    return save();
  }

  /// Muda só na tela (enquanto arrasta o controle); salva no fim.
  static void previewOpacity(double v) =>
      opacityNotifier.value = v.clamp(minOpacity, 1.0).toDouble();

  static void previewStrength(double v) =>
      strengthNotifier.value = v.clamp(minStrength, maxStrength).toDouble();

  static Future<void> setOpacity(double v) {
    previewOpacity(v);
    return save();
  }

  static Future<void> setStrength(double v) {
    previewStrength(v);
    return save();
  }

  /// Cor do menu lateral e da barra do topo: translúcida quando há fundo,
  /// para o fundo aparecer atrás deles também.
  static Color sidebarColor() {
    const base = Color(0xFF0F172A);
    if (!isActive) return base;
    final o = opacityNotifier.value;
    final alpha = AppTheme.isDarkMode ? 1 - 0.72 * o : 1 - 0.40 * o;
    return base.withValues(alpha: alpha);
  }
}

/// Camada de fundo que cobre a área onde é colocada (use com Positioned.fill).
class AppBackgroundLayer extends StatelessWidget {
  const AppBackgroundLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppBackgroundController.listenable,
      builder: (context, _) {
        final style = AppBackgroundController.styleNotifier.value;
        if (style == AppBackgroundStyle.padrao) return const SizedBox.shrink();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final opacity = AppBackgroundController.opacityNotifier.value;
        return IgnorePointer(
          child: Opacity(
            opacity: opacity,
            child: AppBackgroundArt(
              style: style,
              isDark: isDark,
              palette: AppBackgroundController.paletteNotifier.value,
              gradientType: AppBackgroundController.gradientTypeNotifier.value,
              strength: AppBackgroundController.strengthNotifier.value,
              veil: (1.15 - opacity).clamp(0.0, 1.0).toDouble(),
            ),
          ),
        );
      },
    );
  }
}

/// O desenho em si (também usado nas miniaturas do painel).
class AppBackgroundArt extends StatelessWidget {
  final AppBackgroundStyle style;
  final bool isDark;
  final bool thumbnail;
  final AppGradientPalette palette;
  final AppGradientType gradientType;
  final double strength;

  /// 0 = sem véu de leitura; 1 = véu completo.
  final double veil;

  const AppBackgroundArt({
    super.key,
    required this.style,
    required this.isDark,
    this.thumbnail = false,
    this.palette = AppGradientPalette.automatico,
    this.gradientType = AppGradientType.diagonal,
    this.strength = 1.0,
    this.veil = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final pal = _BgPalette.resolve(style, palette, isDark);
    final painter = _painterFor(style, pal.line, thumbnail, strength);
    final mid = (0.30 * strength).clamp(0.12, 0.95).toDouble();

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Degradê de base
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: buildGradient(gradientType, pal.gradient),
            ),
          ),
          // 2. Brilhos radiais
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.85, -0.9),
                radius: 1.1,
                colors: [pal.glowA, pal.glowA.withValues(alpha: 0)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, 0.95),
                radius: 1.0,
                colors: [pal.glowB, pal.glowB.withValues(alpha: 0)],
              ),
            ),
          ),
          // 3. Desenho que some em degradê para o centro
          if (painter != null)
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Colors.white,
                  Colors.white.withValues(alpha: (mid + 0.15).clamp(0.0, 1.0)),
                  Colors.white.withValues(alpha: mid),
                  Colors.white.withValues(alpha: (mid + 0.4).clamp(0.0, 1.0)),
                ],
                stops: const [0.0, 0.45, 0.65, 1.0],
              ).createShader(rect),
              child: CustomPaint(painter: painter, size: Size.infinite),
            ),
          // 4. Véu para manter a leitura (diminui quando a intensidade sobe)
          if (!thumbnail && veil > 0)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: isDark
                      ? [
                          const Color(0xFF0B1120)
                              .withValues(alpha: 0.10 * veil),
                          const Color(0xFF0B1120)
                              .withValues(alpha: 0.35 * veil),
                          const Color(0xFF0B1120)
                              .withValues(alpha: 0.15 * veil),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.10 * veil),
                          Colors.white.withValues(alpha: 0.40 * veil),
                          Colors.white.withValues(alpha: 0.15 * veil),
                        ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static Gradient buildGradient(AppGradientType type, List<Color> colors) {
    switch (type) {
      case AppGradientType.diagonal:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        );
      case AppGradientType.vertical:
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        );
      case AppGradientType.horizontal:
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: colors,
        );
      case AppGradientType.radial:
        return RadialGradient(
          center: Alignment.center,
          radius: 1.1,
          colors: colors.reversed.toList(),
        );
      case AppGradientType.canto:
        return RadialGradient(
          center: Alignment.topRight,
          radius: 1.9,
          colors: colors.reversed.toList(),
        );
    }
  }

  static CustomPainter? _painterFor(
      AppBackgroundStyle style, Color line, bool thumb, double k) {
    switch (style) {
      case AppBackgroundStyle.tecnologia:
        return _TechPainter(line, thumb, k);
      case AppBackgroundStyle.solar:
        return _SolarPainter(line, thumb, k);
      case AppBackgroundStyle.automacao:
        return _AutomationPainter(line, thumb, k);
      case AppBackgroundStyle.arquitetura:
        return _BlueprintPainter(line, thumb, k);
      case AppBackgroundStyle.engenharia:
        return _EngineeringPainter(line, thumb, k);
      case AppBackgroundStyle.aurora:
        return _AuroraPainter(line, thumb, k);
      case AppBackgroundStyle.hexagonos:
        return _HexPainter(line, thumb, k);
      case AppBackgroundStyle.pontos:
        return _DotsPainter(line, thumb, k);
      case AppBackgroundStyle.ondas:
        return _WavesPainter(line, thumb, k);
      case AppBackgroundStyle.topografia:
        return _TopoPainter(line, thumb, k);
      case AppBackgroundStyle.estrelas:
        return _StarsPainter(line, thumb, k);
      case AppBackgroundStyle.perspectiva:
        return _PerspectivePainter(line, thumb, k);
      case AppBackgroundStyle.bokeh:
        return _BokehPainter(line, thumb, k);
      case AppBackgroundStyle.padrao:
      case AppBackgroundStyle.gradiente:
        return null;
    }
  }
}

class _PaletteSpec {
  final List<Color> gradient;
  final Color glowA;
  final Color glowB;
  final Color lineDark;
  final Color lineLight;

  const _PaletteSpec(
      this.gradient, this.glowA, this.glowB, this.lineDark, this.lineLight);
}

class _BgPalette {
  final List<Color> gradient;
  final Color glowA;
  final Color glowB;
  final Color line;

  const _BgPalette(this.gradient, this.glowA, this.glowB, this.line);

  /// Cores escolhidas pelo usuário; "Automático" usa as cores do efeito.
  static _BgPalette resolve(
      AppBackgroundStyle style, AppGradientPalette palette, bool dark) {
    if (palette == AppGradientPalette.automatico) return of(style, dark);
    final d = spec(palette);
    if (dark) return _BgPalette(d.gradient, d.glowA, d.glowB, d.lineDark);
    return _BgPalette(
      [for (final c in d.gradient) Color.lerp(c, Colors.white, 0.84)!],
      d.glowA.withValues(alpha: d.glowA.a * 0.8),
      d.glowB.withValues(alpha: d.glowB.a * 0.8),
      d.lineLight,
    );
  }

  static _PaletteSpec spec(AppGradientPalette p) {
    switch (p) {
      case AppGradientPalette.oceano:
        return const _PaletteSpec(
          [Color(0xFF031525), Color(0xFF0C4A6E), Color(0xFF0E7490)],
          Color(0x5522D3EE),
          Color(0x440EA5E9),
          Color(0xFF67E8F9),
          Color(0xFF0E7490),
        );
      case AppGradientPalette.meiaNoite:
        return const _PaletteSpec(
          [Color(0xFF01040F), Color(0xFF0A0F2C), Color(0xFF111A44)],
          Color(0x444F46E5),
          Color(0x331E3A8A),
          Color(0xFF818CF8),
          Color(0xFF3730A3),
        );
      case AppGradientPalette.safira:
        return const _PaletteSpec(
          [Color(0xFF0B1033), Color(0xFF1E3A8A), Color(0xFF3730A3)],
          Color(0x556366F1),
          Color(0x443B82F6),
          Color(0xFFA5B4FC),
          Color(0xFF4338CA),
        );
      case AppGradientPalette.cianoNeon:
        return const _PaletteSpec(
          [Color(0xFF020617), Color(0xFF083344), Color(0xFF155E75)],
          Color(0x6622D3EE),
          Color(0x442DD4BF),
          Color(0xFF5EEAD4),
          Color(0xFF0F766E),
        );
      case AppGradientPalette.ceu:
        return const _PaletteSpec(
          [Color(0xFF0C1E3E), Color(0xFF1D4ED8), Color(0xFF38BDF8)],
          Color(0x557DD3FC),
          Color(0x4460A5FA),
          Color(0xFFBAE6FD),
          Color(0xFF0369A1),
        );
      case AppGradientPalette.eletrico:
        return const _PaletteSpec(
          [
            Color(0xFF030712),
            Color(0xFF1D4ED8),
            Color(0xFF0EA5E9),
            Color(0xFF1E1B4B),
          ],
          Color(0x6638BDF8),
          Color(0x446366F1),
          Color(0xFF93C5FD),
          Color(0xFF1E40AF),
        );
      case AppGradientPalette.petroleo:
        return const _PaletteSpec(
          [Color(0xFF021A1F), Color(0xFF0F3B4F), Color(0xFF134E5E)],
          Color(0x4414B8A6),
          Color(0x330EA5E9),
          Color(0xFF5EEAD4),
          Color(0xFF115E59),
        );
      case AppGradientPalette.aco:
        return const _PaletteSpec(
          [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF334155)],
          Color(0x3364748B),
          Color(0x3338BDF8),
          Color(0xFFCBD5E1),
          Color(0xFF334155),
        );
      case AppGradientPalette.profundo:
      case AppGradientPalette.automatico:
        return const _PaletteSpec(
          [Color(0xFF020617), Color(0xFF0B1A3A), Color(0xFF172554)],
          Color(0x443B82F6),
          Color(0x3306B6D4),
          Color(0xFF60A5FA),
          Color(0xFF1D4ED8),
        );
    }
  }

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
        case AppBackgroundStyle.bokeh:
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
              Color(0xFF0E7490),
            ],
            Color(0x446366F1),
            Color(0x3306B6D4),
            Color(0xFF93C5FD),
          );
        case AppBackgroundStyle.topografia:
        case AppBackgroundStyle.ondas:
          return const _BgPalette(
            [Color(0xFF031525), Color(0xFF0C3A5E), Color(0xFF0E5470)],
            Color(0x4422D3EE),
            Color(0x333B82F6),
            Color(0xFF7DD3FC),
          );
        default:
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
      case AppBackgroundStyle.aurora:
      case AppBackgroundStyle.bokeh:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFE0F2FE), Color(0xFFF3E8FF)],
          Color(0x5522D3EE),
          Color(0x55A855F7),
          Color(0xFF0891B2),
        );
      case AppBackgroundStyle.engenharia:
      case AppBackgroundStyle.topografia:
      case AppBackgroundStyle.ondas:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFE2E8F0), Color(0xFFCFFAFE)],
          Color(0x3306B6D4),
          Color(0x33818CF8),
          Color(0xFF0E7490),
        );
      case AppBackgroundStyle.gradiente:
        return const _BgPalette(
          [
            Color(0xFFF8FAFC),
            Color(0xFFDBEAFE),
            Color(0xFFE0E7FF),
            Color(0xFFCFFAFE),
          ],
          Color(0x446366F1),
          Color(0x3306B6D4),
          Color(0xFF1D4ED8),
        );
      default:
        return const _BgPalette(
          [Color(0xFFF8FAFC), Color(0xFFDBEAFE), Color(0xFFE0F2FE)],
          Color(0x443B82F6),
          Color(0x3306B6D4),
          Color(0xFF1D4ED8),
        );
    }
  }
}

/// Cores do degradê para a amostra no painel.
List<Color> appGradientSwatch(AppGradientPalette p, bool dark) {
  if (p == AppGradientPalette.automatico) {
    return dark
        ? const [Color(0xFF0B1A3A), Color(0xFF0E7490), Color(0xFFF59E0B)]
        : const [Color(0xFFDBEAFE), Color(0xFFCFFAFE), Color(0xFFFEF3C7)];
  }
  return _BgPalette.resolve(AppBackgroundStyle.gradiente, p, dark).gradient;
}

// ─────────────────────────── DESENHOS ───────────────────────────

abstract class _BasePainter extends CustomPainter {
  final Color color;
  final bool thumb;

  /// Destaque do desenho (multiplica o alpha das linhas).
  final double k;
  _BasePainter(this.color, this.thumb, this.k);

  /// Escala: nas miniaturas o desenho fica menor.
  double get s => thumb ? 0.28 : 1.0;

  double a(double alpha) => (alpha * k).clamp(0.0, 1.0).toDouble();

  Paint stroke(double alpha, [double width = 1]) => Paint()
    ..color = color.withValues(alpha: a(alpha))
    ..style = PaintingStyle.stroke
    ..strokeWidth = width * (thumb ? 0.6 : 1) * (k > 1.4 ? 1.25 : 1);

  Paint fill(double alpha) => Paint()
    ..color = color.withValues(alpha: a(alpha))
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
  bool shouldRepaint(covariant _BasePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.thumb != thumb ||
      oldDelegate.k != k;
}

/// Tecnologia / TI: rede de nós + trilhas de circuito.
class _TechPainter extends _BasePainter {
  _TechPainter(super.color, super.thumb, super.k);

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

    final trace = stroke(0.35, 1.2);
    final step = 46.0 * s;
    for (var t = 0; t < (thumb ? 10 : 26); t++) {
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
  _SolarPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final sun = Offset(size.width * 0.86, size.height * 0.14);
    final r = math.min(size.width, size.height) * 0.07 + 6;
    canvas.drawCircle(sun, r * 2.6, fill(0.05));
    canvas.drawCircle(sun, r * 1.6, fill(0.08));
    canvas.drawCircle(sun, r, stroke(0.55, 1.6));
    for (var i = 0; i < 24; i++) {
      final ang = i * math.pi / 12;
      final dir = Offset(math.cos(ang), math.sin(ang));
      canvas.drawLine(
          sun + dir * r * 1.3,
          sun + dir * r * (i.isEven ? 4.2 : 2.8),
          stroke(i.isEven ? 0.30 : 0.18));
    }

    final horizon = size.height * 0.52;
    final vp = Offset(size.width * 0.5, horizon - size.height * 0.35);
    final p = stroke(0.30);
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
  _AutomationPainter(super.color, super.thumb, super.k);

  void gear(Canvas canvas, Offset c, double r, int teeth, double alpha) {
    final path = Path();
    final inner = r * 0.82;
    for (var i = 0; i < teeth * 4; i++) {
      final ang = i * 2 * math.pi / (teeth * 4);
      final rr = (i % 4 == 1 || i % 4 == 2) ? r : inner;
      final pt = c + Offset(math.cos(ang), math.sin(ang)) * rr;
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
    final w = size.width, h = size.height;
    gear(canvas, Offset(w * 0.82, h * 0.18), u * 0.16, 14, 0.45);
    gear(canvas, Offset(w * 0.82 + u * 0.245, h * 0.18 + u * 0.13), u * 0.10,
        10, 0.40);
    gear(canvas, Offset(w * 0.12, h * 0.85), u * 0.13, 12, 0.40);
    gear(canvas, Offset(w * 0.12 + u * 0.19, h * 0.85 - u * 0.11), u * 0.075, 8,
        0.35);

    final rail = stroke(0.30, 1.2);
    final xL = w * 0.04, xR = w * 0.96;
    canvas.drawLine(Offset(xL, 0), Offset(xL, h), rail);
    canvas.drawLine(Offset(xR, 0), Offset(xR, h), rail);
    final step = 70.0 * s + 8;
    final rnd = math.Random(3);
    for (double y = step; y < h; y += step) {
      final p = stroke(0.20);
      final c1 = xL + (xR - xL) * (0.15 + rnd.nextDouble() * 0.2);
      final c2 = xL + (xR - xL) * (0.55 + rnd.nextDouble() * 0.2);
      final d = 10.0 * s + 2;
      canvas.drawLine(Offset(xL, y), Offset(c1, y), p);
      canvas.drawLine(Offset(c1, y - d), Offset(c1, y + d), stroke(0.45, 1.4));
      canvas.drawLine(
          Offset(c1 + d, y - d), Offset(c1 + d, y + d), stroke(0.45, 1.4));
      canvas.drawLine(Offset(c1 + d, y), Offset(c2, y), p);
      canvas.drawCircle(Offset(c2 + d, y), d, stroke(0.45, 1.4));
      canvas.drawLine(Offset(c2 + 2 * d, y), Offset(xR, y), p);
    }
  }
}

/// Arquitetura: planta baixa estilo blueprint.
class _BlueprintPainter extends _BasePainter {
  _BlueprintPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    grid(canvas, size, 16 * s + 2, stroke(0.07, 0.6));
    grid(canvas, size, 80 * s + 10, stroke(0.16, 0.8));

    final w = size.width, h = size.height;
    final wall = stroke(0.55, 2.4);
    final thin = stroke(0.35);
    final r = Rect.fromLTWH(w * 0.56, h * 0.08, w * 0.38, h * 0.42);
    final midY = r.top + r.height * 0.6;
    canvas.drawRect(r, wall);
    canvas.drawLine(Offset(r.left + r.width * 0.45, r.top),
        Offset(r.left + r.width * 0.45, midY), wall);
    canvas.drawLine(Offset(r.left, midY), Offset(r.right, midY), wall);
    canvas.drawLine(Offset(r.left + r.width * 0.75, midY),
        Offset(r.left + r.width * 0.75, r.bottom), wall);
    final d = r.height * 0.14;
    canvas.drawArc(
        Rect.fromCircle(
            center: Offset(r.left + r.width * 0.45, midY), radius: d),
        -math.pi / 2,
        math.pi / 2,
        false,
        thin);
    canvas.drawArc(
        Rect.fromCircle(
            center: Offset(r.left + r.width * 0.2, midY), radius: d),
        0,
        math.pi / 2,
        false,
        thin);
    final dim = stroke(0.40, 0.9);
    final yDim = r.top - 14 * s - 4;
    canvas.drawLine(Offset(r.left, yDim), Offset(r.right, yDim), dim);
    for (final x in [r.left, r.left + r.width * 0.45, r.right]) {
      canvas.drawLine(Offset(x, yDim - 5), Offset(x, yDim + 5), dim);
    }
    final xDim = r.right + 14 * s + 4;
    canvas.drawLine(Offset(xDim, r.top), Offset(xDim, r.bottom), dim);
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
  _EngineeringPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final step = 40.0 * s + 6;
    final iso = stroke(0.08, 0.6);
    final tan = math.tan(math.pi / 6);
    for (double x = -h; x < w + h; x += step * 2) {
      canvas.drawLine(Offset(x, 0), Offset(x + h / tan, h), iso);
      canvas.drawLine(Offset(x, h), Offset(x + h / tan, 0), iso);
    }
    grid(canvas, size, step * 2, stroke(0.10, 0.7));

    final u = math.min(w, h);
    void target(Offset c, double r) {
      canvas.drawCircle(c, r, stroke(0.45, 1.3));
      canvas.drawCircle(c, r * 0.6, stroke(0.30));
      canvas.drawLine(
          c.translate(-r * 1.3, 0), c.translate(r * 1.3, 0), stroke(0.35, 0.9));
      canvas.drawLine(
          c.translate(0, -r * 1.3), c.translate(0, r * 1.3), stroke(0.35, 0.9));
    }

    target(Offset(w * 0.84, h * 0.2), u * 0.12);
    target(Offset(w * 0.1, h * 0.82), u * 0.09);

    final p = Path()
      ..moveTo(w * 0.55, h * 0.08)
      ..lineTo(w * 0.70, h * 0.08)
      ..lineTo(w * 0.70, h * 0.16)
      ..lineTo(w * 0.64, h * 0.16)
      ..lineTo(w * 0.64, h * 0.30)
      ..lineTo(w * 0.55, h * 0.30)
      ..close();
    canvas.drawPath(p, stroke(0.45, 1.4));
    final y = h * 0.34;
    final dim = stroke(0.35, 0.9);
    canvas.drawLine(Offset(w * 0.55, y), Offset(w * 0.70, y), dim);
    for (final x in [w * 0.55, w * 0.70]) {
      canvas.drawLine(Offset(x, y - 5), Offset(x, y + 5), dim);
    }
    final curve = Path()..moveTo(0, h * 0.62);
    for (double x = 0; x <= w; x += 8) {
      curve.lineTo(x, h * 0.62 + math.sin(x / (w / 6)) * u * 0.05);
    }
    canvas.drawPath(curve, stroke(0.25, 1.2));
  }
}

/// Aurora: faixas de luz onduladas.
class _AuroraPainter extends _BasePainter {
  _AuroraPainter(super.color, super.thumb, super.k);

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
      canvas.drawPath(path, stroke(0.35 - band * 0.05));
    }
  }
}

/// Hexágonos: colmeia técnica, alguns destacados.
class _HexPainter extends _BasePainter {
  _HexPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final r = 30.0 * s + 5;
    final w = math.sqrt(3) * r;
    final h = 1.5 * r;
    final rnd = math.Random(11);
    final line = stroke(0.18, 0.9);
    var row = 0;
    for (double y = 0; y < size.height + r; y += h, row++) {
      final off = row.isOdd ? w / 2 : 0.0;
      for (double x = -w + off; x < size.width + w; x += w) {
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final ang = math.pi / 6 + i * math.pi / 3;
          final pt = Offset(x + r * math.cos(ang), y + r * math.sin(ang));
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        if (rnd.nextDouble() > 0.93) {
          canvas.drawPath(path, fill(0.14));
          canvas.drawPath(path, stroke(0.55, 1.4));
        } else {
          canvas.drawPath(path, line);
        }
      }
    }
  }
}

/// Pontos: matriz de pontos em meio-tom, maiores numa onda diagonal.
class _DotsPainter extends _BasePainter {
  _DotsPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final step = 22.0 * s + 3;
    for (double y = step / 2; y < size.height; y += step) {
      for (double x = step / 2; x < size.width; x += step) {
        final t = math.sin((x + y) / (size.width * 0.18)) * 0.5 + 0.5;
        canvas.drawCircle(Offset(x, y), (0.6 + 2.6 * t) * (thumb ? 0.5 : 1),
            fill(0.18 + 0.4 * t));
      }
    }
  }
}

/// Ondas: linhas paralelas onduladas.
class _WavesPainter extends _BasePainter {
  _WavesPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final gap = 18.0 * s + 3;
    var i = 0;
    for (double base = -size.height * 0.2;
        base < size.height * 1.2;
        base += gap, i++) {
      final path = Path()..moveTo(0, base);
      for (double x = 0; x <= size.width; x += 8) {
        final y = base +
            math.sin(x / size.width * math.pi * 3 + i * 0.25) * gap * 2.2 +
            math.sin(x / size.width * math.pi * 7 + i * 0.6) * gap * 0.4;
        path.lineTo(x, y);
      }
      final strong = i % 5 == 0;
      canvas.drawPath(path, stroke(strong ? 0.38 : 0.16, strong ? 1.3 : 0.9));
    }
  }
}

/// Topografia: curvas de nível.
class _TopoPainter extends _BasePainter {
  _TopoPainter(super.color, super.thumb, super.k);

  void hill(Canvas canvas, Offset c, double maxR, double phase) {
    final step = 16.0 * s + 3;
    var n = 0;
    for (double r = step; r < maxR; r += step, n++) {
      final path = Path();
      for (var i = 0; i <= 90; i++) {
        final ang = i / 90 * 2 * math.pi;
        final rr = r *
            (1 +
                0.12 * math.sin(3 * ang + phase + r / 60) +
                0.06 * math.sin(5 * ang - phase));
        final pt = c + Offset(math.cos(ang) * rr * 1.25, math.sin(ang) * rr);
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      final strong = n % 4 == 0;
      canvas.drawPath(path, stroke(strong ? 0.42 : 0.18, strong ? 1.3 : 0.9));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final u = math.max(size.width, size.height);
    hill(canvas, Offset(size.width * 0.85, size.height * 0.15), u * 0.42, 0.4);
    hill(canvas, Offset(size.width * 0.08, size.height * 0.9), u * 0.32, 2.1);
  }
}

/// Constelação: estrelas e algumas ligações.
class _StarsPainter extends _BasePainter {
  _StarsPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(21);
    final n = (size.width * size.height / (thumb ? 300 : 4500))
        .clamp(30, 420)
        .toInt();
    final big = <Offset>[];
    for (var i = 0; i < n; i++) {
      final p =
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final t = rnd.nextDouble();
      if (t > 0.96) {
        big.add(p);
        canvas.drawCircle(p, 6 * s + 1, fill(0.10));
        canvas.drawCircle(p, 1.8 * s + 0.6, fill(0.9));
      } else {
        canvas.drawCircle(
            p, (0.5 + t) * (thumb ? 0.4 : 1), fill(0.15 + 0.45 * t));
      }
    }
    for (var i = 0; i + 1 < big.length; i++) {
      if ((big[i] - big[i + 1]).distance < 260 * s + 30) {
        canvas.drawLine(big[i], big[i + 1], stroke(0.25, 0.8));
      }
    }
  }
}

/// Grade 3D: piso em perspectiva com horizonte brilhante.
class _PerspectivePainter extends _BasePainter {
  _PerspectivePainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final horizon = size.height * 0.45;
    final vp = Offset(size.width * 0.5, horizon);
    final p = stroke(0.30);
    final cols = thumb ? 14 : 30;
    for (var i = -cols; i <= cols * 2; i++) {
      canvas.drawLine(vp, Offset(size.width * i / cols, size.height), p);
    }
    var y = horizon + 4;
    var gap = 4.0 * s + 1;
    while (y < size.height) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      y += gap;
      gap *= 1.18;
    }
    final band = Rect.fromLTWH(0, horizon - 60 * s, size.width, 120 * s);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: a(0.25)),
            color.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
    canvas.drawLine(
        Offset(0, horizon), Offset(size.width, horizon), stroke(0.6, 1.4));
  }
}

/// Luzes: círculos desfocados (bokeh).
class _BokehPainter extends _BasePainter {
  _BokehPainter(super.color, super.thumb, super.k);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(5);
    final n = thumb ? 14 : 34;
    for (var i = 0; i < n; i++) {
      final c =
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = (14 + rnd.nextDouble() * 70) * s + 2;
      canvas.drawCircle(
          c,
          r,
          fill(0.06 + rnd.nextDouble() * 0.12)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.25));
      canvas.drawCircle(c, r, stroke(0.12, 0.8));
    }
  }
}
