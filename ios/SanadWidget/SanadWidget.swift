import WidgetKit
import SwiftUI

// نفس المفاتيح التي يكتبها pushWirdToHomeWidget في lib/services/sync_service.dart
private let appGroupId = "group.com.sanad.app"
private let defaultText = "قُلْ هُوَ اللَّهُ أَحَدٌ (١) اللَّهُ الصَّمَدُ (٢) لَمْ يَلِدْ وَلَمْ يُولَدْ (٣) وَلَمْ يَكُن لَهُ كُفُوًا أَحَدٌ (٤)"

struct SanadEntry: TimelineEntry {
    let date: Date
    let header: String
    let basmalah: String
    let text: String
    let syncStatus: String
}

struct SanadProvider: TimelineProvider {
    func placeholder(in context: Context) -> SanadEntry {
        SanadEntry(
            date: Date(),
            header: "سند · ٤ سطور يومياً",
            basmalah: "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ",
            text: defaultText,
            syncStatus: "محلي"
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
            basmalah: prefs?.string(forKey: "wird_basmalah") ?? "",
            text: prefs?.string(forKey: "wird_text") ?? defaultText,
            syncStatus: prefs?.string(forKey: "sync_status") ?? "محلي"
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
            if !entry.basmalah.isEmpty {
                Text(entry.basmalah)
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.29))
            }
            Text(entry.text)
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundColor(Color(red: 0.12, green: 0.18, blue: 0.15))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)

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
        .widgetURL(URL(string: "sanad://recite?homeWidget"))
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
