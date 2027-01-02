# 地圖製作流程

這份寫**怎麼修改或新做一張死鬥圖**。先看「每一輪的流程」決定順序，再照「修改一張地圖」的步驟跑工具。兩張練習關卡的模型輸出、匯入與烘焙也沿用相同步驟。地圖長什麼樣、要守哪些設計規則，見 [MAP_PLAN.md](MAP_PLAN.md)。

優先順序：**好不好玩 > 還原概念圖的形狀 > 光影材質**。全部由腳本產生，不手改 `.glb` 和 `maps/*.tscn`。

## 開始前先確認

- 地圖佈局、Blender 建模、模型輸出和光照烘焙依 [AGENTS.md](../AGENTS.md) 在 Windows 筆電執行。Linux 的例外只適用於當次已獲授權的範圍，不自動延伸為可以輸出或烘焙。
- 先看 `git status`、目前分支與提交，再看該輪計畫的狀態。候選圖分支只取選定的參考，不整支合併。
- 先匯入拉下來的新資產；匯入、烘焙、測試與遊戲不要同時跑。模型、光照和 UV2 快取要保持配套。
- 烘焙腳本會自動完成最後匯入，並保留各階段完整日誌；操作方式與失敗後的處理見下面「烘焙光照」。

## 交付狀態怎麼記

| 狀態 | 已完成的證據 | 尚不能宣稱 |
|---|---|---|
| 腳本已修改 | 來源 diff、語法檢查 | 新模型已進遊戲 |
| 模型已輸出 | `.glb`、建模檢查、網格與三角形統計 | 光照與 UV2 已配套 |
| 光照已烘焙 | 圖像、`.lmbake`、UV2 快取、模型戳記 | 玩家視角與效能已驗收 |
| 已驗收 | 功能測試、實際看過的截圖、目標電腦量測 | 未測場景也達標 |

腳本階段跑遊戲測試，驗證的是現有 `.glb`。交接時逐項列出哪些完成、哪些待筆電接續，不能只寫「測試全過」。功能測試指令與輸出判讀見 [TESTING.md](TESTING.md)。

## 檔案

```
tools/layouts/<id>.py              # Shared numbers: elevations, gaps, items, spawns, pads, hazards, teleporters.
tools/layouts/layout_checks.py     # Prints layout numbers of any deathmatch map, including the open / closed ratio.
tools/blender/mapkit.py            # Blender helpers: bevelled boxes, stairs, rails, arches, pipes, rocks...
tools/blender/mapscene.py          # Shared materials, props, lights, previews, .glb export, command line.
tools/blender/maps/build_<id>.py   # Builds one map from its layout.
models/maps/<id>.glb               # Exported model: visual meshes + collision.
tools/map_import.gd                # Adds the shared textures while Godot imports the .glb.
tools/make_maps.py                 # Writes maps/<id>.tscn: model, items, spawns, signs, lights, sky.
tools/mapgen.py                    # Scene writer and layout checks used by make_maps.py.
tools/map_build.sh                 # Runs the whole rebuild of a map: model, scene, import, checks, optional bake.
tools/import_project.sh            # Imports, and restores texture settings that an import reset.
tools/map_exceptions.json          # Findings of the checks that are accepted or wait for the next rebuild.
tools/bake_lightmap.sh             # Bakes maps/lightmaps/<id>.*; settings in tools/bake/plugin.gd.
tools/lightmap_stamp.gd            # Records which model a lightmap was baked for; lists stale lightmaps.
tools/bake_planets.sh              # Draws maps/planets/<id>.webp: the planet's clouds as that map sees them.
tools/map_stats.gd, map_stats.sh   # Bot-match analysis: heat maps, deaths, weapons, items, spawns, stuck spots.
tools/map_wedge.gd                 # Drops real players on every slope; finds crevices that hold them or leave them hanging.
tools/map_headroom.gd              # Finds ramps and stairs whose side runs under a slab.
tools/map_toes.gd                  # Walks onto every slope; finds feet that stop a walker dead.
tools/map_perch.gd                 # Rocket jumps real players onto roofs; finds tops with no ordinary way up and no player clip.
tools/map_leaks.gd                 # Finds seams in the walls through which players see the outside.
tools/map_clip.gd                  # Finds spots where the view ends up inside geometry without collision.
tools/jump_probe.gd                # Scripted-input jump margins on a real map (takeoff point, speed, heading error).
```

