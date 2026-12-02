import AVFoundation
import CoreMedia

/// 把 ReplayKit 給的 App 聲音（通常是 44.1 kHz 立體聲、Int16 big-endian）
/// 轉成 16 kHz 單聲道 Int16 little-endian。
///
/// 擴充只有 50MB 記憶體，所以不用 AVAudioConverter，改用方塊平均降取樣，
/// 對語音辨識已經足夠。
final class PCMConverter {
    private var acc: Float = 0
    private var accCount: Int = 0
    private var phase: Double = 0

    func convert(_ sampleBuffer: CMSampleBuffer) -> Data? {
        guard let format = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(format)
        else { return nil }
        let asbd = asbdPtr.pointee
        guard asbd.mFormatID == kAudioFormatLinearPCM else { return nil }

        let channels = max(1, Int(asbd.mChannelsPerFrame))
        let isFloat = asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let isBigEndian = asbd.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
        let isNonInterleaved = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let bits = Int(asbd.mBitsPerChannel)
        let bytesPerSample = bits / 8
        guard bytesPerSample == 2 || bytesPerSample == 4 else { return nil }

        let maxBuffers = isNonInterleaved ? channels : 1
        let abl = AudioBufferList.allocate(maximumBuffers: maxBuffers)
        defer { free(abl.unsafeMutablePointer) }
        var blockBuffer: CMBlockBuffer?
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: abl.unsafeMutablePointer,
            bufferListSize: AudioBufferList.sizeInBytes(maximumBuffers: maxBuffers),
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer)
        guard status == noErr else { return nil }

        let frames = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frames > 0 else { return nil }

        let ratio = max(1.0, asbd.mSampleRate / SharedConfig.sampleRate)
        var out = [Int16]()
        out.reserveCapacity(Int(Double(frames) / ratio) + 2)

        @inline(__always) func read(_ base: UnsafeRawPointer, _ index: Int) -> Float {
            let offset = index * bytesPerSample
            if bytesPerSample == 2 {
                let raw = base.load(fromByteOffset: offset, as: Int16.self)
                let v = isBigEndian ? Int16(bigEndian: raw) : Int16(littleEndian: raw)
                return Float(v) / 32768.0
            } else if isFloat {
                let raw = base.load(fromByteOffset: offset, as: UInt32.self)
                let v = isBigEndian ? UInt32(bigEndian: raw) : UInt32(littleEndian: raw)
                return Float(bitPattern: v)
            } else {
                let raw = base.load(fromByteOffset: offset, as: Int32.self)
                let v = isBigEndian ? Int32(bigEndian: raw) : Int32(littleEndian: raw)
                return Float(v) / 2147483648.0
            }
        }

        for frame in 0..<frames {
            var sum: Float = 0
            var used = 0
            if isNonInterleaved {
                for ch in 0..<min(channels, abl.count) {
                    guard let data = abl[ch].mData,
                          (frame + 1) * bytesPerSample <= Int(abl[ch].mDataByteSize) else { continue }
                    sum += read(UnsafeRawPointer(data), frame)
                    used += 1
                }
            } else if let data = abl[0].mData,
                      (frame + 1) * channels * bytesPerSample <= Int(abl[0].mDataByteSize) {
                for ch in 0..<channels {
                    sum += read(UnsafeRawPointer(data), frame * channels + ch)
                }
                used = channels
            }
            guard used > 0 else { continue }

            acc += sum / Float(used)
            accCount += 1
            phase += 1
            if phase >= ratio {
                phase -= ratio
                let mono = max(-1, min(1, acc / Float(accCount)))
                out.append(Int16(mono * 32767).littleEndian)
                acc = 0
                accCount = 0
            }
        }

        guard !out.isEmpty else { return nil }
        return out.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
