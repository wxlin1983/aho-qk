# 移動參數基準 (Quake 3 / CPM)

這份文件鎖定遊戲的移動手感：每個數值、照 Q3 原始碼的哪個地方、哪裡刻意和原版不同。**改任何一個數值前先讀這份。**

- 程式在 `player/player.gd` (移動、跳、蹲、擊退、墜落、傳送)、`maps/jump_pad.gd`、`weapons/damage.gd`、`weapons/weapon_defs.gd`。
- 單位：Q3 的 u，32u = 1 m。速度用 ups (units per second)。程式內部用 u 算，只有呼叫 `move_and_slide()` 前後換成公尺。
- 原版出處：id Software 公開的 Quake 3 原始碼 (ioquake3)，主要是 `code/game/bg_pmove.c`、`bg_public.h`、`g_combat.c`、`g_misc.c`、`g_trigger.c`。CPM 是 CPMA (Challenge ProMode Arena) 的 promode 物理，數值來自公開的重現版本。
- 實測出來的跳躍高度、缺口距離等地圖尺寸在 [LEVEL_DESIGN.md](LEVEL_DESIGN.md) 第 1 節，那些是結果，這份是原因。

## 改數值的規則

1. **這份表格就是基準**。程式數值和表格不一樣時，以表格為準，除非專案維護者同意改基準。
2. 要改移動數值、移動公式、物理頻率，先問專案維護者 (這是手感決定，不是純技術選擇)，說明原版是多少、為什麼要改。
3. 改了之後同一次改動裡要：
   - 更新這份表格 (含「和 Q3 不同的地方」)；
   - `godot --headless -s tests/movement_test.gd` 全過；
   - 重跑 `godot --headless --fixed-fps 120 -s tools/level_metrics.gd`，更新 LEVEL_DESIGN.md 第 1 節；
   - 程式註解保留 Q3 出處 (例如 `# pm_friction`)。
4. 不要為了「感覺比較順」順手調數值。手感問題先找是不是實作和 Q3 公式不一樣。

## 物理頻率

| 項目 | 值 | 位置 | 說明 |
|---|---|---|---|
| 物理頻率 | 120 Hz 固定 | `project.godot` `physics_ticks_per_second` | Q3 的 pmove 跟著用戶端幀率跑；這裡固定步長，所以手感和畫面幀率無關 |
| 每幀最多物理步數 | 16 | `max_physics_steps_per_frame` | |
| 物理插值 | 開 | `physics_interpolation` | 只用在本機模擬的角色和投射物；視角轉動不插值 |
| 物理引擎 | Jolt | | |

## 角色尺寸 (`bg_public.h`、`bg_pmove.c`)

| 常數 | 本專案 | Q3 原版 | 說明 |
|---|---|---|---|
| `PLAYER_WIDTH` | 32u (1.0 m) | 30u (mins/maxs ±15) | **刻意不同**，見下方 |
| `STAND_HEIGHT` | 56u | mins z −24、maxs z 32 | |
| `CROUCH_HEIGHT` | 40u | 蹲下 maxs z 16 | |
| `STAND_EYE` | 50u | 24 + `DEFAULT_VIEWHEIGHT` 26 | 從腳底量 |
| `CROUCH_EYE` | 36u | 24 + `CROUCH_VIEWHEIGHT` 12 | |
| 傷害原點 | 腳底上 24u | origin 在腳底上 24u | `get_damage_origin()` |
| `MASS` | 200 | `mass` 200 | 擊退用 |

## 地面與跳躍 (`bg_pmove.c`)

| 參數 | 值 | Q3 名稱 | 用在哪 |
|---|---|---|---|
| `max_speed` | 320 ups | `g_speed` | 最高跑速 (wishspeed) |
| 加速 (Haste) | `max_speed` × 1.3 = 416 ups | `ClientThink_real` (`g_active.c`) | 地面和空中都算 (`run_speed()`)；開火間隔也 ÷ 1.3 (`PM_Weapon`) |
| `gravity` | 800 ups² | `g_gravity` | |
| `jump_speed` | 270 ups | `JUMP_VELOCITY` | |
| `ground_accel` | 10 | `pm_accelerate` | `PM_Accelerate` |
| `air_accel` | 1 | `pm_airaccelerate` | VQ3 空中加速；strafe jump 的來源 |
| `friction` | 6 | `pm_friction` | `PM_Friction` |
| `stop_speed` | 100 ups | `pm_stopspeed` | 低速時摩擦以這個值算 |
| `step_size` | 18u (0.56 m) | `STEPSIZE` | 走上台階；也是貼地距離 |
| `duck_scale` | 0.25 | `pm_duckScale` | 蹲下走路 80 ups |
| `MIN_WALK_NORMAL` | 0.7 (約 45.6°) | `MIN_WALK_NORMAL` | 比這陡的斜面算牆 |
| 地面判定踢飛 | 速度 · 地面法線 > 10 | `PM_GroundTrace` | 斜坡往上衝時算空中，沒有摩擦 (斜坡跳、滑坡) |
| `STEP_TIME` | 0.2 s | `cg_stepTime` 200 | 上台階時鏡頭平滑 |
| `m_yaw` | 0.022 | `m_yaw` | 滑鼠每格轉 靈敏度 × 0.022 度 |
| 仰角限制 | ±89° | | |

