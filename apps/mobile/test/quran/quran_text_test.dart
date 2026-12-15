import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/quran/quran_screens.dart';
import 'package:zahi_life/features/quran/quran_text.dart';

String _fakeFile({int dropSurah = 0, bool swap = false}) {
  final b = StringBuffer();
  for (var s = 1; s <= 114; s++) {
    final n = ayahCounts[s - 1] - (s == dropSurah ? 1 : 0);
    for (var a = 1; a <= n; a++) {
      final aa = swap && s == 2 && a <= 2 ? 3 - a : a;
      b.writeln('$s|$aa|text $s:$aa');
    }
  }
  b.writeln('# notice line');
  return b.toString();
}

void main() {
  test('standard counts: 114 surahs, 6236 ayat, names for each', () {
    expect(ayahCounts.length, 114);
    expect(ayahCounts.fold<int>(0, (a, b) => a + b), 6236);
    expect(surahNamesLatin.length, 114);
    expect(surahNamesArabic.length, 114);
    expect(ayahCounts[1], 286);
    expect(ayahCounts[112], 5);
  });

  test('reads the Tanzil format and keeps each line exactly', () {
    final q = parseTanzil(_fakeFile());
    expect(q.totalAyat, 6236);
    expect(q.ayah(2, 255), 'text 2:255');
    expect(q.notice, [' notice line']);
  });

  test('a missing or out-of-order ayah is refused', () {
    expect(() => parseTanzil(_fakeFile(dropSurah: 9)), throwsA(isA<QuranFormatException>()));
    expect(() => parseTanzil(_fakeFile(swap: true)), throwsA(isA<QuranFormatException>()));
    expect(() => parseTanzil('1|1|x\n'), throwsA(isA<QuranFormatException>()));
  });

  test('surah search by number and name', () {
    expect(searchSurahs('36'), [36]);
    expect(searchSurahs('yasin'), [36]);
    expect(searchSurahs('kahf'), [18]);
    expect(searchSurahs('Al-Mulk'), [67]);
    expect(searchSurahs('الملك'), [67]);
    expect(searchSurahs('200'), isEmpty);
    expect(searchSurahs('').length, 114);
  });

  test('reading place is checked before use', () {
    final p = QuranProgress.fromJson({'surah': 2, 'ayah': 255, 'fontSize': 30});
    expect((p.surah, p.ayah, p.fontSize), (2, 255, 30.0));
    final bad = QuranProgress.fromJson({'surah': 1, 'ayah': 8, 'fontSize': 500});
    expect((bad.surah, bad.ayah, bad.fontSize), (1, null, 48.0));
    expect(QuranProgress.fromJson({'surah': 115}).surah, isNull);
    expect(QuranProgress.fromJson('junk').fontSize, 28);
  });

  test('ayah numbers in Arabic digits', () {
    expect(arabicDigits(7), '٧');
    expect(arabicDigits(286), '٢٨٦');
  });

  // The real file is downloaded from tanzil.net in CI by scripts/fetch_quran.sh.
  final file = File(quranAsset);
  final inCi = Platform.environment['CI'] == 'true';
  test('bundled Quran text is Tanzil\'s original, unchanged', () {
    if (!file.existsSync()) {
      if (inCi) fail('$quranAsset is missing: run scripts/fetch_quran.sh before the tests');
      markTestSkipped('Quran text not downloaded on this machine');
      return;
    }
    final raw = file.readAsStringSync();
    final verses = tanzilVerseLines(raw);
    final verseHash = sha256.convert(utf8.encode('${verses.join('\n')}\n')).toString();
    expect(verseHash, tanzilVerseSha256, reason: 'the Quran text differs from the checked Tanzil copy');
    final q = parseTanzil(raw);
    expect(q.totalAyat, 6236);
    expect(q.notice.join('\n'), contains('Tanzil Project'));
    expect(q.notice.join('\n'), contains('CHANGING IT IS NOT ALLOWED'));
    final fileHash = sha256.convert(file.readAsBytesSync()).toString();
    if (fileHash != tanzilFileSha256) {
      // Only Tanzil's notice lines changed (for example a new copyright year).
      // ignore: avoid_print
      print('Note: Tanzil notice changed; file SHA-256 is now $fileHash');
    }
  });
}
