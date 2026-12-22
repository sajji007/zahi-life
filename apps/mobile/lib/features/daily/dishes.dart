/// A dish and what to buy for it, in Roman Urdu/English and in Urdu.
class Dish {
  const Dish(this.name, this.ur, this.items, this.urItems);
  final String name, ur;
  final List<String> items, urItems;

  String label(String language) => language == 'ur' ? ur : name;
  List<String> shopping(String language) => language == 'ur' ? urItems : items;

  Map<String, Object?> toJson() => {'n': name, 'i': items};
  static Dish? fromJson(Object? j) {
    if (j is! Map || j['n'] is! String || (j['n'] as String).trim().isEmpty) return null;
    final items = [if (j['i'] is List) for (final x in j['i'] as List) if (x is String && x.trim().isNotEmpty) x.trim()];
    final n = (j['n'] as String).trim();
    return Dish(n, n, items, items);
  }
}

const builtInDishes = <Dish>[
  Dish('Daal chawal', 'دال چاول', ['Daal', 'Chawal', 'Pyaz', 'Tamatar'], ['دال', 'چاول', 'پیاز', 'ٹماٹر']),
  Dish('Aloo gosht', 'آلو گوشت', ['Gosht', 'Aloo', 'Pyaz', 'Tamatar'], ['گوشت', 'آلو', 'پیاز', 'ٹماٹر']),
  Dish('Chicken karahi', 'چکن کڑاہی', ['Chicken', 'Tamatar', 'Hari mirch', 'Adrak'], ['چکن', 'ٹماٹر', 'ہری مرچ', 'ادرک']),
  Dish('Chicken biryani', 'چکن بریانی', ['Chicken', 'Chawal', 'Dahi', 'Pyaz', 'Biryani masala'], ['چکن', 'چاول', 'دہی', 'پیاز', 'بریانی مصالحہ']),
  Dish('Pulao', 'پلاؤ', ['Gosht', 'Chawal', 'Pyaz', 'Garam masala'], ['گوشت', 'چاول', 'پیاز', 'گرم مصالحہ']),
  Dish('Bhindi', 'بھنڈی', ['Bhindi', 'Pyaz', 'Tamatar'], ['بھنڈی', 'پیاز', 'ٹماٹر']),
  Dish('Aloo matar', 'آلو مٹر', ['Aloo', 'Matar', 'Tamatar', 'Pyaz'], ['آلو', 'مٹر', 'ٹماٹر', 'پیاز']),
  Dish('Palak gosht', 'پالک گوشت', ['Palak', 'Gosht', 'Pyaz', 'Lehsan'], ['پالک', 'گوشت', 'پیاز', 'لہسن']),
  Dish('Saag', 'ساگ', ['Saag', 'Makhan', 'Makai ka atta'], ['ساگ', 'مکھن', 'مکئی کا آٹا']),
  Dish('Kofta', 'کوفتے', ['Qeema', 'Pyaz', 'Dahi', 'Anday'], ['قیمہ', 'پیاز', 'دہی', 'انڈے']),
  Dish('Qeema matar', 'قیمہ مٹر', ['Qeema', 'Matar', 'Tamatar', 'Pyaz'], ['قیمہ', 'مٹر', 'ٹماٹر', 'پیاز']),
  Dish('Chanay', 'چنے', ['Chanay', 'Pyaz', 'Tamatar', 'Imli'], ['چنے', 'پیاز', 'ٹماٹر', 'املی']),
  Dish('Kadu', 'کدو', ['Kadu', 'Pyaz', 'Tamatar'], ['کدو', 'پیاز', 'ٹماٹر']),
  Dish('Karela', 'کریلے', ['Karela', 'Pyaz', 'Qeema'], ['کریلے', 'پیاز', 'قیمہ']),
  Dish('Baingan ka bharta', 'بینگن کا بھرتا', ['Baingan', 'Tamatar', 'Pyaz', 'Hari mirch'], ['بینگن', 'ٹماٹر', 'پیاز', 'ہری مرچ']),
  Dish('Kari pakora', 'کڑھی پکوڑا', ['Dahi', 'Besan', 'Pyaz', 'Kari patta'], ['دہی', 'بیسن', 'پیاز', 'کڑی پتہ']),
  Dish('Machli', 'مچھلی', ['Machli', 'Besan', 'Lemon', 'Masala'], ['مچھلی', 'بیسن', 'لیموں', 'مصالحہ']),
  Dish('Anday tamatar', 'انڈے ٹماٹر', ['Anday', 'Tamatar', 'Hari mirch'], ['انڈے', 'ٹماٹر', 'ہری مرچ']),
  Dish('Gobi aloo', 'گوبھی آلو', ['Gobi', 'Aloo', 'Adrak', 'Tamatar'], ['گوبھی', 'آلو', 'ادرک', 'ٹماٹر']),
  Dish('Khichdi', 'کھچڑی', ['Chawal', 'Moong daal', 'Dahi'], ['چاول', 'مونگ دال', 'دہی']),
];
