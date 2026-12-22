import 'quran_text.dart';

/// A dua from the Quran. Only the place is stored here; the Arabic always
/// comes unchanged from the bundled Tanzil text, as whole ayat.
class QuranDua {
  const QuranDua(this.surah, this.from, this.to, this.group, this.title, this.meaning);
  final int surah;
  final int from;
  final int to; // inclusive
  final String group;
  final String title;

  /// The dua in simple words. Not a word-for-word translation.
  final String meaning;

  String arabic(QuranText t) => [for (var a = from; a <= to; a++) '${t.ayah(surah, a)} ﴿${arabicDigits(a)}﴾'].join(' ');
  String get reference => '${surahNamesLatin[surah - 1]} $surah:$from${to > from ? '-$to' : ''}';
}

/// Every text sits in a tr() call so the Urdu check covers it.
List<QuranDua> quranDuas(String Function(String) tr) {
  final daily = tr('Every day');
  final family = tr('Parents and family');
  final forgive = tr('Forgiveness');
  final hard = tr('Hard times and illness');
  final learn = tr('Knowledge, work and travel');
  return [
    QuranDua(2, 201, 201, daily, tr('Good in both worlds'),
        tr('Our Lord, give us good in this world and good in the Hereafter, and save us from the punishment of the Fire.')),
    QuranDua(3, 8, 8, daily, tr('A firm heart'),
        tr('Our Lord, do not let our hearts turn away after You have guided us, and give us mercy from Yourself. You are the Giver.')),
    QuranDua(23, 97, 98, daily, tr('Protection from evil whispers'),
        tr('My Lord, I seek Your protection from the whispers of the devils, and from their coming near me.')),
    QuranDua(27, 19, 19, daily, tr('Being thankful'),
        tr('My Lord, help me to be thankful for Your favours on me and my parents, and to do good that pleases You, and by Your mercy let me be among Your righteous servants.')),
    QuranDua(17, 24, 24, family, tr('For parents'),
        tr('My Lord, have mercy on them both, as they raised me when I was small.')),
    QuranDua(14, 40, 41, family, tr('For prayer, children and parents'),
        tr('My Lord, make me and my children keep up prayer, and accept my dua. Our Lord, forgive me, my parents and the believers on the Day of Reckoning.')),
    QuranDua(25, 74, 74, family, tr('For spouse and children'),
        tr('Our Lord, make our spouses and children the coolness of our eyes, and make us an example for those who fear You.')),
    QuranDua(21, 89, 89, family, tr('For children'),
        tr('My Lord, do not leave me alone, and You are the best of inheritors.')),
    QuranDua(7, 23, 23, forgive, tr('Dua of Adam (peace be upon him)'),
        tr('Our Lord, we have wronged ourselves. If You do not forgive us and have mercy on us, we will surely be among the losers.')),
    QuranDua(2, 286, 286, forgive, tr('Do not hold us to account'),
        tr('Our Lord, do not hold us to account if we forget or make a mistake. Do not put on us more than we can bear. Pardon us, forgive us and have mercy on us.')),
    QuranDua(23, 118, 118, forgive, tr('Forgive and have mercy'),
        tr('My Lord, forgive and have mercy, and You are the best of those who show mercy.')),
    QuranDua(59, 10, 10, forgive, tr('For those who came before us'),
        tr('Our Lord, forgive us and our brothers who came before us in faith, and leave no ill feeling in our hearts towards the believers.')),
    QuranDua(21, 87, 87, hard, tr('Dua of Yunus (peace be upon him)'),
        tr('There is no god but You, glory be to You. Truly I was among those who did wrong.')),
    QuranDua(21, 83, 83, hard, tr('Dua of Ayyub (peace be upon him) in illness'),
        tr('Hardship has touched me, and You are the most merciful of those who show mercy.')),
    QuranDua(2, 250, 250, hard, tr('Patience and firmness'),
        tr('Our Lord, pour patience on us, make our steps firm, and help us against those who reject faith.')),
    QuranDua(3, 173, 173, hard, tr('Allah is enough for us'),
        tr('Allah is enough for us, and He is the best one to trust our affairs to.')),
    QuranDua(28, 24, 24, hard, tr('Dua of Musa (peace be upon him) in need'),
        tr('My Lord, I am in need of whatever good You send down to me.')),
    QuranDua(20, 114, 114, learn, tr('For knowledge'), tr('My Lord, increase me in knowledge.')),
    QuranDua(20, 25, 28, learn, tr('Before speaking or an exam'),
        tr('My Lord, open my heart, make my task easy for me, and untie the knot in my tongue so that people understand what I say.')),
    QuranDua(18, 10, 10, learn, tr('For the right way in a matter'),
        tr('Our Lord, give us mercy from Yourself and guide us rightly in our affair.')),
    QuranDua(17, 80, 80, learn, tr('Starting something new'),
        tr('My Lord, let me enter in truth and leave in truth, and give me strength and help from Yourself.')),
    QuranDua(43, 13, 14, learn, tr('When getting into a vehicle'),
        tr('Glory be to Him who put this under our control, for we could not have done it ourselves. And to our Lord we will return.')),
  ];
}
