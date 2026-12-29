#!/usr/bin/env bash
# Headless multiplayer integration tests using local server and client processes.
#   bash tests/net_test.sh
cd "$(dirname "$0")/.." || exit 1
# A shared lock also protects standalone invocations from concurrent network tests.
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-net-${UID}.lock" 8 || { echo "Another aho-qk network test is running." >&2; exit 1; }
cleanup() {
	stop_children
	release_lock
}
. tests/net/processes.sh
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
GODOT_BIN=${GODOT_BIN:-godot}
PORT=27990
LOG=${AHOQK_NET_LOG_DIR:-$(mktemp -d)} || exit 1
mkdir -p -- "$LOG" || exit 1
. tests/with_test_data.sh
isolate_test_data "$LOG" || exit 1
echo "Network subprocess output: $LOG"
fail=0
check() { if [ "$2" = "1" ]; then echo "PASS  $1  ($3)"; else echo "FAIL  $1  ($3)"; fail=1; fi; }

compare() {   # Compare mover FINAL against watcher LASTSEEN.
	local f=$(grep -h "FINAL" "$1" | awk '{print $3,$4,$5}')
	local s=$(grep -h "LASTSEEN" "$2" | awk '{print $3,$4,$5}')
	python3 -c "
import sys,math
f=[float(x) for x in '$f'.split()] if '$f' else None
s=[float(x) for x in '$s'.split()] if '$s' else None
if not f or not s: print('0 missing'); sys.exit()
d=math.dist(f,s); print(('1' if d<0.05 else '0'), 'diff=%.4f m'%d)"
}

run_case() {   # $1 case name, remaining arguments go to the watcher.
	local name=$1
	shift
	start_child "$LOG/$name.B" 30 -s tests/net/net_client.gd -- --role watcher --name B --watch A --port $PORT --expect 2 "$@"
	local wpid=$child_pid
	if [ "${1:-}" = "--host" ]; then
		wait_for_log "$wpid" "Server started:" 15
	fi
	start_child "$LOG/$name.A" 30 -s tests/net/net_client.gd -- --role mover --name A --port $PORT --expect 2
	local mpid=$child_pid
	wait_children "$mpid" "$wpid"
	grep -h "^A \|^B " "$LOG/$name.A" "$LOG/$name.B" | grep -v LASTSEEN | sed "s/^/    /"
	read ok msg <<< "$(compare "$LOG/$name.A" "$LOG/$name.B")"
	check "$name: remote position matches" "$ok" "$msg"
	check "$name: both peers see two players" "$([ $(grep -h 'NAMES A,B' "$LOG/$name.A" "$LOG/$name.B" | wc -l) = 2 ] && echo 1)" "A,B"
	check "$name: remote character model exists" "$(grep -q 'REMOTE_MODEL true' "$LOG/$name.B" && echo 1)" ""
	check "$name: remote character, weapon, and run animation" "$(grep -q 'REMOTE_LOOK char=scout weapon=gauntlet run=true' "$LOG/$name.B" && echo 1)" "$(grep -h 'REMOTE_LOOK' "$LOG/$name.B")"
	check "$name: departure removes player" "$(grep -q 'GONE true' "$LOG/$name.B" && echo 1)" ""
	# Direct test quit() can report resources leaked at exit; exclude that known shutdown report here.
	local errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG/$name".* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
	check "$name: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"
	check "$name: Players contains only players" "$([ $(grep -h 'PLAYERS_CHILDREN 2' "$LOG/$name.A" "$LOG/$name.B" | wc -l) = 2 ] && echo 1)" ""
}

echo "== Dedicated server"
start_child "$LOG/server" 40 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
run_case dedicated
grep -E " I net[[:space:]]" "$LOG/server" | sed "s/^/    /"
stop_process $SPID

echo "== Listen server (B hosts, A joins)"
run_case listen --host

