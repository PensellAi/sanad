/// عدد آيات كل سورة (عدّ الكوفي، ٦٢٣٦ آية).
const List<int> surahAyahCounts = [
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99,
  128, 111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60,
  34, 30, 73, 54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37,
  35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
  14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40,
  31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17, 19, 26, 30, 20,
  15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5,
  4, 7, 3, 6, 3, 5, 4, 5, 6,
];

/// رقم أول آية في كل جزء.
const List<int> juzStartAyahs = [
  1, 149, 260, 386, 517, 641, 751, 900, 1042, 1201, 1328, 1479, 1649, 1803, 2030,
  2215, 2484, 2674, 2876, 3215, 3386, 3564, 3733, 4090, 4265, 4511, 4706, 5105, 5242, 5673,
];

/// عدد السور التي حُفظت كل آياتها.
int countCompletedSurahs(Iterable<int> memorizedGlobalAyahs) => _countComplete(memorizedGlobalAyahs, surahAyahCounts);

/// عدد الأجزاء التي حُفظت كل آياتها.
int countCompletedJuz(Iterable<int> memorizedGlobalAyahs) => _countComplete(memorizedGlobalAyahs, [
      for (var i = 0; i < 30; i++) (i == 29 ? 6237 : juzStartAyahs[i + 1]) - juzStartAyahs[i],
    ]);

int _countComplete(Iterable<int> ayahs, List<int> parts) {
  final memorized = ayahs.toSet();
  var start = 1, completed = 0;
  for (final count in parts) {
    var done = true;
    for (var id = start; id < start + count && done; id++) {
      done = memorized.contains(id);
    }
    if (done) completed++;
    start += count;
  }
  return completed;
}
