import 'dart:math' as math;

/// Pure calculation helpers for the Tools module. No I/O, fully unit-tested.
class Calc {
  const Calc._();

  /// Monthly instalment for a loan. A 0% rate divides the principal evenly.
  static double emi(double principal, double annualRatePct, int months) {
    if (principal <= 0 || months <= 0 || annualRatePct < 0) throw ArgumentError('invalid loan');
    final r = annualRatePct / 12 / 100;
    if (r == 0) return principal / months;
    final f = math.pow(1 + r, months);
    return principal * r * f / (f - 1);
  }

  static double percentOf(double pct, double value) => value * pct / 100;

  /// Percent change from [from] to [to]; null when [from] is zero.
  static double? percentChange(double from, double to) => from == 0 ? null : (to - from) / from.abs() * 100;

  static ({double saved, double finalPrice}) discount(double price, double pct) {
    if (price < 0 || pct < 0 || pct > 100) throw ArgumentError('invalid discount');
    final saved = price * pct / 100;
    return (saved: saved, finalPrice: price - saved);
  }

  static ({double tip, double total, double perPerson}) splitBill(double amount, int people, {double tipPct = 0}) {
    if (amount < 0 || people < 1 || tipPct < 0) throw ArgumentError('invalid bill');
    final tip = amount * tipPct / 100;
    final total = amount + tip;
    return (tip: tip, total: total, perPerson: total / people);
  }

  /// Body mass index for adults. Not a diagnosis.
  static double bmi(double weightKg, double heightCm) {
    if (weightKg <= 0 || heightCm <= 0) throw ArgumentError('invalid body values');
    final m = heightCm / 100;
    return weightKg / (m * m);
  }

  /// WHO adult ranges, used only as a label.
  static String bmiCategory(double bmi) => switch (bmi) {
        < 18.5 => 'Below the usual range',
        < 25 => 'Within the usual range',
        < 30 => 'Above the usual range',
        _ => 'Well above the usual range',
      };

  /// Age in whole years, months and days on [on].
  static ({int years, int months, int days}) age(DateTime birth, DateTime on) {
    final b = DateTime(birth.year, birth.month, birth.day);
    final t = DateTime(on.year, on.month, on.day);
    if (t.isBefore(b)) throw ArgumentError('date of birth is in the future');
    var years = t.year - b.year;
    var months = t.month - b.month;
    var days = t.day - b.day;
    if (days < 0) {
      months -= 1;
      days += DateTime(t.year, t.month, 0).day; // days in the previous month
    }
    if (months < 0) {
      years -= 1;
      months += 12;
    }
    return (years: years, months: months, days: days);
  }

  static int daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// Zakat at 2.5% of net zakatable wealth when it reaches the nisab the user
  /// enters. Returns 0 below the nisab.
  static double zakat({required double assets, double liabilities = 0, required double nisab}) {
    if (assets < 0 || liabilities < 0 || nisab < 0) throw ArgumentError('invalid amounts');
    final net = assets - liabilities;
    if (net <= 0 || net < nisab) return 0;
    return net * 0.025;
  }
}

class UnitDef {
  const UnitDef(this.key, this.label, this.toBase, [this.fromBase]);
  final String key;
  final String label; // English, translated in the UI
  /// Factor to the base unit, or a function for non-linear units.
  final double toBase;
  final double Function(double)? fromBase;
}

class UnitCategory {
  const UnitCategory(this.key, this.label, this.units);
  final String key;
  final String label;
  final List<UnitDef> units;
}

class Units {
  const Units._();

