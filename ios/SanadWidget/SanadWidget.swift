import WidgetKit
import SwiftUI

// نفس المفاتيح التي يكتبها pushWirdToHomeWidget في lib/services/sync_service.dart
private let appGroupId = "group.com.sanad.app"
private let defaultText = "قُلْ هُوَ اللَّهُ أَحَدٌ (١) اللَّهُ الصَّمَدُ (٢) لَمْ يَلِدْ وَلَمْ يُولَدْ (٣) وَلَمْ يَكُن لَهُ كُفُوًا أَحَدٌ (٤)"

// نفس معرّفات lib/models/widget_theme.dart
struct SanadLook {
    let background: Color
    let text: Color
    let accent: Color

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static func named(_ id: String?) -> SanadLook {
        switch id {
        case "emerald": return SanadLook(background: rgb(0x164939), text: rgb(0xFAF7F0), accent: rgb(0xF7E7C4))
        case "gold": return SanadLook(background: rgb(0xF6EBD0), text: rgb(0x1F2D27), accent: rgb(0x1B5E4A))
        case "turquoise": return SanadLook(background: rgb(0x0D4F5D), text: rgb(0xF2FBFA), accent: rgb(0xCDEFEA))
        case "night": return SanadLook(background: rgb(0x151C42), text: rgb(0xFBF6E9), accent: rgb(0xF3DDA6))
        default: return SanadLook(background: rgb(0xFAF7F0), text: rgb(0x1F2D27), accent: rgb(0x1B5E4A))
        }
    }
}

struct SanadEntry: TimelineEntry {
    let date: Date
    let header: String
    let basmalah: String
    let text: String
    let syncStatus: String
    let look: SanadLook
}

struct SanadProvider: TimelineProvider {
    func placeholder(in context: Context) -> SanadEntry {
        SanadEntry(
            date: Date(),
            header: "سند · ٤ سطور يومياً",
            basmalah: "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ",
            text: defaultText,
            syncStatus: "محلي",
            look: .named(nil)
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
            syncStatus: prefs?.string(forKey: "sync_status") ?? "محلي",
            look: .named(prefs?.string(forKey: "widget_theme"))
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
                    .foregroundColor(entry.look.accent)
                Spacer()
                Text(entry.syncStatus)
                    .font(.caption2)
                    .foregroundColor(entry.look.accent)
            }
            Divider()
            if !entry.basmalah.isEmpty {
                Text(entry.basmalah)
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .foregroundColor(entry.look.accent)
            }
            Text(entry.text)
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundColor(entry.look.text)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.45)

            Spacer(minLength: 2)
            HStack {
                Text("حفظتها")
                    .font(.caption.bold())
                    .foregroundColor(entry.look.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(entry.look.accent)
                    .clipShape(Capsule())
                Spacer()
            }
        }
        .padding(12)
        .environment(\.layoutDirection, .rightToLeft)
        .widgetURL(URL(string: "sanad://recite?homeWidget"))
        .containerBackground(entry.look.background, for: .widget)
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
