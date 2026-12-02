# MovieTrans — AI Context

> 只寫「這個專案的事實」。工作流程在 `.agents/harness/engineering-workflow.md`，規則在 `.agents/harness/project-rules.md`，不要在此複製。
> 建立日期：2026-12-02

## 專案用途

即時字幕 iOS 版（LiveSubtitle）：替 iPhone／iPad 上其他 App 播放的影片、直播即時上字幕，給想看懂中、英、日、韓、粵語內容的使用者，以免費 Apple ID 側載安裝。聲音由螢幕錄製擴充取得，辨識全部在裝置上執行，字幕用子母畫面浮在其他 App 上面。功能對照 Android／Windows 版的「即時字幕」，但依 iOS 的系統限制重新設計，程式碼重新撰寫。

## 技術棧

| 層 | 技術 | 版本／備註 |
|---|---|---|
| 語言 | Swift | 5（project.yml 的 SWIFT_VERSION 為 5.0） |
| 框架 | SwiftUI；ReplayKit（螢幕錄製擴充）、AVKit／AVFoundation（子母畫面、背景音訊）、Network（本機迴路 TCP）、Translation（本機翻譯，iOS 18 以上才有） | 最低 iOS 16.0；iPhone 與 iPad |
| 語音辨識 | sherpa-onnx（Swift Package，內含 onnxruntime）；SenseVoice 模型（中英日韓粵）與 Silero VAD | sherpa-onnx 固定 2.0.3 |
| 專案檔 | XcodeGen 從 project.yml 產生 LiveSubtitle.xcodeproj 與兩份 Info.plist | 產生的檔案不進版控 |
| 資料／儲存 | 模型在執行時下載到 Application Support/Models（約 240MB，不隨 App 散佈）；設定放 UserDefaults；Gemini 金鑰放鑰匙圈；字幕紀錄只在記憶體，可匯出 TXT／SRT | 沒有資料庫、沒有伺服器 |
| 平台／部署 | GitHub Actions（macos-15 runner）產出未簽章的 LiveSubtitle-unsigned.ipa，使用者用 Sideloadly 或 AltStore 以自己的 Apple ID 簽章安裝 | 不上架 App Store、不做付費簽章 |

## 重要目錄

| 路徑 | 內容 |
|---|---|
| App/ | 主 App target（LiveSubtitle）：畫面、AudioServer（接收聲音）、SpeechPipeline（VAD 斷句與辨識）、TextConverter（簡轉繁、台灣用語）、Translator（本機／Gemini 翻譯、鑰匙圈）、PiPSubtitle（子母畫面字幕）、SubtitleStore（紀錄與匯出）、ModelStore（模型下載）、KeepAlive（背景執行） |
| Broadcast/ | 螢幕錄製擴充 target（Broadcast，記憶體上限 50MB）：SampleHandler 只取 App 聲音，PCMConverter 降成 16 kHz 單聲道後送給主 App |
| Shared/ | 兩個 target 都編入的常數（SharedConfig：埠號 48123、取樣率 16000） |
| project.yml | XcodeGen 的專案定義：target、相依套件、bundle id、Info.plist 內容。改 target 設定只改這個檔 |
| .github/workflows/ | build.yml（工作流程名稱 Build iOS）：產生專案、不簽章編譯、打包 IPA |
| `docs/` | 總體計畫、架構、決策（`adr/`）、專案層級的快照（`current-status.md`）、計畫（`plans/`：`INDEX.md` 與每個計畫的資料夾）、步驟輸出（`steps/`） |
| `.agents/`、`.claude/`、`.ai/`、`scripts/ai/`、`tools/` | AI agent 的規範、skill、模型路由、交接單、檢查腳本與 STE lint，各檔職責見 `.agents/harness/engineering-workflow.md` 第 0 節 |

## 建置與測試

驗證指令是 agent 判斷「做完了沒有」的唯一依據。沒有寫在這裡的指令，agent 不會自己猜。

開發機是 Windows，**本機無法編譯或執行 iOS 程式**；在這台機器上能跑的只有 AI 結構檢查。程式能不能編譯，只能看 GitHub Actions 的結果，或在 Mac 上建置。

| 目的 | 指令 | 備註 |
|---|---|---|
| 建置（CI） | 推送分支或開 PR 後，由 .github/workflows/build.yml 的 Build iOS 執行（`xcodegen generate` 後用 `xcodebuild` 不簽章編譯 Release） | macos-15 runner；成功時 Artifacts 有 LiveSubtitle-unsigned-ipa，另有 xcodebuild-log。remote 是公開的 chielinHsu/live-subtitle-ios；2026-12-02 第一次執行成功 |
| 建置（Mac） | `brew install xcodegen`、`xcodegen generate`、`open LiveSubtitle.xcodeproj`，在兩個 target 選自己的 Team 後建置 | Windows 開發機做不到 |
| 單元測試 | 無 | 目前沒有單元測試 target |
| 執行 | 把 IPA 側載到實機：開始字幕 → 圓鈕開始螢幕錄製 → 開啟子母畫面字幕 | 螢幕錄製擴充與子母畫面需要實機，本機無法執行 |
| AI 結構檢查 | `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/ai/check-ai-structure.ps1 -Strict` | 改過入口檔、skill、`.claude/`、`scripts/ai/` 之後 |
| 模型路由檢查 | `node scripts/ai/check-model-routing.mjs` | 改過模型路由相關檔案之後 |

