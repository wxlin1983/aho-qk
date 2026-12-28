# 音效

音效用**真實錄音加後製** (決策)。42 個音效都由 `tools/mix_sounds.py` 混音 (44.1 kHz、單聲道)。

## 怎麼做的

- 重新產生：`python3 tools/mix_sounds.py [配方名稱 …]`，再 `godot --headless --import`。需要 numpy、scipy、soundfile。第一次會把素材下載到 `tools/sound_src/` (約 200 MB，不進 git)。
- **配方**：每個音效疊好幾層，通常是起音 (錄音)、身體 (錄音)、低頻 (合成)、尾音，再壓縮、加一點失真、調到固定響度。
- **合成的部分**：電漿和閃電的電子聲、撿東西和比賽提示的音調。它們要短、要一聽就認得，用合成樂器加上小房間的殘響。
- **變化**：`step.wav`、`step-2.wav`、`step-3.wav`… 是同一個音效的不同版本，`Sfx` 會隨機挑，不連續播同一個。常聽到的聲音 (腳步、機槍、閃電、受傷…) 有 3~6 個。
- **殘響**：武器、爆炸、腳步、叫聲、傳送門走 `World` 匯流排，殘響依聽的人四周的空間調整：大廠房長、小走道短、露天幾乎沒有 (`Sfx.hear_space`)。撿東西和比賽提示不走這裡。
- **防破音**：主匯流排有限幅器，很多聲音疊在一起也不會爆音。

## 加或改音效時

- 開頭 25 ms 內就要出聲，操作才有即時感 (強化道具重生和傳送門的漸強是刻意的)。
- 響度用 `save()` 的 `level` 控制 (最大 50 ms 的 RMS)。大概的層次：爆炸 -8、重武器 -8~-10、機槍和電漿 -11、撿東西 -13~-17、受傷 -17、腳步 -19、換槍 -20。
- **受傷不用叫聲** (決策，避免重複人聲)：只有裝甲被打中的悶響，照 Q3 最多每 0.7 秒一次。叫聲只留給死亡。
- 閃電槍每 50 ms 播一段 100 ms 的片段，靠前後重疊接成連續的電弧，改長度要一起改。

## 素材和授權

只用 **CC0** (公共領域，可商用、可改作、可再散布、不用標註)。CC-BY、CC-BY-SA 和「免版稅但不能散布原始檔」的素材包都不用。

| 素材 | 頁面 | 用在 |
|---|---|---|
| The Free Firearm Sound Library | https://opengameart.org/content/the-free-firearm-sound-library | 槍聲、爆炸的起音 |
| Sci-Fi Sounds (Kenney) | https://opengameart.org/content/sci-fi-sounds | 低頻爆炸、碎裂、推進器、金屬撞擊 |
| 50 CC0 Sci-Fi SFX (rubberduck) | https://opengameart.org/content/50-cc0-sci-fi-sfx | 火箭飛行、爆炸尾音、傳送 |
| 100 CC0 SFX (rubberduck) | https://opengameart.org/content/100-cc0-sfx | 金屬、碰撞、開關 |
| Pain sounds by EmoPreben | https://opengameart.org/content/pain-sounds-by-emopreben | 死亡的叫聲 |
| Metal footsteps on concrete | https://opengameart.org/content/metal-footsteps-on-concrete | 腳步 |
| Fantozzi's Footsteps | https://opengameart.org/content/fantozzis-footsteps-grasssand-stone | 腳步、起跳 |
| Gun reload sounds | https://opengameart.org/content/gun-reload-sounds | 換槍、撿武器、霰彈上膛 |
| Equipment Clicks III | https://opengameart.org/content/equipment-clicks-iii | 撿彈藥、沒子彈 |
| Electric Buzz | https://opengameart.org/content/electric-buzz | 閃電槍 |