佈局檔是唯一的數字來源：Blender 腳本和場景產生器讀同一份，物品放哪、平台多高只寫一次。

## 每一輪的流程

新做和改版都是一輪一輪做。每一輪照這個順序，前一步確認了才做下一步：

| 步驟 | 做什麼 | 產出 | 誰確認 |
|---|---|---|---|
| A. 找問題 | 改版才有。跑地圖分析 (`bash tools/map_stats.sh`)，加上審核意見和真人試玩回饋 (選用) | 問題清單，每項附數字、座標或截圖 | — |
| B. 文字描述 | 寫或修訂 MAP_PLAN.md 的描述：主題、地標、區域和動線、高度、強力物品、捷徑、封閉 / 開放比例、掩體、危險區、光色。**改玩法先改這裡，不要直接改模型** | MAP_PLAN.md | 專案維護者 |
| C. 概念圖 | 依文字描述生成。新做的地圖至少 6 張 (見「新做一張」)；改版只補有變的區域 | `docs/concepts/<輪次>/` 加 `prompts.md` | 專案維護者 |
| D. 佈局 | `tools/layouts/<id>.py`，佈局檢查全過 | 平面圖 | 專案維護者審核平面圖 |
| E. 建模、預覽 | `build_<id>.py`。沒有 `BUDGET_FAIL`、`LAYOUT_FAIL` | 預覽圖 | 看過截圖、審核 |
| F. 進遊戲、分析 | 下面「修改一張地圖」的 2~4、6、8 步。**先不烘光照** | 分析結果和改之前的比較 | 測試全過、看數字 |
| G. 筆電收尾 | 烘光照 (第 5 步)、遊戲內截圖 (第 7 步)、量效能 | 光照圖、截圖、量測結果 | 專案維護者 |

- **新做的地圖跑兩輪 B~F**：
  - 第一輪還原概念圖：主空間的形狀、地標、構圖。
  - 第二輪修玩法：拿第一輪的分析結果當 A，補房間和走道，調空間比例、掩體、危險區，從 B 的文字描述開始改。
  - 第二輪通過才做 G。主空間在第二輪之後仍要拍得出概念圖的視角。
- **改版**：一般一輪就好；F 的分析還有大問題就再跑一輪。
- **G 集中做**：Linux 不能烘光照，所以一張圖這一輪的改動全部做完、F 通過，才排到筆電上烘一次。哪幾張的光照過期，用 `godot --headless -s tools/lightmap_stamp.gd -- list` 看。
- **每一輪的計劃**寫在 `docs/MAP_R<n>_PLAN.md`：依據、順序、每張的改動清單、待決事項。做完把結論併進長期文件，剩下的待辦寫進 [TODO.md](TODO.md)，然後刪掉計劃檔。
- **小問題**：在 F 或 G 發現佈局的小問題，可以直接回 D 改，但 B 的文字描述要一起更新，概念圖不必重畫。

### 概念圖的任務書

寫給畫圖的人或 AI 的說明，要包含這幾項。漏掉的通常會畫錯，要重畫：

- **光**：恆星的方位和仰角、影子倒向哪裡、行星哪一側亮。三樣是同一件事：亮面朝恆星，影子倒向反方向，行星不能擋住恆星。不要為了好看另外指定亮面。
- **顏色和標示的意思**：黃黑條紋只用在會摔死的邊緣，斜坡和開口用暖白燈條。
- **玩法的限制**：通道旁的牆面要平，走道上不放柱子，掩體多高。
- **構圖參考**：用佈局的數字做簡單模型，從每個視角拍一張附上。
- 驗收時逐條對照。不對的只請對方改那一塊，寫明「其他保持原樣」。

### 其他 AI 的概念圖和審核

- 其他 AI (例如 Codex) 在自己的資料夾工作時，不要改它的檔案。
- 專案維護者確認後才搬進這個專案：概念圖放 `docs/concepts/<輪次>/`，附 `prompts.md`；審核寫成摘要放進該輪的計劃檔，原文的位置寫在「依據」表。
- 審核意見和分析結果一樣，列進 A 的問題清單，排好順序再做，不要一看到就改。

### 每一輪交付時報告

- 看過哪些預覽和遊戲內截圖，沒看的列出名字。
- 分析數字的改前、改後。
- 哪幾張光照過期、等筆電收尾。
- 預算：每張的網格數和三角形數 (預覽時 `BUILD` 那一行)。

