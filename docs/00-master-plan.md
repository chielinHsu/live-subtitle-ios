# MovieTrans — 總體計畫（Master Plan）

> 進度：[plans/INDEX.md](plans/INDEX.md)（計畫索引）｜ 專案快照：[current-status.md](current-status.md) ｜ 架構：[architecture.md](architecture.md) ｜ 決策：[decisions.md](decisions.md) ｜ 工作規則：[../AGENTS.md](../AGENTS.md)
> 建立日期：2026-12-02。本檔回答「整個專案要做什麼、不做什麼、分幾步做」；每一步是一個計畫，細節與進度在 `docs/plans/<狀態>/<ID>-<slug>/`（入口 `docs/plans/INDEX.md`）。

## 修改紀錄

| 日期 | 修改者 | 說明 |
|---|---|---|
| 2026-12-02 | Claude Code | R02：填入產品目標、架構總覽、SOLID 對應、效能策略、步驟與風險 |
| 2026-12-02 | 範本 | 建立 |

## 1. 要做什麼

即時字幕 iOS 版（LiveSubtitle）替 iPhone／iPad 上其他 App 播放的影片、直播即時上字幕。使用者是想看懂中、英、日、韓、粵語內容的人，以免費 Apple ID 側載安裝，免帳號、免費、不限次數。功能對照 Android／Windows 版的「即時字幕」，但依 iOS 的系統限制重新設計，程式碼重新撰寫。

做法：螢幕錄製擴充取得其他 App 的聲音，主 App 在本機用 SenseVoice 辨識（聲音不上傳），中文與粵語轉成台灣繁體與台灣用語，說話中顯示暫時字幕、一句結束後定稿，字幕用子母畫面小視窗浮在其他 App 上面。外語可以選用本機翻譯（iOS 18 以上）或 Gemini 翻成中文，並可中文加原文雙語顯示；字幕紀錄可匯出 TXT／SRT。

成功的樣子：GitHub Actions 能產出未簽章的 IPA；側載到實機後，按「開始字幕」、開始螢幕錄製、開啟子母畫面，切到 YouTube 或直播 App 時字幕跟得上說話的速度。

**這一版不做**：

- 台語辨識（模型約 1.6GB，手機記憶體與速度不夠）。
- 讀畫面字幕（OCR）：擴充只有 50MB 記憶體，放不下辨識模型。
- 只聽指定 App 的聲音：系統只給整台裝置的聲音。
- 中、英、日、韓、粵語以外的語言。
- App Store 上架與付費簽章。

## 2. 架構總覽

兩個行程：螢幕錄製擴充（Broadcast target）只取聲音並降成 16 kHz 單聲道，經本機迴路 TCP 127.0.0.1:48123 送給主 App；主 App（LiveSubtitle target）負責辨識、文字轉換、翻譯、子母畫面顯示與紀錄。主 App 內由 AppModel 串接各元件，元件之間不互相依賴。模組清單、依賴規則與資料的生命週期見 [architecture.md](architecture.md)。

```mermaid
flowchart TB
  SRC["其他 App 的聲音"] --> EXT["Broadcast 擴充<br/>取聲音、降成 16 kHz 單聲道"]
  EXT -- "TCP 127.0.0.1:48123" --> AS["AudioServer"]
  subgraph APP["主 App"]
    AS --> SP["SpeechPipeline<br/>VAD 斷句 + SenseVoice 辨識"]
    SP --> AM["AppModel"]
    AM --> TXT["TextConverter、Translator（選用）"]
    AM --> PIP["子母畫面字幕"]
    AM --> ST["SubtitleStore 紀錄與匯出"]
  end
```

### 為什麼這樣切（目的／原因／效果）

- 擴充與主 App 分開：目的是取得其他 App 的聲音；原因是螢幕錄製擴充是 iOS 上唯一的管道，而且它只有 50MB 記憶體，放不下模型；效果是擴充只做取聲音與降取樣，辨識全部在主 App。
- 用本機迴路 TCP 而不用 App Group：目的是讓兩個行程傳聲音；原因是免費 Apple ID 側載會改寫 bundle id 與群組 id，寫死的群組 id 會失效；效果是側載後不需要任何設定就能連上。
- 字幕用子母畫面顯示：目的是讓字幕浮在其他 App 上；原因是 iOS 不允許 App 在別的 App 上疊視窗；效果是把字幕畫成影格交給系統的子母畫面。
- 模型在執行時下載：目的是讓 IPA 保持小、模型不隨 App 散佈；原因是模型約 240MB；效果是第一次使用要先下載，之後離線可用。
- 專案檔由 XcodeGen 產生：目的是在沒有 Mac 的開發機上也能維護專案設定；原因是 .xcodeproj 無法在 Windows 上可靠地手改；效果是所有 target 設定都在 project.yml，由 CI 產生專案後建置。

## 3. SOLID 對應

本表描述現況；目前沒有單元測試 target，也還沒有抽象介面，標成「尚未」的項目不是既有保證。

| 原則 | 在本專案的落實方式 |
|---|---|
| S | 一個檔案一個職責：AudioServer 只收聲音、SpeechPipeline 只辨識、TextConverter 只轉文字、PiPSubtitleController 只顯示、SubtitleStore 只管紀錄、ModelStore 只管模型檔。擴充只取聲音與降取樣。 |
| O | 新增語言或翻譯方式時，加一個 enum case 與對應的實作（SpeechLanguage、TranslationMode），不改辨識與顯示的流程。 |
| L | 尚未：目前沒有共用介面的多個實作，也沒有契約測試。兩個行程之間的契約是 Shared/SharedConfig.swift 註明的 PCM 格式，兩端都要遵守。 |
| I | 元件之間用小的 closure 回呼傳資料（onSamples、onConnectionChange、onOutput），畫面只透過 AppModel 公開的狀態與方法操作。 |
| D | AppModel 是唯一的組裝處，由它建立並串接各元件；元件彼此不直接依賴。尚未把元件抽成 protocol。 |

