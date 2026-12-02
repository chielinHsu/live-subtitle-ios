# Agent Handoff

> 覆寫式交接單：每次收工整份重寫，不累積歷史，保持在 60 行內。流程見 `ai-handoff` skill。
> 本檔只寫「上一個 session 留下了什麼」：動了哪些計畫、未提交的變更、不要動的東西。計畫的進度與接續資訊在各計畫的 `status.md`（入口 `docs/plans/INDEX.md`），這裡不重抄。

- 最後一位 agent：Claude Code (Claude Fable 5.2)
- 日期：2026-12-02

## 上一個 session 動到的計畫

- R01（套用 AI 結構，已完成）、R02（填寫 `TODO(project)`，已完成）。
- R03：iOS 版即時字幕第一版（[`docs/plans/active/R03-ios-live-subtitle/`](../docs/plans/active/R03-ios-live-subtitle/plan.md)），程式碼已寫完，尚未編譯。

## 接下來

- R03.9：建立 GitHub repository（需使用者同意）→ 推送 → 看 Build iOS 的編譯結果並修到通過。
- R03.10：側載到 iPhone 做實機驗證。

## 不要動

- 不要把行程間通訊改成 App Group；不要把模型載入搬進螢幕錄製擴充（理由見 R03 `plan.md`「決策」）。

## 未提交的變更

- 無（main 有第一筆結構提交，feat/ios-live-subtitle 有 App 的提交；沒有 remote）。

## 假設與未驗證項目

- 所有 Swift 程式碼都沒有被編譯過（開發機是 Windows），也沒有在實機執行過。
