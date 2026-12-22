/// Turns Urdu (۰-۹), Arabic (٠-٩) and Hindi (०-९) digits into 0-9, so a number
/// typed on an Urdu keyboard is read like any other. Also reads the Arabic
/// decimal and thousands signs.
String latinDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.write(r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.write(r - 0x06F0);
    } else if (r >= 0x0966 && r <= 0x096F) {
      b.write(r - 0x0966);
    } else if (r == 0x066B) {
      b.write('.');
    } else if (r == 0x066C) {
      b.write(',');
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

/// Whole number from user input, or null.
int? readInt(String s) => int.tryParse(latinDigits(s).trim());

/// Decimal number from user input ("2.5" or "2,5"), or null.
double? readDouble(String s) {
  final v = double.tryParse(latinDigits(s).trim().replaceAll(',', '.'));
  return v == null || !v.isFinite ? null : v;
}
