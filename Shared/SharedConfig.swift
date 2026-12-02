import Foundation

/// 主 App 與螢幕錄製擴充共用的常數。
///
/// 兩個行程之間用本機迴路（127.0.0.1）的 TCP 傳聲音，不用 App Group：
/// 免費 Apple ID 側載時 App Group 與 bundle id 都會被改寫，寫死的群組 id 會失效。
enum SharedConfig {
    /// 主 App 監聽、擴充連線的本機埠號。
    static let port: UInt16 = 48123
    /// 傳輸格式：16 kHz、單聲道、Int16 little-endian 的原始 PCM。
    static let sampleRate: Double = 16000
}
