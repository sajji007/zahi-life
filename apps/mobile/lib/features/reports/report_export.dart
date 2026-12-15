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

/// A simple, text-only summary PDF. Uses the PDF built-in font, so it is
/// English/Latin text only; Urdu PDF needs an embedded Nastaliq/Naskh font
/// (listed in NEXT_STEPS.md).
Future<Uint8List> summaryPdf({required String title, required String period, required List<PdfSection> sections}) {
  final doc = pw.Document(title: title, creator: 'Zahi Life');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (c) => [
      pw.Text(title, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF1249A8))),
      pw.Text(period, style: const pw.TextStyle(fontSize: 12)),
      pw.SizedBox(height: 16),
      for (final s in sections) ...[
        pw.Text(s.title, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headers: null,
          data: [for (final l in s.lines) [l.label, l.value]],
          cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
          border: pw.TableBorder.all(color: PdfColors.grey300),
        ),
        pw.SizedBox(height: 14),
      ],
      pw.Text('Generated on this device by Zahi Life. Records are for personal tracking only.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}
