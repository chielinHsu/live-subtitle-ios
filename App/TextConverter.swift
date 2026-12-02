import Foundation

/// 簡體轉繁體，再換成台灣用語。
///
/// 轉換用系統內建的 ICU「Hans-Hant」，它是逐字轉換，一對多的字會轉錯
/// （头发→頭發、皇后→皇後），所以後面接一張修正表，再接台灣用語表。
enum TextConverter {
    static func toTaiwanTraditional(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        let converted = text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
        return replaceTerms(Array(converted))
    }

    /// 單趟、最長優先的取代：取代後的結果不會再被別條規則改到，
    /// 所以表裡「來源＝結果」的項目可以用來保護長詞（大數據不會變成大資料）。
    static func replaceTerms(_ chars: [Character]) -> String {
        var out = String()
        out.reserveCapacity(chars.count)
        var i = 0
        while i < chars.count {
            var matched = false
            if let candidates = table[chars[i]] {
                for (from, to) in candidates where i + from.count <= chars.count {
                    if Array(chars[i..<(i + from.count)]) == from {
                        out.append(to)
                        i += from.count
                        matched = true
                        break
                    }
                }
            }
            if !matched {
                out.append(chars[i])
                i += 1
            }
        }
        return out
    }

    /// 以來源詞的第一個字分組，各組內由長到短。
    private static let table: [Character: [([Character], String)]] = {
        var result: [Character: [([Character], String)]] = [:]
        for (from, to) in variantFixes + taiwanTerms {
            let key = Array(from)
            guard let first = key.first else { continue }
            result[first, default: []].append((key, to))
        }
        for k in Array(result.keys) {
            result[k]?.sort { $0.0.count > $1.0.count }
        }
        return result
    }()

    /// 異體字與一對多轉換的修正。
    private static let variantFixes: [(String, String)] = [
        ("裏", "裡"), ("爲", "為"), ("麽", "麼"), ("衆", "眾"), ("羣", "群"),
        ("牀", "床"), ("啓", "啟"), ("綫", "線"), ("纔", "才"), ("臺灣", "台灣"),
        ("着", "著"), ("喫", "吃"), ("竈", "灶"), ("擡", "抬"), ("峯", "峰"),
        ("頭發", "頭髮"), ("理發", "理髮"), ("毛發", "毛髮"), ("發型", "髮型"),
        ("皇後", "皇后"), ("王後", "王后"), ("太後", "太后"),
        ("幹淨", "乾淨"), ("幹杯", "乾杯"), ("餅幹", "餅乾"), ("幹燥", "乾燥"),
        ("幹脆", "乾脆"), ("幹旱", "乾旱"), ("曬幹", "曬乾"), ("烘幹", "烘乾"),
        ("面條", "麵條"), ("面包", "麵包"), ("面粉", "麵粉"), ("拉面", "拉麵"),
        ("泡面", "泡麵"), ("方便面", "方便麵"), ("炒面", "炒麵"),
        ("瞭解", "了解"), ("隻有", "只有"), ("隻是", "只是"), ("隻要", "只要"),
        ("鬆樹", "松樹"), ("準許", "准許"), ("批準", "批准"),
        ("製度", "制度"), ("控製", "控制"), ("限製", "限制"), ("製止", "制止"),
        ("傢庭", "家庭"), ("傢人", "家人"), ("大傢", "大家"),
        ("裡程", "里程"), ("公裡", "公里"), ("英裡", "英里"), ("千裡", "千里"),
    ]

    /// 中國用語換成台灣用語。只收幾乎不會誤傷的詞。
    private static let taiwanTerms: [(String, String)] = [
        ("視頻會議", "視訊會議"), ("短視頻", "短影音"), ("視頻", "影片"), ("音頻", "音訊"),
        ("軟件", "軟體"), ("硬件", "硬體"), ("固件", "韌體"),
        ("互聯網", "網際網路"), ("局域網", "區域網路"), ("網絡", "網路"),
        ("信息", "資訊"), ("數據庫", "資料庫"), ("大數據", "大數據"), ("數據", "資料"),
        ("程序員", "工程師"), ("應用程序", "應用程式"), ("程序", "程式"),
        ("鼠標", "滑鼠"), ("屏幕", "螢幕"), ("顯示屏", "顯示器"), ("觸摸屏", "觸控螢幕"),
        ("內存", "記憶體"), ("硬盤", "硬碟"), ("光盤", "光碟"), ("U盤", "隨身碟"),
        ("服務器", "伺服器"), ("筆記本電腦", "筆記型電腦"), ("臺式機", "桌上型電腦"),
        ("打印機", "印表機"), ("打印", "列印"), ("默認", "預設"),
        ("文件夾", "資料夾"), ("鏈接", "連結"), ("博客", "部落格"),
        ("短信", "簡訊"), ("賬號", "帳號"), ("賬戶", "帳戶"), ("登錄", "登入"),
        ("用戶", "使用者"), ("人工智能", "人工智慧"), ("智能手機", "智慧型手機"),
        ("智能", "智慧"), ("激光", "雷射"), ("芯片", "晶片"), ("操作系統", "作業系統"),
        ("二維碼", "QR Code"), ("移動支付", "行動支付"), ("充電寶", "行動電源"),
        ("出租車", "計程車"), ("公交車", "公車"), ("自行車", "腳踏車"),
        ("質量", "品質"), ("攝像頭", "攝影機"),
        ("高清", "高畫質"), ("分辨率", "解析度"), ("帶寬", "頻寬"), ("寬帶", "寬頻"),
    ]
}
