import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/quran/quran_duas.dart';
import 'package:zahi_life/features/quran/quran_text.dart';

void main() {
  final duas = quranDuas((s) => s);

  test('every dua points at real ayat', () {
    for (final d in duas) {
      expect(d.from, lessThanOrEqualTo(d.to), reason: d.title);
      expect(d.from, greaterThanOrEqualTo(1), reason: d.title);
      expect(d.to, lessThanOrEqualTo(ayahCounts[d.surah - 1]), reason: d.title);
    }
    expect(duas.map((d) => d.reference).toSet().length, duas.length);
  });

  final file = File(quranAsset);
  test('each ayah holds the words of its dua', () {
    final t = parseTanzil(file.readAsStringSync());
    // Letters only, so vowel marks and Uthmani signs do not matter.
    String bare(String s) => s.replaceAll('ٱ', 'ا').replaceAll(RegExp('[^\u0621-\u063A\u0641-\u064A ]'), '');
    const words = {
      'Al-Baqarah 2:201': 'حسنة', 'Aal-Imran 3:8': 'قلوبنا', 'Al-Isra 17:24': 'ارحمهما', 'Ta-Ha 20:114': 'علما',
      'Al-Anbiya 21:87': 'سبحنك', 'Al-Anbiya 21:83': 'الضر', 'Al-Anbiya 21:89': 'فردا', 'Al-Furqan 25:74': 'اماما',
      'Al-Qasas 28:24': 'فقير', 'Al-Hashr 59:10': 'غلا', 'Az-Zukhruf 43:13-14': 'سخر', 'Al-Baqarah 2:250': 'صبرا',
    };
    String loose(String s) => bare(s).replaceAll(RegExp('[أإآا]'), '');
    for (final e in words.entries) {
      final d = duas.firstWhere((d) => d.reference == e.key);
      expect(loose(d.arabic(t)), contains(loose(e.value)), reason: e.key);
    }
  }, skip: file.existsSync() ? false : 'Quran file is downloaded in CI');
}