## 修改一張地圖

**平常用一個指令** (Git Bash，先關掉其他 Godot 和測試)：

```bash
bash tools/map_build.sh <id> ...          # 輸出模型、產生場景、匯入、跑全部幾何檢查
bash tools/map_build.sh --bake <id> ...   # 同上，全過才烘焙，再截圖、更新縮圖 (dock2 連主選單底圖)
bash tools/map_build.sh --check <id> ...  # 只檢查現況
```

1. 改 `tools/layouts/<id>.py` 或 `build_<id>.py`，跑第一個指令。任何一步失敗都會停下，日誌在 `art/map_build/`。一張圖約 1 分鐘，好幾張一起給會同時檢查。
2. 看形狀：Blender 預覽 (下面第 1 步) 或進遊戲走。這時光照是舊的，不要評斷明暗。
3. 形狀定案才跑 `--bake`，一張約多 2~5 分鐘。看過 `art/maps/shots/` 的截圖，再跑 `bash tests/run_all.sh`。

**檢查找到的東西**要修掉。確定不用修的，寫進 `tools/map_exceptions.json` 並附理由；是真的缺陷、但要等下次重做那張圖才修的，加 `"later": true`。列在裡面的還是會印出來，只是不擋。修好後工具會提醒刪掉那一條。

下面是各步驟的細節，單獨重跑某一步時用。

先看改的是什麼：

| 改了什麼 | 要跑的步驟 |
|---|---|
| 物品、出生點、傳送門、危險區的位置 | 3、4、6、7、8 |
| 區號牌、霧、行星的位置 | 3、4、7 |
| 行星的樣子 (大小、朝向、風暴、暗斑) | 先跑 `bash tools/bake_planets.sh <id>`，再 3、4、7 |
| 形狀 | 1~8 全部 |
| 外觀細節 (模型有變) | 1~7 |
| 只改 `tools/map_import.gd`、shader 或貼圖，模型沒變 | 4、6、7。發光或整體亮度也變了才加 5，因為反彈光會對不上 |
| 即時主題光、太陽 | 3~7 |
| 只改烘焙的燈 | 5~7 |

1. **預覽** (Cycles，不用 GPU)：
   ```
   blender -b --factory-startup -P tools/blender/maps/build_<id>.py -- --render <資料夾> --views all --samples 24 --res 1280x720
   ```
   每張都有 `concept` (對齊概念圖) 和 `plan` (俯視圖，標出物品和出生點) 兩個視角，另外有幾個遊玩視角。
   每次都會印 `BUILD <id> objects=… triangles=…`，並檢查下面兩類問題。
   超過預算時印 `BUDGET_FAIL`：
   - 三角形每張最多 300,000 (ART_STYLE.md)。
   - 網格每張最多 200 個 (`mapscene.py` 的 `MESH_LIMIT`，練習關卡另有較低的上限)。每個 (群組, 材質) 是一個網格，約等於一個 draw call。新零件放進已經用同一個材質的群組就不會多一個網格。真的要提高，先用 `tests/bench/split_bench.gd` 在筆電上量。

   違反建模規則時印 `LAYOUT_FAIL` (規則見下面「建模規則」)：
   - **懸空的管子** (`check_pipes`)：管子末端沒有接到另一根管子、牆、地板或設備。只想看管子清單、不建模，可以加 `-- --check-pipes`，會印 `LOOSE_PIPE` 後結束。
   - **掩體壓到樓梯或坡道** (`blocked_walkways`)。
   - **欄杆沒寫理由，或擋到捷徑、跳台路線** (`rail_problems`)。
   - **樓梯出入口接會死的落差** (`stair_exit_problems`)。
