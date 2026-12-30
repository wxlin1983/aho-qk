# aho qk 架構說明

Godot 4.8 的 FPS，移動手感照 Quake 3（含 CPM 的連跳），目標是區網 8 人以內的個人或團隊死鬥，也可以和 bot 打。
怎麼玩、操作說明見 [README](../README.md)；依工作找文件見 [文件總覽](README.md)。

單位：Quake 的 32u = 1 公尺。程式裡速度常用 ups（units per second），和 Q3 的數字直接對照。

## 執行

首次取得專案或移除 `.godot/` 後，先執行 `godot --headless --import`，建立資產匯入資料與全域類別快取，再啟動遊戲或執行測試。

| 做什麼 | 指令 |
|---|---|
| 開遊戲 | `godot` (主場景是選單 `menu.tscn`) |
| 專用伺服器 | `godot --headless -- --server --port 27960 --fraglimit 20 --timelimit 10 --bots 3 --botskill 3 --name 房名 --map foundry2` |
| 顯示除錯紀錄 | 在 `--` 後面加 `--log-level debug` |

## 檔案

```
menu.gd / menu.tscn       主選單：模式、頁面導覽、組出比賽規則；也處理 --server 參數
settings.gd               設定讀寫 user://settings.cfg，套用顯示、按鍵與手把設定
game.tscn / net_game.gd   多人遊戲核心：連線、名單、角色生成、移動轉送、血量與計分

ui/
  menu_values.gd          選單欄位讀寫，保留同一設定檔裡的其他設定
  stepper.gd              選項元件：左右箭頭加目前的值，取代下拉選單
  number_field.gd         數字元件：同樣有左右箭頭，也能直接打字
  pad_nav.gd              手把操作選單：移動選取、長按連續移動、左右改數值、選取框、操作權與斷線清理
  pad_text_entry.gd       手把文字輸入；數字欄位用數字鍵盤，X 刪除、Y 清空、Start 完成
  menu_widgets.gd         選單共用的配色、標籤、按鈕、地圖縮圖和面板樣式 (靜態函式)
  room_list.gd            選單的加入頁：區網房間清單和手動 IP，用訊號回報要加入哪裡
  match_launcher.gd       從選單進遊戲：練習、開房、本機對戰、加入、專用伺服器，失敗時帶訊息回選單
  connection_status.gd    加入房間時的進度與取消；失敗或取消後保留地址，返回房間清單重試
  menu_background.gd      選單背景：碼頭的靜態底圖，首頁前面即時畫出玩家選的角色；其他頁調暗並停止 3D
  menu_background.jpg     上面的底圖，由 tools/menu_background.gd 拍攝 (dock2 重建、重烘或換天空後要重拍)
  character_preview.gd    獨立世界的旋轉角色預覽，含燈光和武器模型
  game_hud.gd             血量、護甲、彈藥、武器列、速度、按鍵說明
  weapon_icons.png        武器剪影圖集，由 tools/make_weapon_icons.py 從模型產生
  net_hud.gd              擊殺訊息、比分、比賽時間、公告、死亡畫面
  scoreboard.gd           Tab 計分板：標題、排名表 (標籤重複使用)；團隊死鬥按隊伍分組，長結算可各席捲動
  stats_panel.gd          計分板下方的個人統計：最常用的四把武器、撿到的物品
  strafe_hud.gd           strafe jump 訓練器，即時提示最佳角度；只有訓練場預設打開，其他地圖按 F3
  settings_ui.gd          選單和暫停選單共用的分類設定頁，記住分類與焦點
  keybind_panel.gd        鍵盤與手把按鍵設定，分頁保留一次復原，重設前確認
  guarded_confirmation.gd 內嵌確認視窗，先套用目前手把操作權再處理按鈕
  pause_menu.gd           暫停選單
  split_view.gd           左右分割畫面：兩個 SubViewport 共用世界，各有跟隨鏡頭和 HUD
  thumbs/<id>.png         選關卡片和確認頁共用的截圖，由 tools/map_thumbs.gd 產生

player/
  player.gd / player.tscn 真人和 bot 共用的玩家角色：Q3 移動、蹲下、跳台、傷害、物品
  look_control.gd        手把視角加速與瞄準輔助；player.gd 每張畫面呼叫
  target_dummy.gd        測試場的假人
  range_dummy.gd         靶場的靶：站著、左右跑、跳、升降

weapons/
  weapon_defs.gd          8 把武器的 Q3 數值
  weapon_manager.gd       換槍時序、開火、彈藥、命中判定與命中統計
  weapon_view.gd          第一人稱呈現：武器模型、換槍下降、後座、槍口閃光、閃電光束、命中音和準心閃紅
  weapon_models.gd        武器模型載入 (Blender glTF 或程式產生) 和槍口、外框計算，物品和角色也用
  projectile.gd           火箭、榴彈、電漿
  damage.gd               射線與爆炸範圍傷害
  fx.gd                   爆炸、火花、光束等特效；畫面由 fx_*.gdshader 產生
  fx_marks.gd             彈孔和焦痕：整張地圖一個批次，會自己淡掉
  powerup_fx.gd           強化道具在角色和武器上的發光殼、隱形
items/                    物品定義、地圖上的物品、外型 (item_models.gd)、死亡掉落物 (dropped_item.gd)
audio/sfx.gd              音效播放；sounds/*.wav 由 tools/mix_sounds.py 混音

maps/
  map_list.gd             可選地圖登錄、玩法摘要 desc 與世界觀介紹 intro；新增方式寫在檔案開頭
  map_base.gd             地圖根節點：Arena 的格子材質、重要物品的台座和聚光燈
  void_guard.gd           死鬥圖底部位置保護：低於最低出生點 64 m 時走既有危險區死亡流程，避免漏過 Area3D 後無限墜落
  jump_pad.gd             Q3 跳台
  teleporter.gd           Q3 傳送門 (單向)：出口速度 400 ups、傳送殺
  hazard.gd               危險區：即死 (trigger_hurt) 和熔漿 (持續傷害)
  arena.tscn              自動測試用的場地，選單不列出
  training.gd / .tscn     訓練場：過關判定、進度看板、無限直道的繞圈
  gunrange.gd / .tscn     武器靶場：產生靶、傷害看板、物品快速重生
  <id>2.tscn              八張採礦站死鬥圖 (foundry2、mineshaft2、dock2、reactor2、hydro2、radiator2、tower2、crusher2)
  mooring.tscn            第九張死鬥圖：繫泊場；所有地圖模型在 models/maps/，由 Blender 腳本輸出
  lightmaps/              Blender 地圖的烘焙光照，包含兩張練習關卡
  space_sky.gdshader      所有地圖共用的天空：星空、恆星、氣態行星的光 (亮面由太陽的方向算)
  planets/                每張圖的行星雲層貼圖，由 tools/bake_planets.sh 產生
  planet_lightning.gd     行星暗面的閃電 (dock2、tower2、radiator2)：獨立的網格，天空才不用每幀重畫反射

net/
  combat.gd               伺服器驗證遠端開火、命中、彈藥、裝填與投射物
  net_body.gd             遠端角色內插、名字、腳步聲、死亡碎片
  net_discovery.gd        區網房間廣播與搜尋，UDP 27950
  team_rules.gd           紅藍隊伍 id、翻譯名稱與新加入玩家的人數平衡分隊
  match_flow.gd           比賽流程與獨立隊伍分數
  spawn_picker.gd         選出生點：離敵人遠、不在視線內，再從前幾名隨機挑
  item_sync.gd            物品和死亡掉落物的同步
  powerup_sync.gd         強化道具的剩餘時間 (伺服器決定，廣播給所有人)
  shot_fx.gd              遠端開槍特效
  bot_manager.gd          bot 名單與導航管理
characters/ground_shadow.gd   角色腳下的陰影
characters/character_model.gd
                          人物造型、動作、仰角、武器、玩家顏色與碎片
bots/
  bot_brain.gd            選目標、走路、strafe jump、空中修正落點、瞄準、開火
  bot_terrain.gd          bot 周圍的地形判斷與飛行預測：虛空、危險區、低天花板、走不走得上去、會落在哪裡
  bot_nav.gd              烘焙 navmesh，自動加跳台與往下跳的連結，讀地圖寫好的跳躍連結
core/
  log.gd                  紀錄
  pad_input.gd            單支手把輸入、死區、視角曲線、按鍵讀取
  app.gd                  App autoload：啟動資訊、套用介面語言、換場景、卡頓監看
  lang.gd                 介面語言：載入翻譯、選字型、取得譯文

i18n/<語言>.po            繁中、簡中、日文的譯文；英文就是程式裡的原文，沒有檔案

tests/run_all.sh          完整功能測試入口，依序執行並保留完整輸出
tests/                    各項功能測試 (*_test.gd)
  net/                    net_test.sh 啟動的伺服器與客戶端腳本，每個腳本扮演一個角色
  bench/                  效能量測；畫面組需視窗，server 組可無頭，不在完整測試裡
tools/mix_sounds.py      把 CC0 錄音混成音效 (docs/SOUND.md)
tools/make_maps.py        九張死鬥圖與兩張練習關卡的場景產生器
tools/make_textures.py    Blender 地圖的磨損鋼板和岩石貼圖 (maps/textures/)
tools/map_import.gd       匯入 models/maps/*.glb 時依材質名稱接上貼圖
tools/bake_lightmap.sh    隔離烘焙 Blender 地圖的光照、自動匯入；日誌在 art/bake_logs/，外掛在 tools/bake/
tools/bake_planets.sh     畫每張圖的行星雲層 (maps/planets/)，圖樣在 tools/planet_surface.gdshader
tools/mapgen.py           寫出場景檔，並檢查物品與出生點的距離
tools/*_shots.gd          武器、人物、地圖、分割畫面截圖
tools/map_tour.gd         地圖玩家視角與俯瞰截圖
tools/map_thumbs.gd       選單地圖縮圖
tools/menu_background.gd  主選單背景的底圖
tools/level_metrics.gd    用真實移動物理量跳躍、缺口、墜落傷害與火箭跳
tools/map_perch.gd        頂面偵測：用真的玩家試跳，找只有火箭跳到得了、又沒有用擋牆封住的頂面
tools/test_bodies.gd      上面幾個工具共用的一批測試玩家：真的玩家物理，沒有武器、HUD 和聲音
tools/map_wedge.gd        夾縫偵測：把真的玩家丟到斜面附近，找走不出來或懸在半空的地方
tools/map_clip.gd         穿模偵測：玩家站得到的地方，眼睛會不會跑進沒有碰撞的模型
tools/map_leaks.gd        漏縫偵測：靠近牆時會看到外面的縫
tools/passage_check.gd    通道尺寸檢查：太窄的通路和縫、太低的天花板、擋在門口或樓梯口的東西、會勾住人的凸出物
tools/jump_probe.gd       在真實地圖上用腳本輸入試跳，量起跳位置、速度、偏離角度的成功率
tools/map_stats.gd        bot 對戰的地圖分析：停留熱點、死亡位置、武器勝率、物品、出生點、跳台、卡住的地方、分析區域
tools/map_stats.sh        所有死鬥圖同時跑 map_stats.gd，再用 map_stats_table.py 寫比較表
tools/blender/            模型建置與 glTF 輸出
art/                      本機預覽、截圖、量測與分析輸出，Godot 不讀
models/                   遊戲用的 .glb 模型
```

