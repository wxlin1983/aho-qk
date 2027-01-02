# 功能測試與驗收

完整功能測試使用單一入口，所有指令都從專案根目錄執行。先確認沒有其他 Godot、地圖烘焙或測試正在執行。首次取得專案、拉下新資產、切換或合併分支、清除 `.godot/` 後，用隔離的玩家目錄匯入：

```bash
bash tests/with_test_data.sh bash tools/import_project.sh
```

確認沒有其他 Godot、地圖烘焙或測試正在執行，再跑完整測試：

```bash
bash tests/run_all.sh
```

先用 Python 跑烘焙流程測試 (`bake_workflow`，使用模擬引擎、不需 GPU) 與死鬥圖的佈局檢查 (`layout`，即 `python3 tools/make_maps.py --check`)，再依序執行功能測試，最後執行一般多人與區網分割整合測試。完整輸出留在終端機顯示的暫存目錄；多人測試也保留每個伺服器與客戶端的原始輸出。入口檢查退出碼、`ALL PASS`、失敗摘要及引擎／腳本錯誤，最後回傳整體退出碼。`GODOT_BIN` 可指定 Godot 執行檔；`bash tests/run_all.sh map net` 只跑指定的項目。Windows 用 Git Bash 執行。

每次執行都會在輸出目錄下建立獨立的 `user-data.*`，Godot 的設定、引擎與遊戲日誌都寫在這裡。多人測試另建一份供該次的伺服器與客戶端共用。多人入口等待伺服器回報啟動，並在中斷時清理本次建立的程序。一般多人測試與延遲矩陣共用 `tests/net/combat_checks.py` 核對戰鬥結果。中斷或強制終止時可從這些目錄查閱現場，不需還原玩家資料。完整測試與多人測試仍各自使用鎖；執行多人測試時不要另外開遊戲，以免使用相同連接埠。

## 結果怎麼判定

- 同時檢查退出碼、`ALL PASS`、`FAILURES`／`FAILED` 與 `SCRIPT ERROR`／引擎 `ERROR`；不能只看最後一行。完整入口會自動做這些檢查。
- `Full output` 是這次執行的完整輸出目錄，`Test data` 是隔離後的設定與遊戲日誌。多人測試另保留各伺服器、客戶端的原始輸出；失敗時一起看。
- 單獨跑測試時把完整輸出保存後再讀，不要用 `timeout ... | tail` 截掉前面的錯誤。
- 很多地圖測試一起失敗，又有 `Resource file not found` 或 `Failed loading resource`，通常是匯入快取和目前的分支不一致：確認分支和 commit，重新匯入，再把整批重跑。
- 測試鎖是全機共用；看到 `Another aho-qk test suite is running.` 就等現有測試結束，不要停止別人的程序。`net_test.sh` 固定使用 UDP 27990、27950，期間不要開遊戲或跑其他使用相同埠的工具。
- 如果 `user://` 寫入或本機 socket 被執行環境擋住，記為環境阻塞，不能算通過或遊戲失敗。插值測試對 CPU 負載敏感，異常時先排除競爭負載，再單獨重跑。
- 純文件改動檢查內容、連結與 diff 即可；程式或資產交付前跑完整測試，有畫面的改動還要實際看過截圖。

功能測試使用目前的場景與 `.glb`。只改 Blender 腳本而尚未輸出模型時，測到的仍是舊模型；測試通過不代表新造型、碰撞、光照或效能已驗收。地圖流程見 [MAP_PIPELINE.md](MAP_PIPELINE.md)。

## 個別測試

優先用入口選取相關測試，保留相同的輸出檢查與隔離設定：

```bash
bash tests/run_all.sh movement stair
bash tests/run_all.sh map net
```

入口名稱對應 `tests/<名稱>_test.gd`，`bake_workflow`、`layout`、`net` 與 `lan_split` 是例外：

