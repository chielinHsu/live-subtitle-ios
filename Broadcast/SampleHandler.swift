import Foundation
import Network
import ReplayKit

/// 螢幕錄製擴充：只取 App 聲音，轉成 16 kHz 單聲道後經本機迴路送給主 App。
/// 畫面影格完全不處理、不儲存、不上傳。
final class SampleHandler: RPBroadcastSampleHandler {
    private let queue = DispatchQueue(label: "livesubtitle.broadcast.net")
    private let converter = PCMConverter()
    private var connection: NWConnection?
    private var isReady = false
    private var isFinished = false
    private var pendingBytes = 0
    private var attempts = 0

    private let maxAttempts = 6
    private let maxPendingBytes = 512 * 1024

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        queue.async { self.connect() }
    }

    override func broadcastFinished() {
        queue.async {
            self.isFinished = true
            self.connection?.cancel()
            self.connection = nil
        }
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .audioApp else { return }
        guard let data = converter.convert(sampleBuffer) else { return }
        queue.async { self.send(data) }
    }

    // MARK: - 連線

    private func connect() {
        guard !isFinished else { return }
        attempts += 1
        isReady = false

        guard let port = NWEndpoint.Port(rawValue: SharedConfig.port) else { return }
        let conn = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        connection = conn
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.isReady = true
                self.attempts = 0
                self.watchForClose(conn)
            case .waiting, .failed:
                conn.cancel()
                self.connection = nil
                self.retryOrFail()
            default:
                break
            }
        }
        conn.start(queue: queue)
    }

    private func retryOrFail() {
        guard !isFinished else { return }
        if attempts >= maxAttempts {
            fail("連不上「即時字幕」。請先開啟 App 按「開始字幕」，再重新開始螢幕錄製。")
            return
        }
        queue.asyncAfter(deadline: .now() + 0.7) { self.connect() }
    }

    /// 主 App 按停止或被系統結束時會關閉連線，這裡跟著結束錄製。
    private func watchForClose(_ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64) { [weak self, weak conn] _, _, isComplete, error in
            guard let self, let conn, conn === self.connection else { return }
            if isComplete || error != nil {
                conn.cancel()
                self.connection = nil
                self.fail("「即時字幕」已停止，螢幕錄製一併結束。")
            } else {
                self.watchForClose(conn)
            }
        }
    }

    private func send(_ data: Data) {
        guard isReady, let conn = connection else { return }
        // 主 App 來不及收就丟掉新資料，避免擴充超過 50MB 記憶體上限被系統砍掉。
        guard pendingBytes < maxPendingBytes else { return }
        pendingBytes += data.count
        let count = data.count
        conn.send(content: data, completion: .contentProcessed { [weak self] _ in
            self?.queue.async { self?.pendingBytes -= count }
        })
    }

    private func fail(_ message: String) {
        guard !isFinished else { return }
        isFinished = true
        let error = NSError(
            domain: "LiveSubtitle.Broadcast",
            code: 1,
            userInfo: [NSLocalizedFailureReasonErrorKey: message])
        finishBroadcastWithError(error)
    }
}
