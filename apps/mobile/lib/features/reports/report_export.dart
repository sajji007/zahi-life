import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/money.dart';
import '../../database/app_database.dart';

/// Stops spreadsheet apps from treating a cell as a formula (CSV injection).
String safeCell(String? v) {
  final s = v ?? '';
  if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) return "'$s";
  return s;
}

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Transactions as CSV. [categoryNames] maps category id → display name.
String transactionsCsv(List<TxnRow> rows, Map<String, String> categoryNames, Map<String, String> accountNames) {
  final out = <List<dynamic>>[
    ['date', 'type', 'amount', 'currency', 'category', 'account', 'payee', 'note'],
    for (final t in rows)
      [
        _isoDate(t.occurredAt),
        t.kind,
        Money.toMajor(t.amountMinor, t.currency).toStringAsFixed(Money.factor(t.currency) == 1 ? 0 : 2),
        t.currency,
        safeCell(categoryNames[t.categoryId] ?? ''),
        safeCell(accountNames[t.accountId] ?? ''),
        safeCell(t.payee),
        safeCell(t.note),
      ],
  ];
  return csv.encode(out);
}

class PdfLine {
  PdfLine(this.label, this.value);
  final String label;
  final String value;
}

class PdfSection {
  PdfSection(this.title, this.lines);
  final String title;
  final List<PdfLine> lines;
}

/// Bundled Noto Naskh Arabic (SIL Open Font License, see
/// assets/fonts/NotoNaskhArabic-OFL.txt), used for Urdu PDFs.
const urduPdfFontAsset = 'assets/fonts/NotoNaskhArabic-Regular.ttf';

/// A simple summary PDF. With [urduFont] the text is right-to-left in Urdu;
/// numbers and any Latin text fall back to the built-in Helvetica font.
Future<Uint8List> summaryPdf({
  required String title,
  required String period,
  required List<PdfSection> sections,
  String footer = 'Generated on this device by Zahi Life. Records are for personal tracking only.',
  pw.Font? urduFont,
}) {
  final rtl = urduFont != null;
  final theme = rtl
      ? pw.ThemeData.withFont(base: urduFont, bold: urduFont, fontFallback: [pw.Font.helvetica()])
      : pw.ThemeData.base();
  final dir = rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final doc = pw.Document(title: title, creator: 'Zahi Life', theme: theme);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: dir,
    crossAxisAlignment: pw.CrossAxisAlignment.start, // the right side in Urdu
    build: (c) => [
      pw.Text(title, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF1249A8))),
      // Dates and amounts are Latin digits: keep them left-to-right inside Urdu.
      pw.Text(period, style: const pw.TextStyle(fontSize: 12), textDirection: pw.TextDirection.ltr),
      pw.SizedBox(height: 16),
      for (final s in sections) ...[
        pw.Text(s.title, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300),
          // pdf tables do not mirror for right-to-left, so Urdu puts the
          // amount column first (on the left) and the label on the right.
          columnWidths: rtl
              ? const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(2)}
              : const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(1)},
          children: [
            for (final l in s.lines)
              pw.TableRow(children: [
                for (final cell in rtl
                    ? [
                        (l.value, pw.Alignment.centerLeft, pw.TextDirection.ltr),
                        (l.label, pw.Alignment.centerRight, pw.TextDirection.rtl),
                      ]
                    : [
                        (l.label, pw.Alignment.centerLeft, pw.TextDirection.ltr),
                        (l.value, pw.Alignment.centerRight, pw.TextDirection.ltr),
                      ])
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(5),
                    child: pw.Align(alignment: cell.$2, child: pw.Text(cell.$1, textDirection: cell.$3)),
                  ),
              ]),
          ],
        ),
        pw.SizedBox(height: 14),
      ],
      pw.Text(footer, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}
