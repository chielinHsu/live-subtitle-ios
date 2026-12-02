# Agent Handoff

> 覆寫式交接單：每次收工整份重寫，不累積歷史，保持在 60 行內。流程見 `ai-handoff` skill。
> 本檔只寫「上一個 session 留下了什麼」：動了哪些計畫、未提交的變更、不要動的東西。計畫的進度與接續資訊在各計畫的 `status.md`（入口 `docs/plans/INDEX.md`），這裡不重抄。

- 最後一位 agent：Claude Code (Claude Fable 5.2)
- 日期：2026-12-02

## 上一個 session 動到的計畫

- R01（套用 AI 結構，已完成）、R02（填寫 `TODO(project)`，已完成）。
- R03：iOS 版即時字幕第一版（[`docs/plans/active/R03-ios-live-subtitle/`](../docs/plans/active/R03-ios-live-subtitle/plan.md)），CI 第一次編譯成功並產出未簽章 IPA，尚未實機驗證。

## 接下來

- PR 1（https://github.com/chielinHsu/live-subtitle-ios/pull/1）尚未合併：repository 沒有開 auto-merge，等使用者決定。
- R03.10：側載到 iPhone 做實機驗證。

## 不要動

- 不要把行程間通訊改成 App Group；不要把模型載入搬進螢幕錄製擴充（理由見 R03 `plan.md`「決策」）。

## 未提交的變更

- 無。remote 是公開的 chielinHsu/live-subtitle-ios，main 與 feat/ios-live-subtitle 都已推送。

## 假設與未驗證項目

- Swift 程式碼只經過 CI 編譯（Release、不簽章），沒有在實機執行過。
