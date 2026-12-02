# 即時字幕 iOS 版（LiveSubtitle）

替 iPhone／iPad 上播放的影片、直播即時上字幕。辨識在本機執行，聲音不上傳。
功能對照 Android／Windows 版的「即時字幕」，但依 iOS 的系統限制重新設計。

## 功能

- 中、英、日、韓、粵語自動判斷（SenseVoice 模型，經 sherpa-onnx 在本機辨識）
- 簡體轉繁體，並換成台灣用語（视频→影片、软件→軟體）
- 邊講邊出字：說話中顯示暫時字幕，一句結束後定稿
- 子母畫面浮動字幕：字幕小視窗可以浮在 YouTube、直播等 App 上面
- 翻譯成中文（選用）：本機翻譯（系統翻譯功能，iOS 18 以上）或 Gemini 輔助翻譯；可中文＋原文雙語
- 字幕紀錄匯出 TXT／SRT
- 免帳號、免費、不限次數

## 與 Android／電腦版的差異（iOS 系統限制）

| 項目 | iOS 版 | 原因 |
|---|---|---|
| 字幕顯示 | 子母畫面小視窗 | iOS 不允許 App 在其他 App 上疊浮動視窗 |
| 抓聲音 | 螢幕錄製（直播）擴充 | iOS 取得其他 App 聲音的唯一管道 |
| 只聽指定 App | 沒有 | 系統只給整台裝置的聲音 |
| 台語辨識 | 沒有 | 模型約 1.6GB，手機記憶體與速度不夠 |
| 讀畫面字幕（OCR） | 沒有 | 擴充只有 50MB 記憶體，放不下辨識模型 |
| 20 多種其他語言 | 沒有（只有中英日韓粵） | 尚未加入多語模型 |
| 版權保護 App | 抓不到聲音 | 與其他版本相同 |

## 架構

```
其他 App 的聲音
   │  ReplayKit 螢幕錄製擴充（Broadcast/，記憶體上限 50MB）
   │  只取聲音，降成 16 kHz 單聲道
   ▼
本機迴路 TCP 127.0.0.1:48123
   ▼
主 App（App/）
   AudioServer → SpeechPipeline（Silero VAD 斷句 + SenseVoice 辨識）
              → TextConverter（簡轉繁、台灣用語）→ 翻譯（選用）
              → PiPSubtitleController（畫成影格，用子母畫面顯示）
              → SubtitleStore（紀錄、匯出）
```

擴充與主 App 之間用本機迴路而不用 App Group：免費 Apple ID 側載時，
bundle id 與 App Group 都會被側載工具改寫，寫死的群組 id 會失效。

## 編譯

這個專案沒有把 `.xcodeproj` 放進版本控制，由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 從 `project.yml` 產生。

### 用 GitHub Actions（不需要 Mac）

推上 GitHub 後，`.github/workflows/build.yml` 會在 macOS runner 上編譯，
產出未簽章的 `LiveSubtitle-unsigned.ipa`（在該次執行的 Artifacts 下載）。

### 在 Mac 上

```
brew install xcodegen
xcodegen generate
open LiveSubtitle.xcodeproj
```

在 Xcode 的兩個 target（LiveSubtitle、Broadcast）選自己的 Team 後即可裝到手機。

## 安裝到 iPhone（免費 Apple ID 側載）

1. 下載 `LiveSubtitle-unsigned.ipa`。
2. 用 [Sideloadly](https://sideloadly.io/) 或 [AltStore](https://altstore.io/) 以自己的 Apple ID 簽章安裝。
   這個 App 內含一個擴充，側載時要連同擴充一起簽（兩個工具預設都會處理）。
3. iPhone「設定 → 一般 → VPN 與裝置管理」信任開發者；iOS 16 以上另需開啟「開發者模式」。
4. 免費 Apple ID 的簽章 7 天到期，到期後要重新簽一次（AltStore 可自動續簽）。

## 使用

1. 第一次開啟先下載辨識模型（約 240MB）。
2. 按「開始字幕」。
3. 按圓鈕，系統面板選「即時字幕」→「開始直播」。
4. 按「開啟子母畫面字幕」，切到要看的影片或直播。
5. 結束時回到 App 按「停止」。

## 授權與第三方元件

- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)（Apache-2.0）
- [SenseVoice](https://github.com/FunAudioLLM/SenseVoice) 模型，由 sherpa-onnx 轉成 ONNX 格式；模型在執行時下載，不隨 App 散佈
- [Silero VAD](https://github.com/snakers4/silero-vad)（MIT）

本專案的程式碼是重新撰寫的，沒有使用 Android／Windows 版的原始碼。
