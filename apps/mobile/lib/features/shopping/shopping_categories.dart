/// Groups for shopping items, so a list reads like the aisles of a shop.
/// Keys are stored in the item's `category` column.
const shoppingCategoryOrder = [
  'vegetables',
  'fruit',
  'dairy',
  'meat',
  'grocery',
  'bakery',
  'drinks',
  'household',
  'personal',
  'medicine',
  'baby',
  'other',
];

const _words = <String, List<String>>{
  'vegetables': [
    'sabzi', 'sabji', 'aloo', 'alu', 'potato', 'pyaz', 'piyaz', 'onion', 'tamatar', 'tomato', 'lehsan', 'garlic', 'adrak', 'ginger',
    'mirch', 'chilli', 'chili', 'dhania', 'podina', 'mint', 'palak', 'spinach', 'gobhi', 'cabbage', 'cauliflower', 'bhindi', 'okra',
    'kaddu', 'lauki', 'tinda', 'baingan', 'brinjal', 'gajar', 'carrot', 'matar', 'peas', 'kheera', 'cucumber', 'shimla', 'capsicum',
    'salad', 'lemon', 'nimbu', 'lettuce', 'mooli', 'shaljam', 'karela', 'arvi', 'saag',
  ],
  'fruit': [
    'phal', 'fruit', 'kela', 'banana', 'saib', 'seb', 'apple', 'aam', 'mango', 'santra', 'kinnow', 'kinu', 'orange', 'angoor', 'grapes',
    'anar', 'pomegranate', 'tarbooz', 'watermelon', 'kharbooza', 'melon', 'amrood', 'guava', 'khajoor', 'dates', 'chikoo', 'papaya',
    'aadu', 'peach', 'aloo bukhara', 'plum', 'strawberry', 'pineapple', 'nashpati', 'pear', 'falsa', 'jamun',
  ],
  'dairy': ['doodh', 'dudh', 'milk', 'dahi', 'yogurt', 'yoghurt', 'makhan', 'butter', 'cheese', 'paneer', 'cream', 'malai', 'lassi', 'anday', 'anda', 'egg', 'eggs', 'desi ghee'],
  'meat': ['gosht', 'meat', 'chicken', 'murgh', 'murghi', 'beef', 'mutton', 'qeema', 'keema', 'mince', 'machli', 'fish', 'prawn', 'kaleji'],
  'grocery': [
    'atta', 'aata', 'flour', 'maida', 'chawal', 'rice', 'cheeni', 'chini', 'sugar', 'shakkar', 'namak', 'salt', 'daal', 'dal', 'lentil', 'chana',
    'besan', 'oil', 'tel', 'ghee', 'cooking oil', 'masala', 'haldi', 'turmeric', 'zeera', 'cumin', 'garam masala', 'chai', 'patti', 'tea',
    'coffee', 'sooji', 'suji', 'sevaiyan', 'macaroni', 'pasta', 'noodles', 'ketchup', 'sauce', 'sirka', 'vinegar', 'honey', 'shehad',
    'jam', 'cornflakes', 'oats', 'dry fruit', 'badam', 'almond', 'akhrot', 'kishmish', 'pista', 'gur', 'mayonnaise', 'baking',
  ],
  'bakery': ['double roti', 'bread', 'naan', 'roti', 'rusk', 'cake', 'biscuit', 'biscuits', 'bun', 'paratha', 'nimko', 'chips'],
  'drinks': ['pani', 'water', 'juice', 'cold drink', 'pepsi', 'coke', 'sprite', 'drink', 'sharbat', 'rooh afza', 'soda'],
  'household': [
    'sabun', 'soap', 'surf', 'detergent', 'washing powder', 'bartan', 'dishwash', 'vim', 'tissue', 'toilet', 'phenyl', 'harpic', 'cleaner',
    'jharu', 'broom', 'mop', 'bulb', 'battery', 'cells', 'matchbox', 'machis', 'shopper', 'garbage bag', 'foil', 'gas', 'mosquito', 'coil',
  ],
  'personal': ['shampoo', 'toothpaste', 'manjan', 'brush', 'toothbrush', 'razor', 'blade', 'cream', 'lotion', 'deodorant', 'perfume', 'face wash', 'hair oil', 'pads', 'cotton'],
  'medicine': ['dawai', 'dawa', 'medicine', 'tablet', 'tablets', 'goli', 'syrup', 'panadol', 'paracetamol', 'bandage', 'ors', 'vitamin', 'drops', 'inhaler', 'strips'],
  'baby': ['pampers', 'diaper', 'diapers', 'baby', 'formula', 'nido', 'cerelac', 'wipes', 'feeder'],
};

/// Best guess at an item's group from its name (English or Roman Urdu).
/// Longer phrases win over single words ("desi ghee" is dairy, "ghee" is
/// grocery). Unknown items go to 'other'.
String guessShoppingCategory(String name) {
  final n = ' ${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  String? best;
  var bestLen = 0;
  _words.forEach((cat, words) {
    for (final w in words) {
      if (w.length > bestLen && (n.contains(' $w ') || n.contains(' ${w}s '))) {
        best = cat;
        bestLen = w.length;
      }
    }
  });
  return best ?? 'other';
}

String shoppingCategoryLabel(String Function(String) tr, String? key) => switch (key) {
      'vegetables' => tr('Vegetables'),
      'fruit' => tr('Fruit'),
      'dairy' => tr('Milk, eggs & dairy'),
      'meat' => tr('Meat & fish'),
      'grocery' => tr('Grocery (kiryana)'),
      'bakery' => tr('Bread & bakery'),
      'drinks' => tr('Drinks'),
      'household' => tr('Household & cleaning'),
      'personal' => tr('Personal care'),
      'medicine' => tr('Medicine'),
      'baby' => tr('Baby'),
      _ => tr('Other'),
    };
