import SwiftUI
import UIKit

// MARK: - 字幕紀錄

struct HistoryView: View {
    @EnvironmentObject private var store: SubtitleStore
    @State private var shared: SharedFile?
    @State private var confirmClear = false

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(store.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        if let translation = entry.translation, !translation.isEmpty {
                            Text(translation)
                            Text(entry.original).font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text(entry.original)
                        }
                    }
                    .textSelection(.enabled)
                    .id(entry.id)
                }
                if !store.partial.isEmpty {
                    Text(store.partial).foregroundStyle(.secondary).id(-1)
                }
            }
            .overlay {
                if store.entries.isEmpty, store.partial.isEmpty {
                    Text("還沒有字幕").foregroundStyle(.secondary)
                }
            }
            .onChange(of: store.entries.count) { _ in
                if let last = store.entries.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .navigationTitle("字幕紀錄")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("匯出 TXT") { share(store.exportTXT()) }
                    Button("匯出 SRT") { share(store.exportSRT()) }
                    Button("清除紀錄", role: .destructive) { confirmClear = true }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(store.entries.isEmpty)
            }
        }
        .sheet(item: $shared) { file in
            ActivityView(items: [file.url])
        }
        .confirmationDialog("清除所有字幕紀錄？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { store.clear() }
        }
    }

    private func share(_ url: URL?) {
        if let url {
            shared = SharedFile(url: url)
        }
    }
}

struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - 設定

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var models: ModelStore
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section("字幕") {
                VStack(alignment: .leading) {
                    Text("子母畫面字級 \(Int(model.fontScale * 100))%")
                    Slider(value: $model.fontScale, in: 0.6...1.4, step: 0.1)
                }
                Toggle("中文＋原文雙語", isOn: $model.bilingual)
            }

            Section {
                SecureField("API 金鑰", text: $model.geminiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("模型名稱", text: $model.geminiModel)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Gemini 輔助翻譯（選用）")
            } footer: {
                Text("辨識照樣在本機執行，只把辨識出的文字送到 Google Gemini 翻譯。金鑰存在這台裝置的鑰匙圈，可到 Google AI Studio 免費申請。")
            }

            Section("辨識模型") {
                ModelDownloadView()
                if models.state == .ready {
                    Button("刪除模型（約 240MB）", role: .destructive) { confirmDelete = true }
                        .disabled(model.isRunning || model.isLoading)
                }
            }

            Section("關於") {
                LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                LabeledContent("辨識引擎", value: "SenseVoice（sherpa-onnx）")
            }
        }
        .navigationTitle("設定")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("刪除辨識模型？下次使用要重新下載。", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("刪除", role: .destructive) { models.deleteAll() }
        }
    }
}

// MARK: - 說明

struct HelpView: View {
    var body: some View {
        List {
            Section("怎麼用") {
                Text("1. 按「開始字幕」載入模型。")
                Text("2. 按圓鈕，系統面板選「即時字幕」→「開始直播」。這一步是讓 App 拿到其他 App 的聲音，畫面不會被儲存或上傳。")
                Text("3. 按「開啟子母畫面字幕」，再切到 YouTube、直播等 App，字幕小視窗會浮在上面，可以拖曳、用兩指縮放。")
                Text("4. 看完回到這裡按「停止」，螢幕錄製會一起結束。")
            }
            Section("已知限制") {
                Text("iOS 不允許 App 在其他 App 上疊視窗，所以字幕只能用子母畫面顯示；影片進全螢幕時子母畫面仍在，但會蓋住一部分畫面。")
                Text("Netflix、Disney+ 這類有版權保護的 App 抓不到聲音。")
                Text("執行時狀態列會出現螢幕錄製的紅色標示，這是系統規定。")
                Text("SenseVoice 是講完一小段才定稿的模型，說話中顯示的是暫時字幕，定稿時可能會改字。")
                Text("本機翻譯使用系統的翻譯功能，需要 iOS 18 以上，第一次翻某個語言時系統會要求下載語言包（請在 App 內完成）。")
                Text("iOS 版沒有台語辨識、讀畫面字幕與「只聽指定 App」：前兩者模型太大或系統不開放，後者 iOS 只提供整台裝置的聲音。")
            }
        }
        .navigationTitle("使用說明與限制")
        .navigationBarTitleDisplayMode(.inline)
    }
}
