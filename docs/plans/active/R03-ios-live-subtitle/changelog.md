# R03 變更紀錄

> 只新增，新紀錄放最上方；只記本計畫的事。

## 2026-12-02 — Claude Code (Claude Fable 5.2)：建立 remote 與第一次 CI

### 細項
- R03.9：建立 GitHub repository chielinHsu/live-subtitle-ios（先私人，使用者要求後改公開，省下私人 repo 的 macOS runner 分鐘數），推送 main 與 feat/ios-live-subtitle，開 PR 1。
- R03.1、R03.9 改 ✅；R03.2–R03.8 改為「編譯通過、待實機」。

### 修改的檔案
- 本計畫的 plan.md、status.md、changelog.md；AI_CONTEXT.md 與 .agents/harness/project-rules.md 的 remote 說明；.ai/handoff.md。

### 驗證
- Build iOS run 46820940542 成功（Xcode 16.4，`** BUILD SUCCEEDED **`），Artifacts 有 LiveSubtitle-unsigned-ipa（約 11MB）與 xcodebuild-log。程式碼沒有為了通過編譯而修改。
- 未驗證：實機執行（R03.10）。

### Commit
- 程式碼 3b4b80a；本筆文件更新見 `git log`。

## 2026-12-02 — Claude Code (Claude Fable 5.2)

### 細項
- R03.1：建立 `project.yml`、主 App 與螢幕錄製擴充兩個 target，相依 sherpa-onnx 2.0.3。
- R03.2：`Broadcast/SampleHandler.swift`、`Broadcast/PCMConverter.swift`。
- R03.3：`App/AudioServer.swift`、`App/SpeechPipeline.swift`、`App/AppModel.swift`。
- R03.4：`App/ModelStore.swift`。
- R03.5：`App/TextConverter.swift`。
- R03.6：`App/PiPSubtitle.swift`、`App/KeepAlive.swift`、`App/BroadcastPicker.swift`。
- R03.7：`App/Translator.swift`。
- R03.8：`App/SubtitleStore.swift`、`App/ContentView.swift`、`App/SecondaryViews.swift`。
- R03.9：`.github/workflows/build.yml`（尚未執行過）。

### 修改的檔案
- project.yml、README.md、.gitignore、.github/workflows/build.yml
- App/、Broadcast/、Shared/ 底下全部檔案（新增）

### 驗證
- 未驗證：開發機是 Windows，沒有 Swift／Xcode 工具鏈，程式碼未經編譯。
- 已確認：三個模型下載網址回應 200 與檔案大小；sherpa-onnx v2.0.3 標籤的 `Package.swift`
  提供 iOS 靜態 xcframework 與公開的 Swift API（函式簽名對照 `swift-api-examples/SherpaOnnx.swift`）。

### Commit
- 見 `git log`（分支 feat/ios-live-subtitle）。

### 注意事項
- 不要改用 App Group 做行程間通訊，理由見 `plan.md`「決策」。
- 不要把模型載入搬進擴充（50MB 上限）。
