/// نظام دعوة الأصدقاء والعائلة والمكافآت (بدون قفل القرآن!)
/// المبدأ: «الدال على الخير كفاعله» — نفتح مكافآت تشجيعية (ثيمات ودجت، تجميد السلسلة، أوسمة)
/// دون منع المستخدم أبداً من القراءة أو الحفظ.
class ReferralRewards {
  static String buildInviteLink(String refCode) =>
      'https://pensellai.github.io/sanad/?ref=$refCode';

  static List<String> unlockedRewards(int shareCount) {
    final rewards = <String>[];
    if (shareCount >= 1) rewards.add('ثيم الودجت: الزمرد الليلي');
    if (shareCount >= 2) rewards.add('تذكرة تجميد السلسلة (Streak Freeze)');
    if (shareCount >= 3) rewards.add('وسام ناشر الخير + ثيم الذهب الأندلسي');
    return rewards;
  }
}
