import WidgetKit
import SwiftUI
import ActivityKit

struct Entry: TimelineEntry { let date: Date; let title: String; let taskName: String; let endsAt: Date?; let isBreak: Bool }
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .init(date: Date(), title: "サボらん", taskName: "", endsAt: nil, isBreak: false) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [load()], policy: .after(Date().addingTimeInterval(60))))
    }
    func load() -> Entry {
        let d = UserDefaults(suiteName: "group.jp.odimai.saboran")
        let ms = d?.double(forKey: "endsAt") ?? 0
        return .init(date: Date(), title: d?.string(forKey: "title") ?? "サボらん",
                     taskName: d?.string(forKey: "taskName") ?? "",
                     endsAt: ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : nil,
                     isBreak: d?.bool(forKey: "isBreak") ?? false)
    }
}
struct SaboranWidgetView: View {
    var entry: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("🌵 \(entry.title)").font(.headline)
            if let endsAt = entry.endsAt, endsAt > Date() {
                Text(timerInterval: Date()...endsAt, countsDown: true)
                    .font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit()
                if !entry.taskName.isEmpty { Text(entry.taskName).font(.caption).lineLimit(1) }
            } else { Text("タイマー待機中").foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(entry.isBreak ? Color.blue.opacity(0.12) : Color.pink.opacity(0.12), for: .widget)
    }
}
struct SaboranHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SaboranHomeWidget", provider: Provider()) { SaboranWidgetView(entry: $0) }
            .configurationDisplayName("サボらんタイマー")
            .description("タイマー・休憩の残り時間")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
@available(iOS 16.2, *)
struct SaboranLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SaboranActivityAttributes.self) { context in
            HStack {
                Text("🌵").font(.title)
                VStack(alignment: .leading) {
                    Text(context.state.title).font(.headline)
                    if !context.state.taskName.isEmpty { Text(context.state.taskName).font(.caption).lineLimit(1) }
                }
                Spacer()
                Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                    .font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
            }.padding().activityBackgroundTint(context.state.isBreak ? .blue.opacity(0.15) : .pink.opacity(0.15))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("🌵 \(context.state.title)") }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true).monospacedDigit()
                }
            } compactLeading: { Text("🌵") } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true).monospacedDigit()
            } minimal: { Text("🌵") }
        }
    }
}
@main struct SaboranWidgetBundle: WidgetBundle {
    var body: some Widget {
        SaboranHomeWidget()
        if #available(iOS 16.2, *) { SaboranLiveWidget() }
    }
}