## 4. 效能策略與測試

效能目標：辨識要跟得上即時。暫時字幕約 0.7 秒更新一次，定稿在句尾靜音 0.35 秒後出現；擴充的記憶體要低於系統上限 50MB。

量測方法與預算：**尚未在實機量測**，也還沒有訂出數字預算（例如單次辨識耗時、主 App 記憶體）。開發機是 Windows，無法在本機執行；第一次實機驗證時量測並把結果記在該步驟的 perf.md，再回頭補上預算。

測試：目前沒有單元測試 target。驗證指令與 `VERIFIED` 的定義見 `AI_CONTEXT.md`「建置與測試」。

## 5. 實作步驟

每一步是一個計畫，資料夾在 `docs/plans/<狀態>/<ID>-<slug>/`（範本 [plans/_template/](plans/_template/)），做法依 `project-rules.md` 的 Step Protocol。步驟的狀態寫在該計畫的 `plan.md` 與 [plans/INDEX.md](plans/INDEX.md)，本表只放順序與依賴。

| 步驟 | 層級 | 主題 | 關鍵產出 | 主要量測 |
|---|---|---|---|---|
| S01 | 整個 App | 第一次建置與實機驗證：建立 remote、跑通 GitHub Actions 的 Build iOS、側載到實機跑一次完整流程 | 未簽章的 IPA；實機上「開始字幕 → 螢幕錄製 → 子母畫面出字」的驗證紀錄 | 暫時字幕的更新間隔、定稿延遲、擴充與主 App 的記憶體 |

S01 還沒有開計畫（`docs/plans/INDEX.md` 尚無對應項目），開工前先在索引建立；後續的功能步驟等 S01 的結果出來再排。

為什麼這個順序：程式已經寫好，但開發機無法編譯或執行，目前沒有任何一行在 CI 或實機上驗證過。先確認能建置、能在實機出字，並取得第一組效能數字，之後的功能才有可以比較的基準。

## 6. 每一步的輸出規範（4 種輸出形式）

適用範圍：Step Protocol 的步驟與類型為「功能」的計畫；小修正免。範本在 [steps/_template/](steps/_template/)。

| 輸出 | 用法 | 檔案 |
|---|---|---|
| 寫作 Writing | ASD-STE100 風格英文寫 Purpose／Reason／Effect，附繁中摘要；`tools/ste-lint.mjs` 檢查句長與被動語態 | `spec.md` |
| 圖解 Diagrams | Mermaid 結構圖、流程圖、序列圖、狀態圖 | `diagram.md` |
| 互動網頁 Web pages | 單檔 HTML，把概念變成能操作的小 App | `explainer.html` |
| 解說影片 Explainer videos | 一定交付分鏡腳本；實際影片是選配，要使用者同意 | `storyboard.md` |

**誠實說明**：STE-lint 只檢查句長與簡單的被動語態，不是完整的 ASD-STE100 驗證；影片是分鏡而非成片。

## 7. 每完成一步：commit、提示、開新 session

```mermaid
flowchart TD
  A["實作 + 四種輸出 + perf.md"] --> B{"建置／測試／lint 全部通過？"}
  B -- 否 --> C["如實回報，修好再繼續"] --> A
  B -- 是 --> D["更新計畫（細項表、status、changelog、INDEX）與交接單 → commit → merge --no-ff → tag step-NN-done"]
  D --> E["對使用者提示：commit hash、訊息、變更摘要、效能、未解決事項"]
  E --> F["為下一步開新 session（Start prompt 在下一步計畫 plan.md 的底部）"]
  F --> G["本 session 結束，不接著做下一步"]
```

為什麼每步開新 session：每個步驟的上下文很大且彼此獨立；新 session 只靠 `AGENTS.md`、`docs/plans/INDEX.md` 與該步計畫的 `plan.md`、`status.md` 就能接手，不被前一步的雜訊拖累。

## 8. 風險與待決策

| # | 風險／問題 | 對策 | 何時處理 |
|---|---|---|---|
| 1 | 開發機是 Windows，無法編譯或執行；程式尚未經過任何建置 | 靠 GitHub Actions 建置；編譯錯誤從 xcodebuild-log 讀出後修正 | 建立 remote 之後（S01） |
| 2 | 還沒有 remote，CI 從未執行 | 由使用者決定 repository 的位置與是否公開 | 待使用者決定 |
| 3 | 擴充超過 50MB 會被系統終止 | 擴充不載入模型、不用 AVAudioConverter、待送資料設上限 | 實機驗證時量測 |
| 4 | 效能未量測：舊機種上辨識可能跟不上即時 | 實機量測後再決定是否調整暫時字幕的更新間隔 | S01 |
| 5 | 沒有單元測試 target，回歸只能靠實機操作 | 純邏輯（TextConverter、SRT 時間格式、PCM 轉換）適合先補測試 | 待使用者決定是否開計畫 |
| 6 | 免費 Apple ID 的簽章 7 天到期 | 屬於側載的限制，README 已說明；不在本專案解決 | 不處理 |
