# AGENTS.md：給參與這個專案的 AI

這份是給 AI 程式助手的工作規則。人類玩家請看 [README.md](README.md)；程式架構看 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。
**開始改程式前先讀完這份和 ARCHITECTURE.md。** ARCHITECTURE.md 的「要加東西時改哪裡」列出了每種常見改動要碰的所有檔案。

## 專案一句話

**aho qk**，Godot 4.8 (GDScript) 的 FPS，移動手感照 Quake 3 (含 CPM)，區網 8 人以內的個人或團隊死鬥，有 bot。模型用 Blender 腳本產生。

## 目前實作基準

- **渲染與物理**：Mobile 渲染器、Jolt、120 Hz 物理、物理插值；預設上限 120 fps。設定以 `project.godot` 和 `settings.gd` 為準。
- **功能**：單機練習、區網開房 / 加入、專用伺服器、bot、手把、雙人左右分割畫面（含客戶端雙人加入，總上限 8 人）。
- **地圖**：九張死鬥圖、兩張單機練習關卡 (訓練場 `training`、武器靶場 `gunrange`)，都用 Blender 腳本建模、Python 產生場景，有貼圖和烘焙光照。Arena 是只給自動測試用的 CSG 場地，不在選單裡。
- **字型**：`fonts/ui_font.tres`、`fonts/sign_font.tres` 使用系統中文字型；目前沒有隨遊戲附帶的中文字型檔。
- **執行**：透過 Godot 開啟專案；目前沒有匯出腳本或匯出預設。

這份文件記錄目前分支的工作規則。其他分支的新計劃，等實作合併後再更新；不要把規劃中的工具或功能當成已存在。

## 協作與授權規則

- **語言**：回覆、專案文件使用**繁體中文**。遊戲介面有繁中、簡中、英、日四種語言：程式寫英文原文，譯文放 `i18n/`，規則見 ARCHITECTURE.md「介面語言」(決策)。所有程式註解 (含檔案說明、docstring、設定檔與 shader 註解) 及日誌訊息使用**英文**；程式碼識別字、commit 訊息也用英文。玩家名稱等原始資料可保留原文，不要為了日誌翻譯介面文字。
- **commit**：只有專案維護者明確說「commit」才 commit。不要自己 push；本機 commit 不代表授權 push。
- **創意和美術的決定先問**：角色設定、美術風格、介面版面、地圖主題這類「品味」決定，先提出 2~4 個選項讓專案維護者選，再動手。純技術的選擇自己判斷，在報告裡說明。
- **每個階段的收尾**：程式或資產改動交付前跑全部測試；有畫面的改動還要截圖看過。純文件改動檢查內容、連結和 diff 即可。用繁體中文報告做了什麼、測試結果和已知問題；有待提交的改動時，最後一段單獨問要不要 commit。已明確授權 commit 時直接執行。
- **動到外部系統前先問**：例如專案工作區以外的伺服器。
- **顯示環境**：Linux 那台用 X11，Windows 筆電見「環境」。不要換成 Wayland，畫面會不正常。
- **報告要誠實**：沒跑的測試、沒看的截圖、重現不出來的問題，都直接說。

## 效能目標

統一的執行入口、場景和結果格式見 [docs/BENCHMARKS.md](docs/BENCHMARKS.md)。

目標是 **1920×1080 (Full HD) 穩定 120 fps**，每幀約 8.3 ms，包含雙人分割畫面。這是開發目標，不代表目前所有地圖都已達標。物理固定 120 Hz，畫面幀率可由設定調整。