  static const categories = <UnitCategory>[
    UnitCategory('length', 'Length', [
      UnitDef('mm', 'Millimetre', 0.001),
      UnitDef('cm', 'Centimetre', 0.01),
      UnitDef('m', 'Metre', 1),
      UnitDef('km', 'Kilometre', 1000),
      UnitDef('in', 'Inch', 0.0254),
      UnitDef('ft', 'Foot', 0.3048),
      UnitDef('yd', 'Yard', 0.9144),
      UnitDef('mi', 'Mile', 1609.344),
    ]),
    UnitCategory('weight', 'Weight', [
      UnitDef('g', 'Gram', 0.001),
      UnitDef('kg', 'Kilogram', 1),
      UnitDef('tola', 'Tola', 0.01166382),
      UnitDef('maund', 'Maund (40 kg)', 40),
      UnitDef('lb', 'Pound', 0.45359237),
      UnitDef('oz', 'Ounce', 0.028349523125),
    ]),
    UnitCategory('volume', 'Volume', [
      UnitDef('ml', 'Millilitre', 0.001),
      UnitDef('l', 'Litre', 1),
      UnitDef('gal', 'Gallon (US)', 3.785411784),
      UnitDef('cup', 'Cup (US)', 0.2365882365),
    ]),
    UnitCategory('area', 'Area', [
      UnitDef('sqft', 'Square foot', 0.09290304),
      UnitDef('sqm', 'Square metre', 1),
      UnitDef('marla', 'Marla (225 sq ft)', 20.9031),
      UnitDef('kanal', 'Kanal (20 marla)', 418.0627),
      UnitDef('acre', 'Acre', 4046.8564224),
      UnitDef('ha', 'Hectare', 10000),
    ]),
    UnitCategory('temperature', 'Temperature', [
      UnitDef('c', 'Celsius', 1),
      UnitDef('f', 'Fahrenheit', 1),
      UnitDef('k', 'Kelvin', 1),
    ]),
    UnitCategory('speed', 'Speed', [
      UnitDef('kmh', 'km per hour', 1 / 3.6),
      UnitDef('ms', 'Metres per second', 1),
      UnitDef('mph', 'Miles per hour', 0.44704),
    ]),
  ];

  static UnitCategory byKey(String key) => categories.firstWhere((c) => c.key == key);

  static double convert(String category, String from, String to, double value) {
    if (category == 'temperature') {
      final c = switch (from) {
        'c' => value,
        'f' => (value - 32) * 5 / 9,
        'k' => value - 273.15,
        _ => throw ArgumentError.value(from, 'from'),
      };
      return switch (to) {
        'c' => c,
        'f' => c * 9 / 5 + 32,
        'k' => c + 273.15,
        _ => throw ArgumentError.value(to, 'to'),
      };
    }
    final cat = byKey(category);
    final f = cat.units.firstWhere((u) => u.key == from);
    final t = cat.units.firstWhere((u) => u.key == to);
    return value * f.toBase / t.toBase;
  }
}

/// Evaluates + - × ÷ with precedence and parentheses. Returns null on bad input.
double? evaluateExpression(String input) {
  final src = input.replaceAll('×', '*').replaceAll('÷', '/').replaceAll(',', '').replaceAll(' ', '');
  if (src.isEmpty) return null;
  var i = 0;
  late final double? Function() expr;
  double? number() {
    final start = i;
    while (i < src.length && (RegExp(r'[0-9.]').hasMatch(src[i]))) {
      i++;
    }
    if (start == i) return null;
    return double.tryParse(src.substring(start, i));
  }

  double? factor() {
    if (i < src.length && src[i] == '-') {
      i++;
      final v = factor();
      return v == null ? null : -v;
    }
    if (i < src.length && src[i] == '(') {
      i++;
      final v = expr();
      if (i >= src.length || src[i] != ')') return null;
      i++;
      return v;
    }
    final n = number();
    if (n != null && i < src.length && src[i] == '%') {
      i++;
      return n / 100;
    }
    return n;
  }

  double? term() {
    var v = factor();
    while (v != null && i < src.length && (src[i] == '*' || src[i] == '/')) {
      final op = src[i++];
      final r = factor();
      if (r == null) return null;
      if (op == '/' && r == 0) return null;
      v = op == '*' ? v * r : v / r;
    }
    return v;
  }

  expr = () {
    var v = term();
    while (v != null && i < src.length && (src[i] == '+' || src[i] == '-')) {
      final op = src[i++];
      final r = term();
      if (r == null) return null;
      v = op == '+' ? v + r : v - r;
    }
    return v;
  };
  final result = expr();
  if (i != src.length || result == null || result.isNaN || result.isInfinite) return null;
  return result;
}
