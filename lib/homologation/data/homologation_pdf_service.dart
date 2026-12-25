import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/homologation_calc.dart';
import '../domain/homologation_models.dart';

/// Um arquivo gerado para a homologação.
class GeneratedDoc {
  final String id;
  final String title;
  final String fileName;
  final String description;
  const GeneratedDoc(this.id, this.title, this.fileName, this.description);
}

/// Gera os documentos da NDU 013 (Energisa) a partir do projeto.
class HomologationPdfService {
  static final _date = DateFormat('dd/MM/yyyy');
  static final _n1 = NumberFormat('#,##0.0#', 'pt_BR');
  static final _n2 = NumberFormat('#,##0.00', 'pt_BR');

  static const _orange = PdfColor.fromInt(0xFFF97316);
  static const _blue = PdfColor.fromInt(0xFF1D4ED8);
  static const _green = PdfColor.fromInt(0xFF16A34A);
  static const _yellow = PdfColor.fromInt(0xFFFFD60A);

  static List<GeneratedDoc> docsFor(HomologationProject p) => [
        const GeneratedDoc('projeto', 'Projeto Elétrico (prancha A1)', 'Projeto Eletrico.pdf',
            'Unifilar, detalhes do padrão, módulos e inversor, localização e carimbo'),
        const GeneratedDoc('memorial', 'Memorial Descritivo', 'Memorial Descritivo.pdf',
            'Anexo II da NDU 013: normas, ponto de entrega, equipamentos, proteções e materiais'),
        const GeneratedDoc('formulario', 'Formulário de Solicitação de Orçamento de Conexão', 'Formulario de Solicitacao.pdf',
            'Anexo I da NDU 013 preenchido'),
        const GeneratedDoc('procuracao', 'Procuração', 'Procuracao.pdf', 'Do titular para o responsável técnico'),
        const GeneratedDoc('declaracoes', 'Declarações', 'Declaracoes.pdf',
            'Carga instalada e conformidade das instalações (itens c e y)'),
        if (p.creditCompensation)
          const GeneratedDoc('beneficiarias', 'UCs participantes da compensação', 'UCs Beneficiarias.pdf', 'Anexo III'),
        const GeneratedDoc('ficha', 'Ficha para TRT/ART e portal AWGPE', 'Ficha TRT-ART e AWGPE.pdf',
            'Dados prontos para copiar no CREA/CRT e no portal da Energisa'),
      ];

  // ───────────────────────── Base

  static pw.ThemeData? _theme;
  static Future<pw.ThemeData> _loadTheme() async {
    if (_theme != null) return _theme!;
    try {
      _theme = pw.ThemeData.withFont(
        base: await PdfGoogleFonts.interRegular(),
        bold: await PdfGoogleFonts.interBold(),
        italic: await PdfGoogleFonts.interItalic(),
      );
    } catch (_) {
      _theme = pw.ThemeData.base();
    }
    return _theme!;
  }

  static Future<Uint8List> build(String docId, HomologationProject p, EngineerProfile e) async {
    switch (docId) {
      case 'projeto':
        return buildProjectSheet(p, e);
      case 'memorial':
        return buildMemorial(p, e);
      case 'formulario':
        return buildRequestForm(p, e);
      case 'procuracao':
        return buildPowerOfAttorney(p, e);
      case 'declaracoes':
        return buildDeclarations(p, e);
      case 'beneficiarias':
        return buildBeneficiaries(p, e);
      default:
        return buildDataSheet(p, e);
    }
  }