## 移動 (player/player.gd)

照 Quake 3 的 `bg_pmove.c` 寫：地面摩擦 → 加速 (`PM_Accelerate`) → 空中加速 (`PM_AirMove`，air accel 1) → 走樓梯 (`PM_StepSlideMove`，18u)。另外有 CPM 的空中控制和連跳 (`double jump +100`)。物理固定 120 Hz。所有數值、Q3 出處和刻意不同的地方見 [MOVEMENT.md](MOVEMENT.md)，改之前先讀。

墜落傷害照 `PM_CrashLand`：落地速度² × 0.0001 超過 40 扣 5、超過 60 扣 10，空中蹲著加倍，不吃護甲 (`_crash_land`)。多人時由伺服器扣血 (`weapon = "falling"`)，單機練習跟著自傷開關 (F4)。

傳送門和危險區 (`maps/teleporter.gd`、`maps/hazard.gd`)：
- **傳送** (`teleport_to`，照 `TeleportPlayer`)：到出口上方 1u，面向出口方向、仰角歸零，速度設成往前 400 ups，160 ms 內沒有地面摩擦。出口有別的玩家就傳送殺 (`G_KillBox`)，算給傳送的人。只有模擬這個角色的電腦會傳送；別台電腦從狀態裡看到超過 4 m 的瞬移時畫特效 (`net_body.gd`)。
- **危險區** (`hazard_damage`)：即死區照 `trigger_hurt`，一定死；熔漿照 Q3 岩漿，每次 30、吃護甲，0.7 秒一次。死了算自殺扣 1 分。單機練習時即死區直接重生，熔漿跟著 F4 自傷開關。
- 伺服器 (`net_game.gd _damage`)：環境傷害 (`ENV_DAMAGE`：falling、lava、hurt) 只接受自己或伺服器上的角色回報；傳送殺只在被殺的人站在某個傳送門出口附近時才接受。

