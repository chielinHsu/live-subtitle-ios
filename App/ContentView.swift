import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var models: ModelStore
    @EnvironmentObject private var pip: PiPSubtitleController
    @EnvironmentObject private var store: SubtitleStore

    var body: some View {
        NavigationStack {
            List {
                if models.state != .ready {
                    Section("辨識模型") {
                        ModelDownloadView()
                    }
                }

                Section {
                    // 子母畫面的來源圖層必須留在畫面上，系統才允許開啟子母畫面。
                    SubtitleLayerView(layer: pip.displayLayer)
                        .aspectRatio(4, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                } header: {
                    Text("字幕預覽")
                } footer: {
                    if !model.message.isEmpty {
                        Text(model.message)
                    }
                }

                Section("辨識") {
                    Picker("語言", selection: $model.language) {
                        ForEach(SpeechLanguage.allCases) { Text($0.title).tag($0) }
                    }
                    .disabled(model.isRunning || model.isLoading)

                    Picker("翻譯成中文", selection: $model.translationMode) {
                        ForEach(TranslationMode.allCases) { Text($0.title).tag($0) }
                    }
                    if model.translationMode != .off {
                        Toggle("中文＋原文雙語", isOn: $model.bilingual)
                    }
                    if model.translationMode == .local, !LocalTranslation.isAvailable {
                        Text("本機翻譯需要 iOS 18 以上。")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    if model.translationMode == .gemini, model.geminiKey.isEmpty {
                        Text("請到設定填入 Gemini API 金鑰。")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    controls
                } footer: {
                    Text("步驟：① 開始字幕 ② 按圓鈕、選「即時字幕」開始直播 ③ 開子母畫面，再切到要看的影片或直播。")
                }

                Section {
                    NavigationLink("字幕紀錄（\(store.entries.count)）") { HistoryView() }
                    NavigationLink("設定") { SettingsView() }
                    NavigationLink("使用說明與限制") { HelpView() }
                }
            }
            .navigationTitle("即時字幕")
        }
    }

    @ViewBuilder
    private var controls: some View {
        if model.isRunning {
            HStack(spacing: 14) {
                BroadcastPickerButton()
                    .frame(width: 52, height: 52)
                    .background(model.isCapturing ? Color.red : Color.accentColor, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isCapturing ? "正在抓取聲音" : "按圓鈕開始抓取聲音")
                        .font(.headline)
                    Text(model.isCapturing ? "再按一次圓鈕可停止螢幕錄製" : "系統面板會寫「螢幕錄製／直播」，只取聲音、不存畫面")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                pip.isActive ? pip.stop() : pip.start()
            } label: {
                Label(pip.isActive ? "關閉子母畫面" : "開啟子母畫面字幕",
                      systemImage: pip.isActive ? "pip.exit" : "pip.enter")
            }
            .disabled(!pip.isSupported)

            if !pip.isSupported {
                Text("這台裝置不支援子母畫面。").font(.footnote).foregroundStyle(.orange)
            }
            if let error = pip.lastError {
                Text("子母畫面無法開啟：\(error)").font(.footnote).foregroundStyle(.red)
            }

            Button(role: .destructive) {
                model.stop()
            } label: {
                Label("停止", systemImage: "stop.fill")
            }
        } else {
            Button {
                model.start()
            } label: {
                if model.isLoading {
                    HStack {
                        ProgressView()
                        Text("載入模型中…")
                    }
                } else {
                    Label("開始字幕", systemImage: "captions.bubble.fill")
                        .font(.headline)
                }
            }
            .disabled(model.isLoading || models.state != .ready)
        }
    }
}

struct ModelDownloadView: View {
    @EnvironmentObject private var models: ModelStore

    var body: some View {
        switch models.state {
        case .ready:
            Label("模型已下載", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .missing:
            VStack(alignment: .leading, spacing: 8) {
                Text("第一次使用要下載 SenseVoice 辨識模型（約 240MB），建議用 Wi-Fi。下載後辨識都在本機執行，聲音不會上傳。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("下載模型") { models.download() }
                    .buttonStyle(.borderedProminent)
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: progress) {
                    Text("下載中 \(Int(progress * 100))%")
                }
                Text("下載期間請讓 App 留在前景。").font(.footnote).foregroundStyle(.secondary)
                Button("取消", role: .cancel) { models.cancel() }
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 8) {
                Text("下載失敗：\(reason)").font(.footnote).foregroundStyle(.red)
                Button("重試") { models.download() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
