# aho qk

![熔爐：死鬥圖的第一張](docs/images/foundry.jpg)

用 Godot 4.8 做的區網死鬥 FPS，移動手感照 Quake 3：strafe jump、連跳、火箭跳都有，也能切換成 CPM 物理。

- **個人死鬥**：區網最多 8 人，人不夠用 Bot 補 (難度 1~5)
- **九張地圖**：採礦站 ANVIL-7 的八個區域，加上站外的繫泊場
- **六種角色**：外型不同，移動和被打中的範圍相同
- **八種武器、五種強化道具**：被擊殺會掉出武器和沒用完的強化道具
- **雙人分割畫面**：每台電腦兩個人，可用四組區網分割湊滿 8 人，支援手把
- **練習關卡**：分站訓練場和武器靶場，內建 strafe jump 訓練器

[安裝](#安裝) · [遊戲模式](#遊戲模式) · [角色](#角色) · [武器](#武器) · [地圖](#地圖) · [操作](#操作) · [專用伺服器](#專用伺服器) · [常見問題](#常見問題) · [給開發者](#給開發者) · [授權](#授權和來源)

## 安裝

Windows 和 Linux 都可以。目前沒有打包好的執行檔，要用 Godot 開啟專案。介面有繁體中文、簡體中文、英文和日文，會跟隨系統語言，也可以在設定裡切換。電腦上要有中文字型。

1. 安裝 **Godot 4.8**、**Git**，以及中文字型。
   - Windows：`winget install GodotEngine.GodotEngine Git.Git`。繁體中文 Windows 通常已有「Microsoft JhengHei UI」。
   - Linux：從 [Godot 官網](https://godotengine.org/download/linux/) 下載 4.8，把執行檔放到 PATH，並命名為 `godot`。Debian / Ubuntu：`sudo apt install git fonts-noto-cjk`
2. 下載專案。裝好 Git 後先開一個新的終端機：

   ```
   git clone git@github.com:wxlin1983/aho-qk.git
   cd aho-qk
   ```

   沒有 SSH 金鑰時，可以改用 `git clone https://github.com/wxlin1983/aho-qk.git`。

3. 匯入素材。第一次要做，會花一段時間；之後每次更新完也再跑一次：

   ```
   godot --headless --import
   ```

4. 開始玩：

   ```
   godot
   ```

找不到 `godot` 指令時，用 Godot 4.8 執行檔的完整路徑跑上面兩步。也可以直接打開 Godot，匯入這個資料夾的 `project.godot`，等素材匯入完按 F5。

## 遊戲模式

最快的方法是按主畫面的「快速開打」：用上次的角色、關卡和 Bot 設定直接開局。和 Bot 對戰、開房間、雙人分割畫面會先選關卡和角色。

| 模式 | 說明 |
|---|---|
| 和 Bot 對戰 | 在自己的電腦開一場死鬥，區網上的朋友也能加入 |
| 雙人分割畫面 | 同一台電腦兩個人玩，至少需要一支手把 |
| 開房間 | 開區網房間給朋友加入，可以加 Bot 補人數，真人加入時 Bot 會讓位 |
| 加入房間 | 從清單選區網房間，或輸入 IP |
| 練習 | **訓練場**：strafe 跳遠、火箭跳、基本動作、跳台和無限直道，過關會亮燈。**武器靶場**：全部武器、無限彈藥，有固定靶、移動靶和傷害看板 |

### 雙人分割畫面

- 一支手把：1P 用鍵盤滑鼠，2P 用手把。兩支手把：各用一支。
- 確認頁可以設定 2P 的名字、角色，和 Bot 數量 (0~6)。
- 開房確認頁或加入房間頁勾選「這台兩人」，設定 2P 名字與角色後即可雙人連線；每台至少一支手把。
- 可混合單人與雙人連線，總上限仍是 8 人。只剩一席時僅 1P 加入，畫面會告知 2P 未加入。
- 四台各兩人時可連同一台專用伺服器。所有電腦需使用相同版本。

### 強化道具

每張死鬥圖有一個，開場 30~60 秒後出現，之後每 2 分鐘重生，效果 30 秒：三倍傷害、加速、快速回血、防護力場或隱形。剩餘時間顯示在畫面右側。

## 角色

開局前在「選擇角色」挑選。六種都是動力裝甲，差別只在外型：

| 角色 | 外型 |
|---|---|
| 突擊 | 標準動力裝甲、大面罩、背後兩具推進器 |
| 重裝 | 巨大方肩甲、胸口反應爐、喇叭形護腿 |
| 斥候 | 輕薄裝甲、窄面罩、小腿推進器 |
| 工兵 | 潛水頭盔、頭燈、背後氣瓶和扳手 |
| 飛行員 | 整片玻璃頭盔、氧氣管、噴射引擎和短翼 |
| 機械人 | 骨架外露、單眼鏡頭、兩趾機械腳 |

## 武器

數字鍵 1~8 對應下面這八把。詳細手感可以到武器靶場試。

| 鍵 | 武器 | 用法 |
|---|---|---|
| 1 | 拳套 | 近距離連續打擊 |
| 2 | 機槍 | 中距離連射 |
| 3 | 霰彈槍 | 近距離一次射出多顆彈丸 |
| 4 | 榴彈 | 會彈跳，碰到人或時間到就爆炸 |
| 5 | 火箭筒 | 直線火箭，爆炸有濺射，也可以火箭跳 |
| 6 | 閃電槍 | 近距離持續光束 |
| 7 | 電軌槍 | 遠距離穿透射線 |
| 8 | 電漿槍 | 快速連續的電漿彈 |

## 地圖

| | |
|:---:|:---:|
| ![熔爐](ui/thumbs/foundry2.png)<br>**熔爐** · 4~8 人<br>中央熔煉塔圍著渠道和三面平台，南側澆鑄室有熔漿 | ![採掘井](ui/thumbs/mineshaft2.png)<br>**採掘井** · 4~8 人<br>三圈環道往下，圍著吊在坑中的巨大鑽頭 |
| ![貨運碼頭](ui/thumbs/dock2.png)<br>**貨運碼頭** · 4~8 人<br>76 公尺跑道旁是掉下去就死的深谷，對岸整排開口對著太空 | ![反應爐](ui/thumbs/reactor2.png)<br>**反應爐** · 6~8 人<br>六座各不相同的橋通往中央反應柱，橋下還有一層維修層 |
| ![水耕農場](ui/thumbs/hydro2.png)<br>**水耕農場** · 4~6 人<br>四階梯田配弧形大窗，梯田下有泵浦室和隧道 | ![散熱陣列](ui/thumbs/radiator2.png)<br>**散熱陣列** · 4~8 人<br>露天三條巷道，兩側有高過視線的坡，兩端缺口通往太空 |
| ![指揮塔](ui/thumbs/tower2.png)<br>**指揮塔** · 4~6 人<br>中庭貫穿四層，北側光井能一路爬上全開放的觀景台 | ![碎礦場](ui/thumbs/crusher2.png)<br>**碎礦場** · 6~8 人<br>兩座不同的基地夾著中庭，北端碎礦機會吞人 |
| ![繫泊場](ui/thumbs/mooring.png)<br>**繫泊場** · 4~8 人<br>五座平台懸在太空，靠跳台來回。甲板下有貨艙，掉下去就死 | |

### 練習關卡

| | |
|:---:|:---:|
| ![訓練場](ui/thumbs/training.png)<br>**訓練場**<br>大廳通往跳遠、火箭跳、基本動作和跳台。跳台盡頭的傳送門進無限直道 | ![武器靶場](ui/thumbs/gunrange.png)<br>**武器靶場**<br>固定靶、移動靶、濺射區和高低差靶。看板顯示傷害、每秒傷害和命中率 |

## 操作

以下是預設值，可以在「設定 → 按鍵設定」改。遊戲中按 H 也看得到。

| 鍵 | 動作 | 鍵 | 動作 |
|---|---|---|---|
| W A S D | 移動 | 1~8 | 拳套、機槍、霰彈、榴彈、火箭、閃電、電軌、電漿 |
| 空白 / 滾輪下 | 跳 | Q | 上一把武器 |
| C / Ctrl | 蹲 | Tab | 計分板 |
| 滑鼠左鍵 | 開火 | H | 按鍵說明 |
| Esc | 暫停選單 | F10 | 回選單 |

主選單和暫停選單都能打開「設定」。靈敏度和 FOV 的數字和 Quake Live 的 `sensitivity`、`cg_fov` 相同，可以直接沿用。畫面更新預設是 120 fps，也可以改成跟螢幕同步或不限。全螢幕、滑鼠上下反轉也在這裡。

**練習用的按鍵**

| 鍵 | 動作 | |
|---|---|---|
| R | 回出生點 | 只有單機 |
| F1 | 切換 VQ3 / CPM 物理 (只限單機練習) | |
| F2 | 自動連跳 | |
| F3 | strafe 訓練器：完整 / 只有角度條 / 關 | 只有訓練場預設打開 |
| F4 | 自傷 | 只有單機 |

<details>
<summary><b>手把按鍵</b></summary>

用 Xbox 的按鍵名稱，PlayStation 是 A = ✕、B = ○、Y = △。

| 按鍵 | 動作 | 按鍵 | 動作 |
|---|---|---|---|
| 左搖桿 | 移動 (推一半是走) | 右搖桿 | 視角 (按下去 = 蹲) |
| RT | 開火 | LT / A | 跳 |
| B | 蹲 | RB / LB | 下一把 / 上一把武器 |
| Y | 上一把用過的武器 | 十字鍵 | 上 火箭、右 電軌、下 霰彈、左 閃電 |
| Back | 計分板 (按住) | Start | 暫停選單 |

- 搖桿和 Start 固定不能改，其他在「設定 → 按鍵設定 → 手把」改。
- 轉速、上下反轉、瞄準輔助 (準星在敵人身上時轉慢一點) 在「設定」裡調。
- 選單：十字鍵選、A 確定、B 返回、Start 下一步。

</details>

## 專用伺服器

給家裡的伺服器或沒有螢幕的電腦用。房間會自動出現在區網上「加入房間」的清單裡。

```
godot --headless -- --server --map foundry2 --fraglimit 20 --timelimit 10 --bots 3 --botskill 3 --name 房名
```

| 參數 | 說明 | 預設 |
|---|---|---|
| `--map` | 地圖 id：`foundry2`、`mineshaft2`、`dock2`、`reactor2`、`hydro2`、`radiator2`、`tower2`、`crusher2`、`mooring` | `foundry2` |
| `--fraglimit` | 先拿到幾分獲勝，0 = 不限 | 20 |
| `--timelimit` | 比賽時間 (分鐘)，0 = 不限 | 10 |
| `--bots` | Bot 數量 | 0 |
| `--botskill` | Bot 難度 1~5 | 3 |
| `--name` | 房間名稱 | 專用伺服器 (電腦名稱) |
| `--cpm` | 整個房間用 CPM 移動 | 不加就是 VQ3 |
| `--port` | 遊戲用的 UDP port | 27960 |

## 常見問題

### 找不到 `godot` 指令

Godot 裝好了，但終端機還不認得這個名字。關掉終端機再開一次。還是不行，就改用 Godot 4.8 執行檔的完整路徑，例如：

```
"/path/to/Godot_v4.8" --headless --import
"/path/to/Godot_v4.8"
```

Linux 也可以把執行檔放到 PATH，並命名為 `godot`。

### 選單裡的中文變成空框或亂碼

電腦缺少介面用的中文字型。Linux 安裝 `fonts-noto-cjk` 後重開遊戲。Windows 到字型設定確認有「Microsoft JhengHei UI」或「Noto Sans CJK TC」。

### 關卡載入失敗，或匯入時一堆錯誤

多半是素材還沒匯入，或上次匯入沒有完成。關掉遊戲和 Godot，在專案資料夾執行：

```
godot --headless --import
```

### 「加入房間」找不到朋友的房間

確認兩台電腦在同一個區網，防火牆允許 Godot 使用 UDP 27950 (找房間) 和 27960 (遊戲)。還是找不到就請對方給 IP，直接輸入。

兩邊的遊戲版本要一樣：版本不同的房間不會出現在清單裡，用 IP 直接連也會退回選單。

### 回報問題要附什麼

附上紀錄檔。Windows 在 `%APPDATA%\godot\app_userdata\aho-qk\logs\`，Linux 在 `~/.local/share/godot/app_userdata/aho-qk/logs/`。

## 給開發者

從 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) 開始看，裡面有檔案地圖和「要加東西時改哪裡」。進行中的地圖計劃留在 `docs/`，做完會併回對應的正式文件。

| 分類 | 文件 | 內容 |
|---|---|---|
| 程式 | [ARCHITECTURE.md](docs/ARCHITECTURE.md) | 檔案地圖、移動、多人連線、Bot、紀錄、測試 |
| | [MOVEMENT.md](docs/MOVEMENT.md) | 移動參數基準：Q3 / CPM 出處、公式、和原版刻意不同的地方 |
| | [AGENTS.md](AGENTS.md) | 給 AI 助手的工作規則 |
| 地圖 | [MAP_PLAN.md](docs/MAP_PLAN.md) | 九張死鬥圖：主題、佈局重點和待辦 |
| | [MAP_PIPELINE.md](docs/MAP_PIPELINE.md) | 怎麼修改或新做一張地圖 |
| | [LEVEL_DESIGN.md](docs/LEVEL_DESIGN.md) | 設計規範：實測尺寸、動線、物品和出生點 |
| | [PRACTICE_LEVELS.md](docs/PRACTICE_LEVELS.md) | 訓練場和武器靶場 |
| 美術和音效 | [ART_STYLE.md](docs/ART_STYLE.md) | 美術風格指南 |
| | [WEAPON_MODELS.md](docs/WEAPON_MODELS.md) | 武器模型：Blender → Godot 流程 |
| | [CHARACTER_MODELS.md](docs/CHARACTER_MODELS.md) | 人物模型：骨架、動作、輸出 |
| | [SOUND.md](docs/SOUND.md) | 音效：錄音素材、混音腳本、殘響 |

跑全部測試 (Windows 用 Git Bash，不要用 WSL)。跑的時候不要開遊戲，會互相干擾：

```
bash tests/run_all.sh
```

## 授權和來源

Copyright (C) 2026 Wei-Hsun Lin

這個專案以 **GNU GPL 第 2 版或更新版本** (GPL-2.0-or-later) 授權，全文在 [LICENSE](LICENSE)。可以自由使用、修改和散布；散布修改版時要用同樣的授權並提供原始碼。不附任何擔保。

- 移動和部分規則參考 id Software 以同樣授權公開的 [Quake III Arena 原始碼](https://github.com/id-Software/Quake-III-Arena) (Copyright (C) 1999-2005 Id Software, Inc.)，出處列在 [MOVEMENT.md](docs/MOVEMENT.md)。
- 音效用 CC0 錄音混成，清單在 [SOUND.md](docs/SOUND.md)。
