/// القرّاء المتاحون. نفس القائمة في index.html (RECITERS).
class Reciter {
  final String id;
  final String name;
  final int bitrate; // للتشغيل من النت
  final int saveBitrate; // للحفظ على الجهاز: حجم أصغر
  final String? folder; // نفس التلاوة على verses.quran.com، لو موجودة
  const Reciter(this.id, this.name, this.bitrate, this.saveBitrate, this.folder);

  static const defaultId = 'ar.alafasy';
  static const all = [
    Reciter(defaultId, 'مشاري العفاسي', 128, 64, 'Alafasy'),
    Reciter('ar.husary', 'محمود خليل الحصري', 128, 64, null),
    Reciter('ar.minshawi', 'محمد صديق المنشاوي', 128, 128, 'Minshawi/Murattal'),
    Reciter('ar.abdulbasitmurattal', 'عبد الباسط عبد الصمد', 64, 64, 'AbdulBaset/Murattal'),
    Reciter('ar.mahermuaiqly', 'ماهر المعيقلي', 128, 64, null),
    Reciter('ar.abdurrahmaansudais', 'عبد الرحمن السديس', 64, 64, 'Sudais'),
    Reciter('ar.shaatree', 'أبو بكر الشاطري', 128, 64, 'Shatri'),
  ];

  static Reciter of(Object? id) => all.firstWhere((r) => r.id == id, orElse: () => all.first);

  String _url(int rate, int ayah) => 'https://cdn.islamic.network/quran/audio/$rate/$id/$ayah.mp3';
  String url(int ayah) => _url(bitrate, ayah);
  String saveUrl(int ayah) => _url(saveBitrate, ayah);
}
