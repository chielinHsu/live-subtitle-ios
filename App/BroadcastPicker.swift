import ReplayKit
import SwiftUI
import UIKit

/// 系統的「螢幕錄製」選擇鈕。按下後會跳出系統面板，選「即時字幕」開始錄製，
/// 擴充才拿得到其他 App 的聲音。
struct BroadcastPickerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 52, height: 52))
        picker.preferredExtension = BroadcastExtension.bundleIdentifier
        picker.showsMicrophoneButton = false
        for case let button as UIButton in picker.subviews {
            button.imageView?.tintColor = .white
        }
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

enum BroadcastExtension {
    /// 從 App 內嵌的擴充讀出實際的 bundle id。
    /// 側載工具重新簽章時會改寫 bundle id，不能寫死。
    static let bundleIdentifier: String? = {
        guard let plugins = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)
        else { return nil }
        for url in items where url.pathExtension == "appex" {
            if let id = Bundle(url: url)?.bundleIdentifier {
                return id
            }
        }
        return nil
    }()
}
