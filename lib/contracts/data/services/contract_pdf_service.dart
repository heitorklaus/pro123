import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../settings/domain/models/company_model.dart';
import '../../domain/models/contract_model.dart';

/// Serviço de Geração e Impressão de PDF para Contratos Fotovoltaicos
class ContractPdfService {
  /// Gera o arquivo PDF formatado do contrato
  static Future<Uint8List> generatePdf({
    required ContractModel contract,
    CompanyModel? company,
  }) async {
    final pdf = pw.Document();

    // Carrega fontes padrão seguras
    final fontRegular = await PdfGoogleFonts.interRegular();
    final fontBold = await PdfGoogleFonts.interBold();
    final fontItalic = await PdfGoogleFonts.interItalic();

    // Imagem da Logo da Empresa se existir
    pw.MemoryImage? companyLogo;
    if (company?.logoBase64 != null && company!.logoBase64!.isNotEmpty) {
      try {
        final cleanBase64 = company.logoBase64!.contains(',')
            ? company.logoBase64!.split(',').last
            : company.logoBase64!;
        companyLogo = pw.MemoryImage(base64Decode(cleanBase64));
      } catch (e) {
        debugPrint('Erro ao decodificar logo da empresa: $e');
      }
    }

    // Processa os blocos de texto do contrato
    final blocks = _parseMarkdownContent(contract.content);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 36),
        theme: pw.ThemeData.withFont(
          base: fontRegular,
          bold: fontBold,
          italic: fontItalic,
        ),
        header: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 12),
            margin: const pw.EdgeInsets.only(bottom: 14),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD5E1), width: 0.8),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Row(
                  children: [
                    if (companyLogo != null) ...[
                      pw.Image(companyLogo, width: 36, height: 36, fit: pw.BoxFit.contain),
                      pw.SizedBox(width: 10),
                    ],
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          company?.name.toUpperCase() ?? 'CONTRATO DE PRESTAÇÃO DE SERVIÇOS',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: const PdfColor.fromInt(0xFF1E293B),
                          ),
                        ),
                        if (company?.document != null)
                          pw.Text(
                            'CNPJ: ${company!.document}',
                            style: const pw.TextStyle(
                              fontSize: 7.5,
                              color: PdfColor.fromInt(0xFF64748B),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF1F5F9),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    border: pw.Border.all(color: const PdfColor.fromInt(0xFFE2E8F0)),
                  ),
                  child: pw.Text(
                    contract.contractNumber,
                    style: pw.TextStyle(
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 10),
            margin: const pw.EdgeInsets.only(top: 14),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColor.fromInt(0xFFE2E8F0), width: 0.8),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  '${contract.title} • Proposta: ${contract.proposalNumber}',
                  style: const pw.TextStyle(fontSize: 7.5, color: PdfColor.fromInt(0xFF94A3B8)),
                ),
                pw.Text(
                  'Página ${context.pageNumber} de ${context.pagesCount}',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF64748B),
                  ),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return blocks.map((block) => block.buildPdfWidget()).toList();
        },
      ),
    );

    return pdf.save();
  }

  /// Imprime o contrato diretamente na impressora do sistema
  static Future<void> printContract({
    required ContractModel contract,
    CompanyModel? company,
  }) async {
    final pdfBytes = await generatePdf(contract: contract, company: company);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: '${contract.contractNumber}_${contract.clientName.replaceAll(" ", "_")}.pdf',
    );
  }

  /// Compartilha ou baixa o PDF
  static Future<void> sharePdf({
    required ContractModel contract,
    CompanyModel? company,
  }) async {
    final pdfBytes = await generatePdf(contract: contract, company: company);
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: '${contract.contractNumber}_${contract.clientName.replaceAll(" ", "_")}.pdf',
    );
  }

  /// Parser simplificado de Markdown para elementos PDF
  static List<_PdfBlock> _parseMarkdownContent(String content) {
    final lines = content.split('\n');
    final blocks = <_PdfBlock>[];

    for (int i = 0; i < lines.length; i++) {
      String line = lines[i].trim();
      pw.TextAlign? customAlign;
      final alignMatch =
          RegExp(r'^<align:(left|center|right|justify)>([\s\S]*)</align>$')
              .firstMatch(line);
      if (alignMatch != null) {
        switch (alignMatch.group(1)) {
          case 'left':
            customAlign = pw.TextAlign.left;
            break;
          case 'center':
            customAlign = pw.TextAlign.center;
            break;
          case 'right':
            customAlign = pw.TextAlign.right;
            break;
          case 'justify':
            customAlign = pw.TextAlign.justify;
            break;
        }
        line = alignMatch.group(2)!.trim();
      } else {
        line = line
            .replaceAll(RegExp(r'<align:(?:left|center|right|justify)>'), '')
            .replaceAll('</align>', '')
            .trim();
      }

      if (line.isEmpty) {
        blocks.add(_PdfBlock(type: _PdfBlockType.spacer, text: ''));
      } else if (line.startsWith('# ')) {
        blocks.add(_PdfBlock(
          type: _PdfBlockType.h1,
          text: line.substring(2).trim(),
          textAlign: customAlign,
        ));
      } else if (line.startsWith('## ')) {
        blocks.add(_PdfBlock(
          type: _PdfBlockType.h2,
          text: line.substring(3).trim(),
          textAlign: customAlign,
        ));
      } else if (line.startsWith('### ')) {
        blocks.add(_PdfBlock(
          type: _PdfBlockType.h3,
          text: line.substring(4).trim(),
          textAlign: customAlign,
        ));
      } else if (line == '---' || line == '***') {
        blocks.add(_PdfBlock(type: _PdfBlockType.divider, text: ''));
      } else if (line.startsWith('- ') || line.startsWith('• ') || line.startsWith('* ')) {
        blocks.add(_PdfBlock(
          type: _PdfBlockType.bullet,
          text: line.substring(2).trim(),
          textAlign: customAlign,
        ));
      } else {
        blocks.add(_PdfBlock(
          type: _PdfBlockType.paragraph,
          text: line,
          textAlign: customAlign,
        ));
      }
    }

    return blocks;
  }
}

