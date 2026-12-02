import Foundation
import Security
import SwiftUI

#if canImport(Translation)
import Translation
#endif

enum TranslationMode: String, CaseIterable, Identifiable {
    case off
    case local
    case gemini

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "不翻譯"
        case .local: return "本機翻譯"
        case .gemini: return "Gemini"
        }
    }
}

// MARK: - Gemini

/// 只把辨識出的文字送給 Gemini 翻譯；聲音與辨識都留在本機。
enum GeminiTranslator {
    static let defaultModel = "gemini-2.5-flash-lite"

    private static let languageNames = ["en": "英文", "ja": "日文", "ko": "韓文", "yue": "粵語", "zh": "中文"]

    static func translate(_ text: String, from lang: String, apiKey: String, model: String) async -> String? {
        let name = model.trimmingCharacters(in: .whitespaces).isEmpty ? defaultModel : model
        guard !apiKey.isEmpty,
              let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encoded):generateContent")
        else { return nil }

        let source = languageNames[lang] ?? "外語"
        let instruction = """
        你是即時字幕翻譯員。把使用者給的\(source)字幕翻成台灣慣用的繁體中文，口語、自然、精簡。\
        只輸出譯文本身，不要加引號、說明或原文。
        """
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": instruction]]],
            "contents": [["role": "user", "parts": [["text": text]]]],
            "generationConfig": ["temperature": 0.2],
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]]
        else { return nil }

        let result = parts.compactMap { $0["text"] as? String }.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

// MARK: - 本機翻譯（Apple 翻譯框架，iOS 18 以上）

/// 系統的 TranslationSession 只能從 SwiftUI 的 `.translationTask` 取得，
/// 所以這裡用一個佇列把翻譯請求交給掛在畫面上的 session 處理。
@available(iOS 18.0, *)
@MainActor
final class AppleTranslator: ObservableObject {
    static let shared = AppleTranslator()

    @Published private(set) var configuration: TranslationSession.Configuration?

    private var source = ""
    private var generation = 0
    private var waiting: [(text: String, continuation: CheckedContinuation<String?, Never>)] = []
    private var wake: CheckedContinuation<Void, Never>?

    func translate(_ text: String, from lang: String) async -> String? {
        if lang != source {
            // 換來源語言就要換 session：舊的請求全部放棄，叫醒舊迴圈讓它結束。
            source = lang
            generation += 1
            let dropped = waiting
            waiting.removeAll()
            dropped.forEach { $0.continuation.resume(returning: nil) }
            wake?.resume()
            wake = nil
            configuration = TranslationSession.Configuration(
                source: Locale.Language(identifier: lang),
                target: Locale.Language(identifier: "zh-Hant"))
        }
        return await withCheckedContinuation { c in
            waiting.append((text, c))
            wake?.resume()
            wake = nil
        }
    }

    /// 由 `.translationTask` 呼叫，session 存活期間持續處理佇列。
    func run(session: TranslationSession) async {
        let mine = generation
        while mine == generation, !Task.isCancelled {
            if waiting.isEmpty {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    wake = c
                }
                continue
            }
            let job = waiting.removeFirst()
            let response = try? await session.translate(job.text)
            job.continuation.resume(returning: response?.targetText)
        }
    }
}

@available(iOS 18.0, *)
private struct AppleTranslationHost: ViewModifier {
    @ObservedObject private var translator = AppleTranslator.shared

    func body(content: Content) -> some View {
        content.translationTask(translator.configuration) { session in
            await translator.run(session: session)
        }
    }
}

extension View {
    /// 掛在常駐的根畫面上，讓本機翻譯有 session 可用；iOS 17 以下沒有作用。
    @ViewBuilder
    func localTranslationHost() -> some View {
        if #available(iOS 18.0, *) {
            modifier(AppleTranslationHost())
        } else {
            self
        }
    }
}

enum LocalTranslation {
    static var isAvailable: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    @MainActor
    static func translate(_ text: String, from lang: String) async -> String? {
        if #available(iOS 18.0, *) {
            return await AppleTranslator.shared.translate(text, from: lang)
        }
        return nil
    }
}

// MARK: - 鑰匙圈

/// Gemini API 金鑰存在鑰匙圈，不寫進 UserDefaults。
enum Keychain {
    private static let service = "LiveSubtitle"

    static func get(_ account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