- 新功能、特效、地圖、模型都要考慮這個預算。超過時先改善，再如實報告量測場景和差距。
- `tests/bench/run.py` 提供練習關卡渲染、Arena 操作、分割畫面和八人伺服器的基準入口。前三組需要開視窗；八人伺服器 CPU 測試使用 Linux 或 Windows 無頭模式。
- 渲染腳本也接受死鬥地圖 id，可測導覽視角與天空成本。分割畫面請保留三種模式，用不限幀率的結果判斷運算成本。詳見 [效能基準](docs/BENCHMARKS.md)。
- 量幀時間時不要把遊戲的輸出接到管線或檔案 (`| grep`、`> log`)：在 Windows 上每行日誌會多花 1~15 ms，看起來像掉幀 (雙擊或從終端機視窗開只要約 0.2 ms)。用 `Start-Process` 開，結果寫到檔案再讀。
- 玩家設定預設把 `Engine.max_fps` 設回 120。只加 `--disable-vsync` 仍會停在這個上限；要看餘裕就在取樣前設成 0，並把當時實際的上限寫進結果。不要在第一個取樣幀重設垂直同步或幀率上限：這樣做會插入一幀約 150 ms，時間幾乎都在繪製，後面跟著十幾個補追的物理步。那一幀是量測造成的，旁邊的遊戲日誌只是當時最後一筆事件。筆電畫面是 144 Hz，正好 120 fps 代表設定上限，不是螢幕鎖住。
- 戰鬥中會用到的場景 (碎片、武器模型) 要留在記憶體裡。`load()` 後沒人保留的資源會被釋放，下次又從硬碟讀，造成掉幀。材質也一樣：shader 會跟著最後一個使用它的材質一起釋放，所以每發子彈、每次爆炸共用一份 `static` 材質，不要每次新建。
- 無頭模式適合功能測試與 CPU 分析，不能用來判斷 GPU 效能。GPU 要在目標電腦開視窗量；沒量到的寫「沒量」，不要從功能測試通過推論效能達標。

## 環境

有兩台開發電腦，指令名稱相同 (`godot`、`blender`、`python3`)：

| 工具 | 版本 | Linux | Windows 筆電 (RTX 5050，效能目標電腦) |
|---|---|---|---|
| Godot | 4.8 stable (Jolt 物理、Mobile renderer、物理 120 Hz) | `~/.local/bin/godot` | winget `GodotEngine.GodotEngine`；`~/.local/bin/godot` (Git Bash) 和 `godot.cmd` (PowerShell) 轉呼叫 |
| Blender | 5.3.1，只用無頭模式跑腳本 (`blender -b -P script.py`) | `~/.local/bin/blender` | `C:\Program Files\Blender Foundation\Blender 5.3` (在使用者 PATH) |
| Python | 跑產生地圖 / 音效的腳本；`make_textures.py` 需要 numpy，`mix_sounds.py` 還要 scipy 和 soundfile | 系統的 `python3` | 3.13；`~/.local/bin/python3` 轉呼叫 (避開 Microsoft Store 的空殼) |

**Windows**：`.sh` 腳本用 Git Bash 跑，不要用 WSL。`user://` 在 `%APPDATA%\godot\app_userdata\aho-qk\`。`.gitattributes` 固定用 LF 換行。這台有內顯和獨顯，量效能前先看 Godot 啟動訊息用的是哪張顯示卡。

**Linux** 使用 **X11**。那台電腦的螢幕常常是鎖定的：開視窗的 Godot 可能只有大約 1 fps。截圖可等幾幀後拍，但這種狀態的視窗幀率不能當效能結論。

**Linux 沒有獨顯也能截圖**，用虛擬螢幕加軟體算圖。畫面內容可信，幀率不可信；很吃 CPU，不要和測試同時跑：

```bash
VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1920x1080x24" \
  bash tests/with_test_data.sh godot --disable-vsync --resolution 1920x1080 -s tools/map_tour.gd -- dock2
