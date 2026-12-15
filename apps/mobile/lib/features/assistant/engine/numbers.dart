/// Parses amounts written with digits or number words (English / Roman Urdu).
class NumberWords {
  const NumberWords._();

  static const _units = {
    'zero': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9,
    'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
    'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50,
    'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
    'ek': 1, 'do': 2, 'teen': 3, 'char': 4, 'chaar': 4, 'paanch': 5, 'panch': 5, 'chay': 6, 'chhe': 6, 'che': 6,
    'saat': 7, 'aath': 8, 'nau': 9, 'das': 10, 'gyarah': 11, 'barah': 12, 'pandrah': 15, 'bees': 20, 'pachees': 25,
    'tees': 30, 'chalees': 40, 'pachas': 50, 'saath': 60, 'sattar': 70, 'assi': 80, 'nabbay': 90,
    'dhai': 2.5, 'dedh': 1.5, 'derh': 1.5,
  };
  static const _multipliers = {
    'hundred': 100, 'sau': 100, 'thousand': 1000, 'hazar': 1000, 'k': 1000, 'lakh': 100000, 'lac': 100000,
    'million': 1000000, 'crore': 10000000, 'karor': 10000000,
  };

  static bool isNumberWord(String t) => _units.containsKey(t) || _multipliers.containsKey(t);

  /// Finds the first amount in [tokens]. Returns (value, startIndex, endIndex).
  static (double, int, int)? findAmount(List<String> tokens,
      {Set<int> skip = const {}, Set<String> currencyWords = const {}}) {
    for (var i = 0; i < tokens.length; i++) {
      if (skip.contains(i)) continue;
      final t = tokens[i];
      final digit = RegExp(r'^(\d+(?:\.\d+)?)(k|hazar)?$').firstMatch(t);
      if (digit != null || _units.containsKey(t)) {
        double total = 0;
        double current = digit != null ? double.parse(digit.group(1)!) : _units[t]!.toDouble();
        if (digit?.group(2) != null) current *= 1000;
        var j = i + 1;
        while (j < tokens.length) {
          final n = tokens[j];
          if (_multipliers.containsKey(n)) {
            final m = _multipliers[n]!;
            if (m >= 1000) {
              total += current * m;
              current = 0;
            } else {
              current = (current == 0 ? 1.0 : current) * m;
            }
            j++;
          } else if (_units.containsKey(n) && n != 'do' || RegExp(r'^\d+$').hasMatch(n) && j > i + 1 && current == 0) {
            // "paanch hazar paanch sau" style continuation
            current += (_units[n] ?? double.parse(n)).toDouble();
            j++;
          } else {
            break;
          }
        }
        final value = total + current;
        // A lone number word ("do", "ek") only counts as money when a currency
        // word follows, because these are also ordinary words.
        final lone = digit == null && j == i + 1;
        if (lone && !(j < tokens.length && currencyWords.contains(tokens[j]))) continue;
        if (value > 0) return (value, i, j - 1);
      }
    }
    return null;
  }
}
