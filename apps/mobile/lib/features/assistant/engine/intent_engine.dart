import '../../../core/dates.dart';
import 'intent.dart';
import 'normalizer.dart';
import 'numbers.dart';

/// Offline, rule-based intent engine (the default LocalRuleProvider).
/// Works for English, Roman Urdu, Urdu script, basic Hindi and mixed input.
class IntentEngine {
  IntentEngine({DateTime Function()? clock, this.defaultCurrency = 'PKR'}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final String defaultCurrency;

  static const _currencyWords = {
    'rupay': null, 'dollar': 'USD', 'dollars': 'USD', 'usd': 'USD', r'$': 'USD', 'dirham': 'AED', 'aed': 'AED',
    'riyal': 'SAR', 'sar': 'SAR', 'euro': 'EUR', 'euros': 'EUR', 'eur': 'EUR', 'pound': 'GBP', 'pounds': 'GBP',
    'gbp': 'GBP', 'taka': 'BDT', 'lira': 'TRY',
  };

  static const _categoryWords = {
    'petrol': 'fuel', 'fuel': 'fuel', 'diesel': 'fuel', 'cng': 'fuel', 'gas': 'bills',
    'sabzi': 'groceries', 'grocery': 'groceries', 'groceries': 'groceries', 'doodh': 'groceries', 'ration': 'groceries',
    'fruit': 'groceries', 'phal': 'groceries', 'atta': 'groceries', 'cheeni': 'groceries',
    'khana': 'food', 'food': 'food', 'lunch': 'food', 'dinner': 'food', 'breakfast': 'food', 'nashta': 'food',
    'chai': 'food', 'restaurant': 'food',
    'bijli': 'bills', 'electricity': 'bills', 'internet': 'bills', 'mobile': 'bills', 'load': 'bills', 'bill': 'bills',
    'dawa': 'health', 'medicine': 'health', 'doctor': 'health', 'hospital': 'health', 'pharmacy': 'health',
    'fees': 'education', 'fee': 'education', 'school': 'education', 'books': 'education', 'kitab': 'education',
    'kiraya': 'rent', 'rent': 'rent',
    'sadqa': 'charity', 'zakat': 'charity', 'khairat': 'charity', 'charity': 'charity', 'donation': 'charity',
    'rickshaw': 'transport', 'bus': 'transport', 'taxi': 'transport', 'uber': 'transport', 'careem': 'transport',
    'kapray': 'shopping', 'clothes': 'shopping', 'shoes': 'shopping', 'joote': 'shopping',
    'shopping': 'shopping', 'mart': 'groceries', 'kiryana': 'groceries', 'karyana': 'groceries',
    'saman': 'groceries', 'samaan': 'groceries', 'sauda': 'groceries', 'general': 'groceries',
  };

  /// Words that clearly mean money went out.
  static const _spendWords = {
    'kharch', 'kharcha', 'kharchay', 'kharche', 'spent', 'spend', 'expense', 'paid', 'diye', 'diya', 'lagaye',
    'lagaya', 'lage', 'laga', 'kharida', 'kharidi', 'kharide', 'khareeda', 'khareedi', 'khareede', 'bought',
    'payment', 'pay', 'bhara', 'bhari', 'bhare',
  };

  /// Words that mean money went out only when an amount is also said
  /// ("6250 ki shopping ki", "500 ka petrol liya").
  static const _softSpendWords = {'shopping', 'liya', 'liye', 'li', 'lia', 'kiya', 'kiye', 'ki'};

  static const _placeWords = {
    'ghar': 'home', 'home': 'home', 'house': 'home', 'office': 'office', 'daftar': 'office', 'work': 'office',
    'school': 'school', 'college': 'school', 'university': 'school', 'bazar': 'market', 'store': 'market',
    'shop': 'market', 'dukaan': 'market', 'dukan': 'market', 'mall': 'market', 'supermarket': 'market',
    'hospital': 'hospital', 'clinic': 'hospital', 'pharmacy': 'pharmacy', 'chemist': 'pharmacy', 'medical': 'pharmacy',
  };

  static const _weekdays = {
    'monday': 1, 'peer': 1, 'pir': 1, 'somwar': 1, 'tuesday': 2, 'mangal': 2, 'wednesday': 3, 'budh': 3,
    'thursday': 4, 'jumerat': 4, 'jumeraat': 4, 'friday': 5, 'juma': 5, 'jumma': 5, 'saturday': 6, 'hafta': 6,
    'sunday': 7, 'itwar': 7, 'itwaar': 7,
  };

  static const _months = {
    'january': 1, 'jan': 1, 'february': 2, 'feb': 2, 'march': 3, 'mar': 3, 'april': 4, 'apr': 4, 'may': 5,
    'june': 6, 'jun': 6, 'july': 7, 'jul': 7, 'august': 8, 'aug': 8, 'september': 9, 'sep': 9, 'sept': 9,
    'october': 10, 'oct': 10, 'november': 11, 'nov': 11, 'december': 12, 'dec': 12,
  };

  static const _pastMarkers = {
    'kiye', 'kiya', 'diye', 'diya', 'mile', 'mili', 'mila', 'tha', 'the', 'thi', 'spent', 'paid', 'received',
    'piya', 'piye', 'drank', 'yesterday', 'kharche', 'gaye', 'gaya',
  };

  static const _fillers = {
    'mujhe', 'mujhay', 'hamein', 'mera', 'meri', 'mere', 'my', 'me', 'i', 'to', 'the', 'a', 'an', 'please', 'plz',
    'hai', 'hain', 'ki', 'ka', 'ke', 'ko', 'se', 'par', 'pe', 'mein', 'for', 'of', 'about', 'add', 'save', 'kar',
    'karo', 'do', 'dena', 'dein', 'that', 'it', 'is', 'and', 'aur', 'at', 'on', 'in', 'ne', 'bhi', 'new', 'naya',
    'nayi', 'ek', 'one', 'when', 'jab', 'main', 'mai', 'hum',
  };

  ParsedCommand parse(String text) {
    final now = _clock();
    final norm = Normalizer.normalize(text);
    final tokens = norm.isEmpty ? <String>[] : norm.split(' ');
    if (tokens.isEmpty) {
      return ParsedCommand(intent: Intent.unknown, original: text, normalized: norm);
    }
    final used = <int>{};
    final assumptions = <String>[];
    bool has(String w) => tokens.contains(w);
    bool any(Iterable<String> ws) => ws.any(tokens.contains);
    bool phrase(String p) => ' $norm '.contains(' $p ');

    // ---- recurrence -------------------------------------------------------
    String? recurrence;
    int? periodDefaultHour;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final next = i + 1 < tokens.length ? tokens[i + 1] : '';
      if ((t == 'har' || t == 'every' || t == 'each') && next.isNotEmpty) {
        final r = switch (next) {
          'roz' || 'din' || 'day' || 'raat' || 'subah' || 'shaam' || 'night' || 'morning' || 'evening' => 'daily',
          'hafte' || 'hafta' || 'week' => 'weekly',
          'mahine' || 'month' => 'monthly',
          'saal' || 'year' => 'yearly',
          _ => _weekdays.containsKey(next) ? 'weekday:${_weekdays[next]}' : null,
        };
        if (r != null) {
          recurrence = r;
          used.add(i);
          if (!const {'raat', 'subah', 'shaam', 'night', 'morning', 'evening'}.contains(next)) used.add(i + 1);
        }
      } else if (const {'daily', 'rozana', 'roz'}.contains(t)) {
        recurrence ??= 'daily';
        used.add(i);
      } else if (t == 'weekly') {
        recurrence ??= 'weekly';
        used.add(i);
      } else if (t == 'monthly') {
        recurrence ??= 'monthly';
        used.add(i);
      } else if (t == 'yearly' || t == 'annually') {
        recurrence ??= 'yearly';
        used.add(i);
      }
    }

    // ---- time -------------------------------------------------------------
    int? time;
    var afterTime = false;
    String? period;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (const {'subah', 'morning'}.contains(t)) period = 'am';
      if (const {'dopahar', 'afternoon', 'noon'}.contains(t)) period = 'noon';
      if (const {'shaam', 'evening'}.contains(t)) period = 'evening';
      if (const {'raat', 'night', 'tonight'}.contains(t)) period = 'night';
      if (period != null && const {'subah', 'morning', 'dopahar', 'afternoon', 'shaam', 'evening', 'raat', 'night', 'tonight', 'noon'}.contains(t)) {
        used.add(i);
      }
    }
    for (var i = 0; i < tokens.length && time == null; i++) {
      final m = RegExp(r'^(\d{1,2})(?::(\d{2}))?(am|pm)?$').firstMatch(tokens[i]);
      if (m == null) continue;
      final next = i + 1 < tokens.length ? tokens[i + 1] : '';
      final prev = i > 0 ? tokens[i - 1] : '';
      final suffix = m.group(3) ?? (const {'am', 'pm'}.contains(next) ? next : null);
      final isTime = suffix != null || const {'bajay', "o'clock", 'oclock'}.contains(next) || m.group(2) != null ||
          (prev == 'at' && !const {'rupay'}.contains(next));
      if (!isTime) continue;
      var h = int.parse(m.group(1)!);
      final min = int.tryParse(m.group(2) ?? '0') ?? 0;
      if (h > 23 || min > 59) continue;
      if (suffix == 'pm' && h < 12) h += 12;
      if (suffix == 'am' && h == 12) h = 0;
      if (suffix == null) {
        if ((period == 'evening' || period == 'noon' && h < 7) && h < 12) h += 12;
        if (period == 'night') {
          if (h >= 6 && h < 12) h += 12;
          if (h == 12) h = 0;
        }
      }
      time = h * 60 + min;
      used.add(i);
      if (const {'am', 'pm', 'bajay', "o'clock", 'oclock'}.contains(next)) used.add(i + 1);
      if (prev == 'at') used.add(i - 1);
      if (prev == 'after' || prev == 'baad' || next == 'ke' && i + 2 < tokens.length && tokens[i + 2] == 'baad') {
        afterTime = true;
        if (prev == 'after') used.add(i - 1);
      }
    }
    if (time == null && period != null) {
      periodDefaultHour = switch (period) { 'am' => 9, 'noon' => 13, 'evening' => 18, _ => 21 };
      time = periodDefaultHour * 60;
      assumptions.add('time:${periodDefaultHour.toString().padLeft(2, '0')}:00');
    }
    if (phrase('midnight')) time = 0;