  static Future<Uint8List> buildZip(HomologationProject p, EngineerProfile e) async {
    final archive = Archive();
    for (final d in docsFor(p)) {
      final bytes = await build(d.id, p, e);
      archive.addFile(ArchiveFile.bytes(d.fileName, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
  }

  static String zipName(HomologationProject p) {
    final n = p.holderName.isEmpty ? 'projeto' : p.holderName;
    return 'Homologacao - ${n.replaceAll(RegExp(r'[^\w\s\-]'), '').trim()}.zip';
  }

  static Future<pw.MemoryImage?> _netImage(String url) async {
    if (url.isEmpty) return null;
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) return pw.MemoryImage(r.bodyBytes);
    } catch (_) {}
    return null;
  }

  /// Mosaico 3x3 de imagens de satélite (Esri World Imagery) centrado na UC, com o pino.
  static Future<pw.MemoryImage?> _satellite(double? lat, double? lon, {int zoom = 18}) async {
    if (lat == null || lon == null) return null;
    try {
      final n = math.pow(2, zoom).toDouble();
      final xf = (lon + 180) / 360 * n;
      final latR = lat * math.pi / 180;
      final yf = (1 - math.log(math.tan(latR) + 1 / math.cos(latR)) / math.pi) / 2 * n;
      final cx = xf.floor(), cy = yf.floor();
      final canvas = img.Image(width: 768, height: 768);
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final url = 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/$zoom/${cy + dy}/${cx + dx}';
          final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 12));
          if (r.statusCode != 200) continue;
          final tile = img.decodeImage(r.bodyBytes);
          if (tile == null) continue;
          img.compositeImage(canvas, tile, dstX: (dx + 1) * 256, dstY: (dy + 1) * 256);
        }
      }
      final px = ((xf - cx + 1) * 256).round();
      final py = ((yf - cy + 1) * 256).round();
      img.fillCircle(canvas, x: px, y: py, radius: 11, color: img.ColorRgb8(255, 255, 255));
      img.fillCircle(canvas, x: px, y: py, radius: 8, color: img.ColorRgb8(220, 38, 38));
      final crop = img.copyCrop(canvas, x: math.max(0, px - 300), y: math.max(0, py - 200), width: 600, height: 400);
      return pw.MemoryImage(Uint8List.fromList(img.encodeJpg(crop, quality: 85)));
    } catch (_) {
      return null;
    }
  }

  static String _phasesText(HomologationProject p) {
    switch (p.connectionType) {
      case 'trifasica':
        return 'Trifásica';
      case 'bifasica':
        return 'Bifásica';
      default:
        return 'Monofásica';
    }
  }

  static String _classText(String c) => const {
        'residencial': 'Residencial',
        'comercial': 'Comercial',
        'rural': 'Rural',
        'industrial': 'Industrial',
        'servico_publico': 'Serviço Público',
      }[c] ??
      c;

  static String _kw(double v) => _n1.format(v);
  static String _respLine(EngineerProfile e) =>
      '${e.titlePrefix} ${e.name} — ${e.council} ${e.registry}${e.rnp.isNotEmpty ? ' • RNP ${e.rnp}' : ''}';

  // ───────────────────────── 1. Projeto elétrico (prancha A1)

  static Future<Uint8List> buildProjectSheet(HomologationProject p, EngineerProfile e) async {
    final theme = await _loadTheme();
    final sat = await _satellite(p.latitude, p.longitude);
    final logo = await _netImage(e.logoUrl);
    final doc = pw.Document(theme: theme, title: 'Projeto Elétrico - ${p.holderName}');
    final a1 = PdfPageFormat(841 * PdfPageFormat.mm, 594 * PdfPageFormat.mm);
    doc.addPage(pw.Page(
      pageFormat: a1,
      margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
      build: (_) => pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 2)),
        padding: const pw.EdgeInsets.all(18),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('DIAGRAMA UNIFILAR - SISTEMA FOTOVOLTAICO',
                  style: pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 14),
              pw.Expanded(
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.SizedBox(
                    width: 900,
                    child: pw.FittedBox(fit: pw.BoxFit.contain, alignment: pw.Alignment.topLeft, child: _unifilar(p)),
                  ),
                  pw.SizedBox(width: 30),
                  pw.Expanded(
                    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                      pw.SizedBox(height: 40),
                      _entranceDetail(p),
                      pw.SizedBox(height: 60),
                      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        pw.Expanded(child: _modulesDetail(p)),
                        pw.SizedBox(width: 40),
                        pw.Expanded(child: _inverterDetail(p)),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          pw.SizedBox(width: 18),
          pw.SizedBox(width: 620, child: _rightColumn(p, e, sat, logo)),
        ]),
      ),
    ));
    return doc.save();
  }

  static pw.Widget _vline(double h, {PdfColor color = _blue, double w = 2}) =>
      pw.Container(width: w, height: h, color: color);

  static pw.Widget _label(String t, {double size = 15, bool bold = false, PdfColor? color}) => pw.Text(t,
      style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null, color: color));

  /// Trecho vertical de cabo com o texto do condutor ao lado.
  static pw.Widget _cableRun(String title, String spec, {double h = 70}) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(width: 200),
          _vline(h),
          pw.SizedBox(width: 12),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _label(title, size: 13),
            _label(spec, size: 13),
            pw.SizedBox(height: 2),
            pw.CustomPaint(size: const PdfPoint(40, 14), painter: (c, s) {
              c.setStrokeColor(PdfColors.black);
              c.setLineWidth(1);
              c.drawLine(0, s.y / 2, s.x, s.y / 2);
              for (var i = 0; i < 3; i++) {
                c.drawLine(12.0 + i * 6, 2, 16.0 + i * 6, s.y - 2);
              }
              c.strokePath();
            }),
          ]),
        ],
      );

  static pw.Widget _breakerSymbol() => pw.CustomPaint(
        size: const PdfPoint(26, 34),
        painter: (c, s) {
          c.setStrokeColor(PdfColors.black);
          c.setLineWidth(1.6);
          c.drawLine(s.x / 2, 0, s.x / 2, 9);
          c.drawLine(s.x / 2, 9, s.x - 3, s.y - 9);
          c.drawLine(s.x / 2, s.y - 9, s.x / 2, s.y);
          c.strokePath();
          c.drawEllipse(s.x / 2, s.y - 9, 2.2, 2.2);
          c.strokePath();
        },
      );

  static pw.Widget _groundSymbol() => pw.CustomPaint(
        size: const PdfPoint(24, 18),
        painter: (c, s) {
          c.setStrokeColor(_green);
          c.setLineWidth(1.6);
          c.drawLine(s.x / 2, s.y, s.x / 2, s.y - 6);
          c.drawLine(2, s.y - 6, s.x - 2, s.y - 6);
          c.drawLine(6, s.y - 11, s.x - 6, s.y - 11);
          c.drawLine(9, s.y - 16, s.x - 9, s.y - 16);
          c.strokePath();
        },
      );

  static pw.Widget _boxed(String title, List<pw.Widget> children) => pw.Container(
        width: 330,
        padding: const pw.EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey500, width: 1),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _label(title, size: 13, bold: true),
          pw.SizedBox(height: 6),
          ...children,
        ]),
      );

  static pw.Widget _row(List<pw.Widget> c) =>
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [pw.SizedBox(width: 186), ...c]);

  static pw.Widget _unifilar(HomologationProject p) {
    final service = HomologationCalc.conductorLabel(p, p.cableMm2, withEarth: false);
    final invA = HomologationCalc.inverterCurrentA(p) * math.max(1, p.inverterQty);
    final invBreaker = HomologationCalc.inverterBreakerA(p);
    final acCable = math.max(HomologationCalc.acCableMm2(invA), 4.0);
    final layout = HomologationCalc.stringLayout(p);
    final dps = HomologationCalc.phaseNeutralV(p.voltage) > 130 ? '440Vca' : '275Vca';
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(children: [
        pw.SizedBox(width: 30),
        _label('${p.distributor.isEmpty ? 'DISTRIBUIDORA' : p.distributor.split(' ').first}-${p.state}', size: 16),
        pw.SizedBox(width: 80),
        _label('REDE DE DISTRIBUIÇÃO', size: 16),
      ]),
      _label('     ACESSANTE', size: 16),
      _cableRun(HomologationCalc.phasesLabel(p), service, h: 70),
      // Padrão de entrada
      _row([
        _boxed('PADRÃO DE ENTRADA', [
          pw.Row(children: [
            pw.Container(
              width: 56,
              height: 40,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.4)),
              child: _label('kWh', size: 13, bold: true),
            ),
            pw.SizedBox(width: 10),
            _label('Medidor bidirecional', size: 12),
          ]),
          pw.SizedBox(height: 8),
          pw.Row(children: [
            _breakerSymbol(),
            pw.SizedBox(width: 8),
            _label('Disjuntor geral C ${p.breakerA}A (${p.phases}P)', size: 13, bold: true),
          ]),
          pw.Row(children: [_groundSymbol(), pw.SizedBox(width: 6), _label('Neutro aterrado no padrão', size: 11)]),
        ]),
      ]),
      _cableRun(HomologationCalc.phasesLabel(p, earth: true), HomologationCalc.conductorLabel(p, p.cableMm2), h: 60),
      _row([
        _boxed('QUADRO DE DISTRIBUIÇÃO DO CLIENTE', [
          _label('Cargas da UC  •  ponto de conexão: ${p.generatorConnection == 'quadro_distribuicao' ? 'direto no quadro' : 'entre o padrão e o quadro'}',
              size: 11),
        ]),
      ]),
      _cableRun(HomologationCalc.phasesLabel(p, earth: true), HomologationCalc.conductorLabel(p, acCable), h: 60),
      _row([
        _boxed('QUADRO CA (PROTEÇÃO DA GERAÇÃO)', [
          pw.Row(children: [
            _breakerSymbol(),
            pw.SizedBox(width: 8),
            _label('Disjuntor C ${invBreaker}A (${p.phases}P)', size: 13, bold: true),
          ]),
          pw.Row(children: [
            _groundSymbol(),
            pw.SizedBox(width: 6),
            _label('DPS Classe II $dps • In 20kA • Imax 40kA', size: 12),
          ]),
        ]),
      ]),
      _cableRun(HomologationCalc.phasesLabel(p, earth: true), HomologationCalc.conductorLabel(p, acCable), h: 60),
      _row([
        pw.Container(
          width: 120,
          height: 110,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.6)),
          child: pw.CustomPaint(painter: (c, s) {
            c.setStrokeColor(PdfColors.black);
            c.setLineWidth(1.2);
            c.drawLine(0, 0, s.x, s.y);
            c.strokePath();
          }, child: pw.Padding(
            padding: const pw.EdgeInsets.all(10),
            child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Align(alignment: pw.Alignment.topLeft, child: _label('~', size: 22, bold: true)),
              pw.Align(alignment: pw.Alignment.bottomRight, child: _label('=', size: 22, bold: true)),
            ]),
          )),
        ),
        pw.SizedBox(width: 18),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _label(p.isMicroinverter ? 'MICROINVERSOR' : 'INVERSOR${p.inverterQty > 1 ? ' (x${p.inverterQty})' : ''}',
              size: 14, bold: true),
          _label('Fabricante: ${p.inverterBrand}', size: 12),
          _label('Modelo: ${p.inverterModel}', size: 12),
          _label('Potência nominal: ${_kw(p.inverterPowerKw)} kW', size: 12, bold: true),
          _label('Corrente máxima: ${_n1.format(HomologationCalc.inverterCurrentA(p))} A', size: 12),
          _label('Tensão CA: ${p.inverterVoltageV.toStringAsFixed(0)} V', size: 12),
          if (!p.isMicroinverter) _label('MPPTs: ${p.inverterMppts}', size: 12),
          _label('Proteções: 27, 59, 81, 25 e anti-ilhamento', size: 11),
        ]),
      ]),
      _cableRun('CC (+/-)', '2#6mm² cabo solar 1,8kV CC', h: 56),
      _row([
        pw.Container(
          width: 120,
          height: 70,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.2)),
          child: pw.GridView(
            crossAxisCount: 4,
            childAspectRatio: 1.4,
            children: List.generate(8, (_) => pw.Container(
              margin: const pw.EdgeInsets.all(2),
              decoration: pw.BoxDecoration(color: PdfColors.blue100, border: pw.Border.all(color: _blue, width: 0.6)),
            )),
          ),
        ),
        pw.SizedBox(width: 18),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _label('CONFIGURAÇÃO DOS ARRANJOS', size: 14, bold: true),
          _label('Nº de strings: ${layout.stringCount} • Total: ${p.moduleQty} módulos • ${_n2.format(p.moduleKwp)} kWp',
              size: 12),
          for (var i = 0; i < layout.modulesPerMppt.length; i++)
            _label(
                'MPPT-${(i + 1).toString().padLeft(2, '0')}: 1x${layout.modulesPerMppt[i]}'
                '${p.moduleVmp > 0 ? ' • Vmp ${_n2.format(p.moduleVmp * layout.modulesPerMppt[i])} V' : ''}'
                '${p.moduleImp > 0 ? ' • Imp ${_n2.format(p.moduleImp)} A' : ''}',
                size: 12),
          pw.SizedBox(height: 6),
          _label('MÓDULO FOTOVOLTAICO', size: 14, bold: true),
          _label('${p.moduleBrand} - ${p.moduleModel} - ${p.modulePowerW.toStringAsFixed(0)}W', size: 12),
          if (p.moduleVmp > 0)
            _label('Vmp ${_n2.format(p.moduleVmp)} V • Imp ${_n2.format(p.moduleImp)} A • '
                'Voc ${_n2.format(p.moduleVoc)} V • Isc ${_n2.format(p.moduleIsc)} A', size: 12),
          pw.SizedBox(height: 6),
          _label('PROTEÇÃO CC', size: 14, bold: true),
          _label(p.hasStringBox ? 'STRING BOX CC com DPS e chave seccionadora' : 'DPS CC e seccionamento integrados ao inversor',
              size: 12),
        ]),
      ]),
    ]);
  }

  static pw.Widget _warningPlate({double scale = 1}) => pw.Container(
        width: 250 * scale,
        height: 180 * scale,
        padding: pw.EdgeInsets.all(10 * scale),
        decoration: pw.BoxDecoration(
          color: _yellow,
          border: pw.Border.all(color: PdfColors.black, width: 3 * scale),
          borderRadius: pw.BorderRadius.circular(8 * scale),
        ),
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.Container(
            color: PdfColors.black,
            padding: pw.EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 4 * scale),
            child: pw.Text('CUIDADO', style: pw.TextStyle(color: _yellow, fontSize: 26 * scale, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 8 * scale),
          pw.Text('RISCO DE CHOQUE', style: pw.TextStyle(fontSize: 19 * scale, fontWeight: pw.FontWeight.bold)),
          pw.Text('ELÉTRICO', style: pw.TextStyle(fontSize: 19 * scale, fontWeight: pw.FontWeight.bold)),
          pw.Text('GERAÇÃO PRÓPRIA', style: pw.TextStyle(fontSize: 19 * scale, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  static pw.Widget _detailTitle(String t, {String sub = 'SEM ESCALA'}) => pw.Column(children: [
        pw.SizedBox(height: 10),
        pw.Text(t, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline)),
        pw.Text(sub, style: const pw.TextStyle(fontSize: 11)),
      ]);

  static pw.Widget _entranceDetail(HomologationProject p) => pw.Column(children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            _label('Ramal de ligação (vem da BT da distribuidora)', size: 12, color: _orange),
            pw.SizedBox(height: 60),
            _label('Placa de advertência (25 x 18 cm)', size: 12, color: _orange),
            _label('PVC ou acrílico ≥ 1 mm, sem adesivo', size: 11),
            pw.SizedBox(height: 50),
            _label('Caixa de medição ${p.phases == 1 ? 'monofásica' : 'polifásica'} (padrão Energisa)', size: 12, color: _orange),
            pw.SizedBox(height: 40),
            _label('Condutor de aterramento • haste 16 x 2400 mm', size: 12, color: _orange),
          ]),
          pw.SizedBox(width: 16),
          pw.Container(
            width: 26,
            height: 380,
            color: PdfColors.grey400,
            child: pw.Column(children: [
              pw.SizedBox(height: 120),
              pw.Container(width: 26, height: 2, color: PdfColors.black),
              pw.SizedBox(height: 80),
              pw.Container(width: 26, height: 60, color: PdfColors.grey700),
            ]),
          ),
          pw.SizedBox(width: 16),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _label('Poste de aço galvanizado', size: 12, color: _orange),
            pw.SizedBox(height: 40),
            _warningPlate(scale: 0.7),
            pw.SizedBox(height: 20),
            _label('Disjuntor geral ${p.breakerA} A • ramal ${HomologationCalc.fmtMm2(p.cableMm2)} mm²', size: 12),
            _label('Ramal ${p.branchType == 'subterraneo' ? 'subterrâneo' : 'aéreo'}', size: 12),
          ]),
        ]),
        _detailTitle('DETALHE PADRÃO DE ENTRADA E SINALIZAÇÃO (NDU 013.13)'),
      ]);

  static pw.Widget _modulesDetail(HomologationProject p) => pw.Column(children: [
        pw.Container(
          height: 170,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600)),
          padding: const pw.EdgeInsets.all(8),
          child: pw.GridView(
            crossAxisCount: 6,
            childAspectRatio: 0.55,
            children: List.generate(12, (_) => pw.Container(
              margin: const pw.EdgeInsets.all(3),
              decoration: pw.BoxDecoration(color: PdfColors.blue50, border: pw.Border.all(color: _blue)),
            )),
          ),
        ),
        pw.SizedBox(height: 6),
        _label('Trilho, grampo intermediário e grampo final', size: 12),
        _label('Ancoragem a no máximo 170 cm entre pontos', size: 12),
        _label('Instalação: ${p.installationType}${p.roofType.isNotEmpty ? ' • ${p.roofType}' : ''}', size: 12),
        _detailTitle('DETALHE DOS MÓDULOS'),
      ]);

  static pw.Widget _inverterDetail(HomologationProject p) => pw.Column(children: [
        pw.Container(
          height: 170,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600)),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            pw.Container(width: 90, height: 70, decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.4))),
            pw.Container(width: 2, height: 30, color: PdfColors.black),
            _label('1,50 m máx. do piso', size: 12, bold: true),
          ]),
        ),
        pw.SizedBox(height: 6),
        _label('O visor do inversor deve ficar a no máximo', size: 12),
        _label('1,50 m do piso acabado, em local de fácil acesso.', size: 12),
        _detailTitle('DETALHE DO INVERSOR'),
      ]);

  static pw.Widget _sectionHeader(String t) => pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(vertical: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600))),
        alignment: pw.Alignment.center,
        child: pw.Text(t, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
      );

  static const _observations = [
    'Para execução das atividades deverão ser adotados procedimentos de segurança conforme NR 10 (segurança em instalações e serviços em eletricidade), NBR 5410 (instalações elétricas de baixa tensão) e NR 35 (trabalho em altura).',
    'Os cabos strings-inversor devem ser unipolares flexíveis, cobre estanhado, isolação em composto termofixo, resistentes a 120 °C e UV, para até 1 kV CA / 1,5 kV CC.',
    'A distância entre ganchos/parafusos de sustentação deve ser de no máximo 170 cm.',
    'Todas as massas condutoras da instalação fotovoltaica devem ser aterradas.',
    'Aterramento dos módulos pela própria estrutura metálica aterrada, conectada à haste cobreada.',
    'Interligar o aterramento do sistema fotovoltaico ao da edificação; se não existir, executar com haste cobreada.',
    'Neutro aterrado no padrão de entrada.',
    'Placa de advertência "CUIDADO – RISCO DE CHOQUE ELÉTRICO – GERAÇÃO PRÓPRIA" junto ao padrão (item 11.9 da NDU 013).',
  ];

  static pw.Widget _rightColumn(HomologationProject p, EngineerProfile e, pw.MemoryImage? sat, pw.MemoryImage? logo) {
    final utm = (p.latitude != null && p.longitude != null) ? HomologationCalc.toUtm(p.latitude!, p.longitude!) : null;
    pw.Widget kv(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 130, child: pw.Text(k, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))),
            pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 12))),
          ]),
        );
    return pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        _sectionHeader('LOCALIZAÇÃO DA UC'),
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text(
                    utm == null
                        ? 'UTM: —'
                        : 'UTM (SIRGAS 2000): Zona ${utm.zone}${utm.band}\n'
                            '${utm.easting.toStringAsFixed(6)} m E  ${utm.northing.toStringAsFixed(6)} m S',
                    style: const pw.TextStyle(fontSize: 11))),
            pw.Expanded(
                child: pw.Text(
                    p.latitude == null ? 'Graus decimais: —' : 'Graus decimais:\n${p.latitude!.toStringAsFixed(6)}, ${p.longitude!.toStringAsFixed(6)}',
                    style: const pw.TextStyle(fontSize: 11))),
          ]),
        ),
        pw.Container(
          height: 300,
          margin: const pw.EdgeInsets.symmetric(horizontal: 8),
          color: PdfColors.grey200,
          alignment: pw.Alignment.center,
          child: sat != null ? pw.Image(sat, fit: pw.BoxFit.cover) : pw.Text('Imagem de satélite indisponível'),
        ),
        pw.SizedBox(height: 6),
        _sectionHeader('OBSERVAÇÕES'),
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (var i = 0; i < _observations.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text('${i + 1} - ${_observations[i]}', style: const pw.TextStyle(fontSize: 10.5), textAlign: pw.TextAlign.justify),
              ),
          ]),
        ),
        _sectionHeader('LEGENDA'),
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Wrap(spacing: 18, runSpacing: 6, children: [
            for (final l in [
              'kWh  Medidor bidirecional',
              'Disjuntor termomagnético',
              'DPS com aterramento',
              '~/=  Inversor CC/CA',
              'Módulo fotovoltaico',
              'Condutor fase / neutro / terra',
              'Condutor solar + / -',
              '27/59 Sub e sobretensão',
              '81 Sub e sobrefrequência',
              '25 Sincronismo',
              'Anti-ilhamento',
            ])
              pw.SizedBox(width: 280, child: pw.Text('• $l', style: const pw.TextStyle(fontSize: 11))),
          ]),
        ),
        _sectionHeader('CARIMBO DE APROVAÇÃO DO PROJETO'),
        pw.Expanded(child: pw.SizedBox()),
        pw.Container(
          decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.grey600))),
          padding: const pw.EdgeInsets.all(8),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              if (logo != null) pw.SizedBox(height: 46, width: 120, child: pw.Image(logo, fit: pw.BoxFit.contain)),
              pw.Expanded(
                child: pw.Center(child: pw.Text('DADOS DO PROJETO', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold))),
              ),
            ]),
            pw.SizedBox(height: 6),
            kv('TIPO DE OBRA:', 'Projeto e instalação de microgeração solar fotovoltaica${p.alreadyInstalled ? ' (sistema já instalado)' : ''}'),
            kv('POTÊNCIA:', '${_n2.format(p.moduleKwp)} kWp - ${p.moduleQty} módulos de ${p.modulePowerW.toStringAsFixed(0)} Wp • inversor ${_kw(p.inverterTotalKw)} kW'),
            kv('PROPRIETÁRIO:', '${p.holderName} - UC ${p.ucNumber}'),
            kv('ENDEREÇO:', p.fullAddress),
            kv('ASSUNTO:', 'Diagramas, localização e detalhes'),
            kv('RESP. TÉCNICO:', _respLine(e)),
            if (e.email.isNotEmpty || e.phone.isNotEmpty) kv('CONTATO:', [e.email, e.phone].where((s) => s.isNotEmpty).join(' / ')),
            pw.SizedBox(height: 26),
            pw.Center(child: pw.Container(width: 300, height: 1, color: PdfColors.black)),
            pw.Center(child: pw.Text('Assinatura digital (ICP-Brasil) do responsável técnico', style: const pw.TextStyle(fontSize: 10))),
            pw.SizedBox(height: 8),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('ESCALA: Sem escala', style: const pw.TextStyle(fontSize: 11)),
              pw.Text('ATUALIZAÇÃO: ${_date.format(DateTime.now())}', style: const pw.TextStyle(fontSize: 11)),
              pw.Text('FOLHA: 01/01', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            ]),
          ]),
        ),
      ]),
    );
  }

  // ───────────────────────── Documentos A4

  static pw.Widget _a4Header(String title, EngineerProfile e, {String? sub}) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center),
          if (sub != null) pw.Text(sub, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700), textAlign: pw.TextAlign.center),
          pw.SizedBox(height: 4),
          pw.Divider(color: PdfColors.grey500),
          pw.SizedBox(height: 6),
        ],
      );

  static pw.Widget _sec(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10, bottom: 4),
        child: pw.Text(t, style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _blue)),
      );

  static pw.Widget _p(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Text(t, style: const pw.TextStyle(fontSize: 10, lineSpacing: 2), textAlign: pw.TextAlign.justify),
      );

  static pw.Widget _table(List<List<String>> rows, {List<String>? header}) => pw.TableHelper.fromTextArray(
        headers: header,
        data: rows,
        headerStyle: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9.5),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignment: pw.Alignment.centerLeft,
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      );

  static pw.Widget _kvTable(List<List<String>> rows) => pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(5)},
        children: [
          for (final r in rows)
            pw.TableRow(children: [
              pw.Container(
                color: PdfColors.grey100,
                padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                child: pw.Text(r[0], style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                child: pw.Text(r[1], style: const pw.TextStyle(fontSize: 9.5)),
              ),
            ]),
        ],
      );

  static pw.Widget _signature(String name, String sub) => pw.Column(children: [
        pw.SizedBox(height: 40),
        pw.Container(width: 260, height: 0.8, color: PdfColors.black),
        pw.Text(name, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        pw.Text(sub, style: const pw.TextStyle(fontSize: 9)),
      ]);

  static String _place(HomologationProject p, EngineerProfile e) {
    final city = p.city.isNotEmpty ? '${_title(p.city)}-${p.state}' : (e.city.isNotEmpty ? e.city : '');
    const months = [
      'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
      'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
    ];
    final d = DateTime.now();
    return '$city, ${d.day} de ${months[d.month - 1]} de ${d.year}';
  }

  static String _title(String s) => s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : (w.length <= 2 ? w : '${w[0].toUpperCase()}${w.substring(1)}'))
      .join(' ');

  static Future<pw.Document> _a4Doc(String title) async =>
      pw.Document(theme: await _loadTheme(), title: title);

  static pw.MultiPage _a4Page(EngineerProfile e, List<pw.Widget> Function() body) => pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(46, 40, 46, 40),
        footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(e.name.isEmpty ? '' : _respLine(e), style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
          pw.Text('Página ${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        ]),
        build: (_) => body(),
      );

  // 2. Memorial descritivo (Anexo II)
  static Future<Uint8List> buildMemorial(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('Memorial Descritivo - ${p.holderName}');
    final layout = HomologationCalc.stringLayout(p);
    final invA = HomologationCalc.inverterCurrentA(p) * math.max(1, p.inverterQty);
    final invBreaker = HomologationCalc.inverterBreakerA(p);
    final acCable = math.max(HomologationCalc.acCableMm2(invA), 4.0);
    final dps = HomologationCalc.phaseNeutralV(p.voltage) > 130 ? '440 V' : '275 V';
    doc.addPage(_a4Page(e, () => [
          _a4Header('MEMORIAL TÉCNICO DESCRITIVO', e,
              sub: 'Microgeração distribuída fotovoltaica • NDU 013 v9.0 (Grupo Energisa) • REN ANEEL 1.000/2021'),
          _sec('1. IDENTIFICAÇÃO'),
          _kvTable([
            ['Titular da UC', p.holderName],
            ['CPF/CNPJ', p.holderDocument],
            ['Unidade consumidora', p.newConnection ? 'Ligação nova' : p.ucNumber],
            ['Endereço', p.fullAddress],
            ['Coordenadas', p.latitude == null ? '—' : '${p.latitude!.toStringAsFixed(6)}, ${p.longitude!.toStringAsFixed(6)}'],
            ['Classe', _classText(p.tariffClass)],
            ['Distribuidora', p.distributor],
            ['Responsável técnico', _respLine(e)],
          ]),
          _sec('2. OBJETIVO'),
          _p('Este memorial descreve o sistema de microgeração distribuída solar fotovoltaica de '
              '${_n2.format(p.moduleKwp)} kWp (potência de módulos) e ${_kw(p.inverterTotalKw)} kW (potência de inversores), '
              'conectado à rede de baixa tensão da ${p.distributor} na modalidade de '
              '${p.creditCompensation ? 'autoconsumo com compensação em outras unidades' : 'autoconsumo local'}, '
              'conforme o Sistema de Compensação de Energia Elétrica (Lei 14.300/2022 e REN ANEEL 1.000/2021).'),
          _sec('3. NORMAS E DOCUMENTAÇÃO DE REFERÊNCIA (item a)'),
          for (final n in [
            'NDU 013 – Critérios para conexão em BT de acessantes de geração distribuída (Grupo Energisa), versão 9.0;',
            'NDU 001 / NDU 003 – Fornecimento de energia em tensão secundária (Grupo Energisa);',
            'REN ANEEL nº 1.000/2021 e PRODIST Módulo 3;',
            'ABNT NBR 5410 – Instalações elétricas de baixa tensão;',
            'ABNT NBR 16149, 16150 e IEC 62116 – Sistemas fotovoltaicos: interface com a rede e anti-ilhamento;',
            'ABNT NBR 16690 – Instalações elétricas de arranjos fotovoltaicos;',
            'NR 10 e NR 35 – Segurança em eletricidade e trabalho em altura;',
            'Portaria INMETRO nº 140/2022 – certificação de inversores e módulos.',
          ])
            _p('• $n'),
          _sec('4. DADOS DO PONTO DE ENTREGA (item b)'),
          _kvTable([
            ['Tipo de ligação', '${_phasesText(p)} (${HomologationCalc.phasesLabel(p)})'],
            ['Tensão de atendimento', '${p.voltage} V'],
            ['Disjuntor de entrada', '${p.breakerA} A, ${p.phases} polo(s), curva C'],
            ['Ramal de ligação/entrada', '${HomologationCalc.conductorLabel(p, p.cableMm2, withEarth: false)} – cobre, isolação PVC/EPR 0,6/1 kV'],
            ['Tipo de ramal', p.branchType == 'subterraneo' ? 'Subterrâneo' : 'Aéreo'],
            ['Potência disponibilizada', '${_kw(HomologationCalc.availablePowerKw(p))} kW'],
            ['Carga instalada declarada', p.installedLoadKw > 0 ? '${_kw(p.installedLoadKw)} kW' : 'Conforme declaração anexa'],
            ['Transformador particular', p.privateTransformer ? 'Sim' : 'Não'],
            ['Medição agrupada', p.groupedMetering ? 'Sim' : 'Não'],
          ]),
          _sec('5. ESPECIFICAÇÃO DO GERADOR, INVERSOR E PROTEÇÕES (item c)'),
          _table([
            ['Módulo fotovoltaico', '${p.moduleBrand} ${p.moduleModel}', '${p.modulePowerW.toStringAsFixed(0)} Wp', '${p.moduleQty}'],
            ['Inversor', '${p.inverterBrand} ${p.inverterModel}', '${_kw(p.inverterPowerKw)} kW', '${p.inverterQty}'],
          ], header: ['Equipamento', 'Fabricante / modelo', 'Potência', 'Qtd.']),
          pw.SizedBox(height: 6),
          _kvTable([
            ['Arranjo', '${layout.stringCount} string(s): ${layout.modulesPerMppt.map((n) => '1x$n').join(' + ')}'],
            if (p.moduleVmp > 0)
              ['Dados do módulo', 'Vmp ${_n2.format(p.moduleVmp)} V • Imp ${_n2.format(p.moduleImp)} A • Voc ${_n2.format(p.moduleVoc)} V • Isc ${_n2.format(p.moduleIsc)} A'],
            ['Inversor – saída CA', '${p.inverterVoltageV.toStringAsFixed(0)} V • corrente máx. ${_n1.format(HomologationCalc.inverterCurrentA(p))} A${p.inverterMaxDcVoltage > 0 ? ' • CC máx. ${p.inverterMaxDcVoltage.toStringAsFixed(0)} V' : ''}'],
            ['Proteção CA', 'Disjuntor termomagnético $invBreaker A, ${p.phases} polo(s), curva C'],
            ['DPS CA', 'Classe II, $dps, In 20 kA / Imax 40 kA, um por fase e neutro'],
            ['Proteção CC', p.hasStringBox ? 'String box com fusíveis gPV, DPS CC classe II e chave seccionadora' : 'DPS CC e chave seccionadora integrados ao inversor'],
            ['Condutores CA', '${HomologationCalc.conductorLabel(p, acCable)} – cobre, 750 V / 0,6/1 kV'],
            ['Condutores CC', '6 mm² cabo solar 1,8 kV CC, cobre estanhado'],
            ['Conexão do gerador', p.generatorConnection == 'quadro_distribuicao'
                ? 'Direto no quadro de distribuição do cliente'
                : 'Entre o padrão de entrada e o quadro de distribuição do cliente'],
            ['Sistema de armazenamento', p.hasBattery ? 'Sim (ver diagrama)' : 'Não possui'],
            ['Grid Zero', p.gridZero ? 'Sim, sem injeção na rede' : 'Não'],
          ]),
          _sec('6. ATERRAMENTO E EQUIPOTENCIALIZAÇÃO (item d)'),
          _p('Esquema TN-C-S com neutro aterrado no padrão de entrada. Estruturas metálicas dos módulos, carcaça do inversor e '
              'quadros interligados ao barramento de equipotencialização principal, com condutor de proteção de cobre de no '
              'mínimo 6 mm² e haste cobreada 16 x 2400 mm. O aterramento do sistema fotovoltaico é interligado ao da edificação.'),
          _sec('7. FUNÇÕES DE PROTEÇÃO E AJUSTES (item e)'),
          _table([
            ['Subtensão (27)', '< 0,8 pu', '0,4 s'],
            ['Sobretensão (59)', '> 1,1 pu', '0,2 s'],
            ['Subfrequência (81U)', '< 57,5 Hz', '0,2 s'],
            ['Sobrefrequência (81O)', '> 62 Hz', '0,2 s'],
            ['Sincronismo (25)', 'Inversor', 'Automático'],
            ['Anti-ilhamento', 'IEC 62116', '≤ 2 s'],
            ['Reconexão', 'Após normalização da rede', '20 a 300 s'],
          ], header: ['Função', 'Ajuste', 'Tempo']),
          _p('Ajustes conforme NDU 013 (seção 10 e 11) e ABNT NBR 16149, implementados no inversor certificado pelo INMETRO.'),
          _sec('8. LISTA DE MATERIAIS E EQUIPAMENTOS (item f)'),
          _table([
            ['Módulo fotovoltaico ${p.moduleBrand} ${p.moduleModel} ${p.modulePowerW.toStringAsFixed(0)} Wp', '${p.moduleQty} un'],
            ['Inversor ${p.inverterBrand} ${p.inverterModel} ${_kw(p.inverterPowerKw)} kW', '${p.inverterQty} un'],
            ['Disjuntor termomagnético $invBreaker A ${p.phases}P curva C', '1 un'],
            ['DPS CA classe II $dps', '${p.phases + 1} un'],
            if (p.hasStringBox) ['String box CC', '1 un'],
            ['Cabo solar 6 mm² (vermelho e preto)', 'conforme projeto'],
            ['Cabo de cobre ${HomologationCalc.fmtMm2(acCable)} mm² (fases, neutro e terra)', 'conforme projeto'],
            ['Conectores MC4', 'conforme projeto'],
            ['Estrutura de fixação (${p.installationType})', 'conforme projeto'],
            ['Haste de aterramento 16 x 2400 mm', '1 un'],
            ['Placa de advertência 25 x 18 cm (PVC/acrílico)', '1 un'],
          ], header: ['Descrição', 'Quantidade']),
          _sec('9. PREVISÃO DE LIGAÇÃO (item g)'),
          _p(p.expectedConnection.isNotEmpty
              ? 'Previsão de ligação: ${p.expectedConnection}. ${p.alreadyInstalled ? 'O sistema já está instalado.' : 'O sistema ainda não está instalado.'}'
              : (p.alreadyInstalled ? 'O sistema já está instalado.' : 'O sistema ainda não está instalado; ligação prevista após a aprovação.')),
          _sec('10. SINALIZAÇÃO DE SEGURANÇA'),
          _p('Será instalada junto ao padrão de entrada placa de advertência com os dizeres "CUIDADO – RISCO DE CHOQUE ELÉTRICO – '
              'GERAÇÃO PRÓPRIA", em PVC ou acrílico com espessura mínima de 1 mm, 25 x 18 cm, sem uso de adesivo (NDU 013, item 11.9).'),
          pw.SizedBox(height: 10),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Center(child: _signature(e.name.isEmpty ? 'Responsável técnico' : '${e.titlePrefix} ${e.name}', '${e.council} ${e.registry}')),
        ]));
    return doc.save();
  }

  // 3. Formulário de solicitação (Anexo I)
  static Future<Uint8List> buildRequestForm(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('Formulário de Solicitação - ${p.holderName}');
    String yn(bool b) => b ? '(X) Sim  ( ) Não' : '( ) Sim  (X) Não';
    doc.addPage(_a4Page(e, () => [
          _a4Header('FORMULÁRIO DE SOLICITAÇÃO DE ORÇAMENTO DE CONEXÃO', e,
              sub: 'Microgeração distribuída • Anexo I da NDU 013 v9.0 • ${p.distributor}'),
          _sec('1. IDENTIFICAÇÃO DA UNIDADE CONSUMIDORA'),
          _kvTable([
            ['Titular', p.holderName],
            ['CPF/CNPJ', p.holderDocument],
            ['RG/IE', p.holderRg],
            if (p.holderType == 'company') ['Representante legal', '${p.legalRepName} – CPF ${p.legalRepCpf}'],
            ['Nº da UC', p.newConnection ? 'Ligação nova' : p.ucNumber],
            ['Classe', _classText(p.tariffClass)],
            ['Endereço', p.fullAddress],
            ['Coordenadas', p.latitude == null ? '—' : '${p.latitude!.toStringAsFixed(6)}, ${p.longitude!.toStringAsFixed(6)}'],
            ['Telefone / e-mail', [p.phone, p.email].where((s) => s.isNotEmpty).join(' / ')],
          ]),
          _sec('2. DADOS DA CONEXÃO'),
          _kvTable([
            ['Tensão de atendimento', '${p.voltage} V'],
            ['Tipo de ligação', _phasesText(p)],
            ['Disjuntor geral', '${p.breakerA} A'],
            ['Potência disponibilizada', '${_kw(HomologationCalc.availablePowerKw(p))} kW'],
            ['Carga instalada', p.installedLoadKw > 0 ? '${_kw(p.installedLoadKw)} kW' : 'Conforme declaração'],
            ['Aumento de potência / ampliação', yn(p.isExpansion)],
          ]),
          _sec('3. DADOS DA GERAÇÃO (item x)'),
          _kvTable([
            ['Fonte primária', 'Solar fotovoltaica'],
            ['Tipo de geração', 'Empregando conversor eletrônico / inversor'],
            ['Potência instalada de geração', '${_kw(p.inverterTotalKw)} kW (inversores) • ${_n2.format(p.moduleKwp)} kWp (módulos)'],
            ['Inversor', '${p.inverterBrand} ${p.inverterModel} • ${p.inverterQty} un • ${p.inverterVoltageV.toStringAsFixed(0)} V • ${_kw(p.inverterPowerKw)} kW'],
            ['Módulos', '${p.moduleBrand} ${p.moduleModel} • ${p.moduleQty} un • ${p.modulePowerW.toStringAsFixed(0)} Wp'],
            ['Modalidade de compensação', p.creditCompensation ? 'Autoconsumo remoto (ver lista de UCs)' : 'Compensação local (geração junto à carga)'],
            ['Sistema de armazenamento', yn(p.hasBattery)],
            ['Grid Zero (sem injeção)', yn(p.gridZero)],
            ['Sistema já instalado', yn(p.alreadyInstalled)],
          ]),
          _sec('4. OPÇÕES (NDU 013, item 7.2)'),
          _p('( ) Solicito que a contagem do prazo da vistoria comece somente após minha solicitação.'),
          _p('( ) Autorizo a entrega dos contratos e do meio de pagamento junto com o orçamento de conexão.'),
          if (p.gridZero) _p('(X) Solicito dispensa da análise de inversão de fluxo – regra Grid Zero (art. 73-A).'),
          if (!p.gridZero && !p.creditCompensation && p.inverterTotalKw <= 7.5)
            _p('( ) Solicito dispensa da análise de inversão de fluxo – autoconsumo local ≤ 7,5 kW (art. 73-A), com termo de aceite.'),
          _sec('5. RESPONSÁVEL TÉCNICO'),
          _kvTable([
            ['Nome', e.name],
            ['Título / conselho', '${e.isTechnician ? 'Técnico industrial' : 'Engenheiro'} – ${e.council} ${e.registry}'],
            ['${e.docName} (projeto e execução)', 'Nº ____________________ (anexar)'],
            ['Contato', [e.email, e.phone].where((s) => s.isNotEmpty).join(' / ')],
          ]),
          _sec('6. DECLARAÇÃO'),
          _p('Declaro que as informações acima são verdadeiras e que as instalações internas da unidade consumidora, incluindo a '
              'geração distribuída, atendem às normas e padrões da distribuidora, às normas da ABNT e dos órgãos oficiais '
              'competentes e ao art. 8º da Lei nº 9.074/1995, naquilo que for aplicável.'),
          pw.SizedBox(height: 8),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
            _signature(p.holderName, 'Titular da UC'),
            _signature(e.name.isEmpty ? 'Responsável técnico' : e.name, '${e.council} ${e.registry}'),
          ]),
        ]));
    return doc.save();
  }

  // 4. Procuração
  static Future<Uint8List> buildPowerOfAttorney(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('Procuração - ${p.holderName}');
    final outorgante = p.holderType == 'company'
        ? '${p.holderName}, pessoa jurídica inscrita no CNPJ nº ${p.holderDocument}, neste ato representada por '
            '${p.legalRepName}, CPF nº ${p.legalRepCpf}'
        : '${p.holderName}, inscrito(a) no CPF nº ${p.holderDocument}${p.holderRg.isNotEmpty ? ', RG nº ${p.holderRg}' : ''}';
    final outorgado = [
      '${e.name.isEmpty ? '____________________' : e.name}, ${e.isTechnician ? 'técnico industrial' : 'engenheiro'} '
          'registrado no ${e.council} sob nº ${e.registry.isEmpty ? '________' : e.registry}',
      if (e.cpf.isNotEmpty) 'CPF nº ${e.cpf}',
      if (e.companyName.isNotEmpty) 'representante da empresa ${e.companyName}${e.companyCnpj.isNotEmpty ? ', CNPJ ${e.companyCnpj}' : ''}',
      if (e.companyAddress.isNotEmpty) 'com endereço em ${e.companyAddress}',
    ].join(', ');
    doc.addPage(_a4Page(e, () => [
          _a4Header('PROCURAÇÃO PARTICULAR', e),
          pw.SizedBox(height: 10),
          _p('OUTORGANTE: $outorgante, residente/sediado(a) em ${p.fullAddress}, titular da unidade consumidora nº '
              '${p.ucNumber.isEmpty ? '____________' : p.ucNumber} junto à ${p.distributor}.'),
          pw.SizedBox(height: 6),
          _p('OUTORGADO: $outorgado.'),
          pw.SizedBox(height: 6),
          _p('PODERES: pelo presente instrumento, o(a) OUTORGANTE nomeia e constitui o(a) OUTORGADO(A) seu bastante procurador(a), '
              'com poderes específicos para representá-lo(a) perante a ${p.distributor} e demais empresas do Grupo Energisa, '
              'em todos os assuntos técnicos e comerciais relativos à solicitação de acesso e conexão de microgeração distribuída '
              'na unidade consumidora acima, podendo: protocolar projetos elétricos e solicitações de orçamento de conexão; '
              'apresentar e retirar documentos; acompanhar análises; solicitar vistoria; receber orçamentos, cartas e o '
              'relacionamento operacional; prestar informações e assinar os documentos necessários ao fiel cumprimento deste '
              'mandato, conforme NDU 013, item 7, nota I.'),
          pw.SizedBox(height: 6),
          _p('Validade: até a conclusão do processo de conexão.'),
          pw.SizedBox(height: 14),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Center(child: _signature(p.holderName, p.holderType == 'company' ? 'Representante legal: ${p.legalRepName}' : 'Outorgante')),
          pw.SizedBox(height: 14),
          _p('Observação: a NDU 013 exige firma reconhecida em cartório ou assinatura digital no padrão ICP-Brasil.'),
        ]));
    return doc.save();
  }

  // 5. Declarações
  static Future<Uint8List> buildDeclarations(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('Declarações - ${p.holderName}');
    doc.addPage(_a4Page(e, () => [
          _a4Header('DECLARAÇÃO DESCRITIVA DE CARGA INSTALADA', e, sub: 'NDU 013, item 7.2 – alínea c'),
          _p('Eu, ${p.holderName}, CPF/CNPJ ${p.holderDocument}, titular da UC ${p.ucNumber.isEmpty ? '(ligação nova)' : p.ucNumber}, '
              'localizada em ${p.fullAddress}, declaro que a carga instalada da unidade é de '
              '${p.installedLoadKw > 0 ? '${_kw(p.installedLoadKw)} kW' : '______ kW'}, atendida em ${_phasesText(p).toLowerCase()} '
              '${p.voltage} V com disjuntor geral de ${p.breakerA} A, e que '
              '( ) possui  ( ) não possui cargas que possam provocar perturbações no sistema de distribuição '
              '(motores de grande porte, máquinas de solda, fornos a arco, etc.).'),
          _p('Atividade desenvolvida no imóvel: ${_classText(p.tariffClass)}.'),
          pw.SizedBox(height: 6),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Center(child: _signature(p.holderName, 'Titular da UC')),
          pw.SizedBox(height: 30),
          _a4Header('DECLARAÇÃO DE CONFORMIDADE DAS INSTALAÇÕES', e, sub: 'NDU 013, item 7.2 – alínea y'),
          _p('Declaramos que as instalações internas da unidade consumidora nº ${p.ucNumber}, incluindo o sistema de microgeração '
              'distribuída fotovoltaica de ${_kw(p.inverterTotalKw)} kW (${_n2.format(p.moduleKwp)} kWp), atendem às normas e padrões '
              'da ${p.distributor}, às normas da ABNT e às normas dos órgãos oficiais competentes, e ao art. 8º da Lei nº 9.074/1995, '
              'naquilo que for aplicável. Declaramos ainda que os inversores utilizados possuem certificação INMETRO e que o sistema '
              '${p.alreadyInstalled ? 'já está' : 'ainda não está'} instalado.'),
          pw.SizedBox(height: 6),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
            _signature(p.holderName, 'Titular da UC'),
            _signature(e.name.isEmpty ? 'Responsável técnico' : e.name, '${e.council} ${e.registry}'),
          ]),
        ]));
    return doc.save();
  }

  // 6. UCs beneficiárias (Anexo III)
  static Future<Uint8List> buildBeneficiaries(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('UCs participantes - ${p.holderName}');
    final total = p.beneficiaries.fold<double>(0, (a, b) => a + b.percent);
    doc.addPage(_a4Page(e, () => [
          _a4Header('FORMULÁRIO DE UNIDADES CONSUMIDORAS PARTICIPANTES DO SISTEMA DE COMPENSAÇÃO', e,
              sub: 'Anexo III da NDU 013 v9.0'),
          _kvTable([
            ['UC geradora', '${p.ucNumber} – ${p.holderName}'],
            ['Endereço', p.fullAddress],
            ['Potência', '${_kw(p.inverterTotalKw)} kW'],
          ]),
          pw.SizedBox(height: 10),
          _table([
            for (final b in p.beneficiaries) [b.uc, b.holder, b.address, '${_n2.format(b.percent)} %'],
            ['', '', 'TOTAL', '${_n2.format(total)} %'],
          ], header: ['Nº da UC', 'Titular', 'Endereço', '% dos excedentes']),
          pw.SizedBox(height: 8),
          _p('O percentual pode ser alterado por escrito, com antecedência mínima de 30 dias (NDU 013, item 6, alínea u). '
              'Os créditos expiram em 60 meses após o faturamento.'),
          pw.SizedBox(height: 8),
          pw.Text(_place(p, e), style: const pw.TextStyle(fontSize: 10)),
          pw.Center(child: _signature(p.holderName, 'Titular da UC geradora')),
        ]));
    return doc.save();
  }

  // 7. Ficha de dados para TRT/ART e AWGPE
  static Future<Uint8List> buildDataSheet(HomologationProject p, EngineerProfile e) async {
    final doc = await _a4Doc('Ficha TRT/ART e AWGPE - ${p.holderName}');
    final utm = (p.latitude != null && p.longitude != null) ? HomologationCalc.toUtm(p.latitude!, p.longitude!) : null;
    doc.addPage(_a4Page(e, () => [
          _a4Header('FICHA DE DADOS – ${e.docName} E PORTAL AWGPE', e,
              sub: 'Uso interno do responsável técnico. Copie os campos nos sites do conselho e da Energisa.'),
          _sec('A) ${e.docName} – ${e.isTechnician ? 'CRT (SINCETI)' : 'CREA'}'),
          _kvTable([
            ['Contratante', p.holderName],
            ['CPF/CNPJ', p.holderDocument],
            ['Endereço da obra', p.fullAddress],
            ['Coordenadas', p.latitude == null ? '—' : 'Lat ${p.latitude!.toStringAsFixed(6)}  Long ${p.longitude!.toStringAsFixed(6)}'],
            ['Finalidade', _classText(p.tariffClass)],
            ['Atividade 1', 'PROJETO / ELABORAÇÃO – Geração de energia solar fotovoltaica – ${_n2.format(p.moduleKwp)} kWp'],
            ['Atividade 2', 'PROJETO / ELABORAÇÃO – Sistema de geração distribuída – ${_n2.format(p.moduleKwp)} kWp'],
            ['Atividade 3', 'EXECUÇÃO / INSTALAÇÃO – Geração de energia solar fotovoltaica – ${_n2.format(p.moduleKwp)} kWp'],
            ['Observação', 'SISTEMA FOTOVOLTAICO DE ${_n2.format(p.moduleKwp)} kWp'],
          ]),
          _sec('B) PORTAL AWGPE (servicos.energisa.com.br → Projetos Elétricos → Cadastro de Projeto Solar)'),
          _p('1. Informações iniciais / 2. Informações do projeto'),
          _kvTable([
            ['UC', p.ucNumber],
            ['Titular', '${p.holderName} – ${p.holderDocument}'],
            ['Endereço', p.fullAddress],
            ['UTM', utm == null ? '—' : 'Zona ${utm.zone}${utm.band} • ${utm.easting.toStringAsFixed(6)} E • ${utm.northing.toStringAsFixed(6)} S'],
            ['Modalidade', p.creditCompensation ? 'Autoconsumo remoto' : 'Compensação local'],
            ['Sistema já instalado', p.alreadyInstalled ? 'Sim' : 'Não'],
          ]),
          _p('3. Dados técnicos'),
          _kvTable([
            ['Tensão / ligação', '${p.voltage} V • ${_phasesText(p)}'],
            ['Disjuntor / ramal', '${p.breakerA} A • ${HomologationCalc.fmtMm2(p.cableMm2)} mm²'],
            ['Potência instalada', '${_kw(p.inverterTotalKw)} kW (inversor) • ${_n2.format(p.moduleKwp)} kWp (módulos)'],
            ['Inversor', '${p.inverterBrand} ${p.inverterModel} – ${p.inverterQty} un'],
            ['Módulos', '${p.moduleBrand} ${p.moduleModel} – ${p.moduleQty} un de ${p.modulePowerW.toStringAsFixed(0)} W'],
          ]),
          _p('4. Documentação – anexar (assinados digitalmente, ICP-Brasil):'),
          for (final d in [
            'Projeto Elétrico (prancha A1 em PDF)',
            'Memorial Descritivo',
            'Formulário de Solicitação de Orçamento de Conexão',
            '${e.docName} de projeto e execução',
            'Procuração (firma reconhecida ou assinatura ICP)',
            'Documento do titular (RG/CPF ou CNPJ e contrato social)',
            'Fatura de energia e comprovante de posse do imóvel',
            'Certificado INMETRO / relatório de ensaio do inversor e datasheets',
            'Declarações (carga instalada e conformidade)',
            if (p.creditCompensation) 'Lista de UCs participantes (Anexo III)',
          ])
            _p('[   ]  $d'),
          _p('5. Validações / 6. Confirmação e envio → guardar o PROTOCOLO DE ENVIO e anexar no TAOS.'),
          _sec('C) PRAZOS (REN 1.000/2021)'),
          _table([
            ['Triagem da documentação', '5 dias úteis'],
            ['Orçamento de conexão (sem obra)', '15 dias'],
            ['Orçamento de conexão (com obra)', '30 dias'],
            ['Vistoria e instalação do medidor', '5 dias úteis'],
            ['Relatório de vistoria', '3 dias úteis'],
          ], header: ['Etapa', 'Prazo']),
        ]));
    return doc.save();
  }
}
