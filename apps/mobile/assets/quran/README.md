# Quran text

`quran-uthmani.txt` is the Quran text in Uthmani script from the Tanzil
Project (https://tanzil.net), copied without any change. It is downloaded
during the build by `scripts/fetch_quran.sh` and is not stored in git.

Tanzil's terms: the text may be copied and shared verbatim, with a clear
reference to Tanzil and a link to tanzil.net; it must not be changed. The app
shows "Quran text: Tanzil Project (tanzil.net), used without changes" on the
Quran screen, and the file keeps Tanzil's own notice lines at its end.

The test `test/quran/quran_text_test.dart` checks that the file has 114 surahs
and 6236 ayat with the standard ayah count for each surah, and that its
SHA-256 matches the pinned value, so a changed or damaged copy fails the build.
