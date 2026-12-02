# R03 狀態

> 快照，不是歷史：只寫「現在」。

- 更新日期：2026-12-02
- 狀態：進行中
- 分支：feat/ios-live-subtitle

## 目前細項

- R03.9：程式碼已全部寫完並在本機提交，等待建立 GitHub repository 後由 CI 第一次編譯。

## 阻礙

- 開發機是 Windows，無法編譯或執行 iOS 程式。所有 Swift 程式碼都還沒被編譯器檢查過，
  第一次 CI 很可能出現編譯錯誤，需要依紀錄修正。

## 待使用者決定

- 是否建立 GitHub repository（私人或公開）並推送，讓 GitHub Actions 編譯。

## 下一步

1. 建立 GitHub repository、推送分支、開 PR，看 CI 的編譯結果並修到通過。
2. 下載未簽章 IPA，用 Sideloadly／AltStore 側載到 iPhone。
3. 實機驗證，重點見下方「接續資訊」。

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