輸入透過 `input_move()`、`input_jump_held()`、`input_crouch()`、`input_fire()` 讀：真人讀 Input，bot 讀 `bot_cmd`。所以 bot 的移動和真人完全一樣，包括 strafe jump。

畫面：自己的角色開物理插值 (fps 不是 120 的因數時移動也均勻)，但視角轉動不插值，滑鼠立刻反應。

## 多人

ENet，伺服器可以是專用的 (`--server`) 或開房的玩家 (peer id 1)。

| 什麼 | 誰算 | 怎麼傳 |
|---|---|---|
| 移動、視角、手上的武器 | 各自的電腦 (authority = 自己的 peer id) | 每個物理幀以 `_player_state` 單次上傳，再由伺服器用 `_remote_state` 轉送 |
| 命中 | 伺服器依收到的開火方向和已內插的角色位置判定 | `request_shot` → `Combat` |
| 血量、擊殺、重生、計分 | 伺服器 | `_set_health`、`_died`、`_respawned`、`_scores` |
| 擊退 | 伺服器轉給被打的人 (自傷由本機直接套用) | `_knockback` |
| 物品 | 伺服器 | `net/item_sync.gd` |
| 比賽流程 | 伺服器 | `net/match_flow.gd` |
| 別人開槍的畫面 | 散布彈著、命中提示與投射物效果由伺服器同步，電軌與閃電效果由射手廣播 | `net/shot_fx.gd` |
| bot | 伺服器 (authority = 1) | `_bot_state`；血量等在伺服器直接改 |
| 分割畫面的 2P | 操作它的連線 (authority = owner，id = `2_000_000 + owner`) | 遠端 2P 與 1P 一樣走 `_player_state`；只有開房端 2P 使用伺服器直接更新 |

遠端玩家先在本機播放開火效果，再送出槍口與方向。機槍與霰彈槍的散布基底和種子由伺服器產生。機槍、霰彈槍、電軌槍、閃電槍與拳套的命中提示及命中率使用伺服器回傳的結果。伺服器用同一條命最新收到的移動位置核對槍口，再檢查當前武器、彈藥及裝填時間。射線打在已經內插約 30 ms 的目標上，沒有回溯到客戶端開火的時間。重生時伺服器與客戶端先套用出生位置並清掉上一條命的內插資料，再用生命序號辨別移動、換槍和開火請求。 遠端換槍和開火帶物理 tick，伺服器用移動時鐘限制可接受的時間範圍，再依 tick 間隔核對裝填。遠端傳送先在可靠通道送出入口請求，伺服器核對入口並套用地圖出口；傳送序號將位置與開火綁到同一次切換。環境傷害和出生碰撞仍走 `report_damage`。