2. **輸出模型**：同一支腳本改用 `-- --glb models/maps/<id>.glb`。有 `BUDGET_FAIL` 或 `LAYOUT_FAIL` 時不會輸出。
3. **產生場景**：`python3 tools/make_maps.py <id>`。佈局檢查 (`m.check()`，規則在 LEVEL_DESIGN.md) 印出 `WARNING` 時，這張圖的場景不會寫出，最後印 `LAYOUT_FAIL` 並以失敗結束。`python3 tools/make_maps.py --check` 只檢查全部死鬥圖、不寫檔，完整測試的 `layout` 項目就是跑這個。
4. **匯入**：`bash tests/with_test_data.sh bash tools/import_project.sh`，使用隔離玩家目錄。不要同時開兩個，也不要在其他 Godot 執行時跑。Godot 有時會把貼圖的匯入設定重設成預設值 (換分支後特別容易)，這個腳本會還原並重新匯入；直接跑 `godot --headless --import` 就沒有這層保護。
5. **烘焙光照**：`bash tools/bake_lightmap.sh <id>`。腳本會在隔離副本匯入、烘焙、寫入模型戳記，複製完整結果後自動匯入原專案，不必再手動匯入。
   - `bash tools/bake_lightmap.sh --help` 看用法；可用 `GODOT_BIN` 指定 Godot。數值覆寫沿用 `<key>=<number>`，例如 `bash tools/bake_lightmap.sh mooring sky=0.8`；未知欄位或非數值欄位會中止。
   - 各階段完整日誌保留在 `art/bake_logs/<id>.<隨機碼>/`，失敗時印出日誌位置；烘焙超時或程序失敗不會複製結果。最後匯入若失敗，已複製的檔案會保留，修正原因後重跑 `bash tests/with_test_data.sh godot --headless --import`。
   - 腳本用鎖避免不同 worktree 同時烘焙；開始前仍須關閉其他 Godot 與測試。
   - 要開視窗和獨顯，一次只烘一張。烘的時候不要跑測試。
   - `maps/lightmaps/<id>.*` 和 `models/maps/<id>.glb.unwrap_cache` 要一起進 git，否則光影會對不上。
   - 形狀還會再改就先不要 commit 光照 (AGENTS.md「大檔案」)。
   - 烘完會寫 `maps/lightmaps/<id>.stamp`，記下烘的是哪個模型 (網格名稱、外框和每個頂點的位置，精確到 1 mm)，也要進 git。重新輸出沒改過的模型不會被當成過期。
   - 模型改了之後，`map_test` 會印 `NOTE … lightmap is older than the model`。這只是提醒，不算失敗，因為 Linux 上不能烘。`godot --headless -s tools/lightmap_stamp.gd -- list` 列出全部過期的。
6. **測試**：`bash tests/with_test_data.sh godot --headless -s tests/map_test.gd -- <id>`。改了形狀再跑穿模偵測 `godot --headless -s tools/map_clip.gd -- <id>`：`CLIP` 是站著鏡頭就會進到模型裡，要修 (補碰撞或移開)；`JUMP` 是跳到最高點才碰到，看情況。再跑漏縫偵測 `godot --headless -s tools/map_leaks.gd -- <id>`：`LEAK` 是靠近牆時看得到外面的縫，要修。有斜面就再跑 `godot --headless --fixed-fps 120 -s tools/map_wedge.gd -- <id>`：`WEDGE` 是掉進去就走不出來的夾縫，`HANG` 是人懸在兩個面之間、不算落地也不能跳，都要修。再跑淨高偵測 `godot --headless -s tools/map_headroom.gd -- <id>`：`HEAD` 是坡道或樓梯的某一側，人站得下但頭會撞到上方樓板 (LEVEL_DESIGN.md「坡道和上方樓板的邊緣不要對齊」)。再跑坡腳偵測 `godot --headless --fixed-fps 120 -s tools/map_toes.gd -- <id>`：`TOE` 是走上斜坡會在坡腳停住，因為坡腳和地面齊平；把碰撞的坡腳埋到地面以下。bot 卡住會自己跳，對戰看不出來。再跑 `godot --headless -s tools/passage_check.gd -- <id>`，不要比改之前多出太窄的地方 (規範在 LEVEL_DESIGN.md「通道尺寸」)。這些都可以在烘光照前先跑，交付前跑 `bash tests/run_all.sh`。
7. **看畫面**：`godot --disable-vsync -s tools/map_tour.gd -- <id>` 逐張看，再用 `tools/map_thumbs.gd` 更新選單縮圖。
   - 新的背景或特效要從玩家站得到的地方看，不能只看單獨的預覽圖：散熱陣列的行星閃電第一版全落在地平線下，單看行星圖很正常。
   - 會動的東西拍連續畫面，確認看得到，頻率也合適。
   - 靜態截圖看不出閃爍、反光刺眼和水流速度。這些要進遊戲邊走邊看；沒看就在報告裡寫明。
   - 改前、改後用同一個鏡頭拍，並排比較。找缺陷時從玩家走的路線拍，不要只看固定的導覽鏡頭。
   - 改了 dock2 的模型、光照或天空，主選單的底圖也要重拍 (`tools/menu_background.gd`)，並看縮圖和底圖的鏡頭還拍不拍得到重點。
