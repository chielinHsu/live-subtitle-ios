# R02 變更紀錄

> 只新增，新紀錄放最上方；格式見 `docs/plans/_template/changelog.md`。

## 2026-12-02 — Claude Code (Fable 5.2)

### 細項
- R02.1：`AI_CONTEXT.md` 填入專案用途、技術棧、重要目錄（App/、Broadcast/、Shared/、project.yml、.github/workflows/）、建置與測試、`VERIFIED` 的定義、限制與不變條件、Context Routing、詞彙表、範圍外。
- R02.2：`project-rules.md` 填入 Swift 風格與註解慣例、remote 與 CI 的授權範圍（目前沒有 remote，只在本機提交）、提交身分、不提交的路徑、驗證 gate 的說明。
- R02.3：`MODEL_ROUTING.md`「本專案案例」五列換成本專案的例子；`docs/00-master-plan.md` 填入目標、不做的事、架構總覽、切分理由、SOLID 對應、效能策略、步驟 S01 與風險；`docs/architecture.md` 填入結構圖、模組與依賴規則、資料流與生命週期。

### 修改的檔案
- AI_CONTEXT.md
- .agents/harness/project-rules.md
- MODEL_ROUTING.md
- docs/00-master-plan.md
- docs/architecture.md
- docs/plans/completed/R02-fill-project-todos/plan.md
- docs/plans/completed/R02-fill-project-todos/status.md
- docs/plans/completed/R02-fill-project-todos/changelog.md

### 驗證
- `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/ai/check-ai-structure.ps1 -Strict`：RESULT: OK（3 個警告，都是 `AGENTS.md`、`engineering-workflow.md` 提到不存在的 `docs/legacy`）。
- `node scripts/ai/check-model-routing.mjs`：RESULT: OK（76 passed，1 個警告：`.claude/settings.json` 尚未提交，沒有和 git HEAD 比對）。
- iOS 程式的建置與實機執行：未驗證。本次只改文件；開發機是 Windows，而且還沒有 remote，CI 未執行。

### Commit
- 未提交

### 注意事項
- 只改了上列檔案；沒有動 .swift、project.yml、README.md、.github/、`docs/plans/INDEX.md`，資料夾也還沒有搬到 `completed/`。
- `.gitignore` 目前沒有 `*.onnx`，和 `project-rules.md`「不要提交的路徑」不一致，待使用者決定是否補上。
- `docs/00-master-plan.md` 的 S01 是建議的第一步，尚未在 `INDEX.md` 開計畫。
- 效能數字（暫時字幕約 0.7 秒、句尾靜音 0.35 秒）是設計目標，尚未在實機量測；SOLID 對應表裡的 L 與 D 標了「尚未」，是現況不是保證。
- 「本專案案例」的需求文字配合 hook 的關鍵字調整過，讓 hook 的建議和表格一致；改寫時再跑一次 `check-model-routing.mjs`。
