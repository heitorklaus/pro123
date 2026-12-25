import 'dart:math' as math;

import 'homologation_models.dart';

/// Um aviso da checagem técnica.
class HomologationCheck {
  final bool isError; // true = impede; false = atenção
  final String message;
  const HomologationCheck(this.message, {this.isError = false});
}

/// Distribuição das strings pelos MPPTs.
class StringLayout {
  final List<int> modulesPerMppt; // ex.: [11, 11]
  const StringLayout(this.modulesPerMppt);
  int get stringCount => modulesPerMppt.where((n) => n > 0).length;
}

/// Cálculos e regras da NDU 013 v9.0 usados no projeto.
class HomologationCalc {
  static const breakers = [
    16, 20, 25, 32, 40, 50, 60, 63, 70, 80, 90, 100, 125, 150, 160, 175, 200, 225, 250, 300, 350, 400,
    450, 500, 600, 630, 800, 900, 1500,
  ];
  static const cables = <double>[4, 6, 10, 16, 25, 35, 50, 70, 95, 120, 150, 185, 240, 300, 400];
  static const voltagesByConnection = {
    'monofasica': ['127', '220', '254/127'],
    'bifasica': ['220/127', '254/127', '380/220'],
    'trifasica': ['220/127', '380/220'],
  };

  /// Tensão fase-neutro (V) a partir do texto "220/127".
  static double phaseNeutralV(String voltage) {
    final parts = voltage.split('/').map((s) => double.tryParse(s.trim()) ?? 0).toList();
    if (parts.length == 2) return parts[1];
    return parts.isNotEmpty ? parts[0] : 127;
  }

  static double lineV(String voltage) {
    final parts = voltage.split('/').map((s) => double.tryParse(s.trim()) ?? 0).toList();
    return parts.isNotEmpty ? parts[0] : 220;
  }

  /// Potência disponibilizada da UC (kW), pelo disjuntor do padrão.
  static double availablePowerKw(HomologationProject p) {
    final i = p.breakerA.toDouble();
    switch (p.connectionType) {
      case 'trifasica':
        return math.sqrt(3) * lineV(p.voltage) * i / 1000.0;
      case 'bifasica':
        return lineV(p.voltage) * i / 1000.0;
      default:
        return phaseNeutralV(p.voltage) * i / 1000.0;
    }
  }

  /// Distribui os módulos nos MPPTs do inversor da forma mais equilibrada.
  static StringLayout stringLayout(HomologationProject p) {
    final total = p.moduleQty;
    final invs = math.max(1, p.inverterQty);
    final mppts = math.max(1, p.inverterMppts) * invs;
    if (p.isMicroinverter || total == 0) return StringLayout([total]);
    final used = math.min(mppts, math.max(1, total));
    final base = total ~/ used;
    var rest = total % used;
    return StringLayout(List.generate(used, (_) {
      final n = base + (rest > 0 ? 1 : 0);
      if (rest > 0) rest--;
      return n;
    }));
  }

  /// Corrente nominal CA de saída do inversor (A), quando não informada.
  static double inverterCurrentA(HomologationProject p) {
    if (p.inverterMaxCurrentA > 0) return p.inverterMaxCurrentA;
    final v = p.inverterVoltageV > 0 ? p.inverterVoltageV : 220;
    final w = p.inverterPowerKw * 1000;
    return p.phases == 3 ? w / (math.sqrt(3) * lineV(p.voltage)) : w / v;
  }

  /// Disjuntor de proteção CA do inversor (padrão comercial ≥ 1,25 × corrente).
  static int inverterBreakerA(HomologationProject p) {
    final need = inverterCurrentA(p) * math.max(1, p.inverterQty) * 1.25;
    return breakers.firstWhere((b) => b >= need, orElse: () => breakers.last);
  }

  /// Bitola CA mínima (mm²) para a corrente — tabela simplificada NBR 5410 (cobre, PVC, B1).
  static double acCableMm2(double currentA) {
    const table = [
      [2.5, 24.0], [4, 32], [6, 41], [10, 57], [16, 76], [25, 101], [35, 125], [50, 151], [70, 192], [95, 232],
    ];
    for (final row in table) {
      if (row[1] >= currentA) return row[0].toDouble();
    }
    return 120;
  }

