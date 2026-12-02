import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// 用子母畫面（Picture in Picture）顯示字幕。
///
/// iOS 不允許 App 在別的 App 上面疊視窗，子母畫面是唯一能浮在其他 App 上的方式。
/// 做法是把字幕畫成影格，丟進 AVSampleBufferDisplayLayer，再讓系統把這個圖層開成子母畫面。
@MainActor
final class PiPSubtitleController: NSObject, ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var isSupported = AVPictureInPictureController.isPictureInPictureSupported()
    @Published private(set) var lastError: String?

    let displayLayer = AVSampleBufferDisplayLayer()

    private var controller: AVPictureInPictureController?
    private var timer: Timer?
    private var primary = ""
    private var secondary = ""
    private var fontScale: CGFloat = 1

    /// 影格大小決定子母畫面的長寬比（4:1 的橫條）。
    private let frameSize = CGSize(width: 960, height: 240)

    func setUp() {
        guard controller == nil, isSupported else { return }
        displayLayer.videoGravity = .resizeAspect
        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        pip.canStartPictureInPictureAutomaticallyFromInline = true
        pip.requiresLinearPlayback = true
        controller = pip

        render()
        // 定時重送影格：圖層太久沒有新影格時，系統會把子母畫面視為停止。
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.render() }
        }
    }

    func tearDown() {
        timer?.invalidate()
        timer = nil
        controller?.stopPictureInPicture()
        controller = nil
        displayLayer.flushAndRemoveImage()
        isActive = false
    }

    func start() {
        guard let controller else { return }
        lastError = nil
        render()
        controller.startPictureInPicture()
    }

    func stop() {
        controller?.stopPictureInPicture()
    }

    func update(primary: String, secondary: String, fontScale: Double) {
        self.primary = primary
        self.secondary = secondary
        self.fontScale = CGFloat(fontScale)
        render()
    }

    // MARK: - 畫影格

    private func render() {
        guard controller != nil else { return }
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        guard let buffer = makeSampleBuffer() else { return }
        displayLayer.enqueue(buffer)
    }

    private func makeSampleBuffer() -> CMSampleBuffer? {
        let width = Int(frameSize.width)
        let height = Int(frameSize.height)
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [String: Any](),
        ]
        var pixelBufferOut: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                            attrs as CFDictionary, &pixelBufferOut)
        guard let pixelBuffer = pixelBufferOut else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        if let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        {
            // CGContext 原點在左下，翻成 UIKit 的左上原點再畫字。
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            draw(in: CGRect(origin: .zero, size: frameSize))
            UIGraphicsPopContext()
        }
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

        var formatOut: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault, imageBuffer: pixelBuffer, formatDescriptionOut: &formatOut)
        guard let format = formatOut else { return nil }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid)
        var sampleBufferOut: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBufferOut)
        guard let sampleBuffer = sampleBufferOut else { return nil }

        // 沒有時間軸，收到就立刻顯示。
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true) as NSArray?,
           let dict = attachments.firstObject as? NSMutableDictionary {
            dict[kCMSampleAttachmentKey_DisplayImmediately as NSString] = true as NSNumber
        }
        return sampleBuffer
    }

    private func draw(in rect: CGRect) {
        UIColor.black.setFill()
        UIRectFill(rect)

        let hasSecondary = !secondary.isEmpty
        let mainText = primary.isEmpty ? "等待聲音…" : primary
        let mainColor: UIColor = primary.isEmpty ? UIColor(white: 0.55, alpha: 1) : .white

        let inset = rect.insetBy(dx: 24, dy: 14)
        let mainHeight = hasSecondary ? inset.height * 0.62 : inset.height
        let mainRect = CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: mainHeight)
        drawFitted(mainText, in: mainRect, maxSize: 64 * fontScale, minSize: 26, color: mainColor, weight: .semibold)

        if hasSecondary {
            let subRect = CGRect(x: inset.minX, y: mainRect.maxY, width: inset.width, height: inset.height - mainHeight)
            drawFitted(secondary, in: subRect, maxSize: 38 * fontScale, minSize: 20,
                       color: UIColor(white: 0.75, alpha: 1), weight: .regular)
        }
    }

    /// 字太長就縮小字級；縮到最小還放不下時只留句尾（最新的部分）。
    private func drawFitted(_ text: String, in rect: CGRect, maxSize: CGFloat, minSize: CGFloat,
                            color: UIColor, weight: UIFont.Weight) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping

        func attributed(_ string: String, _ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: UIFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: color,
                .paragraphStyle: style,
            ])
        }
        func height(_ string: NSAttributedString) -> CGFloat {
            string.boundingRect(
                with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil).height
        }

        var size = max(minSize, maxSize)
        var content = text
        var string = attributed(content, size)
        while height(string) > rect.height, size > minSize {
            size = max(minSize, size - 4)
            string = attributed(content, size)
        }
        while height(string) > rect.height, content.count > 8 {
            let stripped = content.hasPrefix("…") ? String(content.dropFirst()) : content
            content = "…" + String(stripped.dropFirst(6))
            string = attributed(content, size)
        }

        let textHeight = min(rect.height, height(string))
        let target = CGRect(x: rect.minX, y: rect.minY + (rect.height - textHeight) / 2,
                            width: rect.width, height: textHeight)
        string.draw(with: target, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
}

extension PiPSubtitleController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = true }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = false }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.isActive = false
            self.lastError = message
        }
    }
}

extension PiPSubtitleController: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                setPlaying playing: Bool) {}

    /// 回報成沒有起訖的直播，子母畫面就不會顯示進度條。
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                skipByInterval skipInterval: CMTime,
                                                completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

/// 把字幕圖層放進畫面。子母畫面要求來源圖層必須在視窗裡看得到。
struct SubtitleLayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.backgroundColor = .black
        view.layer.addSublayer(layer)
        view.hosted = layer
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {}

    final class HostView: UIView {
        weak var hosted: CALayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            hosted?.frame = bounds
            CATransaction.commit()
        }
    }
}