`VERIFIED` 的定義：GitHub Actions 的 Build iOS 成功，**而且**在實機上跑過一次「開始字幕 → 螢幕錄製 → 子母畫面出字」。只做到其中一項、或兩項都還沒做時，如實寫「未驗證」與原因（例如「沒有 remote，CI 未執行」「沒有實機」），不可以寫成通過。純文件與 AI 結構的修改，以上表兩個檢查沒有 FAIL 為準。

## 限制與不變條件

- 螢幕錄製擴充（Broadcast/）的記憶體上限是 50MB：擴充不得載入模型，也不得大量配置記憶體；它只做「取聲音、降取樣、送出」。
- 聲音不得離開裝置。唯一會送到網路的使用者內容是辨識出的**文字**，而且只在使用者開啟 Gemini 翻譯時才送。畫面影格不處理、不儲存、不上傳。
- 不寫死 bundle id 與 App Group id：免費 Apple ID 側載時，側載工具會改寫兩者。擴充的 bundle id 在執行時從內嵌的 appex 讀出；兩個行程之間刻意不用 App Group。
- 主 App 與擴充之間的傳輸契約：本機迴路 TCP 127.0.0.1:48123，內容是 16 kHz、單聲道、Int16 little-endian 的原始 PCM。兩端要一起改，常數只放在 Shared/SharedConfig.swift。
- Gemini 金鑰只放鑰匙圈，不寫進 UserDefaults、原始碼或紀錄。
- 最低支援 iOS 16.0；用到 iOS 18 才有的 API（本機翻譯）要做可用性判斷。
- 由 XcodeGen 產生的 LiveSubtitle.xcodeproj、App/Info.plist、Broadcast/Info.plist 不手改、不進版控；要改就改 project.yml。
- 效能：辨識要跟得上即時（暫時字幕約 0.7 秒更新一次，定稿在句尾靜音 0.35 秒後出現）。尚未在實機量測。

## Context Routing（任務 → 先讀什麼）

只載入與任務相關的文件，不要一次讀完。

| 任務 | 必讀文件／skill | 注意 |
|---|---|---|
| 接續上一位 agent 的工作 | `.ai/handoff.md`、`docs/plans/INDEX.md`、該計畫的 `status.md`（需要歷史才讀 `changelog.md`） | 先看 `git status`，別覆蓋未完成的修改 |
| 新需求、展開細項、追蹤進度 | `docs/plans/INDEX.md`、`docs/plans/_template/`、`engineering-workflow.md`「計畫分開管理」 | 先判斷屬於哪個計畫；非單純需求先展開細項再實作 |
| 調整架構、新增模組 | `docs/architecture.md`、`docs/decisions.md`、`docs/adr/` | 已記錄的決定沒有新證據不推翻 |
| 做一個步驟（Step Protocol） | `docs/00-master-plan.md`、`docs/plans/active/<ID>-*/plan.md`、`project-rules.md`、`docs/steps/_template/` | 功能類需求要交付四種輸出 |
| 模型路由、委派 subagent | `MODEL_ROUTING.md`（Claude 專用） | hook 只是建議 |
| 收工、換 agent | `ai-handoff` skill | |
| 改抓聲音或兩個行程之間的傳輸 | Broadcast/ 的兩個檔案、App/AudioServer.swift、Shared/SharedConfig.swift | 擴充 50MB 上限；傳輸格式兩端一起改 |
| 改辨識、斷句或字幕出字時機 | App/SpeechPipeline.swift、App/AppModel.swift | 效能目標見「限制與不變條件」；本機無法實測 |
| 改 target 設定、相依套件、權限或 Info.plist | project.yml、.github/workflows/build.yml | 不手改產生出來的專案檔與 Info.plist |
| 改翻譯或金鑰處理 | App/Translator.swift | 只送文字；金鑰只放鑰匙圈 |

## 詞彙表

| 詞 | 意義 |
|---|---|
| 擴充 | ReplayKit 的螢幕錄製（直播）擴充，Broadcast target；iOS 取得其他 App 聲音的唯一管道 |
| 子母畫面（PiP） | Picture in Picture；iOS 上唯一能浮在其他 App 上的顯示方式，本專案把字幕畫成影格放進去 |
| 暫時字幕／定稿 | 說話中重複辨識累積的聲音得到的暫時結果／VAD 判定一句結束後的最終結果 |
| VAD | 語音活動偵測（Silero VAD），用來斷句 |
| SenseVoice | 整句辨識的語音模型，支援中、英、日、韓、粵語，經 sherpa-onnx 在本機執行 |
| 側載 | 用 Sideloadly 或 AltStore 以免費 Apple ID 簽章安裝未簽章的 IPA；簽章 7 天到期 |
| 本機迴路 | 127.0.0.1 上的 TCP 連線，主 App 監聽、擴充連線 |

## 範圍外

- 台語辨識（模型約 1.6GB，手機記憶體與速度不夠）。
- 讀畫面字幕（OCR）。
- 只聽指定 App 的聲音（系統只給整台裝置的聲音）。
- 中、英、日、韓、粵語以外的語言。
- App Store 上架與付費簽章。
