/// Reads one typed or spoken shopping line: "2 kg sugar", "cheeni 2 kilo",
/// "aadha kilo gosht", "۲ کلو چینی", "12 eggs". Pure logic, no database.
class ShoppingLine {
  const ShoppingLine(this.name, {this.quantity = 1, this.unit});
  final String name;
  final double quantity;
  final String? unit;

  @override
  bool operator ==(Object other) =>
      other is ShoppingLine && other.name == name && other.quantity == quantity && other.unit == unit;
  @override
  int get hashCode => Object.hash(name, quantity, unit);
  @override
  String toString() => 'ShoppingLine($name, $quantity, $unit)';
}

const _units = <String, String>{
  'kg': 'kg', 'kgs': 'kg', 'kilo': 'kg', 'kilos': 'kg', 'کلو': 'kg', 'किलो': 'kg',
  'g': 'g', 'gm': 'g', 'gms': 'g', 'gram': 'g', 'grams': 'g', 'گرام': 'g', 'ग्राम': 'g',
  'l': 'L', 'ltr': 'L', 'liter': 'L', 'litre': 'L', 'liters': 'L', 'litres': 'L', 'لیٹر': 'L', 'लीटर': 'L',
  'ml': 'ml',
  'dozen': 'dozen', 'dozens': 'dozen', 'darjan': 'dozen', 'درجن': 'dozen', 'दर्जन': 'dozen',
  'packet': 'packet', 'packets': 'packet', 'pack': 'packet', 'packs': 'packet', 'pkt': 'packet', 'پیکٹ': 'packet', 'पैकेट': 'packet',
  'bottle': 'bottle', 'bottles': 'bottle', 'botal': 'bottle', 'بوتل': 'bottle', 'बोतल': 'bottle',
  'box': 'box', 'boxes': 'box', 'dabba': 'box', 'ڈبہ': 'box', 'ڈبے': 'box',
  'pcs': 'pcs', 'pc': 'pcs', 'piece': 'pcs', 'pieces': 'pcs', 'adad': 'pcs', 'عدد': 'pcs',
};

const _words = <String, double>{
  'aadha': 0.5, 'adha': 0.5, 'aadhi': 0.5, 'half': 0.5, 'آدھا': 0.5, 'آدھی': 0.5, 'आधा': 0.5,
  'dedh': 1.5, 'derh': 1.5, 'ڈیڑھ': 1.5, 'डेढ़': 1.5,
  'dhai': 2.5, 'ڈھائی': 2.5, 'ढाई': 2.5,
  'ek': 1, 'one': 1, 'ایک': 1, 'एक': 1, 'do': 2, 'two': 2, 'دو': 2, 'दो': 2, 'teen': 3, 'three': 3, 'تین': 3, 'तीन': 3,
  'char': 4, 'chaar': 4, 'four': 4, 'چار': 4, 'चार': 4, 'paanch': 5, 'panch': 5, 'five': 5, 'پانچ': 5, 'पांच': 5, 'पाँच': 5,
  'chay': 6, 'six': 6, 'چھ': 6, 'das': 10, 'ten': 10, 'دس': 10, 'दस': 10,
};

/// "Pao" is a quarter of a kilo.
const _quarterKilo = {'pao', 'paao', 'paav', 'پاؤ', 'पाव'};

String _latinDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.write(r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.write(r - 0x06F0);
    } else if (r >= 0x0966 && r <= 0x096F) {
      b.write(r - 0x0966);
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

double? _number(String t) {
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(t);
  if (frac != null) {
    final d = int.parse(frac.group(2)!);
    return d == 0 ? null : int.parse(frac.group(1)!) / d;
  }
  return double.tryParse(t);
}

/// (quantity, unit, tokens used) read at the start of [t], or null.
(double, String?, int)? _amountAt(List<String> t, int i, {required bool wordsNeedUnit}) {
  if (i >= t.length) return null;
  final w = t[i].toLowerCase();
  final next = i + 1 < t.length ? t[i + 1].toLowerCase() : '';
  if (_quarterKilo.contains(w)) return (0.25, 'kg', 1);
  final glued = RegExp(r'^(\d+(?:\.\d+)?)([^\d./]+)$').firstMatch(w);
  if (glued != null) {
    final u = _units[glued.group(2)!];
    return u == null ? null : (double.parse(glued.group(1)!), u, 1);
  }
  final n = _number(w);
  if (n != null) {
    if (n <= 0) return null;
    final u = _units[next];
    return (n, u, u == null ? 1 : 2);
  }
  final word = _words[w];
  if (word != null) {
    if (_quarterKilo.contains(next)) return (word * 0.25, 'kg', 2);
    final u = _units[next];
    if (u == null && wordsNeedUnit) return null;
    return (word, u, u == null ? 1 : 2);
  }
  return null;
}

ShoppingLine parseShoppingLine(String input) {
  final text = _latinDigits(input).trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return const ShoppingLine('');
  final t = text.split(' ');
  // Amount first: "2 kg sugar". A number word without a unit ("do ande") is
  // left as part of the name unless a unit follows, so names are never eaten.
  final head = _amountAt(t, 0, wordsNeedUnit: true);
  if (head != null && head.$3 < t.length) {
    return ShoppingLine(t.sublist(head.$3).join(' '), quantity: head.$1, unit: head.$2);
  }
  // Amount last: "sugar 2 kg". Only with a unit, so "7up 2" stays a name.
  for (final len in const [2, 1]) {
    final i = t.length - len;
    if (i < 1) continue;
    final tail = _amountAt(t, i, wordsNeedUnit: true);
    if (tail != null && tail.$2 != null && tail.$3 == len) {
      return ShoppingLine(t.sublist(0, i).join(' '), quantity: tail.$1, unit: tail.$2);
    }
  }
  return ShoppingLine(text);
}

/// Splits "doodh, 2 kg cheeni، anday" into separate lines.
List<ShoppingLine> parseShoppingText(String input) => [
      for (final part in input.split(RegExp(r'[,،\n]')))
        if (part.trim().isNotEmpty) parseShoppingLine(part),
    ];