combat_case() {   # $1 case name, $2 server mode.
	local name=$1 bpid spid=""
	if [ "$2" = dedicated ]; then
		start_child "$LOG/$name.S" 40 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0 --log-level debug
		spid=$child_pid
		wait_for_log "$spid" "Server started:" 15
		start_child "$LOG/$name.B" 35 -s tests/net/net_combat.gd -- --role target --name B --port $PORT
		bpid=$child_pid
	else
		start_child "$LOG/$name.B" 35 -s tests/net/net_combat.gd -- --role target --name B --port $PORT --host --log-level debug
		bpid=$child_pid
		wait_for_log "$bpid" "Server started:" 15
	fi
	start_child "$LOG/$name.A" 35 -s tests/net/net_combat.gd -- --role shooter --name A --port $PORT
	wait_children "$child_pid"
	wait_children "$bpid"
	[ -n "$spid" ] && { stop_process $spid; }
	grep -h "^A \|^B " "$LOG/$name.A" "$LOG/$name.B" | sed "s/^/    /"
	local B="$LOG/$name.B" A="$LOG/$name.A"
	check "$name: victim receives knockback" "$(awk '/^B PUSHED/{print ($3>0.5)}' "$B")" "$(grep -h '^B PUSHED' "$B")"
	check "$name: shooter sees dead/hidden proxy" "$(grep -q '^A PROXY_DEAD true' "$A" && grep -q '^A PROXY_HIDDEN true' "$A" && echo 1)" ""
	local authority="$B"
	if [ "$2" = dedicated ]; then authority="$LOG/$name.S"; fi
	python3 tests/net/combat_checks.py "$name" "$A" "$B" "$authority" || fail=1
	check "$name: 14 m fall deals authoritative 10 damage" "$(awk '/^A FALL/{split($3,a,"=");split($4,b,"="); print (a[2]-b[2]==10)}' "$A")" "$(grep -h '^A FALL' "$A")"
	check "$name: auto-respawn after five seconds elsewhere with 125 health" "$(grep -qE '^B RESPAWN hp=125.0' "$B" && awk '/^B RESPAWN/{split($4,m,"=");print (m[2]>4)}' "$B")" "$(grep -h '^B RESPAWN' "$B")"
	check "$name: first post-respawn health tick decays to 124" "$(grep -qx 'B POST_RESPAWN hp=124.0' "$B" && echo 1)" "$(grep '^B POST_RESPAWN' "$B")"
	check "$name: shooter sees respawned proxy" "$(grep -q '^A PROXY_RESPAWNED true visible=true' "$A" && echo 1)" ""
	if [ "$2" = dedicated ]; then
		check "$name: first remote shot at the new spawn is accepted" "$([ "$(grep -c 'Shot accepted: shooter=B weapon=mg' "$LOG/$name.S")" -eq 1 ] && echo 1)" ""
		check "$name: server rejects a second shot before the cooldown" "$(grep -q 'Shot rejected: shooter=B weapon=mg reload not complete' "$LOG/$name.S" && echo 1)" ""
	fi

}

echo "== Combat (dedicated server)"
combat_case combat_dedicated dedicated
echo "== Combat (victim hosts)"
combat_case combat_listen listen

