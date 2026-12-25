/// مطابقة ما سمعه المايك (إملاء عادي) مع كلمات المصحف (رسم عثماني).
///
/// الرسم العثماني يكتب «ٱلْكَٰفِرُونَ» و«يَٰٓأَيُّهَا»، والتعرف الصوتي يكتب «الكافرون» و«يا أيها».
/// لذلك تتحول كل كلمة من المصحف إلى نمط يقبل صور كتابتها الإملائية، بدل حذف الألف الخنجرية.
/// نفس المنطق موجود في index.html — أي تعديل هنا يلزم تكراره هناك.
class RecitationMatcher {
  RecitationMatcher(List<String> quranWords)
      : _words = [for (final w in quranWords) _Word(w)];

  final List<_Word> _words;

  static String normalize(String s) => s
      .replaceAll(RegExp(r'[^\u0621-\u063A\u0641-\u064A\u0671\s]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .trim();

  /// كلمات النص كما كُتبت، بدون الرموز. كل كلمة تقابل [tokenize] بنفس الترتيب.
  static List<String> rawWords(String transcript) =>
      transcript.split(RegExp(r'\s+')).where((w) => normalize(w).isNotEmpty).toList();

  static List<String> tokenize(String transcript) => rawWords(transcript).map(normalize).toList();

  static final _basmalah = [RegExp(r'^بسم$'), RegExp(r'^الله$'), RegExp(r'^الرحما?ن$'), RegExp(r'^الرحيم$')];

  /// عدد كلمات الاستعاذة والبسملة في أول الكلام: ليست من كلمات الورد، سواء قالها المستخدم أو لا.
  static int prefaceLength(List<String> tokens, {required bool basmalah}) {
    var n = 0;
    if (tokens.isNotEmpty && tokens.first == 'اعوذ') {
      n = tokens.take(6).toList().indexOf('الرجيم') + 1;
    }
    if (!basmalah) return n;
    for (var b = 0; b < 4 && n < tokens.length && _basmalah[b].hasMatch(tokens[n]); b++) {
      n++;
    }
    return n;
  }

  /// يبدأ من الكلمة رقم [from] ويحسب ما انكشف بعد سماع [spoken].
  ///
  /// [resumed]: المايك فتح جلسة جديدة في نص التلاوة، فربما ضاعت كلمة أو اثنتان في الفاصل.
  Heard advance(List<String> spoken, int from, {bool resumed = false}) {
    var cur = from, i = 0, used = 0;
    final unsure = <int>{};
    while (i < spoken.length && cur < _words.length) {
      final step = _match(spoken, i, cur);
      if (step != null) {
        if (step.$3) unsure.add(cur);
        i += step.$1;
        cur += step.$2;
        used = i;
        continue;
      }
      final skip = _recover(spoken, i, cur, gap: resumed && cur == from && i <= 1);
      if (skip == null) {
        i++; // كلمة زائدة أو خاطئة: لا تكشف شيئاً
        continue;
      }
      for (var k = 0; k < skip.$2; k++) {
        unsure.add(cur + k);
      }
      i += skip.$1;
      cur += skip.$2;
    }
    return (words: cur, used: used, unsure: unsure);
  }

  /// المايك أخطأ في كلمة واحدة أو أسقطها، وما بعدها صحيح: نكمل بدل أن يتوقف التسميع كله عندها.
  /// يرجع (كلمات مسموعة نتخطاها، كلمات مصحف نكشفها كغير مؤكدة) أو null.
  (int, int)? _recover(List<String> spoken, int i, int cur, {required bool gap}) {
    // سُمعت كلمة أخرى مكانها
    for (var n = 1; n <= 2; n++) {
      if (_follows(spoken, i + n, cur + 1, 2)) return (n, 1);
    }
    // كلمة قصيرة لم تُسمع: «من» ، «في» ، «ما»
    if (_words[cur].length <= 3 && _follows(spoken, i, cur + 1, 2)) return (0, 1);
    // كلمتان متتاليتان: نطلب دليلاً أقوى
    for (var n = 2; n <= 3; n++) {
      if (_follows(spoken, i + n, cur + 2, 3)) return (n, 2);
    }
    if (gap) {
      for (var n = 1; n <= 2; n++) {
        if (_follows(spoken, i, cur + n, 3)) return (0, n);
      }
    }
    return null;
  }

  /// هل [count] كلمات متتالية بعد الموضع سُمعت صحيحة؟
  bool _follows(List<String> spoken, int i, int cur, int count) {
    for (var k = 0; k < count; k++) {
      // قرب نهاية الورد تكفي كلمة أخيرة طويلة
      if (cur >= _words.length) return k > 0 && _words[cur - 1].length >= 4;
      if (i >= spoken.length) return false;
      final step = _match(spoken, i, cur);
      if (step == null || step.$3) return false;
      i += step.$1;
      cur += step.$2;
    }
    return true;
  }

  /// يرجع (عدد الكلمات المسموعة، عدد كلمات المصحف، غير مؤكدة؟) أو null.
  (int, int, bool)? _match(List<String> spoken, int i, int cur) {
    // كلمة مصحف واحدة قد تُسمع عدة كلمات: «يا أيها» ← يَٰٓأَيُّهَا ، «ألف لام ميم» ← الٓمٓ
    var joined = '';
    for (var n = 1; n <= 5 && i + n <= spoken.length; n++) {
      joined += spoken[i + n - 1];
      if (_words[cur].exact(joined)) return (n, 1, false);
    }
    // والعكس: كلمة مسموعة واحدة تقابل كلمتين في المصحف
    if (cur + 1 < _words.length &&
        RegExp('^(?:${_words[cur].pattern})(?:${_words[cur + 1].pattern})\$').hasMatch(spoken[i])) {
      return (1, 2, false);
    }
    return _words[cur].close(spoken[i]) ? (1, 1, true) : null;
  }
}

/// [words] كلمات مكشوفة، [used] كلمات مسموعة نزلت مكانها، [unsure] كلمات لم يسمعها المايك بوضوح.
typedef Heard = ({int words, int used, Set<int> unsure});

class _Word {
  _Word(String quranWord) {
    final p = StringBuffer(), full = StringBuffer(), bare = StringBuffer();
    final units = RegExp(r'([\u0621-\u063A\u0641-\u064A\u0671])([^\u0621-\u063A\u0641-\u064A\u0671]*)')
        .allMatches(quranWord)
        .toList();
    for (var i = 0; i < units.length; i++) {
      final c = units[i][1]!, marks = units[i][2]!;
      final last = i == units.length - 1;
      final dagger = marks.contains('\u0670');
      final silent = marks.contains('\u06DF') || marks.contains('\u06E0');
      final plain = RecitationMatcher.normalize(c);
      String frag;
      if (c == 'ى') {
        frag = dagger ? '[يا]' : (last ? 'يي?' : 'ي'); // يُحْىِ ← يحيي
      } else if (c == 'و' && dagger) {
        frag = '(?:وا?|ا)'; // ٱلصَّلَوٰةَ ← الصلاة
      } else if (c == 'ء') {
        frag = '[ءاوئؤ]?';
      } else if (c == 'ؤ') {
        frag = '[ؤوئءا]?';
      } else if (c == 'ئ') {
        frag = '[ئيءؤ]';
      } else if (c == 'إ' && i > 0) {
        frag = '[ائ]'; // وَمَلَإِي۟هِۦ ← وملئه
      } else if (c == 'ا' && last) {
        frag = '[ايء]'; // رَءَا ← رأى ، لَدَا ← لدى
      } else if (c == 'أ' && last && i > 0) {
        frag = '[اءؤئ]'; // تَبُوٓأَ ← تبوء
      } else if (c == 'و' && last && i > 0) {
        frag = 'وا?'; // جَآءُو ← جاءوا
      } else if (c == 'س' && i == 1 && marks.contains('\u0654')) {
        frag = 'ا?س'; // وَسْـَٔلُوا۟ ← واسألوا
      } else if (c == 'ة' || (c == 'ت' && last)) {
        frag = '[هت]';
      } else if (c == 'ل' && marks.contains('\u0651')) {
        frag = 'لل?'; // ٱلَّيْل ← الليل
      } else if (c == 'ص' && marks.contains('\u06DC')) {
        frag = '[صس]';
      } else {
        frag = plain;
      }
      if (silent) frag = '(?:$frag)?';
      p.write(frag);
      full.write(plain);
      bare.write(plain);
      if (dagger && c != 'ى' && c != 'و') {
        p.write('ا?');
        full.write('ا');
      }
      if (marks.contains('\u06E5')) p.write('و?');
      if (marks.contains('\u0654') || marks.contains('\u0655')) p.write('[ءاويئؤ]?');
      if (marks.contains('\u06E6') || marks.contains('\u06E7')) p.write('ي?');
      if (marks.contains('\u06E8')) p.write('ن?');
    }
    _forms = {full.toString(), bare.toString()};
    length = bare.length;
    final spelled = _spelledLetters[bare.toString()];
    final base = spelled != null && (quranWord.contains('\u0653') || bare.toString() == 'طه')
        ? '(?:$p|$spelled)'
        : p.toString();
    final special = _specialSpelling[bare.toString()];
    pattern = special == null ? base : '(?:$base|$special)';
    _regex = RegExp('^(?:$pattern)\$');
  }

  late final String pattern;
  late final RegExp _regex;
  late final Set<String> _forms;
  late final int length;

  bool exact(String spoken) => _regex.hasMatch(spoken);

  /// سماحية لأخطاء المايك: حروف متقاربة الصوت، أو خطأ حرف واحد في الكلمات الطويلة.
  bool close(String spoken) =>
      (spoken.length >= 5 && _forms.any((f) => f.length >= 5 && _withinOneEdit(spoken, f))) ||
      (spoken.length >= 3 && _forms.any((f) => _sound(f) == _sound(spoken)));

  static String _sound(String s) => s
      .replaceAll(RegExp('[ءؤئ]'), '')
      .replaceAll(RegExp('[ثص]'), 'س')
      .replaceAll(RegExp('[ذظض]'), 'ز')
      .replaceAll('ط', 'ت');

  static bool _withinOneEdit(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0;
    while (i < a.length && i < b.length && a[i] == b[i]) {
      i++;
    }
    var x = a.length, y = b.length;
    while (x > i && y > i && a[x - 1] == b[y - 1]) {
      x--;
      y--;
    }
    return x - i <= 1 && y - i <= 1;
  }

  /// كلمات رسمها بعيد عن إملائها
  static const _specialSpelling = {'يبنؤم': 'ياابن[اؤ]م', 'ليكه': 'الايكه', 'والو': 'وانلو'};

  /// الحروف المقطعة كما تُنطق
  static const _spelledLetters = {
    'الم': 'الفلامميم', 'المص': 'الفلامميمصاد', 'الر': 'الفلامراء?', 'المر': 'الفلامميمراء?',
    'كهيعص': 'كافهاء?ياء?عينصاد', 'طه': 'طاء?هاء?', 'طسم': 'طاء?سينميم', 'طس': 'طاء?سين',
    'يس': 'ياء?سين', 'ص': 'صاد', 'حم': 'حاء?ميم', 'عسق': 'عينسينقاف', 'ق': 'قاف', 'ن': 'نون',
  };
}