### 公式 (照原版，不要改寫成其他形式)

- **摩擦** (`_friction`，`PM_Friction`)：只在地面、且不在擊退時間內。`speed` 取水平速度；`speed < 1` 直接歸零；`drop = max(speed, stop_speed) × friction × dt`，水平速度乘 `max(speed − drop, 0) / speed`。
- **加速** (`_accelerate`，`PM_Accelerate`)：`add = wishspeed − vel·wishdir`；`add ≤ 0` 不加；`accel_speed = min(accel × dt × wishspeed, add)`。只限制速度在 wishdir 方向的投影，所以斜著按可以超過 320，這就是 strafe jump。
- **起跳那一步不算摩擦** (`PM_CheckJump`)：在地面又想跳時先跳，那一步走空中移動，所以連跳不掉速。
- **類比輸入** (`PM_CmdScale`)：wishspeed = `max_speed × min(|輸入|, 1)`，推一半就半速；鍵盤永遠全速。
- **跳台** (`launch_to`，`AimAtTarget`，`g_trigger.c`)：`t = sqrt(高度 / (0.5 g))`，水平速度 = 水平距離 / t，垂直速度 = t × g。軌跡最高點剛好在 apex。
- **走樓梯** (`_try_step_up`，`PM_StepSlideMove` 的抬高重試)：被擋住時往上 18u → 往前 → 往下，落點要能站才接受。往上飛的時候不爬台階。往前被側牆擋到時沿牆滑一次 (同 `PM_SlideMove`)。速度很慢時一步只有幾公釐，往下會碰到台階的邊角、得到斜的法線，這時再往前看 0.1 m (`STEP_LOOK`)，那裡站得住、而且和碰到的邊角一樣高 (差 6 cm 以內) 才接受。測試：`tests/stair_test.gd`。

## CPM (CPMA promode，預設關)

單機練習用 F1 切換。**連線時整個房間用同一種，由房主在確認頁或 `--cpm` 決定，玩家不能自己切換** (決策)：CPM 在空中能轉向、能跳得更高，各自切換不公平。預設 VQ3，地圖的高度和缺口也照 VQ3 設計。Bot 一律用 VQ3，因為它的跳躍計算是照 VQ3 寫的。

| 參數 | 值 | CPMA 名稱 | 說明 |
|---|---|---|---|
| `cpm_air_stop_accel` | 2.5 | `cpm_pm_airstopaccel` | 空中按的方向和速度相反 (vel·wishdir < 0) 時的加速度 |
| `cpm_strafe_accel` | 70 | `cpm_pm_strafeaccel` | 空中只按 A/D 時的加速度 |
| `cpm_strafe_speed` | 30 ups | `cpm_pm_wishspeed` | 空中只按 A/D 時 wishspeed 上限 |
| `cpm_air_control` | 150 | `cpm_pm_aircontrol` | 空中只按 W/S 時轉向 |
| `cpm_double_jump` | +100 ups | `cpm_pm_jump_z` | 上次起跳後 0.4 s 內再跳 |
| `cpm_double_jump_window` | 0.4 s | | |

- **空中控制** (`_air_control`)：只按 W/S、不按 A/D 時，`k = 32 × cpm_air_control × dot² × dt`，`dot = 水平速度方向 · wishdir`，`dot > 0` 才轉；轉向後速率不變，垂直速度不變。
- **跳** (`_jump`)：CPM 是 `max(vel.y, 0) + 270`，再加連跳的 100；VQ3 是固定設成 270。
- 先算一般空中加速，再算空中控制 (同一步兩個都做)。
- 手把搖桿的左右 / 前後分量小於 0.25 當作 0，這樣才按得出「只按 A/D」 (本專案加的，不是 CPMA)。