客戶端或網路停頓時：
- 遊戲卡住超過約 0.13 秒，引擎會丟掉補不回來的物理步，那台電腦的 tick 從此落後。收到的移動狀態連續 0.1 秒都偏晚時，`net_body.gd` 的 `_sync_clock` 直接改用新的時鐘，不等每秒 0.002 秒的慢速修正，不然之後的射擊會被當成過期而拒收。
- 伺服器拒絕換槍時用 `_weapon_denied` 告訴客戶端目前的武器和那把槍的彈藥。客戶端先換回伺服器的武器，有彈藥就再換一次。不要改成靜靜地忽略，不然兩邊的武器會一直不同，每一發都無效。

別人的角色畫面延遲約 30 ms 做內插 (`net/net_body.gd`)，看起來平順。

地圖由伺服器決定 (`rules.map` / `--map`)：客戶端連上後伺服器送 `_welcome(map_id, protocol, cpm, mode, friendly_fire)`；`protocol` 和 `LanDiscovery.PROTOCOL` 不同就退回選單並說明版本不同，8 秒內沒收到也退回。伺服器會中斷 20 秒內沒有註冊的連線，讓看不懂新版封包的舊版不會一直占位子。**改了 RPC 的參數就要把 `PROTOCOL` 加一。** 客戶端載入同一張地圖後才 `_register` 報名字，所以自己的角色生成時地圖已經在了。客戶端沒有那張地圖就回選單並顯示原因。

### NetGame 和子元件

`net_game.gd` 是 `game.tscn` 的根節點，負責連線、玩家名單 (`roster`)、生成角色、移動轉送、血量和計分。名單每筆資料分三種壽命：整個連線 (名字、顏色、隊伍、bot、角色…)、一場比賽 (`reset_match_stats`：擊殺、死亡、命中)、一條命 (`reset_life`：血、甲、死亡狀態)；新欄位放進對應的重設函式。一般武器傷害的計算 (防護服、自傷減半、最少 1 點、護甲) 在 `ItemDefs.weapon_damage`，熔岩和墜落在 `ItemDefs.env_damage`，單機和伺服器共用，`tests/damage_test.gd` 檢查兩邊一致。其餘拆成子節點 (名字固定，所以每台電腦的 RPC 路徑一樣)：

- `Match` (`net/match_flow.gd`)：熱身 → 滿 2 人倒數 → 比賽 → 結算。先到 N 殺或時間到；同分進驟死賽。開局重設透過既有 `_match_reset` 在每台電腦清除上一局的投射物、預測紀錄與閃電光束，再開始新生命。
- `ItemSync` (`net/item_sync.gd`)：撿取申請、物品重生、中途加入時同步。結算期間掃描與申請都不授予物品；暖身、倒數及進行中仍可拾取。死亡掉落物也在這裡：編號從 10000 開始，每台電腦各自算拋出的軌跡，30 秒後消失。強化道具由伺服器直接丟；武器由死者的電腦提名，伺服器核對遠端玩家的武器與彈藥，每次死亡只接受一把。
- `Powerups` (`net/powerup_sync.gd`)：強化道具的結束時間在 `roster[id].powerups`，每次改變就把剩餘秒數送給所有人，存進 `player.powerups`。三倍傷害和加速由玩家自己的電腦套用 (開火和移動都在那裡算)；回血、防護力場由伺服器套用。
- `Combat` (`net/combat.gd`)：依每條命記錄遠端玩家武器與彈藥，並驗證換槍與開火請求、判定命中。
- `ShotFx` (`net/shot_fx.gd`)：畫出別人的彈痕、電軌、閃電、投射物。
- `Bots` (`net/bot_manager.gd`)：bot 名單、讓位、導航。

團隊死鬥使用 `rules.mode = "tdm"`，預設仍為 `ffa`；`friendly_fire` 預設關閉。伺服器在 `add_entry` 將每個座位分到較少人的隊伍，`team` 隨生成資料與計分板同步，紅／藍使用既有角色顏色索引 0／1。每個連線生命週期保留隊伍；不在戰鬥中強制搬動既有玩家。`same_team` 以隊伍 id 判斷，bot 選敵與手把瞄準輔助都排除隊友。

隊分由 `Match.team_scores` 獨立保存，不能從目前在線玩家的個人分數加總，避免有人離線便遺失隊分。擊殺、誤殺、自殺在同一個伺服器死亡流程更新個人與隊伍分數，`_scores(list, totals)` 同步。友軍傷害關閉時，伺服器與客戶端投射物預測共用 `permits_weapon_hit`，在傷害、擊退或命中回饋前拒絕隊友命中，保留自傷與火箭跳；傳送殺也受保護。`_match_state` 額外傳模式、友軍傷害與勝隊 id，客戶端自行翻譯隊名。比賽開始清空隊分，勝負與驟死使用隊伍總分，紅藍兩隊都有人才開始倒數。封包版本為 5。

HUD 和測試常用的比賽狀態 (`game.phase`、`game.rules_text()` …) 在 NetGame 上有轉接，不用知道是哪個元件。

### 一個物理幀裡發生什麼 (120 Hz)