8. **地圖分析** (改了佈局、物品、出生點、危險區時)：見下一節。

## 改行星

每張圖的行星是 `tools/make_maps.py` 裡的 `planet`：位置、大小、朝向、風暴、暗斑、閃電，每個欄位的意思寫在 `MAPS` 上面的註解。雲層先畫成一張貼圖，遊戲裡的 `maps/space_sky.gdshader` 只算光。

- **亮面不能指定**，由 `sun` 決定。改位置時看產生器印的那一行，例如 `Sky: planet 64 deg wide, 26% lit, star 45 deg from its edge`。恆星離行星邊緣不到 2 度會印 `WARNING`，不寫場景。
- **只動行星不用重烘光照**：烘進去的是燈具、發光面、恆星的反彈光和固定顏色的環境光，都不看天空；恆星的直射光和影子是遊戲即時算的。移動恆星 (`sun`) 要重烘，因為反彈光會對不上。
- `bake_planets.sh` 要開視窗，但不需要獨顯；沒有螢幕的電腦用 `xvfb-run -a` 跑。新的貼圖會附上匯入設定，`.webp` 和 `.webp.import` 要一起進 git。
- **不要在天空 shader 裡用 `TIME`**：Godot 會每一幀重畫反射。會動的東西做成獨立的網格，像閃電的 `maps/planet_lightning.gd`。
- Blender 預覽裡的行星只是替身，大小和亮面以遊戲截圖為準。

## 地圖分析 (bot 對戰)

用 bot 對戰把「好不好玩」變成可以比較的數字，取代大部分的人工試玩。真人試玩是選用的：分析看不出手感、視覺辨識和「好不好玩」的感覺，可依驗證需求安排真人試玩。

```
godot --headless -s tools/map_stats.gd -- <id> [seconds=300] [bots=8] [skill=3]   # 一張
bash tools/map_stats.sh [seconds=300]                                              # 所有死鬥圖同時跑，再寫比較表
```

- 對戰照實際時間跑，300 秒就是 5 分鐘。一場大約用掉一個 CPU 核心的 12%，全部可以同時跑。無頭、不用 GPU，Linux 上就能跑。
- 結果在 `art/map_stats/` (不進 git)：
  - `<id>.md`：數字表。`README.md`：各張的比較表。
  - `<id>_heat.png`：停留時間熱點，畫在導航網格上，地面越亮越高。
  - `<id>_deaths.png`：死亡位置、攻擊者到死者的連線、出生點、可能卡住的地方、掉出地圖的地方。
  - `<id>.json`：原始事件，要做別的統計時用。
- 量的東西和怎麼看：

| 數字 | 意思 | 要注意的情況 |
|---|---|---|
| 走過的地面、沒人去的地方 | 有 bot 經過的可走地面比例；最大的幾塊沒人去的區域 | 一大塊沒人去：路線不通、沒有物品吸引人，或是死路 |
| 停留熱點 | 時間花在哪裡 | 全擠在一處：其他區域沒有理由去 |
| 死亡熱點、交戰距離 | 在哪裡打、打多遠 | 都在 20 m 以上：太空曠；都在 5 m 以內：太擠 |
| 武器擊殺佔比、對拿勝率 | 哪把武器在這張圖最強 | 一把武器佔大部分擊殺，或勝率遠高於其他武器 |
| 強力物品被撿次數、撿到後活過 5 秒 | Mega、紅甲、黃甲有沒有人搶，搶到的人走不走得掉 | 0 次：放的位置太難到或沒人經過；很少活過 5 秒：拿完沒有退路 |
| 出生點使用、出生 3 秒內死亡、射手 | 出生點安不安全；出生就死時，射手平均多遠、高多少、從哪個方向來 | 同一個出生點常常出生就死，射手又集中在同一個方向或高處 |
| 可能卡住 | 沒在交戰，6 秒內移動不到 1.5 m | 每一筆都要去看是佈局問題還是 bot 的問題 |
| 掉出地圖 | 低於導航網格最低的地面和危險區頂端 3 m，記錄掉出去前最後的位置；輸出時也印 `WARNING` | 應該是 0。有就是牆或窗戶有縫，在那附近用玩家大小的方塊掃過去找洞 |
| 環境死亡、原因 | 掉進危險區的次數，分成剛出生 (3 秒內)、被打下去 (死前 2 秒內受傷)、跳失敗 (死前 1.5 秒內跳過)、走或滑出去 | 剛出生的多：出生點太靠邊；走出去的多：邊緣不好認或 bot 的問題 |
| 跳台 | 每個跳台的起跳次數，結果分成落到目標 (落點那一層、水平 6 m 內)、落在別處、掉進危險區、空中被打死 | 落在別處的多：從某些方向踩上去會撞到樓板或牆。照 LEVEL_DESIGN.md 的「跳台」，離上方樓板的邊緣至少 3 m |
| 分析區域 | 佈局的 `STAT_ZONES` 框：進入次數、停留時間、換層次數 (離開時的地板高低差 ≥ 2 m)、同層離開、在裡面死亡 | 停留多但換層少：路線太慢或常回頭 |

