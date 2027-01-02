# 人物模型流程 (Blender → Godot)

6 種硬派科幻裝甲角色，身高 1.75 m (Q3 的 56u)，骨架、動作和被打中的範圍都一樣，只有外型不同。玩家在選單「人物」選，bot 輪流用。

| id | 名稱 | 外型 |
|---|---|---|
| assault | 突擊 | 標準體型：橫向深色面罩、短版圓肩甲、左右分片的弧形胸甲、往下收成 V 形的腹甲、背部內嵌雙推進器，大腿外側帶玩家色 |
| heavy | 重裝 | 最寬厚：寬厚斜肩甲、低沉的頭盔、胸口環形反應爐、喇叭形護腿、兩根排氣管 |
| scout | 斥候 | 瘦長：窄面罩、貼肩短甲、V 形胸甲、小腿推進器 |
| engineer | 工兵 | 單側加厚肩盾、潛水頭盔、頭燈、斜背帶和偏置壓力錶、氣瓶和扳手、厚底工作靴 |
| pilot | 飛行員 | 整片玻璃頭盔、氧氣管、背帶、雙噴射引擎和後掠短翼 |
| robot | 機械人 | 骨架外露：單眼鏡頭、分離胸甲、外露肩軸和活塞、兩趾機械腳 |

突擊是風格的基準 (決策)：銀灰裝甲配玩家色、有稜角的大面、少量接縫線和發光線。新角色照它的材質，輪廓要遠看就分得出來。

## 突擊兵設定圖

[整體輪廓與上身裝甲](concepts/assault-armor/silhouette.jpg) 是肩線、胸腹曲面和背部雙推進器的參考。[頭盔與腿甲](concepts/assault-armor/helmet-legs.jpg) 提供面罩切面、大腿外側玩家色和小腿護甲的造型參考。兩張圖都包含正面與背面。

## 檔案

| 檔案 | 是什麼 |
|---|---|
| `tools/blender/build_marines.py` | 輸出模型、碎片和貼圖 |
| `tools/blender/character_armor.py` | 六種外型：身體部件、頭盔、肩甲、背包 |
| `tools/blender/character_body.py` | 裝甲底下連續的緊身衣和關節權重 |
| `tools/blender/character_rig.py` | 共用的骨架、持槍姿勢、動作 |
| `tools/blender/hardsurface.py` | 建模零件 (`Kit`)、程序材質 (`ROLES`)、貼圖烘焙，和武器共用 |
| `models/characters/<id>.glb`、`<id>_gibs.glb` | 蒙皮模型和死亡碎片，共用同一組 UV |
| `models/characters/textures/<id>_{a,orm,n}.png` | 烘好的貼圖，2048 px |
| `tools/skin_import.gd` | Godot 匯入時接上貼圖，並設成會動的物件 (吃光照探針) |
| `characters/character_model.gd` | 遊戲裡的人物：動作切換、上下看、武器、玩家顏色、炸開 |
| `tools/character_shots.gd` | 遊戲裡截圖 → `art/characters/shots/` |

## 改法

外型改 `character_armor.py` 的 `assault()`、`heavy()` 等函式。身體由可替換的部件組成：`Style` 的 `under` (緊身衣)、`chest`、`core`、`legs`、`arms`、`feet` 各指定一個函式，沒指定就用共用的基礎部件；頭盔、肩甲和背後由每個角色自己做。材質改 `hardsurface.py` 的 `ROLES`，動作改 `character_rig.py` 的 `anim_*()`，然後：

```
blender -b --factory-startup -P tools/blender/build_marines.py -- assault --draft   # 草稿，約 15 秒
blender -b --factory-startup -P tools/blender/build_marines.py                       # 六個都做，正式品質
godot --headless --import
```

模型和貼圖一起產生，要一起進 git。有獨顯會自動用來烘貼圖。定稿後再 commit，見 [AGENTS.md](../AGENTS.md)「大檔案」。草稿輸出不等於正式品質已驗收。

## 規則

