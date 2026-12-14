import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class SupplierQuoteComparisonEngine {
  static final _currencyFmt =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  static Future<Uint8List> generatePdf({
    required String requesterName,
    required String requestText,
    required List<Map<String, dynamic>> quotes,
  }) async {
    final sorted = List<Map<String, dynamic>>.from(quotes)
      ..sort((a, b) {
        final pa = (a['totalWithFreight'] as num?)?.toDouble() ?? double.infinity;
        final pb = (b['totalWithFreight'] as num?)?.toDouble() ?? double.infinity;
        return pa.compareTo(pb);
      });

    final validPriced = sorted
        .where((q) => ((q['totalWithFreight'] as num?)?.toDouble() ?? 0.0) > 0)
        .toList();
    final cheapest = validPriced.isNotEmpty ? validPriced.first : null;
    final cheapestPrice =
        (cheapest?['totalWithFreight'] as num?)?.toDouble() ?? 0.0;

    final doc = pw.Document(
      title: 'Comparativo de Cotações - Fornecedores',
      author: 'TAOS CRM',
    );

    final now = DateTime.now();
    final dateStr =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF0F172A),
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'COMPARATIVO DE COTAÇÕES',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      dateStr,
                      style: const pw.TextStyle(
                        color: PdfColor.fromInt(0xFF94A3B8),
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Solicitante: $requesterName  •  ${sorted.length} cotação(ões) recebida(s)',
                  style: const pw.TextStyle(
                    color: PdfColor.fromInt(0xFFCBD5E1),
                    fontSize: 10,
                  ),
                ),
                if (requestText.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Pedido: $requestText',
                    style: const pw.TextStyle(
                      color: PdfColor.fromInt(0xFF94A3B8),
                      fontSize: 9,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          if (cheapest != null) ...[
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFECFDF5),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                border: pw.Border.all(
                  color: const PdfColor.fromInt(0xFF10B981),
                  width: 1.5,
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'MAIS BARATO / MELHOR PREÇO',
                          style: pw.TextStyle(
                            color: const PdfColor.fromInt(0xFF047857),
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          (cheapest['companyName'] ??
                                  cheapest['supplierName'] ??
                                  'Fornecedor')
                              .toString()
                              .toUpperCase(),
                          style: pw.TextStyle(
                            color: const PdfColor.fromInt(0xFF0F172A),
                            fontSize: 13.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          (cheapest['equipmentsSummary'] ?? '').toString(),
                          style: const pw.TextStyle(
                            color: PdfColor.fromInt(0xFF334155),
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'COTAÇÃO COM FRETE',
                        style: const pw.TextStyle(
                          color: PdfColor.fromInt(0xFF047857),
                          fontSize: 8,
                        ),
                      ),
                      pw.Text(
                        _currencyFmt.format(cheapestPrice),
                        style: pw.TextStyle(
                          color: const PdfColor.fromInt(0xFF047857),
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
          ],
          ...List.generate(sorted.length, (idx) {
            final q = sorted[idx];
            final price = (q['totalWithFreight'] as num?)?.toDouble() ?? 0.0;
            final isBest = cheapest != null && identical(q, cheapest);
            final company = (q['companyName'] ?? q['supplierName'] ?? 'Fornecedor')
                .toString();
            final seller = (q['supplierName'] ?? '').toString();
            final equips = (q['equipmentsSummary'] ?? 'Equipamentos conforme anexo')
                .toString();

            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: isBest
                    ? const PdfColor.fromInt(0xFFF0FDF4)
                    : PdfColors.white,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(
                  color: isBest
                      ? const PdfColor.fromInt(0xFF10B981)
                      : const PdfColor.fromInt(0xFFCBD5E1),
                  width: isBest ? 1.3 : 0.8,
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.CrossAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Text(
                          '${idx + 1}. ${company.toUpperCase()}${seller.isNotEmpty && seller.toLowerCase() != company.toLowerCase() ? ' ($seller)' : ''}${isBest ? '  [MAIS BARATO]' : ''}',
                          style: pw.TextStyle(
                            color: isBest
                                ? const PdfColor.fromInt(0xFF047857)
                                : const PdfColor.fromInt(0xFF0F172A),
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.Text(
                        price > 0 ? _currencyFmt.format(price) : 'Sob consulta',
                        style: pw.TextStyle(
                          color: isBest
                              ? const PdfColor.fromInt(0xFF047857)
                              : const PdfColor.fromInt(0xFF0F172A),
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    'EQUIPAMENTOS: $equips',
                    style: const pw.TextStyle(
                      color: PdfColor.fromInt(0xFF334155),
                      fontSize: 9.2,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );

    return doc.save();
  }
}