- **只能比較相同設定的結果**：bot 數、等級、秒數要一樣。單場有隨機性，差距小的時候多跑幾場或跑久一點。
  - 次數少的數字特別不穩：同一份程式，熔爐的 Mega 一場可能被拿 0~3 次。要判斷變好或變壞，新舊兩邊同時各跑 5 場以上，期間不要跑別的吃 CPU 的工作。
- 改佈局前後各跑一次，在報告裡列出變化。
- 看的是 bot 的行為，不是真人。bot 的路線選擇、武器偏好會影響結果；數字反常時先想想是不是 bot 的問題。
- 熱點圖是俯視，多層的地方會疊在一起；要分樓層看「高度分佈」表。
- 不要和 `tests/net_test.sh` 同時跑 (UDP port 會互相干擾)。

**跳躍餘裕** (`godot --headless --fixed-fps 120 -s tools/jump_probe.gd -- <id>`)：用真實的玩家物理和腳本輸入，在地圖上從不同起點、起跳位置、速度 (平跑 320 ups、400~600 ups 起跳) 和偏離角度 (0°、±10°、±20°) 試跳，印出每種組合的成功數。案例寫在檔案開頭的 `CASES`。要驗證「這個跳躍多難」時用它，不要只拿平地的跳遠數字推算。

## 新做一張

照「每一輪的流程」跑兩輪。各步驟要注意的：

1. **文字描述** (B)：主題、地標、玩法定位、區域和動線、高度、強力物品、捷徑、光色，寫進 MAP_PLAN.md。
2. **概念圖** (C)：依文字描述生成，**至少 6 張**，用同一份描述，材質、光色、形狀語言一致：

   | # | 視角 | 用途 |
   |---|---|---|
   | 1 | 主視角 | 地標和主空間的整體構圖 |
   | 2 | 反向視角 | 從主視角的對面看回來，補上背後那一半 |
   | 3~5 | 次要區域 | 每個主要區域、房間或走道各一張 |
   | 6 | 高處俯瞰 | 斜上方鳥瞰，看出各區怎麼連接 |
3. **佈局** (D)：寫 `tools/layouts/<id>.py`。概念圖沒畫到的部分要自己設計，在平面圖標清楚哪些來自概念圖、哪些是補的。概念圖的比例不一定對，和玩法數字衝突時以玩法為準。
4. **建模** (E)：寫 `build_<id>.py`，主空間要拍得出概念圖的視角。
5. **接進遊戲** (F，第一輪就要做，才能跑分析)：
   - `tools/make_maps.py` 的 `MAPS` 加一筆。人數上限不是 8 人的圖加 `players`，佈局檢查會要求「人數 + 2」個出生點。行星照「改行星」畫一張貼圖。
   - `models/maps/<id>.glb.import` 設 `import_script/path="res://tools/map_import.gd"`、`meshes/light_baking=2`、`meshes/lightmap_texel_size=0.25`。
   - `tools/bake/plugin.gd` 的 `MAPS` 加燈光設定。
   - `maps/map_list.gd` 登記，`tools/map_thumbs.gd` 和 `tools/map_tour.gd` 加鏡頭。