```
自己的電腦                                   伺服器                         別人的電腦
───────────                                  ──────                         ──────────
player/player.gd  讀輸入 → pmove → move_and_slide
weapon_manager  預測開火 ─ request_shot ───→ Combat 驗證及判定命中 → _set_health / _died 廣播
               └ 廣播電軌與閃電特效                       └ 廣播散布彈著與投射物效果 → ShotFx
net_body  send_player_state ─ _player_state → 伺服器驗證身分與生命序號 ─ _remote_state → 緩衝區
          (位置、速度、視角、蹲、手上的武器)                                │
                                                                          ▼ 延遲 30 ms 內插
                                                              character_model：從位置變化推出動作、
                                                              下半身轉向、上半身仰角、換手上的武器
```

bot 在伺服器上跑同一套 player/player.gd (輸入來自 `bot_cmd`)，狀態用 `_bot_state` 送出，別人那邊的處理完全相同。

## Bot

bot 就是伺服器上的普通角色 (`is_bot = true`)，由 `bots/bot_brain.gd` 每個物理幀填 `bot_cmd`：

1. **目標**：看得到的敵人 (夠強就追) → 值得撿的物品 (依需要評分，距離用 navmesh 路線長度；正在撿的物品有加成，避免兩個目標來回切換) → 往最近的敵人走 → 漫遊。
   - 候選物品先用含傳送鏈的距離預估篩選，再以實際行進成本評分。傳送跨度不計入跑步距離；固定出口到入口的步行段在導航同步後快取，傳送鏈用小型圖搜尋比較。
   - 走到路徑終點 1 秒仍撿不到的物品 (例如掉在牆的另一邊) 會放棄 15 秒，改選別的目標。
   - 全部 bot 合計每個物理步只算一條候選路線 (`bot_nav.gd` 的 `queue_goal_scoring`)，所以一次決定會跨好幾步。一條路線最多約 0.5 ms，幾個 bot 在同一步各算好幾條會吃掉大半幀。新的路線查詢也不要集中在同一步。
2. **路徑**：`bots/bot_nav.gd` 的 navmesh。開場從碰撞面 (CSG 或模型的 StaticBody) 烘焙 (50~150 ms)，拿掉實心物體內部的假地板 (不然站在窄檯面上的 bot 會以為最近的地板在牆裡，一直往牆走)，再加連結：跳台 (模擬拋物線算落點)、傳送門 (入口到出口，成本幾乎為零) 和往下跳 (沿 navmesh 外緣往外探，下面有地板，而且身體塞得下才連；落點對準塞得下的那一處) 是自動的；要「跳上去」或「跳過缺口」的地方寫在地圖的 `NavLinks` 節點。連線中間沒有地板的算缺口：平跑 (320 ups) 跳不到的不會建立，並印一行警告。危險區在烘焙時從 navmesh 挖掉，往下跳的連結也不會落在危險區裡。
3. **移動**：長直線用 strafe jump (和訓練器同一套角度數學 `StrafeHud.zones()`)；低天花板蹲下；貼著牆不動時順著牆面讓開 (navmesh 半徑等於角色方塊的半寬，切彎時方塊的角會勾到門邊)，之後 1 秒內要真的走到轉角點才換下一點；往上跳之前若側向速度超過 1.5 m/s，先煞車對準再跳 (空中幾乎不能轉向，側著衝過去會飛過平台)；卡住就跳，再卡就換目標。卡住用實際移動距離判斷。
4. **空中**：飛行會經過或落在虛空、危險區旁邊時，先決定落點，再往「預測落點和目標落點的差」按方向鍵 (照 Q3 的 `BotAirControl`)，落地前不跟路徑、不閃躲。
   - 踩跳台起飛一律飛向跳台的落點。頭上有樓板擋著就先後退，過了邊緣再往前。還是撞到頭、掉回跳台時，落在跳台外側再彈一次。
   - 被打歪、落點搆不到時，改去飛得到的地板裡餘裕最大的一塊。
   - 缺口：朝對面直跑，到邊緣時預測跳得到才跳，跳不到就停下來重跑。
   - 預測是把整個身體沿拋物線掃過去 (`bots/bot_terrain.gd` 的 `trace_flight`)。閃躲的跳也用它，落點是虛空就不跳；落在邊緣、來不及煞車又會衝出去的也不跳。
   - 邊緣下方有地板不代表安全：前方是 1 m 以上的落差時，用目前速度預測落點，會飛過下層掉進虛空就先煞車 (繫泊場甲板下的維修廊只有 4 m 寬)。
   - 沒有敵人時，掉到路線下面的樓層也要避免，不然整段要重爬：跑出去或起跳的預測落點，比接下來 6 m 路線的最低點還低 1 m 以上，就煞車、不跳 (`_lands_below_route`)。戰鬥中不限制，往下層躲是合理的閃避。
   - 沒有敵人、一直在走，3 秒卻沒離開 2 m 範圍，就當成在繞圈，換目標。只看速度測不出來。
5. **戰鬥**：反應時間後才開火，視角以有限速度轉向目標加隨機誤差；投射物算提前量，火箭瞄腳下；依距離換武器。沒在交戰時拿著中距離最好用的武器，撿到新武器下次交戰就能用。

難度 1~5 調整反應時間、追瞄延遲 (瞄的是一小段時間前看到的位置和速度，對方閃躲就會打偏)、轉頭速度、瞄準誤差；3 以上會 strafe jump，4 以上記得物品重生時間。

## 手把和雙人分割畫面

