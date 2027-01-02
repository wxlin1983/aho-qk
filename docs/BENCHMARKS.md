# 效能基準測試

畫面目標為 1920×1080、120 fps，每幀預算約 8.33 ms。專用伺服器的物理目標為 120 Hz。畫面和伺服器是兩組獨立量測。

功能測試與錯誤排查見 [TESTING.md](TESTING.md)。本文件說明量測方法；已保存的數字只適用於各報告記錄的提交與場景。

## 執行

先完成 Godot 專案匯入，再從專案根目錄用 Python 3 執行。預設找 PATH 上的 `godot`，也可以用 `GODOT_BIN` 指定 Godot 執行檔。Windows 可直接用 PowerShell 執行，視窗測試時讓遊戲保持在前景。

```sh
python3 tests/bench/run.py render
python3 tests/bench/run.py arena
python3 tests/bench/run.py split --map dock2
python3 tests/bench/run.py split --map dock2 --view single
python3 tests/bench/run.py split --map dock2 --seconds 25 --pilot
python3 tests/bench/run.py server
```

| 組別 | 固定場景 | 主要讀值 |
|---|---|---|
| `render` | 訓練場、武器靶場。每場暖機 30 幀，取樣約 3 秒 | 幀時間、平均渲染 CPU／GPU 時間 |
| `arena` | Arena 固定輸入，暖機後跳躍、轉向並逐把開火 | 幀時間、每幀物理步數 |
| `split` | 預設貨運碼頭，2P 加 6 個技能 3 的 Bot。暖機 8 秒，每種上限切換後等 2 秒 | 無上限、120 fps 上限和垂直同步三種模式的間隔與工作時間 |
| `server` | Linux／Windows 無頭專用伺服器，Arena 的 8 個遠端測試客戶端。待機、持續機槍、移動中分段使用火箭與霰彈槍 | 伺服器 CPU、物理 tick 數與更新間隔、實際接受的射擊數、火箭結束批次 |

每組預設重跑三次。可用 `--trials 1` 快速檢查。分割畫面每種上限預設取樣 30 秒，伺服器每種負載預設 12 秒，可用 `--seconds` 縮短至 8 秒。伺服器預設使用 UDP 28145，可用 `--port` 指定。測試會隔離設定和日誌，並印出結果目錄，也可以用 `--out` 指定尚未建立的目錄。

`split` 預設畫兩個畫面；加 `--view single` 只畫一個，改成 1 位真人加 7 個 Bot。`phys` 欄是一幀裡物理步的時間，包含 Bot 的決策、移動和武器；一幀超過 8.33 ms 時，下一幀可能補跑兩步，所以比較每步成本時要看 `steps`。

**加 `--pilot` 量真實戰鬥**：真人座位改由 bot 的腦操作虛擬手把 (`tests/bench/bench_pilot.gd`)，畫面有自己的槍、火光、受傷、死亡和重生。不加時真人角色原地轉頭，幾乎看不到眼前的爆炸，也量不到擊殺和重生。每場戰鬥不同，取樣至少 25 秒並多跑幾輪，比較前核對報告裡的 `combat` (開槍、擊殺、死亡數) 是否接近。

分割畫面預設用 `--bots 6` 測正式 8 人。貨運碼頭（`dock2`）和熔爐（`foundry2`）支援 `--bots 12` 或 `--bots 16`，benchmark 會在場景實例內補出生點。指定相同的 `--seed` 可讓 A/B 對照使用同一組隨機種子，預設為 71。壓力組暖機 30 秒，每個畫面模式可用 `--seconds` 設定 8 至 90 秒。比較前核對報表內的實際 Bot 數與角色數，16 Bot 加上兩名玩家共 18 個角色 (單人畫面 17 個)。

```sh
python3 tests/bench/run.py split --map dock2 --bots 16 --seed 71 --seconds 90 --trials 1
```