  static String fmtMm2(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');

  /// Notação dos condutores para o unifilar: 2F+N+T → "2#10(10)10mm²".
  static String conductorLabel(HomologationProject p, double mm2, {bool withEarth = true}) {
    final f = p.phases;
    final n = fmtMm2(mm2);
    return withEarth ? '$f#$n($n)${n}mm²' : '$f#$n($n)mm²';
  }

  static String phasesLabel(HomologationProject p, {bool earth = false}) {
    final f = p.phases;
    return earth ? '${f}F+N+T' : '${f}F+N';
  }

  /// Limites de geração por forma de conexão (Tabela 5, EMT/EMR/ESE 220/127 V).
  static double maxGenerationByConnectionKw(HomologationProject p) {
    final pn = phaseNeutralV(p.voltage);
    if (pn <= 127.5) {
      if (p.connectionType == 'monofasica') return 8.8;
      if (p.connectionType == 'bifasica') return 17.7;
      return 75;
    }
    // 380/220, 254/127 e demais: usa a potência disponibilizada como limite prático
    return 75;
  }

  static List<HomologationCheck> checks(HomologationProject p) {
    final out = <HomologationCheck>[];
    final genKw = p.inverterTotalKw;
    if (p.moduleQty == 0 || p.modulePowerW == 0) {
      out.add(const HomologationCheck('Informe a quantidade e a potência dos módulos.', isError: true));
    }
    if (genKw == 0) {
      out.add(const HomologationCheck('Informe a potência do inversor.', isError: true));
    }
    if (genKw > 75) {
      out.add(const HomologationCheck('Acima de 75 kW é minigeração (NDU 015), fora desta norma.', isError: true));
    }
    final avail = availablePowerKw(p);
    if (genKw > 0 && genKw > avail + 0.01) {
      out.add(HomologationCheck(
          'Inversor de ${genKw.toStringAsFixed(1)} kW passa da potência disponibilizada do padrão '
          '(${avail.toStringAsFixed(1)} kW com disjuntor ${p.breakerA} A). Precisa pedir aumento de carga.',
          isError: true));
    }
    final maxConn = maxGenerationByConnectionKw(p);
    if (genKw > maxConn) {
      out.add(HomologationCheck(
          'Pela Tabela 5 da NDU 013, ligação ${p.connectionType} aceita até ${maxConn.toStringAsFixed(1)} kW. '
          'Acima disso o padrão precisa ser trifásico.',
          isError: true));
    }
    if (p.moduleKwp > 0 && genKw > 0) {
      final ratio = p.moduleKwp / genKw;
      if (ratio > 1.5) {
        out.add(HomologationCheck('Sobrecarga CC de ${(ratio * 100).toStringAsFixed(0)}% (módulos/inversor). Confira com o datasheet.'));
      }
    }
    if (p.moduleVoc > 0 && p.inverterMaxDcVoltage > 0) {
      final layout = stringLayout(p);
      final maxMods = layout.modulesPerMppt.fold<int>(0, math.max);
      final vocCold = p.moduleVoc * maxMods * 1.1; // margem para temperatura baixa
      if (vocCold > p.inverterMaxDcVoltage) {
        out.add(HomologationCheck(
            'String de $maxMods módulos chega a ${vocCold.toStringAsFixed(0)} V (Voc com margem), acima do máximo do '
            'inversor (${p.inverterMaxDcVoltage.toStringAsFixed(0)} V). Divida em mais strings.',
            isError: true));
      }
    }
    final invBreaker = inverterBreakerA(p);
    if (invBreaker > p.breakerA) {
      out.add(HomologationCheck('O disjuntor do inversor ($invBreaker A) ficaria maior que o geral (${p.breakerA} A).',
          isError: true));
    }
    if (p.moduleKwp > 10) {
      out.add(const HomologationCheck('Acima de 10 kW a Energisa exige o projeto elétrico (prancha A1) — o TAOS gera.'));
    }
    if (p.creditCompensation) {
      final sum = p.beneficiaries.fold<double>(0, (a, b) => a + b.percent);
      if (p.beneficiaries.isEmpty) {
        out.add(const HomologationCheck('Compensação marcada, mas nenhuma UC beneficiária foi informada.'));
      } else if ((sum - 100).abs() > 0.01) {
        out.add(HomologationCheck('A soma das porcentagens das UCs beneficiárias é ${sum.toStringAsFixed(1)}% (tem que dar 100%).'));
      }
    }
    if (p.latitude == null || p.longitude == null) {
      out.add(const HomologationCheck('Faltam as coordenadas da UC (planta de localização).'));
    }
    if (p.ucNumber.isEmpty && !p.newConnection) {
      out.add(const HomologationCheck('Falta o número da Unidade Consumidora.', isError: true));
    }
    return out;
  }

  /// Conversão lat/long → UTM (WGS84), para a planta de localização.
  static ({int zone, String band, double easting, double northing}) toUtm(double lat, double lon) {
    const a = 6378137.0;
    const f = 1 / 298.257223563;
    const k0 = 0.9996;
    final e2 = f * (2 - f);
    final ep2 = e2 / (1 - e2);
    final zone = ((lon + 180) / 6).floor() + 1;
    final lon0 = ((zone - 1) * 6 - 180 + 3) * math.pi / 180;
    final phi = lat * math.pi / 180;
    final lam = lon * math.pi / 180;
    final n = a / math.sqrt(1 - e2 * math.pow(math.sin(phi), 2));
    final t = math.pow(math.tan(phi), 2).toDouble();
    final c = ep2 * math.pow(math.cos(phi), 2);
    final aa = math.cos(phi) * (lam - lon0);
    final m = a *
        ((1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * math.pow(e2, 3) / 256) * phi -
            (3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * math.pow(e2, 3) / 1024) * math.sin(2 * phi) +
            (15 * e2 * e2 / 256 + 45 * math.pow(e2, 3) / 1024) * math.sin(4 * phi) -
            (35 * math.pow(e2, 3) / 3072) * math.sin(6 * phi));
    final easting = k0 *
            n *
            (aa + (1 - t + c) * math.pow(aa, 3) / 6 + (5 - 18 * t + t * t + 72 * c - 58 * ep2) * math.pow(aa, 5) / 120) +
        500000.0;
    var northing = k0 *
        (m +
            n *
                math.tan(phi) *
                (aa * aa / 2 +
                    (5 - t + 9 * c + 4 * c * c) * math.pow(aa, 4) / 24 +
                    (61 - 58 * t + t * t + 600 * c - 330 * ep2) * math.pow(aa, 6) / 720));
    if (lat < 0) northing += 10000000.0;
    const bands = 'CDEFGHJKLMNPQRSTUVWXX';
    final idx = ((lat + 80) / 8).floor().clamp(0, bands.length - 1);
    return (zone: zone, band: bands[idx], easting: easting, northing: northing);
  }
}
