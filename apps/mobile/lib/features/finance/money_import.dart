import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';
import 'package:xml/xml.dart';

import '../../core/money.dart';

/// Reads money records exported from other apps (Hysab Kytab, bank
/// statements, spreadsheets) as CSV or Excel (.xlsx) and turns them into
/// income and expense entries. Columns are found by their headings, so the
/// exact layout of each app does not matter. Nothing is saved here; the
/// screen shows a preview first.

class ImportTable {
  const ImportTable(this.rows);

  /// All rows including the heading row, as text.
  final List<List<String>> rows;
}

class ImportException implements Exception {
  const ImportException(this.code);

  /// unreadable, empty, no_columns
  final String code;
  @override
  String toString() => 'ImportException($code)';
}

/// Opens a CSV or XLSX file. Throws [ImportException] when it can't.
ImportTable readImportFile(Uint8List bytes, String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.xlsx') || (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B)) {
    return ImportTable(readXlsx(bytes));
  }
  if (lower.endsWith('.xls')) throw const ImportException('old_excel');
  String text;
  try {
    text = utf8.decode(bytes, allowMalformed: false);
  } catch (_) {
    text = latin1.decode(bytes);
  }
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final delimiter = _guessDelimiter(text);
  final rows = CsvDecoder(fieldDelimiter: delimiter)
      .convert(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'))
      .map((r) => r.map((c) => '$c'.trim()).toList())
      .where((r) => r.any((c) => c.isNotEmpty))
      .toList();
  if (rows.isEmpty) throw const ImportException('empty');
  return ImportTable(rows);
}

