import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/ids.dart';

/// An online shop's search page. "{q}" in [url] is replaced by the item name.
class ShopLink {
  const ShopLink(this.id, this.name, this.url, {this.builtIn = false});
  final String id;
  final String name;
  final String url;
  final bool builtIn;

  Uri uriFor(String item) {
    final q = Uri.encodeQueryComponent(item.trim());
    return Uri.parse(url.contains('{q}') ? url.replaceAll('{q}', q) : url);
  }

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'url': url};
}

const builtInShops = [
  ShopLink('daraz', 'Daraz', 'https://www.daraz.pk/catalog/?q={q}', builtIn: true),
  ShopLink('google', 'Google Shopping', 'https://www.google.com/search?tbm=shop&q={q}', builtIn: true),
];

/// Checks and tidies a link the user typed. Returns null if it is not a web
/// address. Only https (http is upgraded); never other schemes.
String? cleanShopUrl(String input) {
  var s = input.trim();
  if (s.isEmpty || s.contains(RegExp(r'\s'))) return null;
  if (!s.contains('://')) s = 'https://$s';
  if (s.toLowerCase().startsWith('http://')) s = 'https://${s.substring(7)}';
  final u = Uri.tryParse(s.replaceAll('{q}', 'x'));
  if (u == null || u.scheme != 'https' || !u.host.contains('.') || u.userInfo.isNotEmpty) return null;
  return s;
}

class ShopLinksNotifier extends AsyncNotifier<List<ShopLink>> {
  static const key = 'shop_links';

  @override
  Future<List<ShopLink>> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    final own = <ShopLink>[];
    try {
      final j = raw == null ? null : jsonDecode(raw);
      if (j is List) {
        for (final e in j) {
          if (e is! Map) continue;
          final id = e['id'], name = e['name'], url = e['url'];
          if (id is! String || name is! String || url is! String || cleanShopUrl(url) == null) continue;
          own.add(ShopLink(id, name, url));
        }
      }
    } catch (_) {
      // unreadable list: show the built-in shops only
    }
    return [...builtInShops, ...own];
  }

  Future<void> _save(List<ShopLink> all) async {
    state = AsyncData(all);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode([for (final s in all) if (!s.builtIn) s.toJson()]));
  }

  /// Returns false when the name is empty or the address is not valid.
  Future<bool> add(String name, String url) async {
    final u = cleanShopUrl(url);
    if (name.trim().isEmpty || u == null) return false;
    final all = await future;
    await _save([...all, ShopLink(newId(), name.trim(), u)]);
    return true;
  }

  Future<void> remove(String id) async {
    final all = await future;
    await _save([for (final s in all) if (s.builtIn || s.id != id) s]);
  }
}

final shopLinksProvider = AsyncNotifierProvider<ShopLinksNotifier, List<ShopLink>>(ShopLinksNotifier.new);
