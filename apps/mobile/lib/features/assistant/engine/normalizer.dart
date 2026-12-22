/// Text normalisation for the offline intent engine. Converts Urdu (Nastaliq),
/// Hindi (Devanagari) and Roman Urdu spellings into one canonical Roman token
/// stream so the rules only need to know one vocabulary.
class Normalizer {
  const Normalizer._();

  static const _digitMaps = {
    '۰': '0', '۱': '1', '۲': '2', '۳': '3', '۴': '4', '۵': '5', '۶': '6', '۷': '7', '۸': '8', '۹': '9',
    '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4', '٥': '5', '٦': '6', '٧': '7', '٨': '8', '٩': '9',
    '०': '0', '१': '1', '२': '2', '३': '3', '४': '4', '५': '5', '६': '6', '७': '7', '८': '8', '९': '9',
  };

  /// Urdu / Hindi script words → canonical Roman Urdu.
  static const scriptWords = {
    // time words
    'آج': 'aaj', 'کل': 'kal', 'پرسوں': 'parson', 'صبح': 'subah', 'شام': 'shaam', 'رات': 'raat',
    'دوپہر': 'dopahar', 'بجے': 'bajay', 'بجّے': 'bajay', 'ہر': 'har', 'روز': 'roz', 'روزانہ': 'rozana',
    'ہفتے': 'hafte', 'مہینے': 'mahine', 'سال': 'saal',
    // money
    'روپے': 'rupay', 'روپیہ': 'rupay', 'روپئے': 'rupay', 'خرچ': 'kharch', 'کیے': 'kiye', 'کئے': 'kiye', 'کیا': 'kiya',
    'دیے': 'diye', 'دئیے': 'diye', 'ملے': 'mile', 'ملی': 'mili', 'تنخواہ': 'tankhwah', 'بل': 'bill', 'بجلی': 'bijli',
    'لینے': 'lene', 'دینے': 'dene', 'ہیں': 'hain', 'ہے': 'hai', 'سے': 'se', 'کو': 'ko', 'پر': 'par', 'میں': 'mein',
    'ادھار': 'udhaar', 'قرض': 'qarz', 'بچت': 'bachat',
    // numbers
    'ایک': 'ek', 'دو': 'do', 'تین': 'teen', 'چار': 'char', 'پانچ': 'paanch', 'چھ': 'chay', 'سات': 'saat',
    'آٹھ': 'aath', 'نو': 'nau', 'دس': 'das', 'بیس': 'bees', 'تیس': 'tees', 'چالیس': 'chalees', 'پچاس': 'pachas',
    'سو': 'sau', 'ہزار': 'hazar', 'لاکھ': 'lakh',
    // items & actions
    'سبزی': 'sabzi', 'دودھ': 'doodh', 'چینی': 'cheeni', 'پانی': 'pani', 'بوتل': 'bottle', 'کی': 'ki', 'کے': 'ke',
    'لیے': 'liye', 'لئے': 'liye', 'گھر': 'ghar', 'لینی': 'leni', 'لینا': 'lena', 'لانا': 'lana', 'خریدنا': 'khareedna',
    'یاد': 'yaad', 'دلانا': 'dilana', 'دلا': 'dila', 'دینا': 'dena', 'دوا': 'dawa', 'دوائی': 'dawai', 'گولی': 'goli',
    'بازار': 'bazar', 'پہنچ': 'pohanch', 'کر': 'kar', 'دفتر': 'office', 'نوٹ': 'note', 'کام': 'kaam', 'کرنا': 'karna',
    'پیا': 'piya', 'پیے': 'piye', 'گلاس': 'glass', 'وزن': 'wazan', 'کلو': 'kg', 'پیٹرول': 'petrol', 'پٹرول': 'petrol',
    'اور': 'aur', 'کھانا': 'khana', 'کرایہ': 'kiraya', 'صدقہ': 'sadqa', 'زکوٰۃ': 'zakat', 'خیرات': 'khairat',
    // Hindi (Devanagari)
    'आज': 'aaj', 'कल': 'kal', 'सुबह': 'subah', 'शाम': 'shaam', 'रात': 'raat', 'बजे': 'bajay', 'हर': 'har',
    'रुपये': 'rupay', 'रुपए': 'rupay', 'खर्च': 'kharch', 'किए': 'kiye', 'याद': 'yaad', 'दिलाना': 'dilana',
    'दवा': 'dawa', 'बिल': 'bill', 'पानी': 'pani', 'दूध': 'doodh', 'चीनी': 'cheeni', 'और': 'aur', 'लेनी': 'leni',
    'है': 'hai', 'हैं': 'hain', 'से': 'se', 'को': 'ko', 'पर': 'par', 'लेने': 'lene', 'देने': 'dene', 'सब्ज़ी': 'sabzi',
    'सब्जी': 'sabzi', 'पांच': 'paanch', 'पाँच': 'paanch', 'सौ': 'sau', 'हज़ार': 'hazar', 'हजार': 'hazar',
    'परसों': 'parson', 'दोपहर': 'dopahar', 'रोज़': 'roz', 'रोज': 'roz', 'हफ्ते': 'hafte', 'महीने': 'mahine', 'साल': 'saal',
    'रुपया': 'rupay', 'रूपये': 'rupay', 'किया': 'kiya', 'दिए': 'diye', 'दिये': 'diye', 'दिया': 'diya', 'मिले': 'mile', 'मिली': 'mili',
    'तनख्वाह': 'tankhwah', 'बिजली': 'bijli', 'में': 'mein', 'का': 'ka', 'की': 'ki', 'के': 'ke', 'ने': 'ne', 'उधार': 'udhaar',
    'क़र्ज़': 'qarz', 'कर्ज': 'qarz', 'बचत': 'bachat', 'एक': 'ek', 'दो': 'do', 'तीन': 'teen', 'चार': 'char', 'छह': 'chay', 'सात': 'saat',
    'आठ': 'aath', 'नौ': 'nau', 'दस': 'das', 'बीस': 'bees', 'तीस': 'tees', 'चालीस': 'chalees', 'पचास': 'pachas', 'लाख': 'lakh',
    'लेना': 'lena', 'लाना': 'lana', 'खरीदना': 'khareedna', 'ख़रीदना': 'khareedna', 'लिए': 'liye', 'घर': 'ghar', 'दवाई': 'dawa',
    'गोली': 'goli', 'बाज़ार': 'bazar', 'बाजार': 'bazar', 'पहुंच': 'pohanch', 'पहुँच': 'pohanch', 'कर': 'kar', 'दफ्तर': 'office',
    'नोट': 'note', 'काम': 'kaam', 'करना': 'karna', 'पिया': 'piya', 'गिलास': 'glass', 'वज़न': 'wazan', 'वजन': 'wazan', 'किलो': 'kg',
    'पेट्रोल': 'petrol', 'खाना': 'khana', 'किराया': 'kiraya', 'ज़कात': 'zakat', 'जकात': 'zakat',
    // more Urdu
    'کا': 'ka', 'نے': 'ne', 'دیا': 'diya', 'لیا': 'liya', 'خریدا': 'kharida', 'خریدے': 'kharide', 'خریدی': 'kharidi',
    'خرچہ': 'kharch', 'خرچے': 'kharch', 'چائے': 'chai', 'ناشتہ': 'nashta', 'فیس': 'fees', 'شاپنگ': 'shopping', 'راشن': 'ration',
    'رکشہ': 'rickshaw', 'کپڑے': 'kapray', 'کمائے': 'kamaye', 'ڈاکٹر': 'doctor', 'سودا': 'sauda', 'سامان': 'saman',
    'ڈیڑھ': 'dedh', 'ڈھائی': 'dhai', 'پیر': 'peer', 'منگل': 'mangal', 'بدھ': 'budh', 'جمعرات': 'jumerat', 'جمعہ': 'juma',
    'ہفتہ': 'hafta', 'اتوار': 'itwar', 'تاریخ': 'tareekh',
  };

