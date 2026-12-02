# 系統架構

> 描述「現在的結構」，原地修改。為什麼這樣設計、否決過什麼，記在 `docs/adr/`（索引見 `decisions.md`），不要寫在這裡。

## 修改紀錄

| 日期 | 修改者 | 說明 |
|---|---|---|
| 2026-12-02 | Claude Code | R02：填入本專案的結構、模組與資料流 |
| 2026-12-02 | 範本 | 建立 |

## 總覽

App 由兩個行程組成：螢幕錄製擴充（Broadcast target）與主 App（LiveSubtitle target）。擴充只負責取得其他 App 的聲音、降成 16 kHz 單聲道，經本機迴路 TCP 127.0.0.1:48123 送給主 App。主 App 做其餘所有事：VAD 斷句、SenseVoice 辨識、簡轉繁與台灣用語、選用的翻譯、把字幕畫成影格用子母畫面顯示，以及紀錄與匯出。兩個行程之間不用 App Group，共用的只有 Shared/SharedConfig.swift 裡的埠號與取樣率。模型檔在執行時下載到 Application Support/Models，不隨 App 散佈。

```mermaid
flowchart TB
    SRC["其他 App 的聲音"] --> SH
    subgraph EXT["Broadcast 擴充（記憶體上限 50MB）"]
        SH["SampleHandler"] --> PCM["PCMConverter<br/>16 kHz 單聲道 Int16"]
    end
    PCM -- "TCP 127.0.0.1:48123" --> AS
    subgraph APP["主 App（LiveSubtitle）"]
        AS["AudioServer"] --> SP["SpeechPipeline<br/>Silero VAD + SenseVoice"]
        SP --> AM["AppModel"]
        AM --> TC["TextConverter<br/>簡轉繁、台灣用語"]
        AM --> TR["Translator（選用）<br/>本機翻譯／Gemini"]
        AM --> PIP["PiPSubtitleController<br/>子母畫面"]
        AM --> ST["SubtitleStore<br/>紀錄、匯出 TXT／SRT"]
        MS["ModelStore<br/>Application Support/Models"] --> SP
        AM --> KA["KeepAlive<br/>背景執行"]
        UI["SwiftUI 畫面"] --> AM
    end
    TR -. "只有文字，且只在開啟 Gemini 時" .-> NET["Gemini API"]
```

## 模組與依賴規則

| 模組 | 路徑 | 職責 | 可以依賴 |
|---|---|---|---|
| SharedConfig | Shared/SharedConfig.swift | 兩個行程共用的常數：埠號、取樣率 | Foundation |
| SampleHandler | Broadcast/SampleHandler.swift | 螢幕錄製擴充的進入點：只取 App 聲音，連線並送出；畫面影格不處理 | ReplayKit、Network、PCMConverter、SharedConfig |
| PCMConverter | Broadcast/PCMConverter.swift | 把 ReplayKit 的聲音降成 16 kHz 單聲道 Int16 little-endian（方塊平均，不用 AVAudioConverter） | AVFoundation、CoreMedia |
| AudioServer | App/AudioServer.swift | 在本機迴路監聽，把收到的 PCM 轉成取樣交給上層 | Network、SharedConfig |
| SpeechPipeline | App/SpeechPipeline.swift | VAD 斷句、暫時字幕與定稿的辨識，在自己的佇列上執行 | SherpaOnnx |
| ModelStore | App/ModelStore.swift | 模型的下載、完整性檢查、存放與刪除 | Foundation |
| TextConverter | App/TextConverter.swift | 簡體轉繁體、修正一對多的字、換成台灣用語 | Foundation |
| Translator | App/Translator.swift | 本機翻譯（系統 Translation）、Gemini 翻譯、鑰匙圈存取 | Foundation、Security、Translation、SwiftUI |
| PiPSubtitleController | App/PiPSubtitle.swift | 把字幕畫成影格，用子母畫面顯示 | AVKit、AVFoundation、UIKit |
| SubtitleStore | App/SubtitleStore.swift | 本次執行的字幕紀錄與匯出 TXT／SRT | Foundation |
| KeepAlive | App/KeepAlive.swift | 播放型音訊工作階段與無聲音訊，讓 App 在背景持續執行 | AVFoundation |
| AppModel | App/AppModel.swift | 組裝處：建立上面各元件、串接流程、保存設定 | App/ 內的所有元件 |
| 畫面 | App/LiveSubtitleApp.swift、App/ContentView.swift、App/SecondaryViews.swift、App/BroadcastPicker.swift | SwiftUI 畫面、系統螢幕錄製選擇鈕 | AppModel 與它公開的元件、SwiftUI、ReplayKit |

依賴方向的規則：

- Broadcast/ 不得依賴 App/ 的任何程式，也不得連結 sherpa-onnx 或載入模型；App/ 也不得依賴 Broadcast/ 的程式。兩邊只共用 Shared/。這條由 project.yml 的 target 來源目錄與相依設定保證：Broadcast target 只編入 Broadcast/ 與 Shared/，沒有 sherpa-onnx 相依，違反時建置會失敗。
- Shared/ 只放兩個行程都需要的常數，只依賴 Foundation。
- 主 App 內，AudioServer、SpeechPipeline、TextConverter、Translator、PiPSubtitleController、SubtitleStore、ModelStore、KeepAlive 彼此不互相依賴，只由 AppModel 串接（用 closure 回呼傳遞資料）。這條目前沒有工具檢查，靠 review。
- 畫面只透過 AppModel 與它公開的元件操作，不直接碰 AudioServer 與 SpeechPipeline。

## 資料流與生命週期

- 聲音：ReplayKit 把整台裝置的 App 聲音交給擴充的 SampleHandler，PCMConverter 降取樣後送到本機迴路；擴充只保留有上限的待送資料，不存檔。主 App 的 AudioServer 收到後交給 SpeechPipeline，取樣只留在記憶體，一句定稿後即丟棄。聲音不寫入磁碟、不離開裝置。
- 辨識結果：SpeechPipeline 在自己的佇列產生暫時字幕與定稿，回到主執行緒由 AppModel 處理；中文與粵語經 TextConverter 轉成台灣繁體，英、日、韓文保留原文，開啟翻譯時定稿再送去翻譯。
- 字幕紀錄：SubtitleStore 擁有，只放在記憶體，關閉 App 就清掉；使用者匯出時才寫成 TXT／SRT 檔。
- 模型檔：ModelStore 擁有，第一次使用時下載到 Application Support/Models，使用者可以刪除；按「開始字幕」時由 SpeechPipeline 載入，按「停止」時卸載。
- 設定：語言、翻譯模式、雙語、字級、Gemini 模型名稱放 UserDefaults；Gemini 金鑰放鑰匙圈。
- 連線：主 App 按「開始字幕」後開始監聽，按「停止」時關閉連線，擴充發現連線關閉後自己結束螢幕錄製。
- 送到網路的資料：模型下載（GitHub、Hugging Face）；以及使用者開啟 Gemini 翻譯時的辨識文字。沒有其他對外傳輸。