```

**分工**：地圖的佈局、Blender 建模、輸出和烘焙光照都在 Windows 筆電做 (決策)。Linux 那台沒有可用的 GPU，烘不了光照，地圖檔來回傳遞沒效率，所以只做功能、介面和文件；任務會碰到地圖檔時，寫下要改什麼，交給筆電。例外：只用 `tools/make_maps.py` 重新產生場景 (文字檔，不動模型和光照) 可以在 Linux 做，但要先問專案維護者。

## 測試

功能測試全部可無頭執行。程式或資產改動先跑相關測試，交付前依序跑全部，保留完整輸出並檢查退出碼：

```bash
bash tests/run_all.sh             # 全部
bash tests/run_all.sh map net     # 只跑指定的項目
```

- 完整測試入口會保留所有輸出，並為這次執行建立獨立設定與日誌目錄；個別測試指令見 ARCHITECTURE.md。不要和其他會存檔的測試同時跑。
- 成功摘要包含 `ALL PASS`；失敗可能是 `FAILURES` 或 `FAILED`，格式不完全一致。除了摘要和退出碼，也要檢查 `SCRIPT ERROR` / 引擎 `ERROR`，不要只看最後一行。
- 測試需要寫入 `user://`，多人測試需要本機 UDP。若被執行環境擋住，明確報告阻礙，不要算成遊戲測試失敗或通過。
- **不要同時跑兩份 `net_test.sh`**，也不要在它跑的時候開遊戲：它固定用 UDP 27990 (遊戲) 和 27950 (區網廣播)，會互相干擾。多個 AI 同時工作時要錯開。
- 測單一項目可用 `bash tests/run_all.sh settings`。需要直接帶 Godot 參數（例如截圖）時，用 `bash tests/with_test_data.sh godot -s tests/menu_test.gd`。直接啟動 Godot 會使用平常的玩家目錄。
- 測試設定與遊戲日誌存放於終端機列出的 `Test data` 目錄，中斷也不必還原玩家檔案。多人測試的伺服器與客戶端繼承該次多人測試的目錄。
- 完整測試和 `net_test.sh` 各有一把鎖 (`tests/lock.sh`，在系統暫存資料夾)，同一台電腦上不同資料夾的副本 (例如 Codex 的工作目錄) 也共用。看到 `Another aho-qk test suite is running.` 時，用 `ps` 找出 `run_all.sh` 和它的工作目錄，等它結束再跑；不要停掉別人的測試，也不要把這次算成失敗。
- 單獨跑某個測試時，把輸出寫到檔案再讀。`timeout ... | tail` 在測試卡住被停掉時什麼都看不到，錯誤訊息 (例如 `SCRIPT ERROR`) 只有完整輸出裡才有。
- 測試裡建遊戲一律指定地圖 (`"map": "arena"` 或 `--map arena`)，預設地圖以後可能會改。
- `net_test` 分別檢查專用伺服器與玩家開房時的重生血量（125）和首次衰減（124）；若失敗，檢查該次測試的伺服器與受害玩家日誌。
- 已知不穩定：`interp_test` 對 CPU 負載敏感，和其他測試同時跑可能失敗，單獨重跑確認。
- 截圖工具 (要開視窗)：`godot -s tools/weapon_shots.gd`、`godot -s tools/character_shots.gd`、`bash tests/with_test_data.sh godot -s tests/menu_test.gd`、`godot -s tools/split_shots.gd` (分割畫面)，輸出在 `art/*/shots/`、`art/menu_shots/`、`art/split_shots/` (這些資料夾不進 git)。

## 程式慣例

