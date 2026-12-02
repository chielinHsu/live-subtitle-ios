---
id: R03
title: iOS 版即時字幕第一版
type: 功能
status: 進行中
created: 2026-12-02
updated: 2026-12-02
depends_on: []
related: [R02]
branch: feat/ios-live-subtitle
---

# R03 — iOS 版即時字幕第一版

## 目標

把 Android／Windows 版「即時字幕」的核心功能做成 iPhone／iPad App：播放影片或直播時，
在本機辨識聲音並用子母畫面小視窗顯示繁體中文字幕，可選擇翻譯與匯出紀錄。

## 範圍

- 螢幕錄製擴充取得其他 App 的聲音，經本機迴路送給主 App。
- SenseVoice（sherpa-onnx）本機辨識中英日韓粵，Silero VAD 斷句，邊講邊出暫時字幕。
- 簡轉繁與台灣用語。
- 子母畫面浮動字幕、App 內預覽。
- 翻譯成中文：系統翻譯（iOS 18 以上）或 Gemini；雙語顯示。
- 字幕紀錄與 TXT／SRT 匯出。
- GitHub Actions 產出未簽章 IPA，供免費 Apple ID 側載。

## 不做

- 台語辨識、讀畫面字幕（OCR）、只聽指定 App、中英日韓粵以外的語言。
- App Store 上架、付費簽章、TestFlight。
- 沿用 Android／Windows 版的原始碼（GPLv3）；本專案重新撰寫。

## 細項

| 編號 | 細項 | 狀態 | 分支／commit | 驗證 |
|---|---|---|---|---|
| R03.1 | 專案骨架：`project.yml`（XcodeGen）、兩個 target、sherpa-onnx 套件 | ✅ | feat/ios-live-subtitle 3b4b80a | VERIFIED：CI Build iOS 成功（run 46820940542），兩個 target 都編譯並產出 IPA |
| R03.2 | 螢幕錄製擴充：取 App 聲音、降成 16 kHz 單聲道、迴路 TCP 傳送 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；待實機 |
| R03.3 | 主 App 接收、VAD 斷句、SenseVoice 辨識、暫時字幕 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；待實機 |
| R03.4 | 模型下載與管理（約 240MB，執行時下載） | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；下載網址以 HEAD 確認 200 與檔案大小；App 內流程待實機 |
| R03.5 | 簡轉繁與台灣用語 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；ICU 轉換結果待實機確認 |
| R03.6 | 子母畫面浮動字幕與背景執行 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；待實機 |
| R03.7 | 翻譯（系統翻譯／Gemini）與雙語 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；待實機 |
| R03.8 | 字幕紀錄、TXT／SRT 匯出、設定與說明頁 | ⚠️ | feat/ios-live-subtitle 3b4b80a | PARTIALLY VERIFIED：CI 編譯通過；待實機 |
| R03.9 | GitHub Actions 編譯並產出未簽章 IPA | ✅ | feat/ios-live-subtitle 3b4b80a | VERIFIED：Build iOS 成功（Xcode 16.4，run 46820940542），產物 LiveSubtitle-unsigned-ipa 約 11MB |
| R03.10 | 實機驗證：開始字幕 → 螢幕錄製 → 子母畫面出字 | ⬜ | | 需要 iPhone 與側載 |

圖例：✅ 完成　⏳ 進行中　⬜ 尚未開始　⚠️ 有未解決問題　⛔ 取消

## 決策

- 擴充與主 App 用本機迴路 TCP（127.0.0.1:48123）而不用 App Group：免費 Apple ID 側載時，
  側載工具會改寫 bundle id 與 App Group id，寫死的群組 id 會失效。同理，螢幕錄製選擇鈕的
  `preferredExtension` 在執行時從內嵌的 `.appex` 讀出。
- 模型不放進擴充：擴充記憶體上限 50MB，SenseVoice 約 240MB，只能在主 App 執行。
- 字幕用子母畫面顯示：iOS 不允許在其他 App 上疊視窗；把字幕畫成影格送進
  `AVSampleBufferDisplayLayer`，再交給 `AVPictureInPictureController`。
- 背景執行靠播放型音訊工作階段（mixWithOthers）與無聲音訊，不打斷其他 App 的聲音。
- 簡轉繁用系統 ICU 的 Hans-Hant 加修正表，不帶 OpenCC 字典，省去相依與體積。
- 相依用 sherpa-onnx 官方 Swift Package（固定 2.0.3），直接使用它的 Swift API。

## 完成定義

- [x] GitHub Actions「Build iOS」成功並產出 IPA
- [ ] 實機跑過一次「開始字幕 → 螢幕錄製 → 子母畫面出字」
- [ ] 細項表全部 ✅ 或 ⛔；`status.md`、`changelog.md` 已更新
- [ ] 完成後資料夾搬到 `docs/plans/completed/`，`INDEX.md` 已更新

## Start prompt（開新 session 時貼上）

```
你正在 D:\ClaudeWork\MovieTrans 繼續專案。回覆一律使用繁體中文（zh-TW），完成時總結修改內容。
請先讀 AGENTS.md、docs/plans/INDEX.md，以及計畫 docs/plans/active/R03-ios-live-subtitle/ 的 plan.md 與 status.md，
只做 R03。完成後更新該計畫的細項表、status.md、changelog.md，並依 project-rules.md 的 Git 規則提交。
```
