import WidgetKit
import SwiftUI

private let appGroupId = "group.com.sanad.app"

struct SanadEntry: TimelineEntry {
    let date: Date
    let header: String
    let line1: String
    let line2: String
    let line3: String
    let line4: String
    let syncStatus: String
}

struct SanadProvider: TimelineProvider {
    func placeholder(in context: Context) -> SanadEntry {
        SanadEntry(
            date: Date(),
            header: "سند · ٤ سطور يومياً",
            line1: "تَبَارَكَ الَّذِي بِيَدِهِ الْمُلْكُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
            line2: "الَّذِي خَلَقَ الْمَوْتَ وَالْحَيَاةَ لِيَبْلُوَكُمْ أَيُّكُمْ أَحْسَنُ",
            line3: "عَمَلًا وَهُوَ الْعَزِيزُ الْغَفُورُ",
            line4: "طِبَاقًا مَا تَرَى فِي خَلْقِ الرَّحْمَنِ مِن تَفَاوُتٍ",
            syncStatus: "متزامن"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SanadEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SanadEntry>) -> Void) {
        let entry = loadEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadEntry() -> SanadEntry {
        let prefs = UserDefaults(suiteName: appGroupId)
        return SanadEntry(
            date: Date(),
            header: prefs?.string(forKey: "wird_header") ?? "سند · ٤ سطور يومياً",
            line1: prefs?.string(forKey: "wird_line_1") ?? "تَبَارَكَ الَّذِي بِيَدِهِ الْمُلْكُ...",
            line2: prefs?.string(forKey: "wird_line_2") ?? "",
            line3: prefs?.string(forKey: "wird_line_3") ?? "",
            line4: prefs?.string(forKey: "wird_line_4") ?? "",
            syncStatus: prefs?.string(forKey: "sync_status") ?? "متزامن"
        )
    }
}

struct SanadWidgetEntryView: View {
    var entry: SanadProvider.Entry

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(entry.header)
                    .font(.caption.bold())
                    .foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.29))
                Spacer()
                Text(entry.syncStatus)
                    .font(.caption2)
                    .foregroundColor(Color(red: 0.37, green: 0.44, blue: 0.41))
            }
            Divider()
            Group {
                Text(entry.line1)
                Text(entry.line2)
                Text(entry.line3)
                Text(entry.line4)
            }
            .font(.system(size: 14, weight: .semibold, design: .serif))
            .foregroundColor(Color(red: 0.12, green: 0.18, blue: 0.15))
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            Spacer(minLength: 2)
            HStack {
                Text("حفظتها")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Color(red: 0.11, green: 0.37, blue: 0.29))
                    .clipShape(Capsule())
                Spacer()
            }
        }
        .padding(12)
        .environment(\.layoutDirection, .rightToLeft)
        .containerBackground(Color(red: 0.98, green: 0.97, blue: 0.94), for: .widget)
    }
}

@main
struct SanadWidget: Widget {
    let kind: String = "SanadWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SanadProvider()) { entry in
            SanadWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("سند — ٤ سطور يومياً")
        .description("يعرض وردك اليومي من القرآن الكريم مع زر حفظتها.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
