import Foundation

/// 辨識模型的下載與存放（Application Support/Models，不進 iCloud 備份）。
@MainActor
final class ModelStore: NSObject, ObservableObject {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed(String)
    }

    struct Item {
        let name: String
        let url: URL
        /// 用來算整體進度，也用來擋掉下載到錯誤頁的情況。
        let expectedBytes: Int64
    }

    static let items: [Item] = [
        Item(name: "silero_vad.onnx",
             url: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx")!,
             expectedBytes: 643_854),
        Item(name: "tokens.txt",
             url: URL(string: "https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/resolve/main/tokens.txt")!,
             expectedBytes: 315_894),
        Item(name: "model.int8.onnx",
             url: URL(string: "https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/resolve/main/model.int8.onnx")!,
             expectedBytes: 239_233_841),
    ]

    @Published private(set) var state: State = .missing

    private var task: Task<Void, Never>?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var continuation: CheckedContinuation<Void, Error>?
    private var currentDestination: URL?
    private var completedBytes: Int64 = 0
    private let totalBytes = ModelStore.items.reduce(Int64(0)) { $0 + $1.expectedBytes }

    var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Models", isDirectory: true)
    }

    func path(_ name: String) -> String {
        directory.appendingPathComponent(name).path
    }

    override init() {
        super.init()
        refresh()
    }

    func refresh() {
        if case .downloading = state { return }
        state = ModelStore.items.allSatisfy(isComplete) ? .ready : .missing
    }

    func download() {
        if case .downloading = state { return }
        state = .downloading(0)
        task = Task { [weak self] in
            guard let self else { return }
            do {
                try self.prepareDirectory()
                self.completedBytes = 0
                for item in ModelStore.items {
                    if self.isComplete(item) {
                        self.completedBytes += item.expectedBytes
                        continue
                    }
                    try await self.fetch(item)
                    guard self.isComplete(item) else {
                        throw NSError(domain: "ModelStore", code: 2, userInfo: [
                            NSLocalizedDescriptionKey: "\(item.name) 下載不完整，請再試一次。",
                        ])
                    }
                    self.completedBytes += item.expectedBytes
                }
                self.state = .ready
            } catch is CancellationError {
                self.state = .missing
            } catch {
                self.state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    func deleteAll() {
        cancel()
        try? FileManager.default.removeItem(at: directory)
        state = .missing
    }

    // MARK: - 內部

    private func isComplete(_ item: Item) -> Bool {
        let url = directory.appendingPathComponent(item.name)
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber else {
            return false
        }
        // 上游檔案若小幅更新也接受，只擋明顯不完整的檔案。
        return size.int64Value >= item.expectedBytes * 9 / 10
    }

    private func prepareDirectory() throws {
        var dir = directory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }

    private func fetch(_ item: Item) async throws {
        try Task.checkCancellation()
        let destination = directory.appendingPathComponent(item.name)
        currentDestination = destination
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            continuation = c
            session.downloadTask(with: item.url).resume()
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let c = continuation else { return }
        continuation = nil
        c.resume(with: result)
    }
}

extension ModelStore: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        Task { @MainActor in
            guard case .downloading = self.state else { return }
            let done = Double(self.completedBytes + totalBytesWritten)
            self.state = .downloading(min(1, done / Double(self.totalBytes)))
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        // 暫存檔在這個函式返回後就會被刪除，所以要先同步搬到另一個暫存位置。
        let holding = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let moved = Result { try FileManager.default.moveItem(at: location, to: holding) }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0

        Task { @MainActor in
            do {
                try moved.get()
                guard (200..<300).contains(status), let destination = self.currentDestination else {
                    try? FileManager.default.removeItem(at: holding)
                    throw NSError(domain: "ModelStore", code: status, userInfo: [
                        NSLocalizedDescriptionKey: "下載失敗（HTTP \(status)）。",
                    ])
                }
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: holding, to: destination)
                self.finish(.success(()))
            } catch {
                self.finish(.failure(error))
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
                                didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in
            if (error as NSError).code == NSURLErrorCancelled {
                self.finish(.failure(CancellationError()))
            } else {
                self.finish(.failure(error))
            }
        }
    }
}
