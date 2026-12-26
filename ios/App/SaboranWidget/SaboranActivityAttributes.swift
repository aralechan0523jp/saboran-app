import ActivityKit
import Foundation

struct SaboranActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var taskName: String
        var endsAt: Date
        var isBreak: Bool
        var isPaused: Bool
        var remainingSec: Int
    }
    var appName: String
}