- **單位**：Quake 的 32u = 1 公尺。速度在程式和介面上常用 ups (units per second)，數字和 Q3 一樣，方便對照原版。
- **照 Q3 原始碼寫的地方要標出處**：例如 `# PM_Accelerate`、`(bg_pmove.c)`。改這些數值前先確認原版是多少。移動手感是這個專案的核心，`tests/movement_test.gd` 必須全過。**移動參數的基準表在 [docs/MOVEMENT.md](docs/MOVEMENT.md)**：改移動數值或公式要先問專案維護者，並同步更新那份表格。
- **註解**：使用英文，保留單位、Q3 出處與設計原因。GDScript 檔案開頭用 `##` 說明這個檔案做什麼；較長的函式前面用 `##` 說明做什麼和為什麼，不要逐行翻譯程式。
- **紀錄**：日誌訊息用英文，事件附上可診斷的 id、地圖、位址或錯誤原因；高頻細節用 debug，避免逐幀刷日誌。遊戲執行期用 `Log.info("category", "English message")` 等方法；類別清單在 ARCHITECTURE.md。測試摘要和工具報表可用 `print`。
- **真人和 bot 共用同一套 player/player.gd 和 weapon_manager.gd**：移動、戰鬥邏輯透過 `input_move()` 等輸入介面讀取，不要繞過它直接讀 `Input`；真人輸入的 `Input` 處理留在輸入介面內，讓 bot 和分割畫面仍能共用邏輯。
- **多人**：
  - RPC 放在 `NetGame` 或它的固定名字子節點上，這樣每台電腦的節點路徑才一樣。
  - 伺服器用 `sender()` 判斷是誰送的，不要相信參數裡的 id。
  - `is_local()` = 這台電腦操作的真人 (含分割畫面 2P)；`is_simulated()` = 這台電腦負責模擬的角色 (本機真人或伺服器上的 bot)。
  - bot 的 id 從 1,000,000 開始，authority 是 1 (伺服器)。
  - 分割畫面 2P 的 id 是 `NetGame.guest_id(peer)`（2,000,000 + peer id），authority 是該連線的 peer；`GUEST_ID` 僅表示開房端 2P（2,000,001）。roster 的 `owner` 才是 RPC 目的地；帶玩家 id 的請求用 `owned_sender()` 核對。處理本機玩家時不要假設只有一人。
  - 移動由客戶端同步。伺服器用收到的開火方向，對上已內插約 30 ms 的角色位置判定遠端玩家的命中，並管理血量、計分、物品與比賽流程。散彈方向由種子在伺服器重算。
  - **同一個事件的狀態放在同一個 RPC**。例如重生時位置、血量、護甲一起放進 `_respawned`：分開送的話，兩則訊息之間的那一刻會看到錯的值，`net_test` 的「重生 hp 125」會偶爾拿到 100。
- **傷害規則只寫一份**：武器傷害在 `ItemDefs.weapon_damage`，熔岩和墜落在 `ItemDefs.env_damage`，單機練習和伺服器共用；改了要跑 `tests/damage_test.gd` (比對兩邊結果)。兩邊刻意不同的地方 (伺服器的回報上限、單機的 F4 自傷開關) 留在各自的流程。
- **class_name 在 `-s` 腳本裡可能還沒註冊**：測試或工具腳本要用某個類別時，用 `preload("res://...")`。
- **`call_deferred` 不會保住 RefCounted 物件**：`Foo.new().bar.call_deferred()` 的物件在呼叫前就被釋放，呼叫靜靜地不會發生。延遲呼叫要掛在節點的方法上，由那個方法建立物件 (例如 `menu.gd` 的 `_start_dedicated`)。
- **介面字型** (`fonts/ui_font.tres`) 用的是含中文的系統字型。**不要用字型裡沒有的符號** (例如「⟶」)：每次排版都要找備援字型，一次約 30 ms，畫面會頓。
- 新的特效第一次出現會編譯 shader，要加進 `Fx.warmup`。

## 美術資產 (Blender)

流程詳見 `docs/WEAPON_MODELS.md`、`docs/CHARACTER_MODELS.md`。重點：