視窗入口請求 1920×1080，實際尺寸、畫面更新率、FPS 上限和垂直同步模式寫進結果。分割畫面依序調整畫面上限；請依各模式的實際設定比較。Windows 上日誌寫到檔案或管線，一行可能卡住畫面 2~40 ms，慢幀會剛好落在擊殺等有日誌的時刻。所以 `run.py` 的輸出被重導向時，會讓遊戲開自己的終端機視窗；引擎錯誤看該輪 `user-data` 裡的 `godot.log`。自己直接開 Godot 量時，也不要重導向輸出。

## 找出變慢的原因

實戰測試回答「有沒有變慢」，不能回答「為什麼」。要找原因時：

1. **先看分項**：`gpu` 增加是畫面的問題，`phys` 或 `game` 增加是遊戲邏輯的問題，再看 draw call 有沒有變多。
2. **改用固定鏡位**：鏡頭放在出生點，不放角色和戰鬥，在同一個程序裡輪流切換設定，每種取中位數，至少重複三輪。這樣重跑只差約 0.1 ms，實戰會差 0.2～0.7 ms。
3. **一次只切換一項**：例如陰影柔邊、陰影解析度、全部換成素色材質。
4. **確認基準版本裡有什麼**：和改動之前的 `main` 比。基準如果是同一條分支的中間版本，只能說明那之後的改動。
5. 沒有單獨切換過的項目，不要說它是原因，也不要說它沒有影響。

`run.py` 會讀 Git commit，所以放基準版本的資料夾要是 Git 工作目錄。

## 比較與保存結果

- 用同一台機器、同一顆 GPU、同版 Godot、相同電源模式和同一組場景參數做 A/B；交替跑兩版並比較多輪。目標機的畫面結果優先使用 RTX 5050 實機。
- `summary.txt` 提供各輪摘要。`result.json` 包含開始時間、Git commit、tracked 檔案是否有修改、平台和每輪讀值。各輪的場景資料附上 Godot 與硬體資訊、畫面設定或伺服器參數。視窗有各輪的 engine JSON，分割畫面另有文字明細，伺服器保留各程序日誌。每完成一輪視窗測試或一組伺服器負載就更新 `progress.json`。後續失敗或中斷時，已通過驗證的結果保留在此檔案。整批完成才產出 `result.json`。
- 畫面報告記錄中位數、P95、P99、最慢一幀與超過 8.33 ms 的幀比例。P95／P99 使用排序後的 `floor(n × q)` 索引。偶數樣本的中位數取中央兩筆的平均。分割畫面的幀間隔含等待顯示器，遊戲和渲染時間另列。伺服器 CPU 以一個邏輯核心為 100%，物理間隔是相鄰 tick 的實際時間。
- 伺服器的遠端玩家在本機 loopback 上執行，混合武器在取樣前配置裝備，並透過正常輸入、換槍與戰鬥判定發射。比較前核對接受的射擊數是否接近。火箭結束批次使用投射物離開場景的時間。
- Linux 虛擬顯示的圖形測試可用來確認程式和報告有正常產出，目標機 GPU 的效能結果需在實機開視窗量測。實測結果放 `benchmarks/`，目前有 [九張地圖與 16 bot](benchmarks/laptop-20261229-bots.md) 和 [地圖外觀：材質、陰影、裝飾](benchmarks/laptop-20270102-map-look.md)。

建立新基準時，保存各組的 `result.json`，並在審查紀錄標明畫面大小、硬體、基準提交和場景。後續變更沿用同一組指令、保留各輪讀值。

## LAN 戰鬥驗收

```sh
bash tests/lan_latency.sh --laptop --calibrate-only
bash tests/lan_latency.sh --laptop
```

Windows 可直接執行 `python tests/net/lan_latency.py <新目錄> --laptop`，加上 `--calibrate-only` 可只量 RTT，無須啟動遊戲。預設矩陣最高測到 50 ms，`--laptop` 加入 100 ms RTT、隨機丟包與上行連續丟包。每組的實測 RTT、校準狀態和戰鬥結果都寫入 `matrix.jsonl`。任一校準或戰鬥檢查失敗，整批回傳非零退出碼。

現行筆電流程見 [筆電效能實驗](BENCHMARK_LAPTOP_FOLLOWUP.md)。
