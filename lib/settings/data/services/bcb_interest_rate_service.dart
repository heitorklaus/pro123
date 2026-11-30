import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Registro de taxa de juros média de uma instituição financeira na API Olinda do Banco Central.
class BcbBankRate {
  final String institutionName;
  final String modality;
  final double monthlyRatePercent;
  final double annualRatePercent;
  final String inicioPeriodo;
  final String fimPeriodo;

  const BcbBankRate({
    required this.institutionName,
    required this.modality,
    required this.monthlyRatePercent,
    required this.annualRatePercent,
    required this.inicioPeriodo,
    required this.fimPeriodo,
  });
}

/// Resultado consolidado da consulta automática de taxas do Banco Central.
class BcbRatesResult {
  final List<BcbBankRate> rates;
  final String referencePeriod;
  final bool fromCache;

  const BcbRatesResult({
    required this.rates,
    required this.referencePeriod,
    this.fromCache = false,
  });

  /// Tenta encontrar a taxa mais adequada para o nome do banco cadastrado no CRM.
  BcbBankRate? findRateForBank(String bankName) {
    final normTarget = _normalize(bankName);
    if (normTarget.isEmpty) return null;

    // Fintechs solares não reportam nessa modalidade do BCB
    if (normTarget.contains('solfacil') || normTarget.contains('meu financiamento')) {
      return null;
    }

    final aliases = _aliasesFor(normTarget);

    for (final alias in aliases) {
      for (final r in rates) {
        final normInst = _normalize(r.institutionName);
        if (normInst.contains(alias) && r.monthlyRatePercent > 0) {
          return r;
        }
      }
    }

    // Fallback: busca por tokens significativos (>= 3 chars)
    final tokens = normTarget
        .split(' ')
        .where((t) => t.length >= 3 && t != 'banco' && t != 'bco' && t != 'solar')
        .toList();
    for (final tok in tokens) {
      for (final r in rates) {
        final normInst = _normalize(r.institutionName);
        if (normInst.contains(tok) && r.monthlyRatePercent > 0) {
          return r;
        }
      }
    }
    return null;
  }

  static List<String> _aliasesFor(String norm) {
    if (norm.contains('santander')) return ['santander'];
    if (norm.contains('banco do brasil') || norm == 'bb') return ['bco do brasil', 'banco do brasil'];
    if (norm.contains('itau')) return ['itau', 'itaú'];
    if (norm.contains('bradesco')) return ['bradesco'];
    if (norm.contains('bv') || norm.contains('votorantim')) return ['banco bv', 'votorantim', 'bv financeira'];
    if (norm.contains('caixa')) return ['caixa economica'];
    if (norm.contains('sicoob')) return ['sicoob'];
    if (norm.contains('sicredi')) return ['sicredi'];
    if (norm.contains('losango')) return ['losango'];
    if (norm.contains('safra')) return ['safra'];
    if (norm.contains('pan')) return ['banco pan', 'bco pan'];
    if (norm.contains('inter')) return ['banco inter', 'bco inter'];
    if (norm.contains('btg')) return ['btg'];
    if (norm.contains('daycoval')) return ['daycoval'];
    if (norm.contains('c6')) return ['c6'];
    return [norm];
  }

  static String _normalize(String s) {
    return s
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ç', 'c');
  }
}

/// Serviço para consulta automática das taxas médias semanais de juros por instituição
/// financeira na API pública oficial do Banco Central do Brasil (Olinda - taxaJuros v2).
class BcbInterestRateService {
  static BcbRatesResult? _cachedResult;
  static DateTime? _cachedAt;

  static double _parsePtBrDouble(dynamic raw) {
    if (raw == null) return 0.0;
    if (raw is num) return raw.toDouble();
    final s = raw.toString().trim().replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(s) ?? 0.0;
  }

  static String _formatPeriod(String inicio, String fim) {
    String fmt(String iso) {
      final parts = iso.split('-');
      if (parts.length == 3) return '${parts[2]}/${parts[1]}/${parts[0]}';
      return iso;
    }

    if (inicio.isEmpty && fim.isEmpty) return 'Última coleta BCB';
    if (inicio.isNotEmpty && fim.isNotEmpty) return '${fmt(inicio)} a ${fmt(fim)}';
    return fmt(fim.isNotEmpty ? fim : inicio);
  }

  static Future<List<BcbBankRate>> _fetchModality(String modality) async {
    final uri = Uri.https(
      'olinda.bcb.gov.br',
      '/olinda/servico/taxaJuros/versao/v2/odata/TaxasJurosDiariaPorInicioPeriodo',
      {
        r'$filter': "Segmento eq 'PESSOA FÍSICA' and Modalidade eq '$modality'",
        r'$top': '200',
        r'$format': 'json',
      },
    );

    final response = await http.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final list = (decoded['value'] as List?) ?? [];

    return list.whereType<Map<String, dynamic>>().map((item) {
      return BcbBankRate(
        institutionName: (item['InstituicaoFinanceira'] ?? '').toString().trim(),
        modality: (item['Modalidade'] ?? modality).toString().trim(),
        monthlyRatePercent: _parsePtBrDouble(item['TaxaJurosAoMes']),
        annualRatePercent: _parsePtBrDouble(item['TaxaJurosAoAno']),
        inicioPeriodo: (item['InicioPeriodo'] ?? '').toString().trim(),
        fimPeriodo: (item['FimPeriodo'] ?? '').toString().trim(),
      );
    }).toList();
  }

  /// Consulta automaticamente a API do Banco Central (com cache em memória de 30 minutos).
  static Future<BcbRatesResult> fetchLatestRates({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedResult != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(minutes: 30)) {
      return BcbRatesResult(
        rates: _cachedResult!.rates,
        referencePeriod: _cachedResult!.referencePeriod,
        fromCache: true,
      );
    }

    final primary = await _fetchModality('Aquisição de outros bens - Prefixado');
    final combined = <BcbBankRate>[...primary];

    // Fallback complementar caso algum banco grande apareça em Crédito pessoal não-consignado
    try {
      final secondary = await _fetchModality('Crédito pessoal não-consignado - Prefixado');
      combined.addAll(secondary);
    } catch (e) {
      debugPrint('[BcbInterestRateService] Fallback secundário falhou: $e');
    }

    final refPeriod = combined.isNotEmpty
        ? _formatPeriod(combined.first.inicioPeriodo, combined.first.fimPeriodo)
        : 'Última coleta BCB';

    final result = BcbRatesResult(
      rates: combined,
      referencePeriod: refPeriod,
      fromCache: false,
    );

    _cachedResult = result;
    _cachedAt = DateTime.now();
    return result;
  }
}