## 擊退、自傷、墜落 (`g_combat.c`、`bg_pmove.c`)

| 參數 | 值 | Q3 出處 | 說明 |
|---|---|---|---|
| `knockback_scale` | 1000 | `g_knockback` | |
| 擊退量 | `min(傷害, 200)` | `G_Damage` | 速度 += 方向 × 1000 × 擊退量 / 200 (每點傷害 5 ups) |
| 擊退後無摩擦時間 | `clamp(擊退量 × 2, 50, 200)` ms | `G_Damage` 的 `pm_time` + `PMF_TIME_KNOCKBACK` | 已經在無摩擦時間內就不重設 |
| 自傷 | 傷害 × 0.5，擊退不減 | `G_Damage` | 多人由伺服器算 (`net_game.gd`)；單機用 F4 開關，預設關 |
| 爆炸方向 | 目標原點 − 爆心，z 再加 24u | `G_RadiusDamage` | `weapons/damage.gd` |
| 爆炸傷害 | `splash × (1 − 距離 / 半徑)`，距離量到對方的碰撞盒 | `G_RadiusDamage` | 只有牆會擋，中間的其他玩家不擋 (`CanDamage`) |
| 火箭 | 直擊 100、濺射 100、半徑 120u、速度 900 ups | `bg_misc.c` / `g_missile.c` | 火箭跳的數字從這裡來 |
| 榴彈 | 直擊 100、濺射 100、半徑 150u、速度 700 ups | 同上 | |
| 墜落 | `delta = 落地速度² × 0.0001`，空中蹲著 × 2；> 40 扣 5、> 60 扣 10，不吃護甲 | `PM_CrashLand`、`EV_FALL_*` | 約 7.8 m 以上扣 5，11.7 m 以上扣 10 |
| 傳送 | 出口上方 1u、往前 400 ups、160 ms 無摩擦、仰角歸零 | `TeleportPlayer` (`g_misc.c`) | `TELEPORT_SPEED`、`TELEPORT_HOLD` |

## 和 Q3 不同的地方 (都是刻意的，改之前先問)

| 項目 | Q3 原版 | 本專案 | 原因 / 影響 |
|---|---|---|---|
| 角色寬度 | 30u | 32u | 剛好 1 m，地圖尺寸好算；過窄縫時差 2u |
| 物理步長 | 跟用戶端幀率，速度每步用 `PM_SnapVector` 取整數 | 固定 120 Hz，不取整數 | 沒有 Q3「125 fps 跳比較高」的現象，不同電腦手感一樣 |
| 重力積分 | `PM_StepSlideMove` 取前後速度平均 | 加速後減重力，再移動 | 原地跳最高 1.39 m，理論值 270²/1600 = 45.6u = 1.42 m |
| 碰撞 | `PM_SlideMove`，`OVERCLIP` 1.001，最多 4 次反彈 | Godot `move_and_slide` (Jolt)，`floor_constant_speed` | 斜坡上保持水平速度；貼牆滑行的細節和原版不完全一樣 |
| 站在別人頭上 | 不會被帶著走 | 關掉 Godot 的移動平台功能 (`platform_floor_layers = 0`) | 開著的話，腳下的人重生或傳送時，上面的人會被一起甩出去。以後做移動平台要用別的碰撞層打開 |
| 按住跳 | 要放開再按 (`PMF_JUMP_HELD`) | 預設按住自動連跳；F2 切回原版行為 | 練習方便；自動連跳時照樣沒有起跳摩擦 |
| 蹲下類比輸入 | wishspeed 上限 320 × 0.25 | wishspeed × 0.25 | 只有手把推一半時不同 (40 對 80 ups)；鍵盤一樣 |
| 單機自傷 | 半傷 | 預設 0 (F4 打開才半傷) | 練習火箭跳；擊退照樣有。多人照原版半傷 |
| 水、梯子 | 有 | 沒做 | 地圖上沒有 |

## 測試鎖住的地方

`tests/movement_test.gd` 檢查：上樓梯、太高的台階擋住、蹲下穿隧道、蹲走 80 ups、跳台落點、strafe jump 能加速 (VQ3 和 CPM 都要超過 360 ups)、CPM 跳 270 / 370 / 斜坡 370、VQ3 跳固定 270、空中最大加速公式、墜落傷害。

另外第一項 `movement baseline` 逐項比對這份表格的 39 個值 (物理頻率、尺寸、地面與跳躍、CPM、擊退、墜落、傳送、火箭與榴彈)，任何一個和表格不同就失敗並列出是哪個。改基準時表格和這個測試的期望值要一起改。