  /// Roman spelling variants → canonical.
  static const romanVariants = {
    'rupees': 'rupay', 'rupee': 'rupay', 'rupaye': 'rupay', 'rupaay': 'rupay', 'rupye': 'rupay', 'rs': 'rupay',
    'pkr': 'rupay', 'ruppay': 'rupay', 'kharcha': 'kharch', 'kharach': 'kharch', 'kiey': 'kiye', 'kie': 'kiye',
    'bajey': 'bajay', 'baje': 'bajay', 'bje': 'bajay', 'yad': 'yaad', 'dilaana': 'dilana', 'dilado': 'dilana',
    'dilaa': 'dila', 'dawai': 'dawa', 'dawaai': 'dawa', 'dwa': 'dawa', 'bazaar': 'bazar', 'market': 'bazar',
    'pohnch': 'pohanch', 'pohanchkar': 'pohanch', 'pahunch': 'pohanch', 'puhanch': 'pohanch', 'hazaar': 'hazar',
    'hazar': 'hazar', 'hajar': 'hazar', 'subha': 'subah', 'sham': 'shaam', 'rat': 'raat', 'paani': 'pani',
    'cheeni': 'cheeni', 'chini': 'cheeni', 'dudh': 'doodh', 'dood': 'doodh', 'sabzi': 'sabzi', 'sabji': 'sabzi',
    'leni': 'leni', 'lainay': 'lene', 'lainy': 'lene', 'lene': 'lene', 'dene': 'dene', 'daine': 'dene',
    'hy': 'hai', 'he': 'hai', 'hen': 'hain', 'hain': 'hain', 'rozana': 'rozana', 'roz': 'roz', 'harroz': 'har roz',
    'tomorow': 'tomorrow', 'tmrw': 'tomorrow', 'tommorow': 'tomorrow', 'todya': 'today',
  };

  static String normalize(String input) {
    var s = input.trim();
    _digitMaps.forEach((k, v) => s = s.replaceAll(k, v));
    // Urdu punctuation and general punctuation to spaces (keep ':' '.' and '/' inside numbers/times).
    s = s.replaceAll(RegExp(r'[۔،؟!?;"“”()\[\]]'), ' ');
    s = s.replaceAll(RegExp(r',(?=\d{3}\b)'), ''); // 1,500 -> 1500
    s = s.replaceAll(',', ' ');
    s = s.replaceAll(RegExp(r'\.(?!\d)'), ' ');
    s = s.toLowerCase();
    final tokens = s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) {
      final script = scriptWords[t];
      if (script != null) return script;
      return romanVariants[t] ?? t;
    });
    return tokens.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
