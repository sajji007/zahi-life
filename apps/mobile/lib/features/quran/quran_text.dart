/// The Quran text from the Tanzil Project (tanzil.net), Uthmani script,
/// bundled without any change. Tanzil's file format "txt-2" is one ayah per
/// line, "surah|ayah|text", followed by Tanzil's own notice lines starting
/// with "#". This file only reads it; it never alters the text.
library;

const quranAsset = 'assets/quran/quran-uthmani.txt';

/// Pinned SHA-256 of the verse lines (every line that is not a "#" notice or
/// empty, joined with "\n" plus a final "\n") of Tanzil's Uthmani text,
/// version 1.1, as downloaded by scripts/fetch_quran.sh.
const tanzilVerseSha256 = 'a0d9cd3755df1570c14a3a2c226b401ede4e4d12df44655f5873c0e1924bdd38';

/// Pinned SHA-256 of the whole downloaded file, including Tanzil's notice.
const tanzilFileSha256 = 'bf4f57b968d03f4131c070b1e285da9be0e0a108a21c910e872801ca273312c8';

/// Standard number of ayat in each surah (Hafs, Kufan count), 6236 in all.
const ayahCounts = <int>[
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135, //
  112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85, //
  54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13, //
  14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, //
  29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, //
  11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
];

/// Surah names in Latin letters, as commonly written in Pakistan.
const surahNamesLatin = <String>[
  'Al-Fatihah', 'Al-Baqarah', 'Aal-Imran', 'An-Nisa', 'Al-Ma\'idah', 'Al-An\'am', 'Al-A\'raf', 'Al-Anfal', 'At-Tawbah', 'Yunus', //
  'Hud', 'Yusuf', 'Ar-Ra\'d', 'Ibrahim', 'Al-Hijr', 'An-Nahl', 'Al-Isra', 'Al-Kahf', 'Maryam', 'Ta-Ha', //
  'Al-Anbiya', 'Al-Hajj', 'Al-Mu\'minun', 'An-Nur', 'Al-Furqan', 'Ash-Shu\'ara', 'An-Naml', 'Al-Qasas', 'Al-Ankabut', 'Ar-Rum', //
  'Luqman', 'As-Sajdah', 'Al-Ahzab', 'Saba', 'Fatir', 'Ya-Sin', 'As-Saffat', 'Sad', 'Az-Zumar', 'Ghafir', //
  'Fussilat', 'Ash-Shura', 'Az-Zukhruf', 'Ad-Dukhan', 'Al-Jathiyah', 'Al-Ahqaf', 'Muhammad', 'Al-Fath', 'Al-Hujurat', 'Qaf', //
  'Adh-Dhariyat', 'At-Tur', 'An-Najm', 'Al-Qamar', 'Ar-Rahman', 'Al-Waqi\'ah', 'Al-Hadid', 'Al-Mujadilah', 'Al-Hashr', 'Al-Mumtahanah', //
  'As-Saff', 'Al-Jumu\'ah', 'Al-Munafiqun', 'At-Taghabun', 'At-Talaq', 'At-Tahrim', 'Al-Mulk', 'Al-Qalam', 'Al-Haqqah', 'Al-Ma\'arij', //
  'Nuh', 'Al-Jinn', 'Al-Muzzammil', 'Al-Muddaththir', 'Al-Qiyamah', 'Al-Insan', 'Al-Mursalat', 'An-Naba', 'An-Nazi\'at', 'Abasa', //
  'At-Takwir', 'Al-Infitar', 'Al-Mutaffifin', 'Al-Inshiqaq', 'Al-Buruj', 'At-Tariq', 'Al-A\'la', 'Al-Ghashiyah', 'Al-Fajr', 'Al-Balad', //
  'Ash-Shams', 'Al-Layl', 'Ad-Duha', 'Ash-Sharh', 'At-Tin', 'Al-Alaq', 'Al-Qadr', 'Al-Bayyinah', 'Az-Zalzalah', 'Al-Adiyat', //
  'Al-Qari\'ah', 'At-Takathur', 'Al-Asr', 'Al-Humazah', 'Al-Fil', 'Quraysh', 'Al-Ma\'un', 'Al-Kawthar', 'Al-Kafirun', 'An-Nasr', //
  'Al-Masad', 'Al-Ikhlas', 'Al-Falaq', 'An-Nas',
];