- 模型都是**腳本產生**的：角色 `build_marines.py` (外型在 `character_armor.py`)、武器 `build_guns.py`，跑完直接輸出 `.glb` 和烘好的貼圖，再 `godot --headless --import`。沒有中間的 `.blend`。
- 方向：Blender +Y = Godot 的前方 (-Z)，+Z = 上。
- `art/` 只放本機截圖，有 `.gdignore`，Godot 不會讀。遊戲用的是 `models/` 底下的 `.glb` 和貼圖。
- 會動的東西 (角色、武器、物品) 要用 `Fx.mark_figure()` 放進角色圖層，才有正確的光。
- 改完美術一定要截圖看過，不能只看測試。
- **風格照 [docs/ART_STYLE.md](docs/ART_STYLE.md)**：色彩分層 (玩家色只給角色)、材質數值、發光分級、建模預算。

## 地圖

- **九張死鬥圖是什麼樣子、外觀規則看 [docs/MAP_PLAN.md](docs/MAP_PLAN.md)**，**怎麼改或新做一張看 [docs/MAP_PIPELINE.md](docs/MAP_PIPELINE.md)** (每一輪的順序、改什麼要重跑哪些步驟、什麼時候要重烘光照、bot 對戰分析)。目前沒有保留的概念圖，新的選定圖放 `docs/concepts/<輪次>/`。繫泊場的外觀規則在 [docs/MOORING_LOOK.md](docs/MOORING_LOOK.md)。現行佈局與外觀以 MAP_PLAN.md、佈局檔及已輸出的模型為準，概念圖只供局部美術參考。
- id 是 `foundry2`、`mineshaft2`、`dock2`、`reactor2`、`hydro2`、`radiator2`、`tower2`、`crusher2`、`mooring`。佈局在 `tools/layouts/`，模型在 `tools/blender/maps/`。
- **設計照 [docs/LEVEL_DESIGN.md](docs/LEVEL_DESIGN.md)**：尺寸 (實測的跳躍、缺口、墜落高度)、佈局、物品、出生點、危險區、傳送門。改了移動物理要重跑 `tools/level_metrics.gd` 更新數字。
- 死鬥圖和練習關卡的場景由 `tools/make_maps.py` 產生。**改 .py 再重跑**，不要手改 `maps/*.tscn`。Arena 例外，它是手工場景，座標寫死在二十多個測試裡，不要改。
- 產生器輸出時會跑 `m.check()` (Mega 和紅甲距離、出生點離武器、物品間距…)：有 `WARNING` 時不寫場景、以失敗結束，完整測試的 `layout` 項目也會失敗。Blender 建模時也會檢查懸空管子、掩體壓樓梯、樓梯接懸崖，印 `LAYOUT_FAIL` 就不輸出模型 (MAP_PIPELINE.md)。
- **改地圖用 `bash tools/map_build.sh <id>`**：輸出、匯入、檢查一次做完，全過再加 `--bake`。不要自己挑步驟跑，漏掉的檢查不會有人發現。
- 加了地圖要跑 `tests/map_test.gd` (出生點、物品、bot 走不走得到、火箭跳飛不出去)，再用 `godot -s tools/map_thumbs.gd` 產生選單縮圖、`godot -s tools/map_tour.gd -- <id>` 截圖看過。
- bot 的導航網格在開場才烘焙，NavigationServer 是**非同步**的：查詢路徑前要等地圖同步好 (`bot_nav.gd` 已經處理，新程式照它的做法)。

## 大檔案

Git 會永遠保留每個舊版本，每次 clone 都要全部下載。每張圖重烘一次約多 20~30 MB。

- **光照等形狀定案再 commit**：同一張圖還要改形狀時，不要 commit 中途烘的光照。最後一次改完才烘，和模型一起進 `main`。還沒重烘的模型留在分支上，不要先合併。
- **概念圖選完再合併**：候選圖留在分支上，`main` 只放選中的，轉成 JPG (約 85% 品質)。**不要合併候選圖的分支**，那會把所有 PNG 帶進 `main` 的歷史；只複製轉好的 JPG。選定圖進 `main` 後，候選分支可以刪 (決策)。
- **不用 Git LFS**，所有檔案都存一般 Git：GitHub 免費帳號的 LFS 每月下載流量只有 10 GiB，用完就停到下個月 (決策)。單檔不能超過 100 MB (GitHub 會拒收)。
- **合併前壓成一個 commit**：分支裡同一批模型或光照提交過好幾版時，push 前先壓成一個，中間版本才不會永久留在 GitHub (決策)。只壓還沒 push 的分支；壓完用 `git diff` 確認內容和原本相同，commit 訊息要列出會影響玩法的改動 (例如物品移位)，不能只寫外觀。
- 不要改寫已經 push 的歷史來清舊檔，除非專案維護者要求。