echo "== Stalls (dedicated server)"
start_child "$LOG/stall.S" 40 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0 --log-level debug
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/stall.C" 35 -s tests/net/net_stall.gd -- --name Z --port $PORT
wait_children "$child_pid"
stop_process $SPID
S="$LOG/stall.S"; C="$LOG/stall.C"
grep -h "^Z " "$C" | sed "s/^/    /"
check "stall: server follows the clock of a client that froze" "$(grep -q 'Clock resynchronized: player=Z' "$S" && echo 1)" "$(grep -oh 'lost_ms=.*' "$S" | head -1)"
check "stall: a late weapon change is repeated until both agree" "$(grep -q '^Z LATE_SWITCH weapon=mg' "$C" && grep -q 'Weapon change rejected: player=Z' "$S" && echo 1)" "$(grep -h '^Z LATE_SWITCH' "$C")"
check "stall: a weapon the server never gave is put away once" "$(grep -q '^Z NOT_OWNED weapon=mg ammo=0' "$C" && [ "$(grep -c 'Weapon change rejected: player=Z' "$S")" -eq 2 ] && echo 1)" "$(grep -h '^Z NOT_OWNED' "$C")"
fired=$(awk '/^Z TOTAL/{split($3,f,"="); print f[2]}' "$C"); accepted=$(grep -c 'Shot accepted: shooter=Z weapon=mg' "$S")
check "stall: every shot after a stall and a late change counts" "$([ "${fired:-0}" -ge 15 ] && [ "$fired" = "$accepted" ] && echo 1)" "fired=$fired accepted=$accepted"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/stall.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "stall: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Split screen (host plus 2P and remote client)"
start_child "$LOG/split.H" 40 -s tests/net/net_split.gd -- --role host --port $PORT
HPID=$child_pid
wait_for_log "$HPID" "Server started:" 15
start_child "$LOG/split.C" 35 -s tests/net/net_split.gd -- --role client --port $PORT
wait_children "$child_pid"
wait_children "$HPID"
H="$LOG/split.H"; C="$LOG/split.C"
grep -h "^HOST \|^CLIENT " "$H" "$C" | sed "s/^/    /"
check "split: client sees 2P name/model" "$(grep -q '^CLIENT SEE_P2 name=二號 model=true local=false' "$C" && echo 1)" ""
check "split: client observes gamepad-driven 2P motion" "$(awk '/^CLIENT P2_MOVED/{print ($3>5)}' "$C")" "$(grep -h '^CLIENT P2_MOVED' "$C")"
check "split: remote kill applies authoritative 2P health/score" "$(grep -q '^HOST P2 hp=0 dead=true guest_deaths=1' "$H" && grep -q '^CLIENT SCORE frags=1' "$C" && grep -q '^CLIENT P2_PROXY_DEAD true' "$C" && echo 1)" "$(grep -h '^HOST P2 \|^CLIENT SCORE' "$H" "$C" | tr '\n' ' ')"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/split.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "split: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Items (dedicated server)"
start_child "$LOG/items.S" 60 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/items.A" 50 -s tests/net/net_items.gd -- --role a --name A --port $PORT
APID=$child_pid
wait_for_log "$APID" "A LOADOUT" 15
start_child "$LOG/items.B" 50 -s tests/net/net_items.gd -- --role b --name B --port $PORT
BPID=$child_pid
wait_for_log "$APID" "A DONE" 40
start_child "$LOG/items.C" 20 -s tests/net/net_items.gd -- --role c --name C --port $PORT
wait_children "$child_pid"
wait_children "$APID" "$BPID"; stop_process $SPID
A="$LOG/items.A"; B="$LOG/items.B"; C="$LOG/items.C"
grep -h "^A \|^B \|^C " "$A" "$B" "$C" | grep -v DONE | sed "s/^/    /"
check "items: spawn loadout gauntlet and machinegun 100" "$(grep -q '^A LOADOUT gauntlet:-1,mg:100 current=mg' "$A" && echo 1)" ""
check "items: rocket pickup grants 10 and autoswitches" "$(grep -q '^A GOT_RL gauntlet:-1,mg:100,rl:10 current=rl' "$A" && echo 1)" ""
check "items: rocket ammo adds five" "$(grep -q '^A AMMO_RL 15' "$A" && echo 1)" ""
check "items: rail 10 plus ammo 10" "$(grep -q '^A RG 20' "$A" && echo 1)" ""
check "items: red armor 100 and Mega +100" "$(grep -q '^A VITALS armor=100 health_gain=' "$A" && awk '/^A VITALS/{split($4,g,"=");print (g[2]>=70)}' "$A")" "$(grep -h '^A VITALS' "$A")"
check "items: Health25 rejected above 100 health" "$(grep -q 'available=true' <(grep '^A HEALTH25' "$A") && echo 1)" "$(grep -h '^A HEALTH25' "$A")"
# Armor is exactly ceil(50 * 0.66) = 33. Health is 17, plus at most one decay point in the 0.4 s wait.
check "items: half self-damage then 66 percent armor absorption" "$(awk '/^A ARMOR_ABSORB/{split($3,a,"=");split($4,h,"="); print (a[2]==33 && h[2]>=17 && h[2]<=18)}' "$A")" "$(grep -h '^A ARMOR_ABSORB' "$A")"
check "items: repeated weapon pickup grants only one ammo" "$(grep -q '^A RG_AGAIN 21' "$A" && echo 1)" ""
check "items: empty ammo switches to best weapon" "$(grep -q '^A OUT_OF_AMMO rg=0 current=rl' "$A" && echo 1)" "$(grep -h '^A OUT_OF_AMMO' "$A")"
check "items: unavailable pickup cannot be collected" "$(grep -q '^B CONTESTED owned_rl=false available=false' "$B" && echo 1)" ""
check "items: weapon respawns after five seconds" "$(awk '/^B RL_RESPAWN/{split($3,t,"=");print (t[2]>3.5 && t[2]<5.5)}' "$B")" "$(grep -h '^B RL_RESPAWN' "$B")"
check "items: another player collects respawned weapon" "$(grep -q '^B B_GOT_RL .*rl:10' "$B" && echo 1)" ""
check "items: remote red armor disappearance" "$(grep -q '^B SEES_BODY_TAKEN true' "$B" && echo 1)" ""
check "items: late joiner receives current item state" "$(grep -q '^C LATE rl=true body=false health=true' "$C" && echo 1)" "$(grep -h '^C LATE' "$C")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/items.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "items: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Powerups and death drops (host plus client)"
start_child "$LOG/drops.H" 40 -s tests/net/net_powerups.gd -- --role host --port $PORT
HPID=$child_pid
wait_for_log "$HPID" "Server started:" 15
start_child "$LOG/drops.C" 35 -s tests/net/net_powerups.gd -- --role client --port $PORT
wait_children "$child_pid"
wait_children "$HPID"
H="$LOG/drops.H"; C="$LOG/drops.C"
grep -h "^HOST \|^CLIENT " "$H" "$C" | sed "s/^/    /"
check "drops: client receives its powerup" "$(grep -q '^CLIENT QUAD true scale=3' "$C" && echo 1)" ""
check "drops: both peers see the weapon and powerup" "$(grep -q '^HOST DROPS quad,weapon_rl' "$H" && grep -q '^CLIENT DROPS quad,weapon_rl quad=false' "$C" && echo 1)" "$(grep -h ' DROPS' "$H" "$C" | tr '\n' ' ')"
check "drops: both peers agree on the landing spot" "$(awk '/ QUAD_AT /{n++; x[n]=$3; y[n]=$4; z[n]=$5} END{print (n==2 && (x[1]-x[2])^2+(y[1]-y[2])^2+(z[1]-z[2])^2<0.04)}' "$H" "$C")" "$(grep -h ' QUAD_AT' "$H" "$C" | tr '\n' ' ')"
check "drops: collecting updates both peers" "$(grep -q '^HOST HOST_QUAD true' "$H" && grep -q '^CLIENT AFTER weapon_rl host_quad=true' "$C" && echo 1)" "$(grep -h '^CLIENT AFTER' "$C")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/drops.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "drops: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Match flow (frag limit two)"
start_child "$LOG/match.S" 60 -- --server --map arena --port $PORT --fraglimit 2 --timelimit 0 --countdown 5 --intermission 3
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/match.A" 50 -s tests/net/net_match.gd -- --role a --name A --port $PORT --scenario limit
APID=$child_pid
wait_for_log "$APID" "A ALONE phase=0" 15
start_child "$LOG/match.B" 50 -s tests/net/net_match.gd -- --role b --name B --port $PORT --time 40
BPID=$child_pid
wait_children "$APID"; stop_process $BPID; stop_process $SPID
A="$LOG/match.A"
grep -h "^A " "$A" | sed "s/^/    /"; grep -E " I match[[:space:]]" "$LOG/match.S" | sed "s/^/    /"
check "match: lone player remains in warmup" "$(grep -q '^A ALONE phase=0' "$A" && echo 1)" ""
check "match: second player starts countdown" "$(grep -q '^A COUNTDOWN true' "$A" && echo 1)" "$(grep -h '^A COUNTDOWN' "$A")"
check "match: warmup kills do not score" "$(grep -q '^A WARMUP_KILL killed=true frags=0 deaths_b=0' "$A" && echo 1)" "$(grep -h '^A WARMUP_KILL' "$A")"
check "match: reset health/loadout/statistics/scores and separate spawns" "$(grep -q '^A START true hp=12[345] rg_owned=false current=mg stats=0 frags=0 b_alive=true apart=true' "$A" && echo 1)" "$(grep -h '^A START' "$A")"
check "match: live kills score" "$(grep -q '^A KILL1 true frags=1 phase=2' "$A" && echo 1)" "$(grep -h '^A KILL1' "$A")"
check "match: frag limit ends match with A winning" "$(grep -q '^A END true winner_me=true frags=2' "$A" && echo 1)" "$(grep -h '^A END' "$A")"
check "match: intermission blocks movement and fire" "$(awk '/^A FROZEN/{split($3,m,"=");split($4,s,"=");print (m[2]<0.05 && s[2]==0)}' "$A")" "$(grep -h '^A FROZEN' "$A")"
check "match: intermission leads to next countdown" "$(grep -q '^A NEXT true' "$A" && echo 1)" ""
check "match: start/remaining-frag announcements" "$(grep -q '^A SAID 開打！|剩 1 殺' "$A" && echo 1)" "$(grep -h '^A SAID' "$A")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/match.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "match: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Match flow (tied time limit -> sudden death)"
start_child "$LOG/ot.S" 60 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0.1 --countdown 1 --intermission 3
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/ot.A" 40 -s tests/net/net_match.gd -- --role a --name A --port $PORT --scenario overtime
APID=$child_pid
wait_for_log "$APID" "Connected; awaiting map:" 15
start_child "$LOG/ot.B" 40 -s tests/net/net_match.gd -- --role b --name B --port $PORT --time 30
BPID=$child_pid
wait_children "$APID"; stop_process $BPID; stop_process $SPID
A="$LOG/ot.A"
grep -h "^A " "$A" | sed "s/^/    /"
check "overtime: six-second match clock" "$(awk '/^A PLAYING true/{split($4,t,"=");print (t[2]>4.5 && t[2]<=6.0)}' "$A")" "$(grep -h '^A PLAYING' "$A")"
check "overtime: 0:0 time limit enters sudden death" "$(grep -q '^A OVERTIME true phase=2' "$A" && echo 1)" "$(grep -h '^A OVERTIME' "$A")"
check "overtime: next kill ends match" "$(grep -q '^A OT_END killed=true true winner_me=true' "$A" && echo 1)" "$(grep -h '^A OT_END' "$A")"
check "overtime: sudden-death announcement" "$(grep -q '驟死賽' <(grep '^A SAID' "$A") && echo 1)" "$(grep -h '^A SAID' "$A")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/ot.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "overtime: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Bots (dedicated server --bots 2)"
start_child "$LOG/bots.S" 70 -- --server --map arena --port $PORT --fraglimit 0 --timelimit 0 --bots 2 --botskill 5
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/bots.H" 65 -s tests/net/net_bots.gd -- --name H --port $PORT
wait_children "$child_pid"
stop_process $SPID
H="$LOG/bots.H"
grep -h "^H " "$H" | sed "s/^/    /"
check "bots: two visible bots marked on scoreboard" "$(grep -q '^H SEE_BOTS 2 score_bots=2' "$H" && echo 1)" ""
check "bots: motion and character models" "$(grep -q '^H BOTS_MOVED 2 models=2' "$H" && echo 1)" "$(grep -h '^H BOTS_MOVED' "$H")"
check "bots: LAN counts humans and bots separately" "$(grep -q '^H LAN players=1 bots=2' "$H" && echo 1)" "$(grep -h '^H LAN' "$H")"
# A rail shot goes through both bots when they stand in line.
check "bots: killing bot scores" "$(grep -qE '^H KILLED_BOT true frags=[12] bot_deaths=1' "$H" && echo 1)" "$(grep -h '^H KILLED_BOT' "$H")"
check "bots: bots damage and kill players" "$(grep -q '^H HURT_BY_BOT true died=true by_bot=true' "$H" && echo 1)" "$(grep -h '^H HURT_BY_BOT' "$H")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/bots.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "bots: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== Map (client follows server Foundry selection)"
start_child "$LOG/map.S" 40 -- --server --map foundry2 --port $PORT --fraglimit 0 --timelimit 0 --bots 2
SPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
start_child "$LOG/map.M" 30 -s tests/net/net_map.gd -- --name M --port $PORT
wait_children "$child_pid"
stop_process $SPID
M="$LOG/map.M"
check "map: client loads Foundry and spawns grounded" "$(grep -q '^M MAP foundry2 items=36 spawned=true on_floor=true' "$M" && echo 1)" "$(grep -h '^M MAP' "$M")"
check "map: bots visible" "$(grep -q '^M BOTS 2' "$M" && echo 1)" "$(grep -h '^M BOTS' "$M")"
check "map: LAN listing includes map name" "$(grep -q '^M LAN map=熔爐' "$M" && echo 1)" "$(grep -h '^M LAN' "$M")"
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/map.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "map: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