| 改動領域 | 入口名稱 | 檢查重點 |
|---|---|---|
| 烘焙流程 | `bake_workflow` | Python 模擬引擎檢查自動匯入、失敗保護和日誌；不執行 GPU 烘焙 |
| 佈局來源 | `layout` | 只執行 Python 佈局檢查，不寫場景 |
| 建模來源淨空 | `map_source` | 不匯入 Blender，檢查水耕樓梯側樑與碼頭階梯旁接合；不代表輸出模型已更新 |
| 地圖材質 | `map_material` | 讀輸出的模型和 `map_import.gd` 的規則，長條結構件貼到有板縫的貼圖就失敗；只查 `STEEL_MAPS` 的地圖 |
| 程式碼警告 | `warnings` | 沒用到的變數與私有成員、多餘的 `await`；這些警告平常只有 Godot 編輯器會顯示。撞名和整數除法不檢查 |
| 移動與顯示插值 | `movement stair interp` | Q3／CPM、樓梯、蹲走、跳台與不同幀率的插值 |
| 戰鬥特效 | `fx` | 爆炸和火花會自己清掉、彈孔和焦痕只留在牆上且有上限、腳下陰影 |
| 武器與傷害 | `weapons beam damage` | 武器數值、投射物、光束起點、單機與伺服器傷害一致 |
| 練習與物品 | `practice items powerup session` | 過關、拾取、強化道具、死亡與換場狀態 |
| 出生點選擇 | `spawn` | 視線、距離、隨機挑選、同時重生不重疊 |
| 音效與日誌 | `sound log` | 播放事件、日誌格式與保存 |
| 介面與輸入 | `settings menu pad` | 設定、選單流程、手把與分割畫面輸入 |
| 介面語言 | `lang` | 譯文齊全、佔位符一致、沒有多餘的譯文、系統語言對應、切換後四種語言的選單不超出畫面 |
| 地圖與邊界 | `map edge` | 出生點、物品、導航、跳台、火箭跳邊界與欄杆 |
| Bot 與環境 | `bot bot_air bot_routes trigger` | 導航、戰鬥、空中控制、傳送門與危險區 |
| 人物呈現 | `character` | 動作、持槍、玩家色、死亡碎片 |
| 多人 | `net` | 執行 `tests/net_test.sh`，檢查伺服器與客戶端同步 |
| 團隊死鬥 | `team team_net` | 自動分隊、友軍傷害開關、團隊計分與驟死、離線保留隊分、四語選單，以及實際 ENet 開房／專用伺服器的遠端 2P 命中與勝負同步 |
| 區網分割 | `lan_split` | 執行 `tests/net/lan_split_cases.sh`，檢查四組雙人、玩家歸屬、傳送與八人席次 |

入口會替 `stair`、`bot_air`、`bot_routes`、`fx` 加上 `--fixed-fps 120`。需要地圖 id、截圖或其他 Godot 參數時，才直接使用 `with_test_data.sh`：

```bash
bash tests/with_test_data.sh godot --headless -s tests/map_test.gd -- dock2
bash tests/with_test_data.sh godot --headless --fixed-fps 120 -s tests/stair_test.gd
bash tests/with_test_data.sh godot -s tests/menu_test.gd
```

測試比對的是繁體中文介面，所以入口會設 `AHOQK_LANG=zh_TW` 取代系統語言。直接執行 Godot 時不會設，在英文系統上比對中文的項目會失敗。要看其他語言的畫面，在指令前面加 `AHOQK_LANG=ja`。

最後一個指令需視窗，會另存選單截圖到 `art/menu_shots/`。團隊模式另可用 `bash tests/with_test_data.sh godot -s tools/team_shots.gd` 擷取四種語言的 720p／1080p 設定頁、一般與分割畫面的隊分及結算，輸出在 `art/team_shots/`；加 `-- --menus-only` 只拍設定頁。其他畫面工具見各資產文件；效能量測使用 [BENCHMARKS.md](BENCHMARKS.md) 的入口，不混入功能測試。

