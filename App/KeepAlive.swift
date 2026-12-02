import AVFoundation

/// 讓 App 退到背景後仍持續執行。
///
/// 子母畫面需要一個啟用中的播放型音訊工作階段；另外循環播放一段無聲音訊，
/// 使用者把子母畫面關掉時 App 才不會立刻被系統暫停、字幕紀錄中斷。
/// 工作階段設為 mixWithOthers，不會打斷 YouTube 等其他 App 的聲音。
final class KeepAlive {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)
    private var isAttached = false
    private var isWanted = false
    private var observers: [NSObjectProtocol] = []

    func start() {
        isWanted = true
        if observers.isEmpty {
            let center = NotificationCenter.default
            observers.append(center.addObserver(
                forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
            ) { [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                if raw == AVAudioSession.InterruptionType.ended.rawValue {
                    self?.resume()
                }
            })
            observers.append(center.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in
                self?.resume()
            })
        }
        resume()
    }

    func stop() {
        isWanted = false
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func resume() {
        guard isWanted, let format else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        if !isAttached {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            isAttached = true
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100) else { return }
        buffer.frameLength = 44100

        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                return
            }
        }
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        player.play()
    }
}