echo "== LAN discovery"
start_child "$LOG/disc.S" 40 -- --server --map arena --port $PORT --name 測試房
SPID=$child_pid
start_child "$LOG/disc.H" 40 -s tests/net/net_discovery.gd -- --role host --name Bob --port $((PORT+1)) --time 9
HPID=$child_pid
wait_for_log "$SPID" "Server started:" 15
wait_for_log "$HPID" "Server started:" 15
start_child "$LOG/disc.F" 40 -s tests/net/net_discovery.gd -- --role find --name F
wait_children "$child_pid"
wait_children "$HPID"; stop_process $SPID
F="$LOG/disc.F"
grep -h "^F " "$F" | sed "s/^/    /"
check "discovery: listener binds port" "$(grep -q "^F BIND_ERROR ''" "$F" && echo 1)" ""
check "discovery: find dedicated and listen servers" "$(awk '/^F FOUND/{split($4,a,"=");print ($3==2 && a[2]<=2.0)}' "$F")" "$(grep -h '^F FOUND' "$F")"
check "discovery: room details match" "$(grep -q '^F ROOM name=測試房 players=0/8 rules=先到 20 殺 · 10 分鐘 phase=熱身 ip=.* port='$PORT "$F" && grep -q '^F ROOM name=Bob 的房間 players=1/8 rules=自由模式 phase=自由 ip=.* port='$((PORT+1)) "$F" && echo 1)" ""
check "discovery: join from listing" "$(grep -q '^F JOINED true' "$F" && echo 1)" ""
check "discovery: player count updates" "$(grep -q '^F PLAYERS_UPDATED 1' "$F" && echo 1)" "$(grep -h '^F PLAYERS_UPDATED' "$F")"
check "discovery: closed rooms expire" "$(grep -q '^F EXPIRED true' "$F" && echo 1)" ""
errs=$(grep -hE "SCRIPT ERROR|^ERROR" "$LOG"/disc.* | grep -v "leaked at exit" | sort -u | head -3 | tr '\n' ' ')
check "discovery: no engine/script errors" "$([ -z "$errs" ] && echo 1)" "$errs"

# Retain raw logs so server and client diagnostics remain reviewable.
raw_errors=$(grep -d skip -hE 'SCRIPT ERROR|^ERROR' "$LOG"/* | grep -v 'leaked at exit' || true)
check "all subprocesses: no engine/script errors" "$([ -z "$raw_errors" ] && echo 1)" "$raw_errors"
[ $fail = 0 ] && echo "ALL PASS" || echo "FAILURES"
exit $fail
