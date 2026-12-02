import Foundation
import Network

/// 在本機迴路上接收螢幕錄製擴充送來的 16 kHz 單聲道 Int16 PCM。
final class AudioServer {
    var onSamples: (([Float]) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    private let queue = DispatchQueue(label: "livesubtitle.audio.server")
    private var listener: NWListener?
    private var connection: NWConnection?
    private var leftover: UInt8?

    func start() throws {
        stop()
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let port = NWEndpoint.Port(rawValue: SharedConfig.port) else { return }
        // 只綁 127.0.0.1，區域網路上的其他裝置連不進來。
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: port)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        queue.sync {
            connection?.cancel()
            connection = nil
            listener?.cancel()
            listener = nil
            leftover = nil
        }
    }

    /// 只關閉目前的擴充連線（擴充會跟著結束螢幕錄製），監聽保持開著。
    func dropConnection() {
        queue.async {
            self.connection?.cancel()
            self.connection = nil
            self.onConnectionChange?(false)
        }
    }

    private func accept(_ conn: NWConnection) {
        connection?.cancel()
        connection = conn
        leftover = nil
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.onConnectionChange?(true)
            case .failed, .cancelled:
                self.connection = nil
                self.onConnectionChange?(false)
            default:
                break
            }
        }
        conn.start(queue: queue)
        receive(conn)
    }

    private func receive(_ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 2, maximumLength: 64 * 1024) { [weak self, weak conn] data, _, isComplete, error in
            guard let self, let conn else { return }
            if let data, !data.isEmpty {
                self.handle(data)
            }
            if isComplete || error != nil {
                if conn === self.connection {
                    self.connection = nil
                    self.onConnectionChange?(false)
                }
                conn.cancel()
                return
            }
            self.receive(conn)
        }
    }

    private func handle(_ data: Data) {
        var bytes = [UInt8]()
        bytes.reserveCapacity(data.count + 1)
        if let b = leftover {
            bytes.append(b)
            leftover = nil
        }
        bytes.append(contentsOf: data)
        if bytes.count % 2 == 1 {
            leftover = bytes.removeLast()
        }
        let count = bytes.count / 2
        guard count > 0 else { return }
        var samples = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let v = Int16(bitPattern: UInt16(bytes[2 * i]) | (UInt16(bytes[2 * i + 1]) << 8))
            samples[i] = Float(v) / 32768.0
        }
        onSamples?(samples)
    }
}
