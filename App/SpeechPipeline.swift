import Foundation
import SherpaOnnx

/// VAD 斷句 + SenseVoice 辨識。
///
/// SenseVoice 是整句辨識的模型，「邊講邊出字」的做法是：說話中每隔一小段時間
/// 把目前累積的聲音重新辨識一次當作暫時字幕，VAD 判定一句結束後再出定稿。
final class SpeechPipeline {
    struct Output {
        let utterance: Int
        let text: String
        /// zh／en／ja／ko／yue，辨識不出來時為空字串。
        let lang: String
        let isFinal: Bool
        let duration: TimeInterval
    }

    var onOutput: ((Output) -> Void)?

    private let queue = DispatchQueue(label: "livesubtitle.asr", qos: .userInitiated)
    private var recognizer: SherpaOnnxOfflineRecognizer?
    private var vad: SherpaOnnxVoiceActivityDetectorWrapper?

    private let window = 512
    private let sampleRate = 16000
    private var pending: [Float] = []
    private var current: [Float] = []
    private var preroll: [Float] = []
    private var lastPartialCount = 0
    private var utterance = 0

    /// 暫時字幕的更新間隔（取樣數）。
    private let partialStep = 16000 * 7 / 10
    private let prerollLimit = 16000 * 3 / 10

    func load(modelPath: String, tokensPath: String, vadPath: String, language: String, completion: @escaping (Bool) -> Void) {
        queue.async {
            self.unloadLocked()
            let fm = FileManager.default
            guard fm.fileExists(atPath: modelPath), fm.fileExists(atPath: tokensPath), fm.fileExists(atPath: vadPath) else {
                completion(false)
                return
            }

            let senseVoice = sherpaOnnxOfflineSenseVoiceModelConfig(
                model: modelPath,
                language: language,
                useInverseTextNormalization: true)
            let modelConfig = sherpaOnnxOfflineModelConfig(
                tokens: tokensPath,
                numThreads: 2,
                provider: "cpu",
                debug: 0,
                senseVoice: senseVoice)
            var config = sherpaOnnxOfflineRecognizerConfig(
                featConfig: sherpaOnnxFeatureConfig(sampleRate: self.sampleRate, featureDim: 80),
                modelConfig: modelConfig)
            self.recognizer = SherpaOnnxOfflineRecognizer(config: &config)

            let silero = sherpaOnnxSileroVadModelConfig(
                model: vadPath,
                threshold: 0.5,
                minSilenceDuration: 0.35,
                minSpeechDuration: 0.25,
                windowSize: self.window,
                maxSpeechDuration: 10.0)
            var vadConfig = sherpaOnnxVadModelConfig(
                sileroVad: silero,
                sampleRate: Int32(self.sampleRate),
                numThreads: 1,
                provider: "cpu",
                debug: 0)
            self.vad = SherpaOnnxVoiceActivityDetectorWrapper(config: &vadConfig, buffer_size_in_seconds: 30)
            completion(true)
        }
    }

    func unload() {
        queue.async { self.unloadLocked() }
    }

    func feed(_ samples: [Float]) {
        queue.async { self.process(samples) }
    }

    // MARK: - 以下都在 queue 上執行

    private func unloadLocked() {
        recognizer = nil
        vad = nil
        pending.removeAll()
        current.removeAll()
        preroll.removeAll()
        lastPartialCount = 0
    }

    private func process(_ samples: [Float]) {
        guard let vad, recognizer != nil else { return }
        pending.append(contentsOf: samples)

        // 辨識跟不上時丟掉最舊的聲音，字幕寧可漏一句也不要越落後越多。
        let limit = sampleRate * 20
        if pending.count > limit {
            pending.removeFirst(pending.count - limit)
        }

        var offset = 0
        while pending.count - offset >= window {
            let chunk = Array(pending[offset..<(offset + window)])
            offset += window
            vad.acceptWaveform(samples: chunk)

            if vad.isSpeechDetected() {
                if current.isEmpty {
                    current = preroll
                    preroll.removeAll(keepingCapacity: true)
                }
                current.append(contentsOf: chunk)
            } else {
                preroll.append(contentsOf: chunk)
                if preroll.count > prerollLimit {
                    preroll.removeFirst(preroll.count - prerollLimit)
                }
            }

            var finalized = false
            while !vad.isEmpty() {
                let segment = vad.front()
                let speech = segment.samples
                vad.pop()
                emit(samples: speech, isFinal: true)
                finalized = true
            }
            if finalized {
                current.removeAll(keepingCapacity: true)
                lastPartialCount = 0
            } else if !vad.isSpeechDetected(), !current.isEmpty {
                // 太短、不算一句話的聲音：收回暫時字幕。
                current.removeAll(keepingCapacity: true)
                lastPartialCount = 0
                onOutput?(Output(utterance: utterance, text: "", lang: "", isFinal: false, duration: 0))
            }
        }
        if offset > 0 {
            pending.removeFirst(offset)
        }

        // 沒有積壓時才做暫時字幕，定稿優先。
        if !current.isEmpty, current.count - lastPartialCount >= partialStep, pending.count < window {
            lastPartialCount = current.count
            emit(samples: current, isFinal: false)
        }
    }

    private func emit(samples: [Float], isFinal: Bool) {
        guard let recognizer, samples.count >= sampleRate / 5 else { return }
        let result = recognizer.decode(samples: samples, sampleRate: sampleRate)
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lang = result.lang.lowercased().filter { $0.isLetter }
        let duration = Double(samples.count) / Double(sampleRate)

        if isFinal {
            let id = utterance
            utterance += 1
            onOutput?(Output(utterance: id, text: text, lang: lang, isFinal: true, duration: duration))
        } else if !text.isEmpty {
            onOutput?(Output(utterance: utterance, text: text, lang: lang, isFinal: false, duration: duration))
        }
    }
}
