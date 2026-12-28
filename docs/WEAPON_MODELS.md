# 武器模型流程 (Blender → Godot)

每把武器的模型由第一人稱、第三人稱與地上物品共用，各自調整擺放。外觀規則見 [美術風格](ART_STYLE.md)，測試執行方式見 [功能測試](TESTING.md)。

## 檔案

| 檔案 | 是什麼 |
|---|---|
| `tools/blender/build_guns.py` | 八把武器的外型，並輸出模型和貼圖 |
| `tools/blender/hardsurface.py` | 建模零件 (`Kit`)、程序材質 (`ROLES`)、貼圖烘焙，和人物共用 |
| `models/weapons/<id>.glb` | 遊戲讀的模型 (手上的武器、地上的武器都用這個) |
| `models/weapons/textures/<id>_{a,orm,n}.png` | 烘好的貼圖，1024 px |
| `tools/skin_import.gd` | Godot 匯入時接上貼圖 |
| `weapons/weapon_models.gd` | 共用模型載入快取、槍口與外框計算 |
| `weapons/weapon_view.gd` | 第一人稱擺放、換槍、後座與槍口效果 |
| `tools/make_weapon_icons.py` | 從模型產生 HUD 剪影 `ui/weapon_icons.png` |
| `tools/weapon_shots.gd` | 在遊戲裡截圖每把武器 → `art/weapons/shots/` |

Blender 5.3.1，指令 `blender`；兩台電腦的安裝位置見 AGENTS.md「環境」。

## 修改流程

改 `build_guns.py` 裡的武器函式 (`def rl(k): …`)，然後：

```
blender -b --factory-startup -P tools/blender/build_guns.py -- rl --draft   # 只做一把，草稿品質
blender -b --factory-startup -P tools/blender/build_guns.py                 # 八把都做，正式品質
python3 tools/make_weapon_icons.py
godot --headless --import
```

模型、貼圖與 HUD 圖示要一起檢查。定稿後再 commit，見 [AGENTS.md](../AGENTS.md)「大檔案」。

## 規則 (改模型時要遵守)

- **方向**：Blender 的 +Y 是槍口方向，+Z 是上。原點 = 握把上緣 (手握的位置)。單位公尺，接近真實尺寸 (遊戲裡會縮放)。
- **節點**：`Body`；`Muzzle` 是槍口，火光、光束、子彈軌跡從這裡出來，**一定要有** (函式的回傳值)；`Spin` 選用，開火時繞前後軸轉，現在只有拳套用。
- **先畫側面輪廓**：機匣、握把、槍托用 `profile()` 從側面輪廓擠出，圓的零件用 `lathe()`。照真實槍械的結構想：機匣、彈匣、護木、瞄具、散熱孔。
- **剪影要分得開**：武器色只剩小塊標記 (`accent`) 和指示燈 (`glow`)，遠處靠形狀認。
- **第一人稱看到的是左側和上面，槍尾在畫面外**：指示燈和細節放左側和上面的前半段。
- **預算**：每把 6000 個三角形以內，現況 2200~5200。

## 遊戲裡怎麼用

- `weapons/weapon_models.gd` 的 `make_model(def)`：有 `.glb` 就載入，沒有就用程序化模型。`WeaponManager.make_model()` 保留為轉接。模型場景保留在記憶體，避免換槍時反覆讀檔。
- 第一人稱：擺法照 Quake 3，設定在 `weapons/weapon_view.gd` 的 `VIEW_*` 常數。每把槍的槍口對齊畫面同一點 (`VIEW_MUZZLE`，中間偏右、
  約七成高)，槍尾從下緣出畫面，不能露出來。短槍會自動拉近 (`VIEW_REAR`)。畫面上的大小固定用 `VIEW_FOV` 計算，不受視野設定影響。
  模型縮小 0.45 倍放在鏡頭前，看起來和真實尺寸放遠一點一樣，但比較不會插進牆裡。
- 第三人稱：`characters/character_model.gd` 把武器掛在右手的 `WeaponMount`；`net/net_body.gd` 同步目前武器，遠端光束使用持槍模型的槍口。
- 地上的武器：`items/item.gd` 依外框置中、縮放到最長邊 0.9 公尺。
- `tests/weapons_test.gd` 會檢查每把都有 .glb、有 Muzzle、槍口在前方、大小合理、拳套會轉。

## 檢查

```
bash tests/with_test_data.sh godot --disable-vsync -s tools/weapon_shots.gd      # Inspect art/weapons/shots/.
bash tests/run_all.sh weapons
```

## 之後可以做

- 換槍、開火的動畫 (現在是程式做的上下移動和後座力)
