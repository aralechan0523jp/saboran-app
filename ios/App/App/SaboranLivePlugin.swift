import Foundation
import UIKit
import Capacitor
import ActivityKit
import UserNotifications
import WidgetKit
import AVFoundation
import StoreKit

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
        CAPPluginMethod(name: "scheduleReservationNotifications", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPremiumProduct", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPremiumStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "purchasePremium", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "restorePremium", returnType: CAPPluginReturnPromise)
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
    // 有料プラン: 承認待ち・更新・解約などの取引変化をJSへ知らせる
    private var premiumUpdatesTask: Task<Void, Never>?
    override public func load() {
        super.load()
        if #available(iOS 15.0, *) {
            premiumUpdatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let transaction) = update {
                        await transaction.finish()
                        let st = await self?.premiumStatus() ?? ["active": false]
                        self?.notifyListeners("premiumChanged", data: st)
                    }
                }
            }
        }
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

    // ---------- 有料プラン（StoreKit 2） ----------
    // 月260円・買った人だけに効く。加入中はJS側でトークンを減らさない。
    private let premiumProductId = "jp.odimai.saboran.premium.monthly"

    @available(iOS 15.0, *)
    private func premiumStatus() async -> [String: Any] {
        var active = false
        var expiresAt: Double = 0
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == premiumProductId,
                  transaction.revocationDate == nil else { continue }
            if let exp = transaction.expirationDate {
                if exp > Date() { active = true; expiresAt = exp.timeIntervalSince1970 * 1000 }
            } else {
                active = true
            }
        }
        return ["active": active, "expiresAt": expiresAt]
    }

    @objc func getPremiumStatus(_ call: CAPPluginCall) {
        guard #available(iOS 15.0, *) else { call.resolve(["active": false, "expiresAt": 0]); return }
        Task { call.resolve(await premiumStatus()) }
    }

    @objc func getPremiumProduct(_ call: CAPPluginCall) {
        guard #available(iOS 15.0, *) else { call.resolve([:]); return }
        Task {
            do {
                let products = try await Product.products(for: [premiumProductId])
                guard let product = products.first else { call.resolve([:]); return }
                var result = await premiumStatus()
                result["displayPrice"] = product.displayPrice
                result["displayName"] = product.displayName
                call.resolve(result)
            } catch {
                call.resolve(["error": "\(error)"])
            }
        }
    }

    @objc func purchasePremium(_ call: CAPPluginCall) {
        guard #available(iOS 15.0, *) else { call.resolve(["active": false]); return }
        Task { @MainActor in
            do {
                let products = try await Product.products(for: [premiumProductId])
                guard let product = products.first else {
                    call.resolve(["active": false, "error": "product not found"]); return
                }
                let result = try await product.purchase()
                switch result {
                case .success(let verification):
                    if case .verified(let transaction) = verification {
                        await transaction.finish()
                        call.resolve(await premiumStatus())
                    } else {
                        call.resolve(["active": false, "error": "unverified"])
                    }
                case .userCancelled:
                    call.resolve(["active": false, "cancelled": true])
                case .pending:
                    call.resolve(["active": false, "pending": true])
                @unknown default:
                    call.resolve(["active": false])
                }
            } catch {
                call.resolve(["active": false, "error": "\(error)"])
            }
        }
    }

    @objc func restorePremium(_ call: CAPPluginCall) {
        guard #available(iOS 15.0, *) else { call.resolve(["active": false]); return }
        Task {
            do {
                try await AppStore.sync()
                call.resolve(await premiumStatus())
            } catch {
                call.resolve(["active": false, "error": "\(error)"])
            }
        }
    }
}
