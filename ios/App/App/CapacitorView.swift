import SwiftUI
import Capacitor

// App target 内のローカルプラグインは cap sync が生成する
// capacitor.config.json の packageClassList に入らないため、
// ここで明示的に登録する（登録しないと JS からの呼び出しが届かない）。
class SaboranBridgeViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(SaboranLivePlugin())
    }
}

public struct CapacitorView: UIViewControllerRepresentable {
    public func makeUIViewController(context: Context) -> CAPBridgeViewController {
        SaboranBridgeViewController()
    }

    public func updateUIViewController(_ vc: CAPBridgeViewController, context: Context) {}
}
