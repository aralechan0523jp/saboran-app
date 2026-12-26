import Foundation
import UIKit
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
        CAPPluginMethod(name: "getPermissionStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "registerPush", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "playSound", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopSound", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scheduleReservationNotifications", returnType: CAPPluginReturnPromise)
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
    // APNs: AppDelegate が受けた端末トークンを JS へ渡す
    override public func load() {
        NotificationCenter.default.addObserver(forName: Notification.Name("SaboranPushToken"), object: nil, queue: .main) { [weak self] note in
            if let token = note.userInfo?["token"] as? String {
                self?.notifyListeners("pushToken", data: ["token": token])
            }
        }
    }
    @objc func registerPush(_ call: CAPPluginCall) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
            }
            call.resolve(["granted": granted, "error": error?.localizedDescription ?? ""])
        }
    }
    // 最初の画面で許可を聞くかどうかの判定用。
    // Live Activity は許可ダイアログを出す仕組みがなく初期ONのため、状態だけ返す。
    @objc func getPermissionStatus(_ call: CAPPluginCall) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status: String
            switch settings.authorizationStatus {
            case .notDetermined: status = "notDetermined"
            case .denied: status = "denied"
            case .authorized: status = "authorized"
            case .provisional: status = "provisional"
            case .ephemeral: status = "ephemeral"
            @unknown default: status = "unknown"
            }
            var liveEnabled = true
            if #available(iOS 16.2, *) {
                liveEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
            }
            call.resolve(["notifications": status, "liveActivitiesEnabled": liveEnabled])
        }
    }
    @objc func requestNotifications(_ call: CAPPluginCall) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            call.resolve(["granted": granted, "error": error?.localizedDescription ?? ""])
        }
    }

    // サボらん側の予約ローカル通知。既存の予約通知を全て消して張り直す。
    // アプリ表示中の抑制は AppDelegate.willPresent で行う。
    @objc func scheduleReservationNotifications(_ call: CAPPluginCall) {
        let items = call.getArray("items", JSObject.self) ?? []
        let requestPermission = call.getBool("requestPermission") ?? false
        let center = UNUserNotificationCenter.current()
        let schedule = {
            center.getPendingNotificationRequests { pending in
                let old = pending.map(\.identifier).filter { $0.hasPrefix("saboran-reserve-") }
                center.removePendingNotificationRequests(withIdentifiers: old)
                var scheduled = 0
                for item in items {
                    guard let id = item["id"] as? String, id.hasPrefix("saboran-reserve-"),
                          let atMs = (item["at"] as? NSNumber)?.doubleValue else { continue }
                    let date = Date(timeIntervalSince1970: atMs / 1000)
                    guard date.timeIntervalSinceNow > 1 else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = item["title"] as? String ?? "予約の時間だよ"
                    content.body = item["body"] as? String ?? "スマホを置いてね"
                    content.sound = .default
                    let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                    scheduled += 1
                }
                call.resolve(["scheduled": scheduled])
            }
        }
        if requestPermission && !items.isEmpty {
            center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in schedule() }
        } else {
            schedule()
        }
    }
}
