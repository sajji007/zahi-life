/// Reads the money facts out of a bank or wallet SMS the user pastes or
/// shares. Nothing is read from the phone's inbox: the app never asks for
/// SMS permission. Account and card numbers are dropped, never stored.
class BankSms {
  const BankSms({required this.kind, required this.amountMinor, this.merchant, this.date, this.category, required this.ref});
  final String kind; // expense | income
  final int amountMinor; // in paisa (2 decimals)
  final String? merchant;
  final DateTime? date;
  final String? category; // system category name, e.g. fuel
  final String ref; // fingerprint of the message, to skip it if pasted twice
}

const _out = [
  'debited', 'debit', 'spent', 'paid', 'sent', 'withdrawn', 'withdrawal', 'purchase', 'purchased', 'deducted', 'charged',
  'transferred to', 'payment of', 'bill payment', 'pos', 'atm cash',
];
const _in = ['credited', 'credit of', 'received', 'deposited', 'deposit', 'refund', 'refunded', 'reversed', 'cashback'];

const _merchantCats = <String, String>{
  'shell': 'fuel', 'pso': 'fuel', 'total parco': 'fuel', 'attock': 'fuel', 'byco': 'fuel', 'go petrol': 'fuel', 'petrol': 'fuel',
  'filling station': 'fuel', 'fuel': 'fuel',
  'foodpanda': 'food', 'kfc': 'food', 'mcdonald': 'food', 'pizza': 'food', 'restaurant': 'food', 'cafe': 'food', 'burger': 'food',
  'hardees': 'food', 'bundu khan': 'food', 'savour': 'food',
  'k-electric': 'bills', 'k electric': 'bills', 'lesco': 'bills', 'iesco': 'bills', 'mepco': 'bills', 'fesco': 'bills', 'gepco': 'bills',
  'pesco': 'bills', 'hesco': 'bills', 'sngpl': 'bills', 'ssgc': 'bills', 'ptcl': 'bills', 'wapda': 'bills', 'jazz': 'bills',
  'zong': 'bills', 'telenor': 'bills', 'ufone': 'bills', 'nayatel': 'bills', 'stormfiber': 'bills', 'bill': 'bills',
  'imtiaz': 'groceries', 'carrefour': 'groceries', 'al-fatah': 'groceries', 'al fatah': 'groceries', 'metro': 'groceries',
  'chase up': 'groceries', 'naheed': 'groceries', 'mart': 'groceries', 'store': 'groceries', 'grocery': 'groceries',
  'daraz': 'shopping', 'outfitters': 'shopping', 'khaadi': 'shopping', 'gul ahmed': 'shopping', 'sapphire': 'shopping',
  'j.': 'shopping', 'bata': 'shopping', 'servis': 'shopping', 'amazon': 'shopping', 'aliexpress': 'shopping',
  'pharmacy': 'health', 'hospital': 'health', 'clinic': 'health', 'chughtai': 'health', 'lab': 'health', 'dawakhana': 'health',
  'careem': 'transport', 'uber': 'transport', 'indrive': 'transport', 'bykea': 'transport', 'yango': 'transport', 'pia': 'transport',
  'airblue': 'transport', 'serene': 'transport', 'daewoo': 'transport', 'faisal movers': 'transport',
  'school': 'education', 'college': 'education', 'university': 'education', 'academy': 'education',
  'netflix': 'entertainment', 'spotify': 'entertainment', 'youtube': 'entertainment', 'cinema': 'entertainment',
  'edhi': 'charity', 'shaukat khanum': 'charity', 'akhuwat': 'charity', 'saylani': 'charity',
};

const _months = {'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12};

int _fnv(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

DateTime? _date(String t) {
  int year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);
  DateTime? ok(int y, int m, int d) => (m >= 1 && m <= 12 && d >= 1 && d <= 31 && y >= 2000 && y <= 2100) ? DateTime(y, m, d) : null;
  var m = RegExp(r'\b(\d{1,2})[-/ ]([A-Za-z]{3})[A-Za-z]*[-/ ,]+(\d{2,4})\b').firstMatch(t);
  if (m != null) {
    final mon = _months[m.group(2)!.toLowerCase()];
    if (mon != null) return ok(year(m.group(3)!), mon, int.parse(m.group(1)!));
  }
  m = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b').firstMatch(t);
  if (m != null) return ok(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  m = RegExp(r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b').firstMatch(t);
  if (m != null) return ok(year(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!)); // Pakistan: day first
  return null;
}

String? _cleanMerchant(String? raw) {
  if (raw == null) return null;
  var s = raw
      .replaceAll(RegExp(r'\b\d{4,}\b'), '') // account, card, phone and reference numbers
      .replaceAll(RegExp(r'\*+\w*'), '')
      .replaceAll(RegExp(r'\b(your|a/?c|acct?|account|card|ending|wallet|mobile)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  s = s.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9.)]+$'), '').trim();
  if (s.length < 2) return null;
  return s.length > 40 ? s.substring(0, 40).trim() : s;
}

/// Parses one SMS. Returns null when it holds no clear amount, or when it
/// does not say whether money went out or came in (OTP texts, promotions,
/// balance-only messages).
BankSms? parseBankSms(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  final lower = t.toLowerCase();
  if (RegExp(r'\b(otp|one[- ]time|verification code|pin)\b').hasMatch(lower) && !RegExp(r'\b(debited|credited)\b').hasMatch(lower)) {
    return null;
  }
  final amt = RegExp(r'(?:pkr|rs\.?|rupees)\s*:?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false).firstMatch(t) ??
      RegExp(r'([\d,]+(?:\.\d{1,2})?)\s*(?:pkr|rs\b)', caseSensitive: false).firstMatch(t);
  if (amt == null) return null;
  final value = double.tryParse(amt.group(1)!.replaceAll(',', ''));
  if (value == null || value <= 0 || value > 1e10) return null;

  int firstAt(List<String> words) {
    var best = -1;
    for (final w in words) {
      final i = RegExp('\\b${RegExp.escape(w)}\\b').firstMatch(lower)?.start ?? -1;
      if (i >= 0 && (best < 0 || i < best)) best = i;
    }
    return best;
  }

  final o = firstAt(_out), i = firstAt(_in);
  if (o < 0 && i < 0) return null;
  final kind = (i >= 0 && (o < 0 || i < o)) ? 'income' : 'expense';

  final stop = r'(?=\s+(?:on|dated|via|ref|tid|trx|txn|from your|avl|available|bal|balance|at\s+\d|successfully|successful|is|has|was|done)\b|[.;,]|$)';
  final merchantMatch = (kind == 'expense'
          ? RegExp('\\b(?:at|to|for|towards)\\s+(.+?)$stop', caseSensitive: false)
          : RegExp('\\b(?:from|by)\\s+(.+?)$stop', caseSensitive: false))
      .firstMatch(t);
  final merchant = _cleanMerchant(merchantMatch?.group(1));

  String? category;
  if (kind == 'expense') {
    final hay = lower;
    var len = 0;
    _merchantCats.forEach((k, v) {
      if (k.length > len && hay.contains(k)) {
        category = v;
        len = k.length;
      }
    });
  }

  return BankSms(
    kind: kind,
    amountMinor: (value * 100).round(),
    merchant: merchant,
    date: _date(t),
    category: category,
    ref: _fnv(lower).toRadixString(16),
  );
}

/// Splits pasted text into separate messages (blank lines between them).
List<String> splitMessages(String text) =>
    [for (final p in text.split(RegExp(r'\n\s*\n'))) if (p.trim().isNotEmpty) p.trim()];
