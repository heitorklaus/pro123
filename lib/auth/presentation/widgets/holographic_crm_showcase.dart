import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Monitor 3D Holográfico Vetorial do TAOS CRM com números crescendo e gráficos subindo em tempo real.
/// Substitui imagens PNG recortadas por UI 100% vetorial nítida e animada.
class HolographicCrmMonitor extends StatefulWidget {
  const HolographicCrmMonitor({super.key});

  @override
  State<HolographicCrmMonitor> createState() => _HolographicCrmMonitorState();
}

class _HolographicCrmMonitorState extends State<HolographicCrmMonitor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatBrlInt(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final revIdx = s.length - i;
      buf.write(s[i]);
      if (revIdx > 1 && revIdx % 3 == 1) {
        buf.write('.');
      }
    }
    return 'R\$ $buf';
  }

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0011)
        ..rotateY(-0.13)
        ..rotateX(0.025),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          // Curva suave que sobe de 0 -> 1 nos primeiros 75% e sustenta no topo
          final raw = _controller.value;
          final growT = Curves.easeOutCubic.transform((raw / 0.78).clamp(0.0, 1.0));
          final pulse = 0.5 + 0.5 * math.sin(raw * math.pi * 2);

          final salesValue = (148200 + (284350 - 148200) * growT).round();
          final salesPct = (14 + 19 * growT).round();
          final proposalsCount = (12 + 24 * growT).round();
          final proposalsPct = (18 + 22 * growT).round();
          final activeRow = ((raw * 5).floor()) % 5;

          return Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF071326),
                  Color(0xFF0C1E3A),
                  Color(0xFF08142A),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Color.lerp(
                  const Color(0xFF0EA5E9),
                  const Color(0xFF22D3EE),
                  pulse,
                )!,
                width: 2.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF06B6D4)
                      .withValues(alpha: 0.25 + 0.12 * pulse),
                  blurRadius: 34,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 28,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Topbar TAOS CRM
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF061022).withValues(alpha: 0.9),
                    border: Border(
                      bottom: BorderSide(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.22),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF06B6D4), Color(0xFF3B82F6)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Center(
                          child: Text(
                            'T',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'TAOS',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: Colors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'CRM',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: const Color(0xFF22D3EE),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F2342),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 13,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Buscar clientes, propostas, usinas...',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Corpo: Sidebar + Dashboard
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Sidebar esquerda
                      Container(
                        width: 118,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF061022).withValues(alpha: 0.65),
                          border: Border(
                            right: BorderSide(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.16),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: const [
                            _MiniNavItem(
                              icon: Icons.home_rounded,
                              label: 'Início',
                              active: true,
                            ),
                            _MiniNavItem(
                              icon: Icons.people_outline_rounded,
                              label: 'Clientes',
                            ),
                            _MiniNavItem(
                              icon: Icons.solar_power_outlined,
                              label: 'Usinas',
                            ),
                            _MiniNavItem(
                              icon: Icons.description_outlined,
                              label: 'Propostas',
                            ),
                            _MiniNavItem(
                              icon: Icons.handshake_outlined,
                              label: 'Contratos',
                            ),
                            _MiniNavItem(
                              icon: Icons.bar_chart_rounded,
                              label: 'Financeiro',
                            ),
                            _MiniNavItem(
                              icon: Icons.auto_awesome_rounded,
                              label: 'IA Copilot',
                            ),
                          ],
                        ),
                      ),

                      // Área Principal
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Linha de KPIs + Gráficos Animados
                              SizedBox(
                                height: 132,
                                child: Row(
                                  children: [
                                    // KPI 1: Vendas no mês + gráfico de linha subindo
                                    Expanded(
                                      flex: 3,
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0A1B36)
                                              .withValues(alpha: 0.85),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: const Color(0xFF22D3EE)
                                                .withValues(alpha: 0.25),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Vendas no mês',
                                              style: GoogleFonts.inter(
                                                fontSize: 10.5,
                                                color: const Color(0xFF94A3B8),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                Text(
                                                  _formatBrlInt(salesValue),
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                            0xFF10B981)
                                                        .withValues(alpha: 0.2),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Text(
                                                    '↑ $salesPct%',
                                                    style: GoogleFonts.inter(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: const Color(
                                                          0xFF34D399),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Expanded(
                                              child: CustomPaint(
                                                size: Size.infinite,
                                                painter: _RisingLineChartPainter(
                                                  progress: growT,
                                                  pulse: pulse,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    // KPI 2: Propostas + barras subindo
                                    Expanded(
                                      flex: 2,
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0A1B36)
                                              .withValues(alpha: 0.85),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: const Color(0xFF38BDF8)
                                                .withValues(alpha: 0.22),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Propostas',
                                              style: GoogleFonts.inter(
                                                fontSize: 10.5,
                                                color: const Color(0xFF94A3B8),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Text(
                                                  '$proposalsCount',
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  '↑ $proposalsPct%',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: const Color(
                                                        0xFF34D399),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Expanded(
                                              child: CustomPaint(
                                                size: Size.infinite,
                                                painter:
                                                    _RisingBarsChartPainter(
                                                  progress: growT,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Tabela Propostas Recentes
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0A1B36)
                                        .withValues(alpha: 0.85),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFF38BDF8)
                                          .withValues(alpha: 0.2),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Propostas recentes',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            _ProposalMiniRow(
                                              client: 'Nova Era Solar',
                                              value: 'R\$ 42.500',
                                              status: 'Aprovada',
                                              statusColor:
                                                  const Color(0xFF10B981),
                                              highlighted: activeRow == 0,
                                            ),
                                            _ProposalMiniRow(
                                              client: 'Construtora Horizonte',
                                              value: 'R\$ 88.900',
                                              status: 'Enviada',
                                              statusColor:
                                                  const Color(0xFF0EA5E9),
                                              highlighted: activeRow == 1,
                                            ),
                                            _ProposalMiniRow(
                                              client: 'AgroSul Energia',
                                              value: 'R\$ 118.750',
                                              status: 'Aprovada',
                                              statusColor:
                                                  const Color(0xFF10B981),
                                              highlighted: activeRow == 2,
                                            ),
                                            _ProposalMiniRow(
                                              client: 'Clínica Vitalis',
                                              value: 'R\$ 29.300',
                                              status: 'Negociação',
                                              statusColor:
                                                  const Color(0xFFF59E0B),
                                              highlighted: activeRow == 3,
                                            ),
                                            _ProposalMiniRow(
                                              client: 'Rede Delta',
                                              value: 'R\$ 61.200',
                                              status: 'Aprovada',
                                              statusColor:
                                                  const Color(0xFF10B981),
                                              highlighted: activeRow == 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MiniNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _MiniNavItem({
    required this.icon,
    required this.label,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: active
            ? const LinearGradient(
                colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
              )
            : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 13,
            color: active ? Colors.white : const Color(0xFF94A3B8),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? Colors.white : const Color(0xFFCBD5E1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProposalMiniRow extends StatelessWidget {
  final String client;
  final String value;
  final String status;
  final Color statusColor;
  final bool highlighted;

  const _ProposalMiniRow({
    required this.client,
    required this.value,
    required this.status,
    required this.statusColor,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? const Color(0xFF0EA5E9).withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              client,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                color: Colors.white,
                fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                color: const Color(0xFFCBD5E1),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.55),
                width: 0.8,
              ),
            ),
            child: Text(
              status,
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RisingLineChartPainter extends CustomPainter {
  final double progress;
  final double pulse;

  _RisingLineChartPainter({required this.progress, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final points = <Offset>[
      Offset(0, size.height * 0.85),
      Offset(size.width * 0.18, size.height * 0.65),
      Offset(size.width * 0.36, size.height * 0.72),
      Offset(size.width * 0.55, size.height * 0.42),
      Offset(size.width * 0.74, size.height * 0.48),
      Offset(size.width, size.height * (0.14 - 0.04 * pulse)),
    ];

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final extract = metric.extractPath(0, metric.length * progress.clamp(0.05, 1.0));

    final glowPaint = Paint()
      ..color = const Color(0xFF22D3EE).withValues(alpha: 0.38)
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawPath(extract, glowPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(extract, linePaint);

    final tangent =
        metric.getTangentForOffset(metric.length * progress.clamp(0.05, 1.0));
    if (tangent != null) {
      canvas.drawCircle(
        tangent.position,
        4.5,
        Paint()..color = const Color(0xFF22D3EE),
      );
      canvas.drawCircle(
        tangent.position,
        2.2,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RisingLineChartPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.pulse != pulse;
}

class _RisingBarsChartPainter extends CustomPainter {
  final double progress;

  _RisingBarsChartPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    const ratios = [0.35, 0.52, 0.46, 0.72, 0.92];
    final barW = size.width / (ratios.length * 1.7);
    final gap = barW * 0.7;

    for (int i = 0; i < ratios.length; i++) {
      final h = size.height * ratios[i] * progress.clamp(0.1, 1.0);
      final left = i * (barW + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - h, barW, h),
        const Radius.circular(4),
      );
      final paint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF22D3EE), Color(0xFF0284C7)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RisingBarsChartPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Card Holográfico 3D "IA do TAOS" com espectro de voz animado em tempo real
/// e frases rotativas mostrando tudo que a IA do sistema faz.
class HolographicIaVoiceCard extends StatefulWidget {
  const HolographicIaVoiceCard({super.key});

  @override
  State<HolographicIaVoiceCard> createState() => _HolographicIaVoiceCardState();
}

class _HolographicIaVoiceCardState extends State<HolographicIaVoiceCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _voiceCtrl;
  Timer? _phraseTimer;
  int _phraseIndex = 0;

  static const List<String> _phrases = [
    '“Analise esta conta de luz e dimensione a usina solar ideal em segundos.”',
    '“Gere uma proposta comercial em PDF e envie no WhatsApp do cliente agora.”',
    '“Crie o contrato jurídico completo com assinatura digital automática.”',
    '“Importe kits de fornecedores por PDF com visão computacional IA.”',
    '“Acompanhe vendas, contas a receber e comissões da equipe em tempo real.”',
    '“Calcule payback, economia mensal e parcelas com taxas do Banco Central.”',
  ];

  @override
  void initState() {
    super.initState();
    _voiceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    _phraseTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      setState(() => _phraseIndex = (_phraseIndex + 1) % _phrases.length);
    });
  }

  @override
  void dispose() {
    _phraseTimer?.cancel();
    _voiceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0014)
        ..rotateY(0.14)
        ..rotateX(-0.04),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xE60B1E3D), Color(0xE6071328)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF22D3EE).withValues(alpha: 0.78),
            width: 1.6,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF06B6D4).withValues(alpha: 0.30),
              blurRadius: 24,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Espectro de voz animado (barras falando no microfone)
                AnimatedBuilder(
                  animation: _voiceCtrl,
                  builder: (context, _) {
                    final t = _voiceCtrl.value * math.pi * 2;
                    return SizedBox(
                      height: 24,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: List.generate(7, (i) {
                          final wave = 0.35 +
                              0.65 *
                                  (0.5 +
                                      0.5 * math.sin(t * 2.0 + i * 0.95));
                          final barH = 6.0 + 16.0 * wave;
                          return Container(
                            width: 3.2,
                            height: barH,
                            margin: const EdgeInsets.only(right: 3),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF67E8F9), Color(0xFF0EA5E9)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 10),
                Text(
                  'IA do TAOS',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.mic_rounded,
                        size: 11,
                        color: Color(0xFF34D399),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'VOZ ATIVA',
                        style: GoogleFonts.inter(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF34D399),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.16),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Align(
                  key: ValueKey<int>(_phraseIndex),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _phrases[_phraseIndex],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.2,
                      color: const Color(0xFFE2E8F0),
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
