import Foundation
import Capacitor
import ActivityKit
import UserNotifications
import WidgetKit
import AVFoundation

@objc(SaboranLivePlugin)
public class SaboranLivePlugin: CAPPlugin, CAPBridgedPlugin, AVAudioPlayerDelegate {
    public let identifier = "SaboranLivePlugin"
    public let jsName = "SaboranLive"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "update", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "end", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestNotifications", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "playSound", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopSound", returnType: CAPPluginReturnPromise)
    ]
    private let groupId = "group.jp.odimai.saboran"
    private var soundPlayer: AVAudioPlayer?
    // 終了音のネイティブ再生。WebViewの <audio> 再生だとロック画面に
    // 「再生中メディア」として出てしまうため、こちらで鳴らす。
    // mixWithOthers のセッションは Now Playing の対象にならない。
    @objc func playSound(_ call: CAPPluginCall) {
        guard let b64 = call.getString("data"), let data = Data(base64Encoded: b64) else {
            call.resolve(["played": false]); return
        }
        DispatchQueue.main.async {
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
                let player = try AVAudioPlayer(data: data)
                player.delegate = self
                player.numberOfLoops = (call.getBool("loop") ?? false) ? -1 : 0
                player.prepareToPlay()
                self.soundPlayer?.stop()
                self.soundPlayer = player
                call.resolve(["played": player.play()])
            } catch {
                call.resolve(["played": false, "error": "\(error)"])
            }
        }
    }
    @objc func stopSound(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.soundPlayer?.stop()
            self.soundPlayer = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            call.resolve()
        }
    }
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === soundPlayer { soundPlayer = nil }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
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