/// Surah names in Arabic script.
const surahNamesArabic = <String>[
  'الفاتحة', 'البقرة', 'آل عمران', 'النساء', 'المائدة', 'الأنعام', 'الأعراف', 'الأنفال', 'التوبة', 'يونس', //
  'هود', 'يوسف', 'الرعد', 'إبراهيم', 'الحجر', 'النحل', 'الإسراء', 'الكهف', 'مريم', 'طه', //
  'الأنبياء', 'الحج', 'المؤمنون', 'النور', 'الفرقان', 'الشعراء', 'النمل', 'القصص', 'العنكبوت', 'الروم', //
  'لقمان', 'السجدة', 'الأحزاب', 'سبأ', 'فاطر', 'يس', 'الصافات', 'ص', 'الزمر', 'غافر', //
  'فصلت', 'الشورى', 'الزخرف', 'الدخان', 'الجاثية', 'الأحقاف', 'محمد', 'الفتح', 'الحجرات', 'ق', //
  'الذاريات', 'الطور', 'النجم', 'القمر', 'الرحمن', 'الواقعة', 'الحديد', 'المجادلة', 'الحشر', 'الممتحنة', //
  'الصف', 'الجمعة', 'المنافقون', 'التغابن', 'الطلاق', 'التحريم', 'الملك', 'القلم', 'الحاقة', 'المعارج', //
  'نوح', 'الجن', 'المزمل', 'المدثر', 'القيامة', 'الإنسان', 'المرسلات', 'النبأ', 'النازعات', 'عبس', //
  'التكوير', 'الانفطار', 'المطففين', 'الانشقاق', 'البروج', 'الطارق', 'الأعلى', 'الغاشية', 'الفجر', 'البلد', //
  'الشمس', 'الليل', 'الضحى', 'الشرح', 'التين', 'العلق', 'القدر', 'البينة', 'الزلزلة', 'العاديات', //
  'القارعة', 'التكاثر', 'العصر', 'الهمزة', 'الفيل', 'قريش', 'الماعون', 'الكوثر', 'الكافرون', 'النصر', //
  'المسد', 'الإخلاص', 'الفلق', 'الناس',
];

class QuranFormatException implements Exception {
  const QuranFormatException(this.message);
  final String message;
  @override
  String toString() => 'QuranFormatException($message)';
}

/// The parsed text: [surahs][surah-1][ayah-1] is the ayah, exactly as in the file.
class QuranText {
  const QuranText(this.surahs, this.notice);
  final List<List<String>> surahs;

  /// Tanzil's own notice lines (without the leading "#").
  final List<String> notice;

  String ayah(int surah, int ayah) => surahs[surah - 1][ayah - 1];
  int get totalAyat => surahs.fold(0, (a, s) => a + s.length);
}

/// The verse lines of the file, in order (used for the checksum test).
/// Lines are kept byte for byte, the same way `grep -v '^#' | grep -v '^$'`
/// in scripts/fetch_quran.sh reads them.
List<String> tanzilVerseLines(String raw) {
  final parts = raw.split('\n');
  if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
  return [for (final l in parts) if (l.isNotEmpty && !l.startsWith('#')) l];
}

/// Reads Tanzil's txt-2 file. Throws [QuranFormatException] unless the file
/// has every surah and ayah in order with the standard counts.
QuranText parseTanzil(String raw) {
  final surahs = [for (final _ in ayahCounts) <String>[]];
  final notice = <String>[];
  for (final line in raw.split('\n')) {
    final l = line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
    if (l.trim().isEmpty) continue;
    if (l.startsWith('#')) {
      notice.add(l.substring(1));
      continue;
    }
    final a = l.indexOf('|');
    final b = a < 0 ? -1 : l.indexOf('|', a + 1);
    if (b < 0) throw QuranFormatException('bad line');
    final s = int.tryParse(l.substring(0, a));
    final n = int.tryParse(l.substring(a + 1, b));
    if (s == null || n == null || s < 1 || s > 114) throw const QuranFormatException('bad number');
    final list = surahs[s - 1];
    if (n != list.length + 1) throw QuranFormatException('out of order at $s:$n');
    final text = l.substring(b + 1);
    if (text.trim().isEmpty) throw QuranFormatException('empty ayah $s:$n');
    list.add(text);
  }
  for (var i = 0; i < ayahCounts.length; i++) {
    if (surahs[i].length != ayahCounts[i]) throw QuranFormatException('surah ${i + 1} has ${surahs[i].length} ayat');
  }
  return QuranText(surahs, notice);
}

/// Eastern Arabic digits for ayah markers, e.g. 12 -> ١٢.
String arabicDigits(int n) => n.toString().split('').map((c) => String.fromCharCode(0x0660 + int.parse(c))).join();

/// Finds surahs by number or by name (Latin letters, ignoring case, dashes and apostrophes, or Arabic).
List<int> searchSurahs(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return [for (var i = 1; i <= 114; i++) i];
  final num = int.tryParse(q);
  if (num != null) return num >= 1 && num <= 114 ? [num] : const [];
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r"[-'\s]"), '');
  final nq = norm(q);
  return [
    for (var i = 0; i < 114; i++)
      if (norm(surahNamesLatin[i]).contains(nq) || norm(surahNamesLatin[i]).replaceFirst(RegExp(r'^(al|an|ar|as|at|az|ad|adh|ash|aal)'), '').startsWith(nq) || surahNamesArabic[i].contains(query.trim()))
        i + 1,
  ];
}