**手把** (`core/pad_input.gd`)：真人的 player/player.gd 都有一個 `pad`，`input_move()` 等函式同時讀鍵盤滑鼠和手把 (bot 照舊讀 `bot_cmd`)。
- 一個人玩：任何一支手把都能和鍵盤滑鼠一起用 (`device = ANY`)。
- 設定分為手把、鍵盤滑鼠、畫面與聲音、介面；`SettingsUI` 同時是可建立的 VBoxContainer 與共用列工具。分類以左右箭頭切換，保留上次分類及各分類的焦點。暫停頁也會顯示焦點設定的說明。
- 按鍵標示由 `Settings.pad_label_of(code, device)` 統一產生，支援自動辨識或指定 Xbox、PlayStation、Nintendo。HUD 使用各座位最後操作的裝置，選單使用取得操作權的裝置；這個設定不更動綁定。PlayStation 使用文字名稱，避免缺字型符號造成字型備援查找。
- 按鍵頁的更改、清除和恢復預設可復原一次，鍵盤滑鼠與手把各保留一份快照；衝突交換的兩個動作一起還原。恢復預設先開確認視窗，預設焦點是取消，只重設目前頁面。
- 按鍵：預設在 `Settings.PAD_ACTIONS`，改過的存在 `Settings.pad_bindings` (設定檔的 `[pad_keys]`)，在「按鍵設定 → 手把」改。
  寫法 `"j:<JoyButton>"`、扳機 `"t:l"` / `"t:r"`；搖桿 (移動、視角) 和 Start (選單) 固定。按鈕的「剛按下」在每個物理步驟 `_pad_tick()` 判斷，視角在 `_process` 每張畫面轉 (`Settings.pad_speed` 度/秒，推到底一陣子加速)。
- 類比移動：推一半就是半速 (PM_CmdScale)；很小的左右 / 前後分量當作 0，CPM 的「只按 A/D」空中加速才用得到。
- 瞄準輔助 (`Settings.aim_assist`)：準星的線離敵人中心 1 m 以內、看得到，轉速降到 0.45 倍。不會自動拉準星。
- 選單：A 確定、B 返回 (settings.gd 加到 `ui_accept` / `ui_cancel`)、Start 下一步；有手把時換頁會自動選一個按鈕。第一支操作的手把取得選單操作權，其他手把按 Start 接管；接管的那次 Start 只接管，不同時下一步或關閉。接了兩支以上手把時，右上角才顯示由誰操作。鍵盤滑鼠仍可操作。
- 手把斷線、視窗失焦、頁面或彈出視窗切換會清除長按狀態；搖桿須回到中央才恢復導覽。斷線釋出選單操作權，重新連接不會自動接管。
- 暫停選單可開「操作說明」，列出目前手把綁定；單機還能使用連跳、自傷、訓練器與重生工具。HUD 的武器提示和開場說明使用相同的目前輸入裝置判斷。

**雙人分割畫面** (`rules.split`，本機模式及區網開房／加入皆可)：
- 一條連線可操作兩個玩家，2P id 由 `guest_id(peer)` 計算，authority 是 owner peer。`GUEST_ID`（2_000_001）只表示開房端 2P；bot 與 owner=1 的 2P 才是 `is_server_local()`。客戶端 2P 讀本機手把（`seat=2`、`keyboard=false`），傷害、物品與重生回報送到 owner，再以玩家 id 選正確角色。
- roster 記錄 `owner`；生成資料將它設為 authority。帶 id 的移動、戰鬥、物品與重生請求先經 `owned_sender()` 檢查；排除移動回傳與計分板 ping 也使用 owner。2P 斷線時同一 owner 的兩名玩家一起移除，bot 按釋出的席次補位。移除角色要先 `remove_child` 再 `queue_free`：MultiplayerSpawner 的上限是 8，等到幀末才釋放的話，補位的角色會生不出來。客戶端預測的投射物用 `shooter:id` 索引，兩個座位的編號才不會互相覆蓋。
- 開房和加入都有「這台兩人」，沿用本機分割的角色與手把分配。註冊以 roster 限制 8 人，bot 逐席讓位；只剩一席時僅 1P 加入並顯示原因。多人封包本輪有更動，連線雙方需一起更新。
- 選單在換頁和手把插拔時用 `PadInput.assign_split()` 更新分配。兩支以上各一支，只有一支時 1P 用鍵盤滑鼠、2P 用手把。沒有手把時可以調整選項，確認頁暫停開局，加入頁也阻止連線。
- 畫面 (`ui/split_view.gd`)：整個視窗不畫 3D (`root.disable_3d`)，兩個 SubViewport 共用 World3D，各有一台跟隨鏡頭 (複製玩家 Camera3D，身體用插值後的位置)。
  每個人的 HUD 搬進自己那一半，多人 HUD (NetHud) 一人一個 (`me_id`)。分割畫面的計分板只顯示四欄，個人武器與物品統計在結算時顯示。
- 互相看得到：第一人稱武器掛在自己的跟隨鏡頭下、畫在第 11 / 12 層；自己的角色模型 (含手上的武器、碎片) 畫在第 13 / 14 層，自己的鏡頭不畫。
- 暫停選單由兩人共用，開啟者的手把取得操作權；設定頁標示套用範圍。目前 FOV、轉速等設定仍為全域共用，修改 FOV 會即時更新兩人的鏡頭。
- 這台電腦的真人可能有兩個：`game.local_ids()`、群組 `local_player`；死因和重生等待用 `death_text(id)`、`respawn_wait(id)`。

