import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:zahi_life/features/reports/report_export.dart';

void main() {
  test('Urdu report PDF is made with the bundled Naskh font', () async {
    final font = pw.Font.ttf(File(urduPdfFontAsset).readAsBytesSync().buffer.asByteData());
    final bytes = await summaryPdf(
      title: 'زاہی لائف رپورٹ',
      period: '01/12/2026 - 19/12/2026',
      urduFont: font,
      footer: 'یہ رپورٹ اسی فون پر بنی ہے۔',
      sections: [
        PdfSection('پیسے', [PdfLine('آمدنی', 'Rs 85,000'), PdfLine('اخراجات', 'Rs 12,500'), PdfLine('بچت', 'Rs 72,500')]),
        PdfSection('کام اور یاد دہانیاں', [PdfLine('مکمل کام', '12'), PdfLine('باقی کام', '3')]),
      ],
    );
    expect(bytes.length, greaterThan(1000));
    final s = String.fromCharCodes(bytes.take(8));
    expect(s.startsWith('%PDF'), isTrue);
    expect(String.fromCharCodes(bytes).contains('NotoNaskhArabic'), isTrue, reason: 'font embedded');
    final out = Platform.environment['ZL_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
