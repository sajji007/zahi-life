import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/shopping/shop_links.dart';
import 'package:zahi_life/features/shopping/shopping_line.dart';

void main() {
  test('amounts before and after the name', () {
    const cases = {
      'sugar': ShoppingLine('sugar'),
      '2 kg sugar': ShoppingLine('sugar', quantity: 2, unit: 'kg'),
      '2kg sugar': ShoppingLine('sugar', quantity: 2, unit: 'kg'),
      'cheeni 2 kilo': ShoppingLine('cheeni', quantity: 2, unit: 'kg'),
      'chicken 500g': ShoppingLine('chicken', quantity: 500, unit: 'g'),
      '12 eggs': ShoppingLine('eggs', quantity: 12),
      '2 large eggs': ShoppingLine('large eggs', quantity: 2),
      'aadha kilo gosht': ShoppingLine('gosht', quantity: 0.5, unit: 'kg'),
      'pao dahi': ShoppingLine('dahi', quantity: 0.25, unit: 'kg'),
      '1/2 kg daal': ShoppingLine('daal', quantity: 0.5, unit: 'kg'),
      '۲ کلو چینی': ShoppingLine('چینی', quantity: 2, unit: 'kg'),
      '1 dozen anday': ShoppingLine('anday', quantity: 1, unit: 'dozen'),
    };
    cases.forEach((k, v) => expect(parseShoppingLine(k), v, reason: k));
  });

  test('names that only look like amounts are kept', () {
    for (final n in ['7up', 'do ande', 'Surf Excel 2', 'kg', '5', '0 kg atta']) {
      expect(parseShoppingLine(n).name, n, reason: n);
    }
  });

  test('several items in one line', () {
    expect(parseShoppingText('doodh, 2 kg cheeni، anday,').map((e) => e.name), ['doodh', 'cheeni', 'anday']);
  });

  test('shop links: item is encoded, only web addresses are allowed', () {
    expect(builtInShops.first.uriFor('atta & cheeni').toString(), 'https://www.daraz.pk/catalog/?q=atta+%26+cheeni');
    expect(cleanShopUrl('shop.pk/search?q={q}'), 'https://shop.pk/search?q={q}');
    expect(cleanShopUrl('http://shop.pk'), 'https://shop.pk');
    for (final bad in ['', 'shop', 'javascript:alert(1)', 'tel://123.4', 'file:///a.b', 'my shop.pk', 'https://a@shop.pk']) {
      expect(cleanShopUrl(bad), isNull, reason: bad);
    }
  });
}
