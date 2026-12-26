import WidgetKit
import SwiftUI
import ActivityKit

struct Entry: TimelineEntry { let date: Date; let title: String; let taskName: String; let endsAt: Date?; let isBreak: Bool; let isPaused: Bool; let remainingSec: Int }
func formatRemaining(_ sec: Int) -> String {
    let s = max(0, sec)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
    return String(format: "%02d:%02d", s / 60, s % 60)
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .init(date: Date(), title: "サボらん", taskName: "", endsAt: nil, isBreak: false, isPaused: false, remainingSec: 0) }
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
                     isBreak: d?.bool(forKey: "isBreak") ?? false,
                     isPaused: d?.bool(forKey: "isPaused") ?? false,
                     remainingSec: d?.integer(forKey: "remainingSec") ?? 0)
    }
}
private extension Color {
    static let saboranPink = Color(red: 253/255, green: 226/255, blue: 233/255)
    static let saboranPinkText = Color(red: 90/255, green: 40/255, blue: 55/255)
    static let saboranBlue = Color(red: 220/255, green: 240/255, blue: 250/255)
    static let saboranBlueText = Color(red: 40/255, green: 70/255, blue: 95/255)
}
private struct SaboranCharacter: View {
    var size: CGFloat
    var body: some View {
        Image("saboran")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}
private struct WidgetBackground: ViewModifier {
    let color: Color
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(color, for: .widget)
        } else {
            content.padding().background(color)
        }
    }
}
struct SaboranWidgetView: View {
    var entry: Entry
    @Environment(\.widgetFamily) private var family
    private var background: Color { entry.isBreak ? .saboranBlue : .saboranPink }
    private var foreground: Color { entry.isBreak ? .saboranBlueText : .saboranPinkText }
    @ViewBuilder private var remaining: some View {
        if entry.isPaused {
            Text(formatRemaining(entry.remainingSec))
        } else if let endsAt = entry.endsAt, endsAt > Date() {
            Text(timerInterval: Date()...endsAt, countsDown: true)
        } else {
            Text("--:--")
        }
    }
    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        SaboranCharacter(size: 38)
                        Text(entry.title).font(.headline).lineLimit(1)
                    }
                    remaining.font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    if !entry.taskName.isEmpty { Text(entry.taskName).font(.caption).lineLimit(1).opacity(0.75) }
                }
            } else {
                HStack(spacing: 12) {
                    SaboranCharacter(size: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).font(.headline).lineLimit(1)
                        if !entry.taskName.isEmpty { Text(entry.taskName).font(.caption).lineLimit(1).opacity(0.75) }
                    }
                    Spacer(minLength: 4)
                    remaining.font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                }
            }
        }
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .modifier(WidgetBackground(color: background))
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
            HStack(spacing: 12) {
                SaboranCharacter(size: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title).font(.headline).lineLimit(1)
                    if !context.state.taskName.isEmpty { Text(context.state.taskName).font(.caption).lineLimit(1).opacity(0.75) }
                }
                Spacer(minLength: 4)
                if context.state.isPaused {
                    Text(formatRemaining(context.state.remainingSec))
                        .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                } else {
                    Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                        .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            .foregroundStyle(context.state.isBreak ? Color.saboranBlueText : Color.saboranPinkText)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .activityBackgroundTint(context.state.isBreak ? .saboranBlue : .saboranPink)
            .activitySystemActionForegroundColor(context.state.isBreak ? .saboranBlueText : .saboranPinkText)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        SaboranCharacter(size: 34)
                        Text(context.state.title).font(.headline).lineLimit(1)
                    }
                    .foregroundStyle(context.state.isBreak ? Color.saboranBlue : Color.saboranPink)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isPaused { Text(formatRemaining(context.state.remainingSec)).font(.title3.bold()).monospacedDigit() }
                    else { Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true).font(.title3.bold()).monospacedDigit() }
                }
                if !context.state.taskName.isEmpty {
                    DynamicIslandExpandedRegion(.bottom) {
                        Text(context.state.taskName).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                SaboranCharacter(size: 24)
            } compactTrailing: {
                if context.state.isPaused { Text(formatRemaining(context.state.remainingSec)).monospacedDigit() }
                else { Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true).monospacedDigit() }
            } minimal: {
                SaboranCharacter(size: 24)
            }
            .keylineTint(context.state.isBreak ? .saboranBlue : .saboranPink)
        }
    }
}
@main struct SaboranWidgetBundle: WidgetBundle {
    var body: some Widget {
        SaboranHomeWidget()
        if #available(iOS 16.2, *) { SaboranLiveWidget() }
    }
}