String _guessDelimiter(String text) {
  final head = text.split('\n').take(10).join('\n');
  final counts = {for (final d in [',', ';', '\t']) d: d.allMatches(head).length};
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// Minimal reader for the first sheet of an .xlsx file (text and numbers).
List<List<String>> readXlsx(Uint8List bytes) {
  Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const ImportException('unreadable');
  }
  String? text(String name) {
    final f = zip.findFile(name);
    final b = f?.readBytes();
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  final shared = <String>[];
  final ss = text('xl/sharedStrings.xml');
  if (ss != null) {
    for (final si in XmlDocument.parse(ss).findAllElements('si')) {
      shared.add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }
  // The first sheet in workbook order.
  var sheetPath = 'xl/worksheets/sheet1.xml';
  final wb = text('xl/workbook.xml'), rels = text('xl/_rels/workbook.xml.rels');
  if (wb != null && rels != null) {
    final first = XmlDocument.parse(wb).findAllElements('sheet').firstOrNull;
    final rid = first?.attributes.where((a) => a.name.local == 'id').firstOrNull?.value;
    final target = XmlDocument.parse(rels)
        .findAllElements('Relationship')
        .where((r) => r.getAttribute('Id') == rid)
        .firstOrNull
        ?.getAttribute('Target');
    if (target != null) sheetPath = target.startsWith('/') ? target.substring(1) : 'xl/$target';
  }
  final sheet = text(sheetPath);
  if (sheet == null) throw const ImportException('unreadable');
  final out = <List<String>>[];
  for (final row in XmlDocument.parse(sheet).findAllElements('row')) {
    final cells = <int, String>{};
    var next = 0;
    for (final c in row.findElements('c')) {
      final ref = c.getAttribute('r');
      final col = ref == null ? next : _colIndex(ref);
      next = col + 1;
      final t = c.getAttribute('t');
      final v = c.findElements('v').firstOrNull?.innerText ?? '';
      String value;
      if (t == 's') {
        final i = int.tryParse(v);
        value = i != null && i >= 0 && i < shared.length ? shared[i] : '';
      } else if (t == 'inlineStr') {
        value = c.findAllElements('t').map((e) => e.innerText).join();
      } else {
        value = v;
      }
      cells[col] = value.trim();
    }
    if (cells.isEmpty) continue;
    final width = cells.keys.reduce((a, b) => a > b ? a : b) + 1;
    final list = List<String>.generate(width, (i) => cells[i] ?? '');
    if (list.any((c) => c.isNotEmpty)) out.add(list);
    if (out.length > 20000) break;
  }
  if (out.isEmpty) throw const ImportException('empty');
  return out;
}

int _colIndex(String ref) {
  var n = 0;
  for (final ch in ref.codeUnits) {
    if (ch < 65 || ch > 90) break;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

/// Which column holds what. -1 means not found.
class ImportColumns {
  const ImportColumns({this.date = -1, this.amount = -1, this.debit = -1, this.credit = -1, this.type = -1, this.category = -1, this.note = -1, this.account = -1});
  final int date, amount, debit, credit, type, category, note, account;
  bool get usable => date >= 0 && (amount >= 0 || debit >= 0 || credit >= 0);
}

/// Finds the heading row (within the first 10 rows) and the columns in it.
(int headerRow, ImportColumns cols) detectColumns(ImportTable t) {
  int find(List<String> h, List<String> words, {Set<int> not = const {}}) {
    for (var i = 0; i < h.length; i++) {
      if (not.contains(i)) continue;
      final x = h[i].toLowerCase();
      if (words.any((w) => x == w || x.startsWith('$w ') || x.endsWith(' $w') || x.contains(' $w ') || x.contains('($w') || x == '$w:')) return i;
    }
    for (var i = 0; i < h.length; i++) {
      if (not.contains(i)) continue;
      final x = h[i].toLowerCase();
      if (words.any((w) => w.length > 3 && x.contains(w))) return i;
    }
    return -1;
  }

  for (var r = 0; r < t.rows.length && r < 10; r++) {
    final h = t.rows[r];
    final date = find(h, ['date', 'tareekh', 'تاریخ', 'transaction date', 'value date', 'posting date', 'day']);
    final debit = find(h, ['debit', 'withdrawal', 'withdrawals', 'dr', 'paid out', 'money out', 'expense amount'], not: {date});
    final credit = find(h, ['credit', 'deposit', 'deposits', 'cr', 'paid in', 'money in', 'income amount'], not: {date, debit});
    final amount = find(h, ['amount', 'raqam', 'رقم', 'amount (pkr)', 'amount pkr', 'value', 'price', 'total'], not: {date, debit, credit});
    final type = find(h, ['type', 'transaction type', 'kind', 'income/expense', 'record type', 'قسم'], not: {date, amount, debit, credit});
    final category = find(h, ['category', 'categories', 'head', 'زمرہ'], not: {date, amount, debit, credit, type});
    final note = find(h, ['note', 'notes', 'description', 'details', 'memo', 'remarks', 'narration', 'title', 'تفصیل'],
        not: {date, amount, debit, credit, type, category});
    final account = find(h, ['account', 'wallet', 'payment mode', 'payment method', 'source', 'اکاؤنٹ'],
        not: {date, amount, debit, credit, type, category, note});
    final cols = ImportColumns(date: date, amount: amount, debit: debit, credit: credit, type: type, category: category, note: note, account: account);
    if (cols.usable) return (r, cols);
  }
  throw const ImportException('no_columns');
}

class ImportedEntry {
  const ImportedEntry({required this.date, required this.amountMinor, required this.kind, this.category, this.note, this.account, required this.ref});
  final DateTime date;
  final int amountMinor;
  final String kind; // expense or income
  final String? category, note, account;

  /// Stable fingerprint so importing the same file twice adds nothing twice.
  final String ref;
}

class ImportResult {
  const ImportResult(this.entries, this.skipped);
  final List<ImportedEntry> entries;
  final int skipped; // rows that were not money entries or could not be read
}

/// Turns the table into entries. Transfers and unreadable rows are skipped.
ImportResult parseImport(ImportTable t, {String currency = 'PKR'}) {
  final (h, c) = detectColumns(t);
  final out = <ImportedEntry>[];
  var skipped = 0;
  String cell(List<String> r, int i) => i >= 0 && i < r.length ? r[i].trim() : '';
  for (final r in t.rows.skip(h + 1)) {
    final date = parseImportDate(cell(r, c.date));
    final type = cell(r, c.type).toLowerCase();
    if (type.contains('transfer')) {
      skipped++;
      continue;
    }
    int? minor;
    String? kind;
    if (c.debit >= 0 || c.credit >= 0) {
      final d = parseImportAmount(cell(r, c.debit), currency), cr = parseImportAmount(cell(r, c.credit), currency);
      if (d != null && d != 0) {
        minor = d.abs();
        kind = 'expense';
      } else if (cr != null && cr != 0) {
        minor = cr.abs();
        kind = 'income';
      }
    }
    if (minor == null && c.amount >= 0) {
      final a = parseImportAmount(cell(r, c.amount), currency);
      if (a != null && a != 0) {
        minor = a.abs();
        if (type.contains('income') || type.contains('credit') || type.contains('aamdani') || type == 'in' || type.contains('آمدنی')) {
          kind = 'income';
        } else if (type.isNotEmpty) {
          kind = 'expense';
        } else {
          kind = 'expense'; // no type column: amounts are spending unless the category says income
        }
        if (type.isEmpty && a > 0 && _looksLikeIncome(cell(r, c.category))) kind = 'income';
      }
    }
    if (date == null || minor == null || kind == null) {
      skipped++;
      continue;
    }
    final cat = cell(r, c.category), note = cell(r, c.note), acc = cell(r, c.account);
    final ref = sha1.convert(utf8.encode([date.toIso8601String(), minor, kind, cat, note, acc].join('|'))).toString().substring(0, 20);
    out.add(ImportedEntry(
      date: date,
      amountMinor: minor,
      kind: kind,
      category: cat.isEmpty ? null : cat,
      note: note.isEmpty ? null : (note.length > 300 ? note.substring(0, 300) : note),
      account: acc.isEmpty ? null : acc,
      ref: ref,
    ));
  }
  return ImportResult(out, skipped);
}

bool _looksLikeIncome(String category) {
  final x = category.toLowerCase();
  return ['salary', 'income', 'tankhwah', 'تنخواہ', 'profit', 'business income', 'bonus'].any(x.contains);
}

/// "Rs. 1,250.50", "(500)", "-300", "PKR 2000" -> minor units (negative for
/// outflows). Null when there is no number.
int? parseImportAmount(String s, String currency) {
  var t = s.trim();
  if (t.isEmpty) return null;
  final negative = t.startsWith('-') || (t.startsWith('(') && t.endsWith(')')) || t.toLowerCase().endsWith('dr');
  final num = RegExp(r'\d[\d,]*(\.\d+)?').firstMatch(t);
  if (num == null) return null;
  final v = double.tryParse(num[0]!.replaceAll(',', ''));
  if (v == null) return null;
  final m = Money.toMinor(v, currency);
  return negative ? -m : m;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'sept': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

/// Reads the date styles that exports use. Day-first (Pakistan) when a date
/// like 03/04/2026 could be either way. Excel serial numbers work too.
DateTime? parseImportDate(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final serial = double.tryParse(t);
  if (serial != null) {
    if (serial < 20000 || serial > 80000) return null;
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
    return DateTime(d.year, d.month, d.day);
  }
  DateTime? ok(int y, int m, int d) {
    if (y < 100) y += 2000;
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) return null;
    final r = DateTime(y, m, d);
    return r.month == m ? r : null;
  }

  var m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(t);
  if (m != null) return ok(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(t);
  if (m != null) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!), y = int.parse(m[3]!);
    return b > 12 && a <= 12 ? ok(y, a, b) : ok(y, b, a);
  }
  m = RegExp(r'^(\d{1,2})[\s-]+([A-Za-z]{3,9})[,\s-]+(\d{2,4})').firstMatch(t);
  if (m != null) {
    final mon = _months[m[2]!.toLowerCase().substring(0, 3)];
    return mon == null ? null : ok(int.parse(m[3]!), mon, int.parse(m[1]!));
  }
  m = RegExp(r'^([A-Za-z]{3,9})[\s-]+(\d{1,2}),?[\s-]+(\d{2,4})').firstMatch(t);
  if (m != null) {
    final mon = _months[m[1]!.toLowerCase().substring(0, 3)];
    return mon == null ? null : ok(int.parse(m[3]!), mon, int.parse(m[2]!));
  }
  return null;
}

/// Maps a category word from another app to a Zahi Life category name.
String? matchCategory(String? raw, String kind) {
  if (raw == null) return null;
  final x = raw.toLowerCase();
  const expense = {
    'food': ['food', 'restaurant', 'khana', 'dining', 'eating', 'meal'],
    'groceries': ['grocer', 'kiryana', 'ration', 'sabzi', 'vegetable', 'fruit', 'milk', 'doodh'],
    'transport': ['transport', 'travel', 'taxi', 'uber', 'careem', 'bus', 'rickshaw', 'kiraya'],
    'fuel': ['fuel', 'petrol', 'diesel', 'cng'],
    'bills': ['bill', 'electric', 'bijli', 'gas', 'water', 'internet', 'mobile', 'utility', 'phone'],
    'health': ['health', 'medical', 'medicine', 'doctor', 'hospital', 'dawai', 'pharmacy'],
    'education': ['education', 'school', 'fee', 'tuition', 'books', 'college', 'university'],
    'shopping': ['shopping', 'clothes', 'kapre', 'shoes', 'electronics'],
    'rent': ['rent', 'kiraya makan', 'house rent'],
    'family': ['family', 'kids', 'children', 'ghar'],
    'charity': ['charity', 'zakat', 'sadqa', 'sadaqah', 'donation', 'khairat'],
    'entertainment': ['entertainment', 'movie', 'cinema', 'game', 'netflix', 'outing'],
  };
  const income = {
    'salary': ['salary', 'tankhwah', 'pay', 'wage'],
    'business': ['business', 'profit', 'sale', 'karobar'],
    'gift': ['gift', 'eidi', 'tohfa'],
  };
  for (final e in (kind == 'income' ? income : expense).entries) {
    if (e.value.any(x.contains)) return e.key;
  }
  return kind == 'income' ? 'other_income' : 'other_expense';
}