6. **筆電收尾** (G，第二輪通過後)：烘光照、遊戲內截圖，再量效能：1080p、8 人，單人和分割畫面都要 120 fps。

## 佈局檔的格式

- 座標單位公尺，+x 東、+y 上、+z 南。方向角從 +x 往 +z 量。
- `ITEMS = [(物品 id, x, y, z)]`
- `SPAWNS = [((x, y, z), (看向的 x, z))]`
- `PADS = [(名稱, 起點, 落點)]`
- `SHORTCUTS = [(編號, 起點, 終點, 說明)]`
- `NAVLINKS = [(起點, 終點)]`：bot 要「跳上去」或「跳過缺口」的地方，單向；來回都要走就寫兩筆。往下跳和跳台會自動連。
  - 缺口的兩端放在離邊緣 1~3 m 的地板上，讓 bot 有助跑，中間要是直線、沒有障礙。
  - 缺口太寬、平跑跳不到時 bot 不會走，`map_test` 會失敗。同高約 6.7 m，對面低 1 m 約 7.8 m，高 1 m 約 5.2 m。
- `HAZARDS = [(名稱, "kill" 或 "lava", (x0, x1, y0, y1, z0, z1), 顯示用的框, [距離])]`：第 5 欄可省略，預設 8 m (出生點、物品、跳台、傳送門要離這麼遠)。只有刻意貼著路線的危險區 (例如 dock2 的深谷) 才寫比較小的值，要寫明原因。
- `PLAYER_CLIPS = [(名稱, [(x, z), …], y0, y1)]`：只擋玩家的牆，封住只有火箭跳到得了的頂面 (規則在 LEVEL_DESIGN.md「火箭跳」)。底貼著頂面、頂到罩子，平面要是凸多邊形；方塊、稜柱和環用 `tools/layouts/clips.py` 產生。寫進場景而不是模型，所以不用重建模或重烘。
- `TELEPORTS = [(名稱, 入口位置, 走進去的方向, 出口位置, 出來面向的方向)]`
- `STAT_ZONES = [(名稱, (x0, x1, y0, y1, z0, z1))]`：選用，只給 `map_stats.gd` 統計用 (進出、換層、死亡)，不影響遊戲。改版前後用同一個名稱、同一個範圍，才能比較。
- 地板區塊標上 `open` / `semi` / `closed`，用來算空間比例。

## 建模規則

- **網格**：主要結構對齊 1 m。樓梯每階 0.375 m (Q3 的 12u)。**超過 30 度的不要做成樓梯**：連跳往上會撞到台階停下來，在 `stairs()` / `stairs_c()` 加 `ramp=True` 改成同尺寸的斜坡。改了樓梯要重跑 `python3 tools/blender/stair_ends.py`，`tests/stair_test.gd` 才測得到。
- **形狀**：大塊鋼結構切 45° 倒角，弧形肋骨把空間分段。每張 1~2 個地標，從 20 m 外看剪影就認得出來。
- **碰撞和畫面分開**：
  - 碰撞用簡單的方塊或凸形，物件名 `<前綴>-convcolonly`，Godot 會自動變成 StaticBody。
  - 前綴 `Floor` / `Wall` / `Plat` / `Stair` / `Ramp` / `Cover`… 讓導航和測試能分辨。`Glass` 和 `Clip` 會被 bot 導航略過。
  - 畫面模型超出碰撞不超過 0.25 m，搆不到的地方除外。
  - 碰撞多邊形超過 16 邊要切開 (`mapkit.col_prism` 會處理)，因為 `bot_nav.gd` 會略過超過 32 個頂點的凸形。
- **機械要說得通**：科幻可以誇張，但看得出每個東西在做什麼、接到哪裡。
  - 管子和電纜兩端要接到牆、地板、設備或另一根管子 (建模時檢查管子；電纜沒有檢查)。
  - 會動的東西要有帶動它的東西：滾輪要有馬達或皮帶，滑輪要有纜繩，吊具要有軌道。
  - 鑽頭要對著鑽孔或閘門，不要對著平地；鑽頭最寬的地方要比孔小，否則下不去。操作用的手輪、面板要放在人搆得到的地方。
  - 運送的東西要有來處和去處：輸送帶兩端接機器、落料口或轉運箱，不要送到人走的樓梯上；吊車的行程要蓋到它要服務的地方 (例如鑄模)。
  - 軌道要看得出通往哪裡：接到門、閘門或隧道口，不要只在原地繞圈。車要有輪子，壓在軌道上。
  - 為了玩法挖的洞、隆起、台階，要給它一個用途 (裝卸井、設備罩、檢修台)，不要只是一塊沒有說明的幾何。**跳躍缺口也一樣**：旁邊要有打開的機構說明它為什麼斷開，例如收起來的伸縮橋。只加外觀，不動碰撞和缺口寬度。
  - 門不能是一塊黑色平面：要有門板、門框和門檻，關著也看得出怎麼開。
