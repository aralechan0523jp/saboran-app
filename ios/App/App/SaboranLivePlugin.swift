import Foundation
import Capacitor
import ActivityKit
import UserNotifications
import WidgetKit

@objc(SaboranLivePlugin)
public class SaboranLivePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "SaboranLivePlugin"
    public let jsName = "SaboranLive"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "update", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "end", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestNotifications", returnType: CAPPluginReturnPromise)
    ]
    private let groupId = "group.jp.odimai.saboran"
    private func save(_ call: CAPPluginCall) {
        let d = UserDefaults(suiteName: groupId)
        d?.set(call.getString("title") ?? "", forKey: "title")
        d?.set(call.getString("taskName") ?? "", forKey: "taskName")
        d?.set(call.getDouble("endsAt") ?? 0, forKey: "endsAt")
        d?.set(call.getBool("isBreak") ?? false, forKey: "isBreak")
        d?.set(call.getBool("isPaused") ?? false, forKey: "isPaused")
        d?.set(call.getInt("remainingSec") ?? 0, forKey: "remainingSec")
        WidgetCenter.shared.reloadAllTimelines()
    }
    private func state(_ call: CAPPluginCall) -> SaboranActivityAttributes.ContentState {
        .init(title: call.getString("title") ?? "サボらん中",
              taskName: call.getString("taskName") ?? "",
              endsAt: Date(timeIntervalSince1970: (call.getDouble("endsAt") ?? 0) / 1000),
              isBreak: call.getBool("isBreak") ?? false,
              isPaused: call.getBool("isPaused") ?? false,
              remainingSec: call.getInt("remainingSec") ?? 0)
    }
    @objc func start(_ call: CAPPluginCall) {
        save(call)
        guard #available(iOS 16.2, *) else { call.resolve(["started": false]); return }
        Task { @MainActor in
            do {
                guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                    call.resolve(["started": false, "error": "Live Activities are disabled"]); return
                }
                for a in Activity<SaboranActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
                _ = try Activity.request(attributes: SaboranActivityAttributes(appName: "サボらん"),
                    content: .init(state: state(call), staleDate: state(call).endsAt), pushType: nil)
                call.resolve(["started": true])
            } catch { call.resolve(["started": false, "error": "\(error)"]) }
        }
    }
    @objc func update(_ call: CAPPluginCall) {
        save(call)
        guard #available(iOS 16.2, *) else { call.resolve(); return }
        Task { @MainActor in
            let s = state(call)
            if let a = Activity<SaboranActivityAttributes>.activities.first {
                await a.update(.init(state: s, staleDate: s.endsAt))
            }
            call.resolve()
        }
    }
    @objc func end(_ call: CAPPluginCall) {
        let d = UserDefaults(suiteName: groupId)
        d?.removeObject(forKey: "endsAt"); d?.removeObject(forKey: "title"); d?.removeObject(forKey: "isPaused"); d?.removeObject(forKey: "remainingSec")
        WidgetCenter.shared.reloadAllTimelines()
        guard #available(iOS 16.2, *) else { call.resolve(); return }
        Task { @MainActor in
            for a in Activity<SaboranActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
            call.resolve()
        }
    }
    @objc func requestNotifications(_ call: CAPPluginCall) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            call.resolve(["granted": granted, "error": error?.localizedDescription ?? ""])
        }
    }
}