## 分支命名

`main` 是唯一的整合分支。新工作從當時的 `main` 開分支，名稱用 `<類型>/<短名>`。

- 全小寫英文，單字用 `-` 連接。不要空白、底線、中文、大寫。
- 短名寫這次要做的事。不要寫工具名或人名，例如 `grok`、`codex`、`claude`。
- 地圖相關的短名帶地圖 id，例如 `mooring`、`dock2`。
- 已經 push 的分支不要改名。這條規則生效前留下的分支維持原名，直到合併或放棄。
- 只讀的 review 不開新分支。要另開工作區時，用 worktree 接到被審查的分支，或停在那個 commit。
- review 會留下 commit 時才開分支：要進 `main` 的審查紀錄用 `docs/`，修正留在原分支，合併預演在原短名後加 `-merge`。

| 類型 | 用在 |
|---|---|
| `feat/` | 新功能、介面、bot、多人 |
| `fix/` | 修錯誤 |
| `docs/` | 只改文件 |
| `art/` | 概念圖、候選圖、模型外觀。候選圖分支不合併進 `main`，見「大檔案」 |
| `map/` | 單張地圖的佈局、灰盒、建模 |
| `test/` | 測試與測試資料 |
| `refactor/` | 不改行為的整理 |
| `research/` | 量測、對戰分析、重現紀錄。需要釘住某個版本時，短名結尾加短 hash |

例子：`feat/gamepad-menu-navigation`、`fix/respawn-health`、`art/mooring-main-concepts`、`map/mooring-graybox`、`research/bot-map-study-4986ca4`。

## 多個 AI 同時工作

- 開始前先 `git status`，看看有沒有別人還沒 commit 的改動；不是你改的檔案不要動，也不要 `git checkout` / `git stash` 掉。
- 盡量只改和任務有關的檔案，大範圍重構先和專案維護者確認。
- 會產生檔案的工具 (地圖、模型、縮圖、音效) 輸出是共用的，重跑前確認沒有別人正在改同一份來源。
- 長時間佔用的資源：`net_test.sh` 的 port 和測試鎖 (見「測試」)、Blender 輸出的 `models/`。
- **合併別人的分支前**，先在合併後的版本跑完整測試；修不穩定測試的分支，相關測試要連跑幾次 (例如 `net_test.sh` 五次)。跑之前先用 `git log -1` 和 `git status` 確認合併真的成功，再重新匯入一次，不然測到的是舊版本；合併和測試不要排在同一串指令裡盲跑。通過才放進 `main`，已合併的遠端分支再問專案維護者要不要刪。
- 交接時把「做到哪、還沒做什麼、哪些測試沒跑」寫清楚。沒做完的事寫進 [docs/TODO.md](docs/TODO.md)；決策寫進對應的長期文件 (見下一條)；測試結果、本機路徑和分支狀態寫在 commit 或報告裡，不要寫成新文件。
- **決策寫成現在的規則**：寫清楚規則、原因和例外，結尾標 `(決策)`，放進它管的那份長期文件。不要寫日期、commit、分支，也不要寫「以前怎樣、後來改成怎樣」；沒採用的做法只在別人可能會再提時，用一句話說明為什麼不行。標 `(決策)` 的內容由專案維護者定案，改之前先問。只有量測結果 (`docs/benchmarks/`) 要標明日期和 commit，因為數字只對那個版本成立。