- **方向**：Blender +Y = 角色面向，+Z = 上，原點 = 腳底。
- **骨架**：19 根骨頭 (`hips spine chest neck head`，左右各 `thigh shin foot shoulder upper_arm forearm hand`，`.L` / `.R`)。六種要一模一樣 (動作共用)。
- **裝甲零件**只跟一根骨頭動，不用畫權重。緊身衣是一整片連續的皮，關節附近的權重由 `character_body.py` 算好。炸開時依每個面主要跟著的骨頭切成碎片。
- **持槍姿勢**：上身側轉、左肩在前，頭、手和武器朝正前方 (`character_rig.py` 的 `BLADE`)。
- **甲片**用 `Kit.plate()` (沿著身體包一段，每一列各有起迄角度，0° 是正面、90° 是右側) 或 `Kit.slab()` (直接給頂點座標)。兩者都有厚度和倒角，並回傳表面函式，讓 `Kit.trace()` 在上面畫接縫線和發光線。
- **突擊的甲片**用 `shell()`：在身體輪廓 (`A_TORSO`、`A_THIGH` 等) 上畫出邊緣，從同一個表面長出來。改體型只改輪廓，緊身衣和甲片會一起跟著變；不要在最後把整個模型再變形一次。
- **WeaponMount**：Empty，掛在 `hand.R`，持槍姿勢時剛好在右手握把、朝前。
- **遊戲裡的材質只有三個**：`body` (全部烘好)、`team` (烤漆，遊戲染成玩家色)、`team_glow` (發光條)。
- **動作**：`idle`、`run`、`crouch`、`crouch_walk`、`air`，手臂都是持槍姿勢。新增動作的話，`character_model.gd` 要加播放的條件。
- 每個 18000 個三角形以內，現況 8640~16292。

## 遊戲裡

- `CharacterModel` 每幀從 Player 讀狀態，網路上的別人和伺服器上的 bot 用同一套：
  - 位置變化 → 站 / 跑 (依速度調播放速度，往後跑倒著播) / 蹲 / 蹲走 / 空中
  - 移動時骨盆最多轉 60°，大腿補足側移角度。八方向共用同一段跑步動畫，移動方向與面向夾角超過 108° 時倒播，回到 98° 以內才恢復正播，避免反覆切換。
  - 起跳時收腿，下降時伸腿。遠端角色用垂直位移判斷落地，避免在跳躍最高點切回跑步。
  - 急停與變向時依世界座標中的速度變化調整重心。落地後 0.24 秒內依下落速度下沉再回彈，最多 9 公分，蹲姿減半。
  - `AimModifier` 讓脊椎傾斜，再由胸部抵銷旋轉以維持瞄準。收腿、伸腿與下沉時用雙節逆向運動學調整膝蓋，保留動畫中的腳掌朝向。
  - 接地時從兩腳踝分別向地圖取樣，範圍是角色原點上下各 42 公分，可涵蓋鑄造廠西梯每階 37.5 公分的落差。依地面高度與法線修正腳掌，骨盆最多下移 32 公分。跨步時減弱抬腳側的修正，離地、無頭模式和選單預覽停用地形取樣。只調整顯示骨架，不改碰撞或移動。
  - 上下看：spine、chest 各轉一半的角度
  - `AimModifier.HOLDS` 記錄各遠程武器的握把相對右肩位置、托槍手相對握把位置及手肘外張程度。先用雙節逆向運動學調整手臂，再套用後座力。選單預覽共用這些握姿，近戰沿用原始動畫。
  - 第三人稱後座力讀取 `Weapons.last_fire` 與 `last_fire_weapon`。七種遠程武器各有後推距離、上揚角度與回復時間，連射重新觸發，換槍時清除。胸部與雙肩一起帶動手上的武器，第一人稱和命中判定沿用原本流程。
  - 手上武器 = `Weapons.current` (網路狀態每幀帶著目前武器)
- 電軌、閃電的光束從別人手上那把槍的槍口畫出來。
- 死亡：每根骨頭的碎片照當下的姿勢炸開 (RigidBody，自己一層，不會擋玩家)，4 秒後縮小消失。碎片在載入時先做好，重複使用。
- `tests/character_test.gd` 檢查以上全部；`tests/net_test.sh` 檢查別人看得到你的造型、武器和跑步動作。

## 交付檢查

匯入後先跑相關測試，再拍遊戲內截圖檢查輪廓、玩家色、持槍與動作；不要只看 Blender 預覽。截圖後、交付前跑完整測試，執行與判讀方式見 [TESTING.md](TESTING.md)。

```bash
bash tests/run_all.sh character weapons
bash tests/with_test_data.sh godot -s tools/character_shots.gd
```

看過 `art/characters/shots/` 的結果，模型和貼圖定案後再提交。碎片與戰鬥中會使用的模型需保留在記憶體，避免死亡或換槍時讀檔造成卡頓。
