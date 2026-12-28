#!/usr/bin/env python3
"""Compare maps from tools/map_stats.gd results:

    python3 tools/map_stats_table.py art/map_stats [map id ...] > art/map_stats/README.md

Reads the "summary" block of <dir>/<id>.json for each map and prints Markdown tables in Traditional Chinese.
"""
import json
import sys
from pathlib import Path

WEAPONS = [("mg", "機槍"), ("sg", "霰彈"), ("gl", "榴彈"), ("rl", "火箭"), ("lg", "閃電"), ("rg", "電軌"), ("pg", "電漿")]
POWER_ITEMS = {"health_mega": "Mega", "armor_body": "紅甲", "armor_combat": "黃甲"}


def pct(x):
    return f"{100 * x:.0f}%"


def main():
    d = Path(sys.argv[1] if len(sys.argv) > 1 else "art/map_stats")
    ids = sys.argv[2:] or sorted(p.stem for p in d.glob("*.json"))
    rows = []
    for i in ids:
        p = d / f"{i}.json"
        if p.exists():
            rows.append(json.loads(p.read_text())["summary"])
    if not rows:
        print("No results.")
        return
    s0 = rows[0]
    out = ["# 地圖分析比較 (bot 對戰)", "",
           f"每張 {s0['bots']} 個 bot、等級 {s0['skill']}、{s0['seconds']:.0f} 秒，各跑一場。單場有隨機性，差距小的數字不要當結論。", "",
           "## 總覽", "",
           "| 地圖 | 每分鐘死亡 | 環境死亡 | 出生 3 秒內死亡 | 走過的地面 | 最大的沒人去區域 | 可能卡住 | 掉出地圖 | 每分鐘撿物品 |",
           "|---|---|---|---|---|---|---|---|---|"]
    for s in rows:
        dz = s["dead_zones"][0] if s["dead_zones"] else None
        dzs = f"{dz['area']:.0f} m² @ ({dz['x']:.0f}, {dz['y']:.0f}, {dz['z']:.0f})" if dz else "-"
        out.append(f"| {s['map']} | {s['kills_per_min']:.1f} | {s['env_deaths']} | {s['spawn_deaths']} | {pct(s['coverage'])} "
                   f"| {dzs} | {s['stuck']} | {s.get('fell_out', '-')} | {s['pickups_per_min']:.1f} |")
    out += ["", "## 武器擊殺佔比 (對拿勝率)", "",
            "| 地圖 | " + " | ".join(n for _, n in WEAPONS) + " |",
            "|---|" + "---|" * len(WEAPONS)]
    for s in rows:
        cells = []
        for wid, _ in WEAPONS:
            w = s["weapons"].get(wid, {})
            k, lo = w.get("kills", 0), w.get("losses", 0)
            share = k / max(s["pvp"], 1)
            cells.append(f"{pct(share)} ({pct(k / (k + lo))})" if k + lo else "-")
        out.append(f"| {s['map']} | " + " | ".join(cells) + " |")
    out += ["", "## 交戰距離 (玩家擊殺)", "",
            "| 地圖 | 0~5 m | 5~10 m | 10~20 m | 20~40 m | 40 m 以上 |", "|---|---|---|---|---|---|"]
    for s in rows:
        h = s["dist_hist"]
        n = max(sum(h), 1)
        out.append(f"| {s['map']} | " + " | ".join(pct(x / n) for x in h) + " |")
    out += ["", "## 強力物品被撿次數", "", "| 地圖 | Mega | 紅甲 | 黃甲 |", "|---|---|---|---|"]
    for s in rows:
        c = {k: 0 for k in POWER_ITEMS}
        for it in s["items"]:
            if it["item"] in c:
                c[it["item"]] += it["count"]
        out.append(f"| {s['map']} | " + " | ".join(str(c[k]) for k in POWER_ITEMS) + " |")
    out += ["", "## 環境死亡原因", "",
            "剛出生 = 出生 3 秒內；被打下去 = 死前 2 秒內受過傷；跳失敗 = 死前 1.5 秒內跳過；其他算走或滑出去。", "",
            "| 地圖 | 環境死亡 | 剛出生 | 被打下去 | 跳失敗 | 走或滑出去 |", "|---|---|---|---|---|---|"]
    for s in rows:
        k = s.get("env_kinds")
        cells = [str(k[x]) for x in ("spawn", "hit", "jump", "walk")] if k else ["-"] * 4
        out.append(f"| {s['map']} | {s['env_deaths']} | " + " | ".join(cells) + " |")
    out += ["", "## 強力物品撿到後活過 5 秒 (活過 / 被撿)", "", "| 地圖 | Mega | 紅甲 | 黃甲 |", "|---|---|---|---|"]
    for s in rows:
        pw = s.get("power", {})
        out.append(f"| {s['map']} | " + " | ".join(
            f"{pw[k]['kept']} / {pw[k]['pickups']}" if k in pw else "-" for k in POWER_ITEMS) + " |")
    prows = [(s["map"], q) for s in rows for q in s.get("pads", [])]
    if prows:
        out += ["", "## 跳台", "", "落到目標 = 落在跳台預定落點那一層、水平 6 m 內。", "",
                "| 地圖 | 跳台 | 起跳 | 落到目標 | 落在別處 | 掉進危險區 | 空中被打死 |", "|---|---|---|---|---|---|---|"]
        out += [f"| {m} | {q['name']} | {q['launches']} | {q['landed']} | {q['missed']} | {q['fell']} | {q['shot']} |"
                for m, q in prows]
    zrows = [(s["map"], z) for s in rows for z in s.get("zones", [])]
    if zrows:
        out += ["", "## 分析區域 (佈局的 STAT_ZONES)", "",
                "| 地圖 | 區域 | 進入 | 停留時間 | 平均每次 | 換層 (上 / 下) | 每分鐘換層 | 同層離開 | 在裡面死亡 |",
                "|---|---|---|---|---|---|---|---|---|"]
        for m, z in zrows:
            minutes = next(s["seconds"] for s in rows if s["map"] == m) / 60
            out.append(f"| {m} | {z['name']} | {z['visits']} | {pct(z['share'])} | {z['mean_visit']:.1f} s "
                       f"| {z['changed']} ({z['up']} / {z['down']}) | {z['changed'] / minutes:.1f} | {z['same']} | {z['died']} |")
    out += ["", "## 出生點", "", "| 地圖 | 出生點數 | 沒用過的 | 出生 3 秒內死亡最多的 |", "|---|---|---|---|"]
    for s in rows:
        sp = s["spawns"]
        unused = sum(1 for x in sp if x["uses"] == 0)
        worst = max(sp, key=lambda x: x["spawn_deaths"]) if sp else None
        ws = f"#{sp.index(worst)} ({worst['x']:.0f}, {worst['y']:.0f}, {worst['z']:.0f}) {worst['spawn_deaths']} 次" \
            if worst and worst["spawn_deaths"] else "-"
        out.append(f"| {s['map']} | {len(sp)} | {unused} | {ws} |")
    out += ["", "每張的細節在 `<id>.md`，圖在 `<id>_heat.png`、`<id>_deaths.png`。", ""]
    print("\n".join(out))


if __name__ == "__main__":
    main()
