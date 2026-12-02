# R03 狀態

> 快照，不是歷史：只寫「現在」。

- 更新日期：2026-12-02
- 狀態：進行中
- 分支：feat/ios-live-subtitle

## 目前細項

- R03.10：CI 第一次編譯就成功（run 46820940542，Xcode 16.4），未簽章 IPA 已產出；等使用者側載到 iPhone 做實機驗證。

## 阻礙

- 沒有實機驗證就無法確認執行期行為；開發機是 Windows，無法在本機執行。

## 待使用者決定

- repository 沒有開「Allow auto-merge」，PR 要不要直接合併由使用者決定。

## 下一步

1. 到 GitHub Actions 該次執行的 Artifacts 下載 LiveSubtitle-unsigned-ipa，用 Sideloadly／AltStore 側載到 iPhone。
2. 實機驗證，重點見下方「接續資訊」；依結果修正。

## 接續資訊

- 實機要特別確認的地方：
  - 迴路 TCP 在擴充與主 App 之間是否暢通（連不上時擴充會以錯誤訊息結束錄製）。
  - 主 App 在背景時是否持續執行（子母畫面開著、關掉各試一次）。
  - 子母畫面 4:1 的長寬比是否被系統接受；`canStartPictureInPictureAutomaticallyFromInline` 是否生效。
  - ReplayKit 給的聲音格式（預期 44.1 kHz 立體聲 Int16 big-endian），`PCMConverter` 是否轉對。
  - 系統翻譯在背景時是否仍能翻；語言包未下載時的行為。
  - ICU Hans-Hant 的實際輸出，修正表是否需要增減。
- sherpa-onnx 的 Swift 包裝在建立辨識器失敗時會 `fatalError`，所以載入前先檢查檔案存在與大小。
- 模型下載網址（2026-12-02 以 HEAD 確認）：HuggingFace `csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17`
  的 `model.int8.onnx`（239,233,841 bytes）、`tokens.txt`；GitHub `k2-fsa/sherpa-onnx` release `asr-models` 的 `silero_vad.onnx`。
