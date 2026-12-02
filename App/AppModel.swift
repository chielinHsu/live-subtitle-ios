import Foundation
import SwiftUI

enum SpeechLanguage: String, CaseIterable, Identifiable {
    case auto, zh, en, ja, ko, yue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自動判斷"
        case .zh: return "中文"
        case .en: return "英文"
        case .ja: return "日文"
        case .ko: return "韓文"
        case .yue: return "粵語"
        }
    }
}

/// 整個 App 的流程：模型 → 接收聲音 → 辨識 → 轉繁體／翻譯 → 子母畫面與紀錄。
@MainActor
final class AppModel: ObservableObject {
    let models = ModelStore()
    let pip = PiPSubtitleController()
    let store = SubtitleStore()

    @Published private(set) var isRunning = false
    @Published private(set) var isLoading = false
    @Published private(set) var isCapturing = false
    @Published private(set) var message = ""

    @Published var language: SpeechLanguage {
        didSet { defaults.set(language.rawValue, forKey: "language") }
    }
    @Published var translationMode: TranslationMode {
        didSet { defaults.set(translationMode.rawValue, forKey: "translationMode") }
    }
    @Published var bilingual: Bool {
        didSet { defaults.set(bilingual, forKey: "bilingual"); refreshPiP() }
    }
    @Published var fontScale: Double {
        didSet { defaults.set(fontScale, forKey: "fontScale"); refreshPiP() }
    }
    @Published var geminiModel: String {
        didSet { defaults.set(geminiModel, forKey: "geminiModel") }
    }
    @Published var geminiKey: String {
        didSet { Keychain.set(geminiKey, for: "geminiKey") }
    }

    private let defaults = UserDefaults.standard
    private let server = AudioServer()
    private let pipeline = SpeechPipeline()
    private let keepAlive = KeepAlive()

    /// 需要翻成中文的來源語言。
    private let foreign: Set<String> = ["en", "ja", "ko"]

    init() {
        let defaults = UserDefaults.standard
        language = SpeechLanguage(rawValue: defaults.string(forKey: "language") ?? "") ?? .auto
        translationMode = TranslationMode(rawValue: defaults.string(forKey: "translationMode") ?? "") ?? .off
        bilingual = defaults.object(forKey: "bilingual") as? Bool ?? true
        fontScale = defaults.object(forKey: "fontScale") as? Double ?? 1.0
        geminiModel = defaults.string(forKey: "geminiModel") ?? GeminiTranslator.defaultModel
        geminiKey = Keychain.get("geminiKey")
    }

    // MARK: - 開始／停止

    func start() {
        guard !isRunning, !isLoading else { return }
        guard models.state == .ready else {
            message = "請先下載辨識模型。"
            return
        }
        isLoading = true
        message = "載入模型中…"

        pipeline.onOutput = { [weak self] output in
            Task { @MainActor in self?.handle(output) }
        }
        pipeline.load(
            modelPath: models.path("model.int8.onnx"),
            tokensPath: models.path("tokens.txt"),
            vadPath: models.path("silero_vad.onnx"),
            language: language.rawValue
        ) { [weak self] ok in
            Task { @MainActor in self?.didLoad(ok) }
        }
    }

    private func didLoad(_ ok: Bool) {
        isLoading = false
        guard ok else {
            message = "模型檔案不完整，請到設定重新下載。"
            models.refresh()
            return
        }

        let pipeline = self.pipeline
        server.onSamples = { samples in
            pipeline.feed(samples)
        }
        server.onConnectionChange = { [weak self] connected in
            Task { @MainActor in
                guard let self else { return }
                self.isCapturing = connected
                if self.isRunning {
                    self.message = connected ? "正在聽聲音。" : "已就緒，請按下方圓鈕開始螢幕錄製來抓聲音。"
                }
            }
        }
        do {
            try server.start()
        } catch {
            message = "無法啟動本機接收：\(error.localizedDescription)"
            pipeline.unload()
            return
        }

        keepAlive.start()
        pip.setUp()
        store.beginSessionIfNeeded()
        isRunning = true
        message = "已就緒，請按下方圓鈕開始螢幕錄製來抓聲音。"
        refreshPiP()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        isCapturing = false
        // 關掉連線後，擴充會自己結束螢幕錄製。
        server.stop()
        pipeline.unload()
        pip.tearDown()
        keepAlive.stop()
        store.partial = ""
        message = "已停止。"
    }

    // MARK: - 辨識結果

    private func handle(_ output: SpeechPipeline.Output) {
        guard isRunning else { return }
        let lang = output.lang.isEmpty && language != .auto ? language.rawValue : output.lang
        // 中文與粵語一律轉成台灣繁體；其他語言保留原文。
        let text = foreign.contains(lang) ? output.text : TextConverter.toTaiwanTraditional(output.text)

        guard output.isFinal else {
            store.partial = text
            refreshPiP()
            return
        }

        store.partial = ""
        guard !text.isEmpty else {
            refreshPiP()
            return
        }
        let id = store.append(text: text, lang: lang, duration: output.duration)
        refreshPiP()

        guard translationMode != .off, foreign.contains(lang) else { return }
        let mode = translationMode
        let key = geminiKey
        let model = geminiModel
        Task { [weak self] in
            let translated: String?
            switch mode {
            case .gemini:
                translated = await GeminiTranslator.translate(text, from: lang, apiKey: key, model: model)
            case .local:
                translated = await LocalTranslation.translate(text, from: lang)
            case .off:
                translated = nil
            }
            guard let self, let translated, !translated.isEmpty else { return }
            self.store.setTranslation(TextConverter.toTaiwanTraditional(translated), for: id)
            self.refreshPiP()
        }
    }

    /// 子母畫面上的字：說話中顯示暫時字幕，否則顯示最後一句（有譯文就以譯文為主）。
    private func refreshPiP() {
        var primary = ""
        var secondary = ""
        if !store.partial.isEmpty {
            primary = store.partial
        } else if let last = store.entries.last {
            if let translation = last.translation, !translation.isEmpty {
                primary = translation
                secondary = bilingual ? last.original : ""
            } else {
                primary = last.original
            }
        }
        pip.update(primary: primary, secondary: secondary, fontScale: fontScale)
    }
}