    // ---- date -------------------------------------------------------------
    DateTime? date;
    final today = Dates.startOfDay(now);
    final past = any(_pastMarkers);
    for (var i = 0; i < tokens.length && date == null; i++) {
      final t = tokens[i];
      if (t == 'aaj' || t == 'today' || t == 'tonight') {
        date = today;
      } else if (t == 'tomorrow') {
        date = today.add(const Duration(days: 1));
      } else if (t == 'yesterday') {
        date = today.subtract(const Duration(days: 1));
      } else if (t == 'parson') {
        date = past ? today.subtract(const Duration(days: 2)) : today.add(const Duration(days: 2));
        assumptions.add(past ? 'date:day_before_yesterday' : 'date:day_after_tomorrow');
      } else if (t == 'kal') {
        date = past ? today.subtract(const Duration(days: 1)) : today.add(const Duration(days: 1));
        assumptions.add(past ? 'date:yesterday' : 'date:tomorrow');
      } else if (_weekdays.containsKey(t) && recurrence == null && !(t == 'hafta' && i > 0 && tokens[i - 1] == 'har')) {
        final wd = _weekdays[t]!;
        var diff = (wd - today.weekday) % 7;
        if (diff == 0) diff = 7;
        date = today.add(Duration(days: diff));
      } else {
        final dm = RegExp(r'^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?$').firstMatch(t);
        if (dm != null) {
          final d = int.parse(dm.group(1)!), mo = int.parse(dm.group(2)!);
          var y = dm.group(3) == null ? today.year : int.parse(dm.group(3)!);
          if (y < 100) y += 2000;
          if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) date = DateTime(y, mo, d);
        } else {
          final ord = RegExp(r'^(\d{1,2})(st|nd|rd|th)?$').firstMatch(t);
          final next = i + 1 < tokens.length ? tokens[i + 1] : '';
          if (ord != null && (ord.group(2) != null || next == 'tareekh' || next == 'tarikh' || _months.containsKey(next))) {
            final d = int.parse(ord.group(1)!);
            var mo = _months[next] ?? (i > 0 ? _months[tokens[i - 1]] : null);
            final explicitMonth = mo != null;
            mo ??= today.month;
            var candidate = DateTime(today.year, mo, d);
            if (candidate.isBefore(today) && !past) {
              candidate = explicitMonth ? DateTime(today.year + 1, mo, d) : DateTime(today.year, mo + 1, d);
            }
            if (d >= 1 && d <= 31) {
              date = candidate;
              if (next == 'tareekh' || next == 'tarikh' || _months.containsKey(next)) used.add(i + 1);
              if (i > 0 && _months.containsKey(tokens[i - 1])) used.add(i - 1);
            }
          }
        }
      }
      if (date != null) used.add(i);
    }
    if (phrase('day after tomorrow')) date = today.add(const Duration(days: 2));
    if (phrase('next week') && date == null) date = today.add(const Duration(days: 7));

    // ---- currency & amount -------------------------------------------------
    String? currency;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (_currencyWords.containsKey(t)) {
        currency = _currencyWords[t] ?? _rupeeCurrency();
        used.add(i);
        break;
      }
      if (t.startsWith(r'$')) currency = 'USD';
    }
    final cleanTokens = [for (final t in tokens) t.startsWith(r'$') ? t.substring(1) : t];
    final amt = NumberWords.findAmount(cleanTokens, skip: used, currencyWords: _currencyWords.keys.toSet());
    double? amount;
    if (amt != null) {
      amount = amt.$1;
      for (var i = amt.$2; i <= amt.$3; i++) {
        used.add(i);
      }
    }

    // ---- intent -----------------------------------------------------------
    final reminderWords = any(['yaad', 'remind', 'reminder', 'alarm', 'yaaddihani']);
    final medWords = any(['dawa', 'medicine', 'medicines', 'tablet', 'tablets', 'goli', 'pill', 'pills', 'capsule', 'syrup', 'injection']);
    final reachWords = any(['pohanch', 'reach', 'arrive', 'arriving', 'leave', 'leaving', 'nikal', 'nikloon', 'nikalte', 'exit', 'get']) &&
        (has('pohanch') || has('reach') || has('arrive') || has('arriving') || has('leave') || has('leaving') || has('nikal') || has('nikalte') || has('nikloon') || has('exit') || phrase('get to'));
    final placeIdx = tokens.indexWhere(_placeWords.containsKey);
    final shoppingVerb = any(['leni', 'lena', 'lene', 'lane', 'lana', 'khareedna', 'kharidna', 'khareedni', 'buy', 'purchase']) || phrase('shopping list');
    final drinkWords = any(['piya', 'piye', 'pi', 'drank', 'drink', 'drunk', 'glass', 'glasses', 'ml']);
    final debtReceivable = (has('se') && any(['lene', 'lena', 'leni']) && amount != null) || phrase('owes me') || has('lent') ||
        phrase('udhaar diya') || phrase('qarz diya');
    final debtPayable = (has('ko') && any(['dene', 'dena', 'deni']) && amount != null) || phrase('i owe') || has('borrowed') ||
        phrase('udhaar liya') || phrase('qarz liya');

    Intent intent;
    var confidence = 0.9;
    if (any(['search', 'find', 'dhoondo', 'dhundo', 'talash', 'khojo']) || phrase('show me')) {
      intent = Intent.searchRecords;
    } else if (reachWords && placeIdx >= 0 && (reminderWords || any(['show', 'dikhana', 'dikhao', 'batana']))) {
      intent = Intent.createLocationReminder;
    } else if (medWords && (reminderWords || recurrence != null || time != null) && !shoppingVerb) {
      intent = Intent.addMedicationReminder;
    } else if (has('bill') && !reminderWords && !any(['kharch', 'spent', 'paid'])) {
      intent = Intent.addBill;
    } else if (debtReceivable || debtPayable) {
      intent = Intent.addDebt;
    } else if ((phrase('save for') || phrase('saving goal') || phrase('savings goal') || has('bachat') || phrase('jama karna')) && !reminderWords) {
      intent = Intent.addSavingsGoal;
    } else if ((has('pani') || has('water')) && drinkWords && !shoppingVerb) {
      intent = Intent.recordWater;
    } else if (any(['weight', 'wazan', 'weigh'])) {
      intent = Intent.recordWeight;
    } else if (any(['mili', 'mile', 'mila', 'received', 'income', 'salary', 'tankhwah', 'kamaye', 'earned', 'kamai']) || phrase('got paid')) {
      intent = Intent.addIncome;
    } else if ((any(_spendWords) || (amount != null && any(_softSpendWords) && !shoppingVerb)) && !reminderWords) {
      intent = Intent.addExpense;
    } else if (reminderWords) {
      intent = Intent.addReminder;
    } else if (shoppingVerb) {
      intent = Intent.addShoppingItem;
    } else if (any(['note', 'notes', 'likh', 'likho', 'diary']) || phrase('write down')) {
      intent = Intent.addNote;
    } else if (any(['task', 'todo', 'to-do', 'kaam', 'karna']) ) {
      intent = Intent.addTask;
    } else if (amount != null && tokens.any(_categoryWords.containsKey)) {
      intent = Intent.addExpense;
      confidence = 0.6;
    } else if (amount != null) {
      // An amount with nothing else recognised is most often money spent.
      // The preview lets the person change it before anything is saved.
      intent = Intent.addExpense;
      confidence = 0.5;
      assumptions.add('kind:expense_guess');
    } else {
      intent = Intent.unknown;
      confidence = 0;
    }

    // ---- entities per intent -------------------------------------------------
    final missing = <String>[];
    String? category;
    String? person;
    String? placeKind;
    String? transition;
    String? description;
    DebtDirection? direction;
    double? quantity;
    var items = <String>[];

    String rest({Set<String> extraStop = const {}}) {
      final out = <String>[];
      for (var i = 0; i < tokens.length; i++) {
        if (used.contains(i)) continue;
        final t = tokens[i];
        if (extraStop.contains(t)) continue;
        out.add(t);
      }
      while (out.isNotEmpty && _fillers.contains(out.first)) {
        out.removeAt(0);
      }
      while (out.isNotEmpty && _fillers.contains(out.last)) {
        out.removeLast();
      }
      return out.join(' ');
    }

    switch (intent) {
      case Intent.addExpense:
      case Intent.addIncome:
        final catTok = tokens.firstWhere(_categoryWords.containsKey, orElse: () => '');
        if (intent == Intent.addExpense) {
          category = catTok.isEmpty ? null : _categoryWords[catTok];
        } else {
          category = any(['salary', 'tankhwah']) ? 'salary' : null;
        }
        description = rest(extraStop: {
          ..._spendWords, 'kiye', 'kiya', 'liya', 'liye', 'lia', 'mili', 'mile',
          'mila', 'received', 'income', 'kamaye', 'earned', 'kamai', 'on', 'par', 'pe', 'for',
          'hai', 'hain', 'ki', 'ka', 'ke', 'isko', 'isay', 'ise', 'add', 'kar', 'karo', 'do', 'dein', 'likho', 'likh',
        });
        if (amount == null) missing.add('amount');
        date ??= today;
      case Intent.addDebt:
        direction = debtReceivable ? DebtDirection.receivable : DebtDirection.payable;
        final anchor = tokens.indexOf(direction == DebtDirection.receivable ? 'se' : 'ko');
        if (anchor > 0 && !used.contains(anchor - 1)) {
          person = _titleCase(tokens[anchor - 1]);
        } else {
          final m = RegExp(r'(?:owes me|i owe|lent|borrowed from|to|from)\s+([a-z]+)').firstMatch(norm);
          if (m != null && !_fillers.contains(m.group(1))) person = _titleCase(m.group(1)!);
        }
        if (person == null) missing.add('person');
        if (amount == null) missing.add('amount');
      case Intent.addReminder:
      case Intent.addMedicationReminder:
        description = rest(extraStop: {
          'yaad', 'dilana', 'dila', 'dilao', 'remind', 'reminder', 'alarm', 'set', 'karwana', 'karwa', 'dena', 'bajay',
        });
        if (intent == Intent.addMedicationReminder && (description.isEmpty)) description = 'dawa';
        if (time == null) missing.add('time');
        if (description.isEmpty) missing.add('description');
      case Intent.createLocationReminder:
        placeKind = _placeWords[tokens[placeIdx]];
        used.add(placeIdx);
        transition = any(['leave', 'leaving', 'nikal', 'nikalte', 'nikloon', 'exit']) ? 'exit' : 'enter';
        description = rest(extraStop: {
          'pohanch', 'reach', 'arrive', 'arriving', 'leave', 'leaving', 'nikal', 'nikalte', 'nikloon', 'exit', 'get',
          'kar', 'yaad', 'dilana', 'dila', 'remind', 'reminder', 'show', 'dikhana', 'dikhao', 'batana', 'after', 'baad',
          'jab', 'when', 'mein', 'main',
        });
        if (description.isEmpty && has('shopping')) description = 'shopping';
        if (description.isEmpty) missing.add('description');
      case Intent.addShoppingItem:
        final normFor = norm.replaceAllMapped(RegExp(r'(\S+) ke liye'), (m) => '');
        final chunkSource = normFor.split(' ').where((t) => t.isNotEmpty).toList();
        final stop = {'leni', 'lena', 'lene', 'lane', 'lana', 'khareedna', 'kharidna', 'khareedni', 'buy', 'purchase', 'hai', 'hain', 'to', 'add', 'shopping', 'list', 'mujhe', 'need', 'i', 'please', 'kal', 'aaj', 'subah', 'shaam', 'raat', 'tomorrow', 'today', 'my', 'the', 'in'};
        final chunk = <String>[];
        void flush() {
          while (chunk.isNotEmpty && (stop.contains(chunk.first) || _fillers.contains(chunk.first))) {
            chunk.removeAt(0);
          }
          while (chunk.isNotEmpty && (stop.contains(chunk.last) || _fillers.contains(chunk.last))) {
            chunk.removeLast();
          }
          if (chunk.isNotEmpty) items.add(chunk.join(' '));
          chunk.clear();
        }
        for (final t in chunkSource) {
          if (t == 'aur' || t == 'and' || t == '&') {
            flush();
          } else {
            chunk.add(t);
          }
        }
        flush();
        items = items.where((e) => e.isNotEmpty).toList();
        if (items.isEmpty) missing.add('items');
      case Intent.addTask:
      case Intent.addNote:
        description = rest(extraStop: {'task', 'todo', 'to-do', 'note', 'notes', 'likh', 'likho', 'lo', 'write', 'down', 'diary', 'karna', 'kaam', 'create'});
        if (description.isEmpty) missing.add('description');
      case Intent.addBill:
        final idx = tokens.indexOf('bill');
        final nameParts = <String>[];
        for (var i = idx - 1; i >= 0 && !used.contains(i) && !_fillers.contains(tokens[i]); i--) {
          nameParts.insert(0, tokens[i]);
        }
        final base = nameParts.isEmpty ? '' : nameParts.join(' ');
        description = base.isEmpty ? 'bill' : (base == 'bijli' ? 'electricity bill' : '$base bill');
        category = 'bills';
        if (amount == null) missing.add('amount');
        if (date == null) missing.add('dueDate');
      case Intent.addSavingsGoal:
        description = rest(extraStop: {'save', 'saving', 'savings', 'goal', 'bachat', 'jama', 'karna', 'liye', 'want'});
        if (amount == null) missing.add('amount');
        if (description.isEmpty) missing.add('description');
      case Intent.recordWater:
        quantity = _waterMl(cleanTokens, assumptions);
        if (quantity == null) missing.add('amount');
        amount = null;
      case Intent.recordWeight:
        quantity = _weightKg(cleanTokens);
        if (quantity == null) missing.add('amount');
        amount = null;
      case Intent.searchRecords:
        description = rest(extraStop: {'search', 'find', 'dhoondo', 'dhundo', 'talash', 'khojo', 'show', 'me', 'karo'});
        if (description.isEmpty) missing.add('query');
      case Intent.unknown:
        break;
    }

    if (amount != null && currency == null && intent != Intent.recordWater && intent != Intent.recordWeight) {
      currency = defaultCurrency;
      assumptions.add('currency:$defaultCurrency');
    }

    return ParsedCommand(
      intent: intent,
      original: text,
      normalized: norm,
      confidence: missing.isEmpty ? confidence : confidence * 0.7,
      amount: amount,
      currency: amount == null ? null : currency,
      category: category,
      person: person,
      date: date,
      time: time,
      recurrence: recurrence,
      placeKind: placeKind,
      placeTransition: transition,
      items: items,
      description: description,
      debtDirection: direction,
      quantity: quantity,
      afterTime: afterTime,
      showShoppingList: intent == Intent.createLocationReminder && phrase('shopping list'),
      missing: missing,
      assumptions: assumptions,
    );
  }

  String _rupeeCurrency() => const {'PKR', 'INR', 'NPR', 'LKR'}.contains(defaultCurrency) ? defaultCurrency : 'PKR';

  static String _titleCase(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static double? _waterMl(List<String> t, List<String> assumptions) {
    for (var i = 0; i < t.length; i++) {
      final m = RegExp(r'^(\d+(?:\.\d+)?)(ml|l|liter|litre)?$').firstMatch(t[i]);
      double? n = m == null ? null : double.parse(m.group(1)!);
      if (n == null && NumberWords.isNumberWord(t[i])) {
        n = NumberWords.findAmount([t[i]], currencyWords: {t[i]})?.$1;
      }
      if (n == null) continue;
      final unit = m?.group(2) ?? (i + 1 < t.length ? t[i + 1] : '');
      if (unit == 'ml') return n;
      if (const {'l', 'liter', 'litre', 'liters', 'litres'}.contains(unit)) return n * 1000;
      if (const {'glass', 'glasses', 'gilaas', 'cup', 'cups'}.contains(unit)) {
        assumptions.add('glass:250ml');
        return n * 250;
      }
    }
    return null;
  }

  static double? _weightKg(List<String> t) {
    for (var i = 0; i < t.length; i++) {
      final m = RegExp(r'^(\d+(?:\.\d+)?)(kg|lbs?)?$').firstMatch(t[i]);
      if (m == null) continue;
      final v = double.parse(m.group(1)!);
      final unit = m.group(2) ?? (i + 1 < t.length ? t[i + 1] : '');
      if (unit.startsWith('lb') || unit == 'pound' || unit == 'pounds') return double.parse((v * 0.45359237).toStringAsFixed(1));
      if (v > 0 && v < 700) return v;
    }
    return null;
  }
}
