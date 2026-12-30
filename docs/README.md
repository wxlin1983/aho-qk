# 開發文件總覽

先看要做什麼，再選對應的文件。玩家的安裝、操作和第一場對戰見專案根目錄的 [README](../README.md)；AI 協作與環境規則見 [AGENTS.md](../AGENTS.md)。

## 依工作閱讀

| 要做什麼 | 先讀 | 接著讀 |
|---|---|---|
| 找程式入口、理解多人與 bot | [架構](ARCHITECTURE.md) | [功能測試與驗收](TESTING.md) |
| 修移動或調整跳躍 | [移動基準](MOVEMENT.md) | [關卡尺寸](LEVEL_DESIGN.md)；改數值前先取得專案維護者同意 |
| 看九張地圖的用途與配置 | [地圖說明](MAP_PLAN.md) | [關卡設計規範](LEVEL_DESIGN.md) |
| 修改地圖、輸出模型、烘光照 | [地圖製作流程](MAP_PIPELINE.md) | [美術風格](ART_STYLE.md)、該輪計畫 |
| 修改訓練場或武器靶場 | [練習關卡](PRACTICE_LEVELS.md) | [地圖製作流程](MAP_PIPELINE.md) |
| 修改人物或武器外型 | [人物模型](CHARACTER_MODELS.md)、[武器模型](WEAPON_MODELS.md) | [美術風格](ART_STYLE.md) |
| 修改音效 | [音效](SOUND.md) | 配方在 `tools/mix_sounds.py`，播放在 `audio/sfx.gd` |
| 驗證功能、重現測試失敗 | [功能測試與驗收](TESTING.md) | 對應測試的原始輸出與遊戲日誌 |
| 量畫面、伺服器或 LAN 負載 | [效能基準](BENCHMARKS.md) | [筆電效能實驗](BENCHMARK_LAPTOP_FOLLOWUP.md) |

## 哪份資料說了算

| 內容 | 維護位置 |
|---|---|
| 程式分工、資料流、擴充入口 | [ARCHITECTURE.md](ARCHITECTURE.md) |
| 移動參數與 Q3 差異 | [MOVEMENT.md](MOVEMENT.md)，與移動程式、測試同步更新 |
| 所有地圖共用的玩法規則與尺寸 | [LEVEL_DESIGN.md](LEVEL_DESIGN.md) |
| 各張地圖的玩法、辨識特徵與外觀規則 | [MAP_PLAN.md](MAP_PLAN.md) |
| 座標、物品、出生點、跳台 | `tools/layouts/<id>.py`；概念圖不能覆蓋佈局數字 |
| 主題光、天空、區號牌 | `tools/make_maps.py`；地圖場景由它產生，不手改 `.tscn` |
| 地圖形狀、材質 | `tools/blender/maps/build_<id>.py`；遊戲實際載入的是輸出的 `.glb` |
| 檢查與輸出順序 | [MAP_PIPELINE.md](MAP_PIPELINE.md) |
| 顏色、發光、材質和建模預算 | [ART_STYLE.md](ART_STYLE.md) |
| 功能測試指令、輸出判讀 | [TESTING.md](TESTING.md) |
| 效能指令與指標 | [BENCHMARKS.md](BENCHMARKS.md)；實測結果放 `benchmarks/` |

## 計畫與未完成工作

| 文件 | 用途 |
|---|---|
| [未完成的工作](TODO.md) | 所有待辦，做完就刪 |
| [新地圖計劃](MAP_R4_PLAN.md) | 居住艙、冰礦、終墜 (最後一關) 的設計；終墜已建模，還沒烘光照 |
| [筆電效能實驗](BENCHMARK_LAPTOP_FOLLOWUP.md) | 效能與區網延遲的量測流程 |

## 概念圖與外觀

| 位置 | 用途 |
|---|---|
| [概念圖索引](concepts/README.md) | 新概念圖的存放位置；目前沒有圖 |
| [繫泊場外觀](MOORING_LOOK.md) | 船身、吊臂、行星和配色的規則 |

## 更新文件時

長期文件只寫現在的規則和原因，不寫改動經過；決策的寫法見 [AGENTS.md](../AGENTS.md)「多個 AI 同時工作」。待辦寫進 [TODO.md](TODO.md)，量測結果放 `benchmarks/` 並標明提交與環境。計畫做完後，把結論併進長期文件，然後刪掉。舊內容用 Git 歷史查。搬移文件時一併修正相對連結；歷史量測與原始 JSON 不改成新版本的結果。

文件指令預設從專案根目錄執行。Windows 的 `.sh` 使用 Git Bash；平台、版本、GPU 與地圖製作分工以 [AGENTS.md](../AGENTS.md) 為準。