## LAN 戰鬥

LAN 戰鬥的正式驗收上限是 **30 ms RTT**。延遲測試使用本機 UDP 轉送，每個測試客戶端有獨立的連接埠，逐一測專用伺服器和玩家開房。指令會隔離設定及日誌，並印出完整日誌目錄。需要 Python 3、Bash 和 Godot，可用 `GODOT_BIN` 指定執行檔。

現行矩陣使用固定靶，核對伺服器接受的射擊順序、電軌槍扣血與擊殺歸屬、雙方計分、電軌槍及霰彈槍的伺服器命中回饋、火箭自傷與擊退，以及遠端看到火箭出現和消失。`--laptop` 另測 100 ms RTT、30 ms RTT／±5 ms 單向抖動加 0.5%／1%／3% 雙向隨機丟包，以及 120 ms 的上行連續丟包。RTT 校準不合格時仍保留戰鬥結果，整批回傳非零退出碼。爆炸落點與逐發伺服器彈藥數仍未比對。

效能測試入口、A/B 量測規格和結果格式見 [效能基準測試](BENCHMARKS.md)。

## Bot 實際上跳路線

`bash tests/run_all.sh bot_routes` 以正式玩家物理測碎礦場、水耕農場與繫泊場的手動導航連結，以及熔爐、散熱陣列、行星大樓曾經讓 bot 卡住或反覆掉下去的路線。每條路線使用新 bot 與三種起步朝向，要求在目標樓層落地；碎礦場另測由溝底和輸送帶上經箱子回中庭的完整路線 (從輸送帶來要在箱頂轉 90 度再跳)。這項測試使用固定 120 fps 的模擬時間，不是效能測試。

改了水耕、碼頭或碎礦場的形狀後，用 `bash tests/with_test_data.sh godot --headless --fixed-fps 120 -s tools/bot_route_audit.gd` 複驗曾經卡住 bot 的樓梯側縫和屋頂路線；它不在完整測試裡。`trigger` 也檢查圖下位置保護的單機重生與 bot 死亡計分。

冷區環路使用 `tools/bot_route_audit.gd -- cold`，包含必須實際通過後門或傳送門的路線；改了對應的佈局或模型後要重跑。這個工具只登記了水耕、碼頭、碎礦場、熔爐和行星大樓的路線；其他圖沒有路線可跑，回報成功不代表檢查過。`trigger` 另檢查多段單向傳送鏈、路徑成本與物品候選估距。

## 區網雙人連線

`bash tests/run_all.sh lan_split` 使用真實 ENet 行程，依序測專用伺服器加四組雙人、開房端雙人加三組雙人，以及七個單人後再加入一組雙人；另測四組雙人替換滿房 bot、第五組被拒並回到選單，以及離線補回兩席。核對玩家與 owner、移動、物品只給正確 2P、互射、擊殺計分與命中確認、環境傷害、傳送序號、武器拒絕修正、不同座位的投射物編號、跨連線冒用拒絕、重生、斷線成對移除與只剩一席時的單人回退。滿房案例也驗證 bot 讓位後立即釋出 MultiplayerSpawner 名額。

所有測試仍共用 UDP 27990 與多人鎖；此項已納入完整測試。`menu` 另測開房與加入的「這台兩人」、2P 身份及缺手把時的啟動保護。畫面截圖與 120 fps 驗收各自獨立，無頭八人通過不代表 GPU 效能達標。

## 團隊死鬥 bot 完整比賽

`bash tests/with_test_data.sh godot --headless -s tests/team_test.gd -- --bots-only` 另跑兩場 Arena 的 4 對 4 bot 比賽，分別關閉與開啟友軍傷害。每場先到 3 隊分結算，最多等 65 秒；核對紅藍各四人、敵隊擊殺、友軍傷害關閉時零誤殺，以及個人分數加總與隊伍帳目一致。這是即時煙霧測試，不在預設套件內；請在完整測試結束後單獨執行。