enum _PdfBlockType { h1, h2, h3, paragraph, bullet, divider, spacer }

class _PdfBlock {
  final _PdfBlockType type;
  final String text;
  final pw.TextAlign? textAlign;

  const _PdfBlock({
    required this.type,
    required this.text,
    this.textAlign,
  });

  pw.Widget buildPdfWidget() {
    switch (type) {
      case _PdfBlockType.h1:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 8),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.Text(
              _cleanMarkdown(text),
              textAlign: textAlign ?? pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF0F172A),
                decoration: pw.TextDecoration.underline,
              ),
            ),
          ),
        );
      case _PdfBlockType.h2:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 6),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.Text(
              _cleanMarkdown(text),
              textAlign: textAlign ?? pw.TextAlign.left,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF1E293B),
              ),
            ),
          ),
        );
      case _PdfBlockType.h3:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
          child: pw.SizedBox(
            width: double.infinity,
            child: pw.Text(
              _cleanMarkdown(text),
              textAlign: textAlign ?? pw.TextAlign.left,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF334155),
              ),
            ),
          ),
        );
      case _PdfBlockType.divider:
        return pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          child: pw.Divider(color: const PdfColor.fromInt(0xFFCBD5E1), thickness: 0.6),
        );
      case _PdfBlockType.spacer:
        return pw.SizedBox(height: 4);
      case _PdfBlockType.bullet:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(left: 12, bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('• ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
              pw.Expanded(
                child: _buildRichText(
                  text,
                  fontSize: 8.5,
                  textAlign: textAlign ?? pw.TextAlign.justify,
                ),
              ),
            ],
          ),
        );
      case _PdfBlockType.paragraph:
        // Linhas de assinatura com traços
        if (text.startsWith('_____')) {
          final colAlign = textAlign == pw.TextAlign.center
              ? pw.CrossAxisAlignment.center
              : (textAlign == pw.TextAlign.right
                  ? pw.CrossAxisAlignment.end
                  : pw.CrossAxisAlignment.start);
          return pw.Padding(
            padding: const pw.EdgeInsets.only(top: 16, bottom: 4),
            child: pw.Column(
              crossAxisAlignment: colAlign,
              children: [
                pw.Container(
                  width: 250,
                  height: 0.8,
                  color: const PdfColor.fromInt(0xFF0F172A),
                ),
              ],
            ),
          );
        }
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: _buildRichText(
            text,
            fontSize: 8.5,
            textAlign: textAlign ?? pw.TextAlign.justify,
          ),
        );
    }
  }

  pw.Widget _buildRichText(
    String rawText, {
    double fontSize = 8.5,
    pw.TextAlign textAlign = pw.TextAlign.justify,
  }) {
    final baseStyle = pw.TextStyle(
      fontSize: fontSize,
      color: const PdfColor.fromInt(0xFF1E293B),
      lineSpacing: 2.0,
    );
    final spans = _parsePdfInlineSpans(
      rawText,
      baseStyle: baseStyle,
      sizeScale: fontSize / 13.0,
    );

    return pw.SizedBox(
      width: double.infinity,
      child: pw.RichText(
        textAlign: textAlign,
        text: pw.TextSpan(
          style: baseStyle,
          children: spans.isEmpty ? [pw.TextSpan(text: rawText)] : spans,
        ),
      ),
    );
  }

  List<pw.TextSpan> _parsePdfInlineSpans(
    String input, {
    required pw.TextStyle baseStyle,
    required double sizeScale,
  }) {
    final tokenRegex = RegExp(
      r'(<size:(\d+)>([\s\S]*?)</size>|<u>([\s\S]*?)</u>|\*\*([\s\S]*?)\*\*|\*([^\*\n]+?)\*)',
    );
    final spans = <pw.TextSpan>[];
    int lastEnd = 0;

    for (final m in tokenRegex.allMatches(input)) {
      if (m.start > lastEnd) {
        spans.add(pw.TextSpan(text: input.substring(lastEnd, m.start), style: baseStyle));
      }

      String inner = '';
      pw.TextStyle nextStyle = baseStyle;

      if (m.group(2) != null && m.group(3) != null) {
        final sz = double.tryParse(m.group(2)!) ?? 13.0;
        inner = m.group(3)!;
        nextStyle = baseStyle.copyWith(fontSize: (sz * sizeScale).clamp(6.0, 26.0));
      } else if (m.group(4) != null) {
        inner = m.group(4)!;
        nextStyle = baseStyle.copyWith(decoration: pw.TextDecoration.underline);
      } else if (m.group(5) != null) {
        inner = m.group(5)!;
        nextStyle = baseStyle.copyWith(fontWeight: pw.FontWeight.bold);
      } else if (m.group(6) != null) {
        inner = m.group(6)!;
        nextStyle = baseStyle.copyWith(fontStyle: pw.FontStyle.italic);
      } else {
        spans.add(pw.TextSpan(text: m.group(0)!, style: baseStyle));
        lastEnd = m.end;
        continue;
      }

      spans.addAll(
        _parsePdfInlineSpans(
          inner,
          baseStyle: nextStyle,
          sizeScale: sizeScale,
        ),
      );
      lastEnd = m.end;
    }

    if (lastEnd < input.length) {
      spans.add(pw.TextSpan(text: input.substring(lastEnd), style: baseStyle));
    }
    return spans;
  }

  String _cleanMarkdown(String text) {
    return text
        .replaceAll('**', '')
        .replaceAll('*', '')
        .replaceAll('__', '')
        .replaceAll(RegExp(r'</?u>'), '')
        .replaceAll(RegExp(r'</?size(?::\d+)?>'), '')
        .replaceAll(RegExp(r'</?align(?::(?:left|center|right|justify))?>'), '');
  }
}