## 要加東西時改哪裡

**新地圖**
- 死鬥圖：照 `docs/MAP_PIPELINE.md` 的「新做一張」。
- 簡單的 CSG 測試場：做場景 (根節點用 `maps/map_base.gd`，需要的節點寫在 `maps/map_list.gd` 開頭) → 加進 `MapList.LIST` → `tools/map_thumbs.gd` 的 `VIEWS` 加鏡頭並產生縮圖 → 跑 `tests/map_test.gd`。

**改死鬥圖**：看 `docs/MAP_PIPELINE.md` 的「修改一張地圖」，裡面列了改什麼要重跑哪些步驟。

**新武器**
1. `weapons/weapon_defs.gd` 的 `LIST` 加數值 (type 決定開火方式：bullet / rail / beam / projectile / melee)。
2. 模型：`tools/blender/build_guns.py` 加一個建模函式並放進 `WEAPONS`、`COLORS`，再輸出 (docs/WEAPON_MODELS.md)。沒有模型會用程式產生的方塊代替。
3. 按鍵：`settings.gd` 的 `ACTIONS` 加 `weapon_N`。
4. 地圖上撿得到：`items/item_defs.gd` 加武器和彈藥的物品。
5. bot 會不會用：`bots/bot_brain.gd` 的 `_item_value` (想不想撿) 和 `_pick_weapon` (什麼距離用)。
6. 在 `tools/make_weapon_icons.py` 的 `IDS` 加上武器並重跑，產生 HUD 剪影。

**新人物造型**
1. `tools/blender/character_armor.py` 寫一個外型函式放進 `VARIANTS` (骨架和動作共用，在 `character_rig.py`)。
2. 輸出 (docs/CHARACTER_MODELS.md)，然後在 `characters/character_model.gd` 的 `LIST` 加一筆。選單、bot 輪流用都會自動包含。

**傳送門 / 危險區**：佈局檔寫 `TELEPORTS`、`HAZARDS` (格式見 `docs/MAP_PIPELINE.md`，設計規則見 `docs/LEVEL_DESIGN.md`)，場景產生器會放好節點並檢查距離。傳送門的門框在模型裡。`PLAYER_CLIPS` 是只擋玩家的牆，在碰撞層 `Damage.CLIP_LAYER`，子彈和視線的射線會略過它。`map_test` 檢查傳送門有 bot 連結、危險區離出生點和物品 ≥ 8 m (或那個危險區自己寫的距離)。

**新物品**：`items/item_defs.gd` 加定義，地圖的 `Items` 下放一個 `item.gd` 節點，`item_id` 填新的 id。bot 要撿就在 `_item_value` 給分數。血、甲、彈藥的外型在 `items/item_models.gd` (新彈藥要在 `_symbol` 加圖案)。

**新強化道具**：`item_defs.gd` 加 `type = "powerup"`、`item_models.gd` 的 `POWERUPS` 加圖案 (HUD 也用這個)、`powerup_fx.gd` 的 `ORDER`、`map_base.gd` 的 `IMPORTANT`、`tools/mapgen.py` 的 `power`、bot 的 `_item_value`，效果用 `player.has_powerup(id)` 判斷。

**新的選單模式**：`menu.gd` 的 `MODES` 加按鈕、`FLOWS` 寫它要經過哪幾頁 (可以重用 map / character / confirm / rooms)；新的頁面寫一個 `_page_xxx()` 並加進 `_show()` 的 match，比較大的頁面照 `ui/room_list.gd` 做成獨立元件、用訊號回報。進遊戲的方式加在 `ui/match_launcher.gd`。`tests/menu_test.gd` 照著加一段。

**新的 RPC**：RPC 是照節點路徑配對的，所以放在 `NetGame` 或它的固定名字子節點 (`Match`、`ItemSync`、`Combat`、`ShotFx`、`Bots`) 上。伺服器收到時用 `sender()` 判斷是誰送的，不要相信參數裡的 id。

## 介面語言 (core/lang.gd)

介面有繁體中文、簡體中文、英文、日文，在設定裡切換，馬上生效。第一次開啟時先跟隨系統語言 (不支援的用英文)，並在「歡迎」頁請玩家確認。

- **程式裡寫英文原文當鍵值** (決策)：`Lang.t("Settings")`；有單複數的用 `Lang.n("%d player", "%d players", n) % n`。`const` 表格 (武器、物品、地圖、按鍵…) 只存英文，顯示時才翻。
- **加或改文字**：同時更新 `i18n/` 的三個 PO 檔。改英文原文等於換鍵值，三個檔的 `msgid` 都要改。佔位符 (`%s`、`%d`) 的數量和順序要和英文相同。新的 `const` 表格要加進 `tests/lang_test.gd` 的 `_source_texts()`。
- **寫整句，不要拼**：語序各語言不同，左右、開關這類差異寫成兩個完整的句子。
- **不要用文字判斷邏輯，也不要在網路上傳譯文**：傳代號和數字，由每台電腦翻成自己的語言 (例如 `MatchFlow.announce` 傳事件、房間廣播傳地圖 id 和規則數字)。房間名稱和玩家名稱是資料，照原樣顯示。
- **地圖場地上的文字不翻譯** (決策)：招牌、說明牌和看板維持繁體中文。靶場看板上目前武器的名稱取自武器表，會跟著介面語言。
- 一次只載入一種語言：全部登記的話，繁中缺的字 Godot 會拿簡中來補。節點的自動翻譯整個關掉，取名叫「Settings」的玩家才不會被翻譯。
- 換語言時字型的優先順序也會換 (同一個漢字在各地字形不同)，其他地區的字型留作備援，給玩家名稱用。
- 切換後要重建的畫面 (選單、暫停選單) 處理 `NOTIFICATION_TRANSLATION_CHANGED`。欄位寬度用 `W.align_labels()` 依文字決定，不要寫死。

