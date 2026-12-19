import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/finance/money_import.dart';

Uint8List _xlsx(List<List<Object>> rows) {
  final shared = <String>[];
  final sb = StringBuffer('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
  for (var r = 0; r < rows.length; r++) {
    sb.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final ref = '${String.fromCharCode(65 + c)}${r + 1}';
      final v = rows[r][c];
      if (v is num) {
        sb.write('<c r="$ref"><v>$v</v></c>');
      } else {
        shared.add('$v');
        sb.write('<c r="$ref" t="s"><v>${shared.length - 1}</v></c>');
      }
    }
    sb.write('</row>');
  }
  sb.write('</sheetData></worksheet>');
  final ss = '<sst>${shared.map((s) => '<si><t>${const HtmlEscape().convert(s)}</t></si>').join()}</sst>';
  final a = Archive()
    ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook><sheets><sheet name="Records" sheetId="1" r:id="rId1" xmlns:r="x"/></sheets></workbook>'))
    ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>'))
    ..addFile(ArchiveFile.string('xl/sharedStrings.xml', ss))
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sb.toString()));
  return ZipEncoder().encodeBytes(a);
}

void main() {
  test('Hysab Kytab style CSV: type column decides income or expense', () {
    const csv = 'Date,Type,Category,Amount,Account,Note\n'
        '15/12/2026,Expense,Groceries,"1,250",Cash,Sabzi aur doodh\n'
        '01/12/2026,Income,Salary,85000,Bank,December\n'
        '02/12/2026,Transfer,,5000,Bank,To JazzCash\n'
        ',,,,,\n'
        'bad date,Expense,Food,300,Cash,\n';
    final r = parseImport(readImportFile(Uint8List.fromList(utf8.encode(csv)), 'records.csv'));
    expect(r.entries.length, 2);
    expect(r.skipped, 2);
    final g = r.entries.first;
    expect((g.kind, g.amountMinor, g.date, g.category, g.note), ('expense', 125000, DateTime(2026, 12, 15), 'Groceries', 'Sabzi aur doodh'));
    expect(r.entries.last.kind, 'income');
    expect(matchCategory('Groceries', 'expense'), 'groceries');
    expect(matchCategory('Salary', 'income'), 'salary');
    expect(matchCategory('Something new', 'expense'), 'other_expense');
  });

  test('bank statement with debit and credit columns and a title row above', () {
    const csv = 'Account statement for 0300xxxx\n'
        'Transaction Date;Description;Debit;Credit;Balance\n'
        '2026-12-03;K-Electric bill;4,500.00;;10,000\n'
        '2026-12-05;Salary Dec;;90,000.00;100,000\n';
    final r = parseImport(readImportFile(Uint8List.fromList(utf8.encode(csv)), 'statement.csv'));
    expect(r.entries.map((e) => (e.kind, e.amountMinor)), [('expense', 450000), ('income', 9000000)]);
    expect(r.entries.first.note, 'K-Electric bill');
  });

  test('Excel file with text and Excel date numbers', () {
    final bytes = _xlsx([
      ['Date', 'Category', 'Amount', 'Notes'],
      [46371, 'Fuel', 3000, 'Petrol'], // 46371 = 2026-12-15
      ['16 Dec 2026', 'Health', -800, 'Dawai'],
    ]);
    final r = parseImport(readImportFile(bytes, 'export.xlsx'));
    expect(r.entries.length, 2);
    expect(r.entries.first.date, DateTime(2026, 12, 15));
    expect(r.entries.first.amountMinor, 300000);
    expect(r.entries.last.date, DateTime(2026, 12, 16));
    expect(r.entries.last.kind, 'expense');
  });

  test('the same row gives the same fingerprint, so a second import adds nothing', () {
    const csv = 'Date,Amount,Note\n15/12/2026,500,Chai\n';
    final a = parseImport(readImportFile(Uint8List.fromList(utf8.encode(csv)), 'a.csv')).entries.single.ref;
    final b = parseImport(readImportFile(Uint8List.fromList(utf8.encode(csv)), 'b.csv')).entries.single.ref;
    expect(a, b);
  });

  test('files without date and amount headings are refused', () {
    expect(() => parseImport(readImportFile(Uint8List.fromList(utf8.encode('a,b\n1,2\n')), 'x.csv')), throwsA(isA<ImportException>()));
    expect(() => readImportFile(Uint8List.fromList([1, 2, 3]), 'old.xls'), throwsA(isA<ImportException>()));
  });

  test('dates and amounts in many styles', () {
    expect(parseImportDate('03/04/2026'), DateTime(2026, 4, 3), reason: 'day first');
    expect(parseImportDate('12/25/2026'), DateTime(2026, 12, 25), reason: 'month first when the day is over 12');
    expect(parseImportDate('Dec 5, 2026'), DateTime(2026, 12, 5));
    expect(parseImportDate('31/02/2026'), isNull);
    expect(parseImportAmount('Rs. 1,250.50', 'PKR'), 125050);
    expect(parseImportAmount('(500)', 'PKR'), -50000);
    expect(parseImportAmount('abc', 'PKR'), isNull);
  });
}
