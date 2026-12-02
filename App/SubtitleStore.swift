import Foundation

struct SubtitleEntry: Identifiable, Equatable {
    let id: Int
    /// 相對於本次開始的秒數，匯出 SRT 用。
    let start: TimeInterval
    let end: TimeInterval
    let time: Date
    let lang: String
    let original: String
    var translation: String?
}

/// 本次執行的字幕紀錄與匯出。紀錄只放在記憶體，關閉 App 就清掉。
@MainActor
final class SubtitleStore: ObservableObject {
    @Published private(set) var entries: [SubtitleEntry] = []
    @Published var partial = ""

    private var sessionStart = Date()
    private var nextID = 0
    private let limit = 5000

    func beginSessionIfNeeded() {
        if entries.isEmpty {
            sessionStart = Date()
        }
    }

    @discardableResult
    func append(text: String, lang: String, duration: TimeInterval) -> Int {
        let now = Date()
        let end = max(0, now.timeIntervalSince(sessionStart))
        let start = max(entries.last?.end ?? 0, end - duration)
        let id = nextID
        nextID += 1
        entries.append(SubtitleEntry(id: id, start: min(start, end), end: end, time: now,
                                     lang: lang, original: text, translation: nil))
        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
        return id
    }

    func setTranslation(_ text: String, for id: Int) {
        guard let index = entries.lastIndex(where: { $0.id == id }) else { return }
        entries[index].translation = text
    }

    func clear() {
        entries.removeAll()
        partial = ""
        sessionStart = Date()
    }

    // MARK: - 匯出

    func exportTXT() -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let body = entries.map { entry -> String in
            var line = "[\(formatter.string(from: entry.time))] \(entry.original)"
            if let t = entry.translation, !t.isEmpty {
                line += "\n           \(t)"
            }
            return line
        }.joined(separator: "\n")
        return write(body, ext: "txt")
    }

    func exportSRT() -> URL? {
        let body = entries.enumerated().map { index, entry -> String in
            var text = entry.original
            if let t = entry.translation, !t.isEmpty {
                text = t + "\n" + entry.original
            }
            let end = max(entry.end, entry.start + 0.5)
            return "\(index + 1)\n\(Self.srtTime(entry.start)) --> \(Self.srtTime(end))\n\(text)\n"
        }.joined(separator: "\n")
        return write(body, ext: "srt")
    }

    static func srtTime(_ seconds: TimeInterval) -> String {
        let ms = Int((seconds * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }

    private func write(_ body: String, ext: String) -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("字幕紀錄-\(formatter.string(from: Date())).\(ext)")
        do {
            try body.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
