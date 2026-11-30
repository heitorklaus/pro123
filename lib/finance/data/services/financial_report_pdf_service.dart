import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/models/financial_entry_model.dart';

class FinancialReportPdfService {
  static Future<void> printReceivablesReport({
    required List<FinancialEntryModel> entries,
    required DateTime startDate,
    required DateTime endDate,
    required String originLabel,
    required String statusLabel,
    String? companyName,
  }) async {
    final doc = pw.Document();
    final currencyFmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final dateFmt = DateFormat('dd/MM/yyyy');
    final nowFmt = DateFormat('dd/MM/yyyy HH:mm');

    double totalAll = 0;
    double totalReceived = 0;
    double totalPending = 0;
    double totalOverdue = 0;

    for (final e in entries) {
      totalAll += e.amount;
      final st = e.effectiveStatus;
      if (st == FinancialEntryStatus.paid) {
        totalReceived += e.amount;
      } else if (st == FinancialEntryStatus.overdue) {
        totalOverdue += e.amount;
      } else {
        totalPending += e.amount;
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'RELATÓRIO DE CONTAS A RECEBER',
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#0F172A'),
                      ),
                    ),
                    if (companyName != null && companyName.isNotEmpty)
                      pw.Text(
                        companyName,
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColor.fromHex('#475569'),
                        ),
                      ),
                  ],
                ),
                pw.Text(
                  'Emitido em ${nowFmt.format(DateTime.now())}',
                  style: pw.TextStyle(
                    fontSize: 9,
                    color: PdfColor.fromHex('#64748B'),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F1F5F9'),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Período: ${dateFmt.format(startDate)} até ${dateFmt.format(endDate)}',
                    style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    'Tipo: $originLabel',
                    style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    'Status: $statusLabel',
                    style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'TAOS CRM • Relatório Financeiro',
              style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#94A3B8')),
            ),
            pw.Text(
              'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
              style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#94A3B8')),
            ),
          ],
        ),
        build: (ctx) => [
          // Resumo KPIs
          pw.Row(
            children: [
              _pdfKpi('TOTAL NO PERÍODO', currencyFmt.format(totalAll), '#0284C7'),
              pw.SizedBox(width: 8),
              _pdfKpi('RECEBIDO', currencyFmt.format(totalReceived), '#059669'),
              pw.SizedBox(width: 8),
              _pdfKpi('A RECEBER (EM DIA)', currencyFmt.format(totalPending), '#D97706'),
              pw.SizedBox(width: 8),
              _pdfKpi('VENCIDO', currencyFmt.format(totalOverdue), '#DC2626'),
            ],
          ),
          pw.SizedBox(height: 14),

          if (entries.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 24),
              child: pw.Center(
                child: pw.Text(
                  'Nenhum título a receber encontrado para os filtros selecionados.',
                  style: pw.TextStyle(fontSize: 11, color: PdfColor.fromHex('#64748B')),
                ),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#0F172A'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              oddRowDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
              ),
              columnWidths: {
                0: const pw.FixedColumnWidth(58),
                1: const pw.FlexColumnWidth(2.2),
                2: const pw.FlexColumnWidth(1.6),
                3: const pw.FlexColumnWidth(1.2),
                4: const pw.FixedColumnWidth(68),
                5: const pw.FixedColumnWidth(72),
              },
              headers: const [
                'VENC.',
                'DESCRIÇÃO / TÍTULO',
                'CLIENTE / PAGADOR',
                'ORIGEM',
                'STATUS',
                'VALOR (R\$)',
              ],
              data: entries.map((e) {
                final st = e.effectiveStatus;
                return [
                  dateFmt.format(e.dueDate),
                  e.title,
                  e.counterpartyName.isNotEmpty ? e.counterpartyName : '-',
                  e.origin.label,
                  st.label,
                  currencyFmt.format(e.amount),
                ];
              }).toList(),
            ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#ECFDF5'),
                border: pw.Border.all(color: PdfColor.fromHex('#10B981')),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                '${entries.length} registro(s)  •  Total: ${currencyFmt.format(totalAll)}',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#065F46'),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: 'Relatorio_Contas_a_Receber_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf',
    );
  }

  static pw.Widget _pdfKpi(String label, String value, String hexColor) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#64748B'),
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex(hexColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