- **掩體不能壓到樓梯或坡道**：碰撞名稱 `Cover` 開頭的掩體 (箱子、礦車、機櫃) 和 `Stair` 開頭的樓梯台階或 `Ramp` 開頭的坡道重疊超過 5 cm，建模時印 `LAYOUT_FAIL`，加 `--glb` 時不輸出 (`mapscene.blocked_walkways`)。加樓梯或搬掩體都會檢查到；新的掩體或樓梯要照這個命名，才會被檢查。
- **樓梯不能通往會死的落差**：每座樓梯的兩端 (底和頂) 往外 1.5 m 內，如果會掉進危險區或掉出地圖，就擋下輸出；先碰到牆或欄杆就算合格。掉到一般地板沒關係 (決策)：不會死，往下跳本來就是路線。檢查在 `mapscene.stair_exit_problems`，只看 `mapkit` 的 `stairs` / `stairs_c` / `arc_stairs` 建的樓梯，在兩端的中間和兩側 (離邊 0.5 m) 各測一次；用 `block` 自己堆的台階不會被檢查到。
- **斜面不要剛好超過 45.6 度**：看起來走得上去、實際會滑下來，旁邊有東西就變成卡人的夾縫 (散熱片做成 46.4 度時有 19 處)。要讓人走就在 43 度以下，不讓人走就用明顯的牆。斜面的碰撞底端要埋進下面的地板或底座，否則走路會停在接縫 (`map_toes.gd` 會檢查)。
- **有碰撞的凸出物要有斜面**：門框、柱子、隔板末端的迎面用 `k.solid()` 加一塊斜的 (同時有外觀和碰撞)，平的會讓沿牆跑的人停住 (LEVEL_DESIGN.md「通道尺寸」)。
- **弧形斜坡**：每一片碰撞的底端埋進前一片下面，頂端伸進樓板，重疊用公尺算，不要用固定角度 (半徑小時會變太短)。接到的樓板用 `ring_collision(exact_ends=True)`。`build_tower2.py` 的 `arc_ramp()` 可參考碰撞片與樓板如何接合。它目前用固定角度延伸，套用到不同半徑之前要換算成實際重疊長度，再實走檢查接縫。
- **接縫不能留空**：牆要伸進地板以下，否則會看到天空，也會漏光。兩面牆在牆角相接時，一面要伸進另一面，相接的邊不要倒角 (`bevel=0.0`)：兩個倒角碰在一起會留下看得到外面的細縫。用 `tools/map_leaks.gd` 檢查。
  - **屋頂的兩塊板要重疊**，不能只是邊對邊：太陽會從縫照進室內，在牆上留下一條亮線。`map_leaks.gd` 只從牆邊的站位往外看，這種縫不一定找得到，要看截圖。
- **兩個面不要疊在同一個平面上**：遊戲裡會閃爍，靜態預覽常常看不出來。讓一面退進去或凸出來幾公分。
- **走道和房間不要空著**：長走道照 ART_STYLE.md 每 4~8 m 放結構物，再加壁燈、配電箱、踢腳板這類貼牆的設備。壁燈的發光材質會參與烘焙，還是太暗就在 `tools/bake/plugin.gd` 加 `fills`。
- **兩個對稱的區域要看得出差別**：家具、設備不要左右照抄，玩家才知道自己在哪一邊。
- **通往虛空的缺口**：外面用看不見的 `Clip` 豎井圍住，掉出去的人一定會碰到危險區，也不能從外面繞回來。
- **效能**：重複的零件用 linked duplicate 共用網格。不加大面積的半透明 (瀑布、霧、玻璃牆)。預算見 ART_STYLE.md 第 4 節。
- **Cycles 預覽只能看形狀**：遊戲用 Mobile 渲染器，亮度和材質以遊戲內截圖為準。