## 第一次開啟與解析度 (menu.gd、settings.gd)

- 沒有設定檔時，選單先開「歡迎」頁選語言、解析度和全螢幕，按「開始」才存檔，之後不再出現。中途關掉遊戲，下次會再問。這一頁出現前就有設定檔的玩家不會被問 (`setup_done`)。
- **全螢幕永遠是螢幕的原生解析度** (決策)：選較低的解析度只降低 3D 的解析度 (`scaling_3d_scale`)，介面和文字維持清晰。視窗模式的解析度就是視窗大小，比桌面大時改為最大化；玩家自己拉過的視窗大小不會被改回去。
- 自動測試用 `AHOQK_SETUP=skip` 跳過這一頁 (`tests/with_test_data.sh` 會設)；要看這一頁就設成 `ask`。

## 介面尺寸

- `Settings.ui_large` 存在設定檔 `[ui] large`，預設關閉；標準為 100%，大字為 125%。`Settings.pad_scheme` 存在同節的 `pad_scheme`，0 為自動，1／2／3 分別是 Xbox／PlayStation／Nintendo。
- `Settings.apply_interface()` 使用現有 `canvas_items` 的 `Window.content_scale_factor` 放大選單與 HUD，不改 `scaling_3d_scale`。`Settings.notify_interface()` 同時送出 App 的 `interface_changed`，讓按鍵提示即時更新。
- 結算表依各座位視窗限制高度。內容超出時顯示捲動提示，用既有 `input_move()` 讀取該席的移動操作，只有結算時捲動自己的表，暫停選單開啟時停止捲動。
- 大字時邏輯畫布縮小：首頁、練習與角色清單可捲動，設定頁收起側欄並在設定下方顯示說明，重綁頁依剩餘高度配置捲動清單。雙人視窗繼續按實際像素繪製 3D，只縮小 `size_2d_override`；分隔線也換算，讓兩個渲染目標的實際尺寸保持不變。

## 紀錄 (core/log.gd)

遊戲名稱是 **aho qk**。程式內的識別碼一律用 `aho-qk`：使用者目錄 `godot/app_userdata/aho-qk` (`project.godot`)、區網封包、日誌檔名和測試鎖；環境變數的前綴是 `AHOQK_`。使用者目錄和區網識別碼不要隨意改：前者會讓玩家的設定消失，後者會讓不同版本看不到彼此的房間。

```gdscript
Log.info("net", "Player joined: name=%s" % name)
Log.debug("bot", "Goal changed: goal=%s" % goal)  # Hidden unless debug is enabled.
```

- 日誌訊息和程式註解使用英文，玩家名稱等原始資料保留原文。介面文字見「介面語言」。
- 一行格式：`17:52:15.550 I net    Player joined: id=1000000 name=鐵柱 bot=true guest=false skill=3 players=1`
- 同時寫進 `user://logs/aho-qk_日期_時間_角色_pid.log` (Linux：`~/.local/share/godot/app_userdata/aho-qk/logs/`；Windows：`%APPDATA%\godot\app_userdata\aho-qk\logs\`)，保留最多 10 個，清理時不刪除本行程正在寫入的檔案。
- 等級：`--log-level debug|info|warn|error` 或環境變數 `AHOQK_LOG_LEVEL`；`--no-log-file` 不寫檔。
- 換行、Tab 與終端機跳脫字元會跳脫，確保一筆事件只有一行；檔案輸出失敗會在終端機警告並繼續執行。
- 類別：`app` 啟動 / 場景、`menu`、`settings`、`net` 連線和名單、`match` 比賽流程、`frag` 擊殺、`item`、`bot`、`lan` 區網搜尋、`sound`、`perf` 卡頓、`log` 日誌系統本身的錯誤。
- `App` 會在有畫面時監看幀時間：卡頓 (超過 25 ms 且是平均的 2.5 倍) 記一筆並附上前一筆紀錄，每分鐘寫一行統計。

## 效能注意事項

- 介面字型用含中文的系統字型 (`fonts/ui_font.tres`，名稱清單由 `core/lang.gd` 依語言設定)。**不要用字型裡沒有的符號** (例如「⟶」)：每次排版都要找系統備援字型，一次 ~30 ms，畫面會頓。
- 第一次出現的特效會編譯 shader：開場用 `Fx.warmup` 預熱。
- 鎖 120 fps (和 120 Hz 物理一對一)，設定裡可以改。目標筆電的螢幕是 144 Hz，所以正好 120 fps 是設定上限，不是螢幕鎖住。
- 量測方法見 [效能基準](BENCHMARKS.md)，實測結果放 `benchmarks/`。

## 測試

```bash
bash tests/run_all.sh
```

完整輸出、隔離設定、測試鎖、個別測試與 LAN 驗收見 [功能測試與驗收](TESTING.md)。畫面和伺服器的效能量測另見 [效能基準](BENCHMARKS.md)。
