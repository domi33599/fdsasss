extends Node
## Game state, simulation, actions, alien raids, player movement (port of the web version's logic).

const T := 32
const MW := 26
const MH := 22
const SAVE_PATH := "user://alien_farm_save_v1.json"

var S: Dictionary = {}
var ui = null                 # ui.gd (set by main)

var aliens: Array = []
var shots: Array = []
var particles: Array = []
var weather: Array = []
var raid = null
var blast_cd = 0.0
var busy = false
var started = false
var modal_open = false
var overlay = false
var world_time = 0.0
var flash = 0.0
var bolt_t = 12.0
var player_anim = 0.0
var walk_t = 0.0
var moving = false
var mouse = {"x": 0.0, "y": 0.0, "moved": 0, "tile": null, "over": false}
var cam = Vector2.ZERO
var W = 640
var H = 360
var SCALE = 2
var _fr_key = ""
var _fr: Array = []

# ============================================================ UTIL
func has(id) -> bool:
    return id != null and S.research.has(id)

func fmt(n) -> String:
    var s = str(int(floor(float(n))))
    var neg = s.begins_with("-")
    if neg:
        s = s.substr(1)
    var out = ""
    while s.length() > 3:
        out = "," + s.substr(s.length() - 3) + out
        s = s.substr(0, s.length() - 3)
    return ("-" if neg else "") + s + out

func cur_tool() -> Dictionary:
    var id = S.hotbar[int(S.tool)]
    if id != null and D.TOOL_BY.has(id):
        return D.TOOL_BY[id]
    return D.HAND

func toast(msg: String, col: String = "#dff6ff", ms: int = 3200) -> void:
    if ui:
        ui.toast(msg, col, ms)

func float_text(x: float, y: float, txt: String, col: String) -> void:
    if ui:
        ui.float_text(x, y, txt, col)

func unlocked(id: String) -> bool:
    return D.CROPS[id].req == null or has(D.CROPS[id].req)

# ============================================================ STATE
func new_state() -> Dictionary:
    var s = {
        "v": 1, "credits": 120, "data": 0, "time": 6.0, "planet": "frigia", "planets": ["frigia"],
        "inv": {}, "seeds": {"tuber": 8}, "items": {"pest": 2, "fert": 0, "sprinkler": 0, "fence": 0, "turret": 0},
        "res": {"stone": 0, "crystal": 0},
        "water": 15, "research": {}, "earned": 0, "harvested": 0, "firstHarvest": {},
        "market": {}, "farms": {}, "tool": 0, "seed": "tuber", "hint": 0, "won": false,
        "hotbar": D.DEFAULT_HOTBAR.duplicate(), "farmV": 3, "nextRaid": null,
        "player": {"x": 4.0 * T + T, "y": 4.0 * T + 20, "dir": 0},
    }
    for id in D.CROP_IDS:
        var hist = []
        hist.resize(24)
        hist.fill(1.0)
        s.market[id] = {"m": 1.0, "target": 1.0, "hist": hist}
    return s

func gen_farm(pid: String) -> Dictionary:
    var P = D.PLANETS[pid]
    var R = RandomNumberGenerator.new()
    R.seed = pid.length() * 977 + pid.unicode_at(0) * 31
    var tiles = []
    for y in MH:
        for x in MW:
            var t = {"t": "g", "fert": clampf(P.fert + (R.randf() - 0.5) * 30.0, 10.0, 100.0), "moist": 0.0, "crop": null, "last": null,
                "o": null, "d": null, "st": null, "spr": false, "fence": null, "tur": null}
            if x == 0 or y == 0 or x == MW - 1 or y == MH - 1:
                t.t = "b"
                t.o = P.border[R.randi() % 4]
            elif y == 5:
                t.t = "p"
            elif D.plot_at(x, y) >= 0:
                if D.plot_at(x, y) != 0:
                    t.t = "w"
                    t.o = P.wild[R.randi() % 4] if R.randf() < 0.28 else null
            elif D.is_path_tile(x, y):
                t.t = "p"
            elif R.randf() < 0.22:
                t.d = [2, 2] if R.randf() < 0.5 else [3, 2]
            tiles.append(t)
    for st in D.STRUCTS:
        for y in range(st.y, st.y + st.h):
            for x in range(st.x, st.x + st.w):
                var t = tiles[y * MW + x]
                t.t = "x"
                t.st = st.id
                t.d = null
    for l in D.LAMPS:
        var t = tiles[l[1] * MW + l[0]]
        t.t = "x"
        t.st = "lamp"
        t.d = null
    for st in D.STRUCTS:   # keep doors clear of decor
        tiles[(st.y + st.h) * MW + st.x].d = null
    return {"tiles": tiles, "clears": 0, "plots": [true, false, false, false, false, false]}

func farm(pid = null) -> Dictionary:
    if pid == null:
        pid = S.planet
    if not S.farms.has(pid):
        S.farms[pid] = gen_farm(pid)
    return S.farms[pid]

func tile_at(x: int, y: int, f = null):
    if x < 0 or y < 0 or x >= MW or y >= MH:
        return null
    if f == null:
        f = farm()
    return f.tiles[y * MW + x]

func plot_open(i: int, pid = null) -> bool:
    return i >= 0 and bool(farm(pid).plots[i])

func in_farm(x: int, y: int) -> bool:
    return plot_open(D.plot_at(x, y))

func open_plot_count() -> int:
    var n = 0
    for p in farm().plots:
        if p:
            n += 1
    return n

func next_plot_cost() -> int:
    return D.PLOT_COST[mini(D.PLOT_COST.size() - 1, open_plot_count())]

func save() -> void:
    var f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if f:
        f.store_string(JSON.stringify(S))

func load_state():
    if not FileAccess.file_exists(SAVE_PATH):
        return null
    var txt = FileAccess.get_file_as_string(SAVE_PATH)
    var s = JSON.parse_string(txt)
    if s is Dictionary and int(s.get("v", 0)) == 1:
        return s
    return null

func delete_save() -> void:
    if FileAccess.file_exists(SAVE_PATH):
        DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func fix_items() -> void:
    var items = {"pest": 0, "fert": 0, "sprinkler": 0, "fence": 0, "turret": 0}
    items.merge(S.get("items", {}), true)
    S.items = items
    var res = {"stone": 0, "crystal": 0}
    res.merge(S.get("res", {}), true)
    S.res = res
    for k in S.research.keys():
        if not D.RES.has(k):
            S.research.erase(k)
    if not (S.get("hotbar") is Array) or S.hotbar.size() != 10:
        S.hotbar = D.DEFAULT_HOTBAR.duplicate()
        S.tool = 0
    if not S.has("nextRaid"):
        S.nextRaid = null
    if int(S.get("farmV", 0)) != 3:
        S.farms = {}
        S.farmV = 3
        S.player.x = 6.0 * T + 16
        S.player.y = 6.0 * T + 24
    # JSON numbers come back as floats: normalize the integer ones
    S.tool = int(S.tool)
    S.player.dir = int(S.player.dir)
    _fr_key = ""

# ============================================================ TIME / SIM
func day() -> int:
    return int(floor(S.time / 24.0)) + 1

func hour_of_day() -> float:
    return fmod(S.time, 24.0)

func season() -> int:
    return int(floor((day() - 1) / 7.0)) % 4

func day_in_season() -> int:
    return (day() - 1) % 7 + 1

func grow_mult(id: String, pid: String) -> float:
    return D.PLANETS[pid].grow * (1.25 if D.CROPS[id].seasons.has(season()) else 0.85)

func regen_rate() -> float:
    return 1.0 if has("nitro") else 0.5

func tick_hour() -> void:
    var hod = int(round(S.time)) % 24
    for pid in S.farms.keys():
        sim_farm(pid, hod)
    for id in D.CROP_IDS:   # galactic market
        var m = S.market[id]
        m.target = clampf(m.target + (randf() - 0.5) * 0.09, 0.6, 1.6)
        m.m = clampf(m.m + (m.target - m.m) * 0.08 + (randf() - 0.5) * 0.035, 0.4, 2.2)
        m.hist.append(m.m)
        if m.hist.size() > 48:
            m.hist.pop_front()
    if hod == 6:
        daily_events()

func sim_farm(pid: String, hod: int) -> void:
    var P = D.PLANETS[pid]
    var f = S.farms[pid]
    var dry: float = (1.3 if season() == 3 else 1.0) / P.moistH
    for y in MH:
        for x in MW:
            var t = f.tiles[y * MW + x]
            if t.spr and (hod == 6 or hod == 16):
                var R = 2 if has("sprinkler2") else 1
                for dy in range(-R, R + 1):
                    for dx in range(-R, R + 1):
                        var n = tile_at(x + dx, y + dy, f)
                        if n and n.t == "s":
                            n.moist = 1.0
                if pid == S.planet:
                    burst((x + 0.5) * T, (y + 0.5) * T, 14, "#7ff0ff", 1, 50)
            if t.t != "s":
                continue
            t.moist = maxf(0.0, t.moist - dry)
            var c = t.crop
            if c == null:
                t.fert = minf(100.0, t.fert + regen_rate())
                continue
            if c.dead:
                continue
            c.tot += 1
            if c.pest > 0:
                c.pest += 1
                if c.pest >= 30:
                    c.dead = true
                    c.pest = 0
                    if pid == S.planet:
                        toast("%s이(가) 해충 때문에 시들었습니다" % D.CROPS[c.id].n, "#ff7a9a")
                elif randf() < 0.035:
                    var d = [[1, 0], [-1, 0], [0, 1], [0, -1]][randi() % 4]
                    var n = tile_at(x + d[0], y + d[1], f)
                    if n and n.crop and not n.crop.dead and not n.crop.pest:
                        n.crop.pest = 1
                continue
            if t.moist > 0:
                c.g += grow_mult(c.id, pid)
                c.wet += 1
            var ripe: bool = c.g >= D.CROPS[c.id].hours
            if not ripe:
                var pc: float = 0.0035 * P.pest * (1.6 if season() == 3 else 1.0) * (1.6 if t.fert < 30 else 1.0)
                if randf() < pc:
                    c.pest = 1
                    if pid == S.planet:
                        toast("해충 발생! 농약으로 퇴치하세요", "#c6ff5a")

func daily_events() -> void:
    for pid in S.farms.keys():   # random pest swarm encounter
        var P = D.PLANETS[pid]
        if randf() < 0.12 * P.pest:
            var crops = []
            for t in S.farms[pid].tiles:
                if t.crop and not t.crop.dead and not t.crop.pest and t.crop.g < D.CROPS[t.crop.id].hours:
                    crops.append(t)
            if crops.size():
                var n = mini(crops.size(), 2 + randi() % 4)
                for i in n:
                    var k = randi() % crops.size()
                    crops[k].crop.pest = 1
                    crops.remove_at(k)
                toast("[경보] %s에 외계 해충 떼 출현! (%d곳)" % [P.n, n], "#c6ff5a", 6000)
    if randf() < 0.3:
        var pool = []
        for id in D.CROP_IDS:
            if unlocked(id):
                pool.append(id)
        var id = pool[randi() % pool.size()]
        S.market[id].target = 1.9
        toast("은하 시장: %s 수요 급증!" % D.CROPS[id].n, "#ffe066", 6000)
    if day_in_season() == 1:
        toast("%s이(가) 시작되었습니다" % D.SEASONS[season()].n, "#7ff0ff", 5000)

func advance_hours(h: float) -> void:
    var end: float = S.time + h
    while floor(S.time) + 1 <= end:
        S.time = floor(S.time) + 1
        tick_hour()
    S.time = end

func sleep(pass_out: bool) -> void:
    if busy:
        return
    if raid and raid.phase == "active" and not pass_out:
        toast("외계생명체가 침입 중이라 잘 수 없습니다!", "#ff8a6a")
        return
    busy = true
    ui.close_modal()
    ui.fade(true, func():
        var hod = hour_of_day()
        var target: float = (floor(S.time / 24.0) + 1) * 24 + 6 if hod >= 6 else floor(S.time / 24.0) * 24 + 6
        advance_hours(target - S.time)
        var home = D.STRUCTS[0]
        S.player.x = (home.x + 1.0) * T
        S.player.y = (home.y + home.h) * T + 20.0
        S.player.dir = 0
        save()
        ui.fade(false, func(): busy = false)
        toast("너무 늦게까지 일해 쓰러졌습니다… 아침입니다." if pass_out else "%d일차 아침입니다. 저장되었습니다." % day(), "#7ff0ff"))

func travel(pid: String) -> void:
    var cost = 40
    if raid:
        toast("침입 경보 중에는 행성을 떠날 수 없습니다!", "#ff8a6a")
        return
    if S.credits < cost:
        toast("연료비가 부족합니다", "#ff7a9a")
        return
    busy = true
    ui.close_modal()
    ui.fade(true, func():
        S.credits -= cost
        advance_hours(3)
        S.planet = pid
        if not S.planets.has(pid):
            S.planets.append(pid)
        farm(pid)
        _fr_key = ""
        var pad = D.STRUCTS[4]
        S.player.x = (pad.x + 1.0) * T
        S.player.y = (pad.y + pad.h) * T + 20.0
        S.player.dir = 0
        particles.clear()
        save()
        ui.fade(false, func(): busy = false)
        toast("%s에 도착했습니다" % D.PLANETS[pid].n, "#7ff0ff"))

# ============================================================ ACTIONS
func clear_cost() -> int:
    return int(round((20 + farm().clears * 3) * (0.5 if has("drone") else 1.0)))

func mineral_price(id: String) -> int:
    return maxi(1, int(round(D.MINERALS[id].price * (1.12 if has("market") else 1.0))))

func price_of(id: String, grade: int = 0) -> int:
    var in_s: bool = D.CROPS[id].seasons.has(season())
    return maxi(1, int(round(D.CROPS[id].price * S.market[id].m * D.GRADES[grade].mul * (0.9 if in_s else 1.12) * (1.12 if has("market") else 1.0))))

func seed_price(id: String) -> int:
    return maxi(1, int(round(D.CROPS[id].seed * (0.75 if has("seedbank") else 1.0))))

func grade_q(t, c, pid: String) -> float:
    var C = D.CROPS[c.id]
    var wet: float = float(c.wet) / float(c.tot) if c.tot else 1.0
    return t.fert / 100.0 * 0.45 + wet * 0.25 + (0.15 if C.seasons.has(season()) else 0.0) + (0.15 if C.spec == pid else 0.0) + (0.1 if has("gene") else 0.0)

func grade_odds(q: float) -> Array:
    var cdf = func(th: float) -> float: return clampf((th - q * 0.75) / 0.55, 0.0, 1.0)
    var c: float = cdf.call(0.62)
    var b: float = cdf.call(0.82) - c
    var a: float = cdf.call(1.0) - cdf.call(0.82)
    var s: float = 1.0 - cdf.call(1.0)
    return [c, b, a, s]

func roll_grade(q: float) -> int:
    var r = q * 0.75 + randf() * 0.55
    return 3 if r > 1.0 else (2 if r > 0.82 else (1 if r > 0.62 else 0))

func harvest(t, x: int, y: int) -> void:
    var c = t.crop
    var C = D.CROPS[c.id]
    var g = roll_grade(grade_q(t, c, S.planet))
    var key: String = c.id + "_" + str(g)
    S.inv[key] = int(S.inv.get(key, 0)) + 1
    var d_gain: int = D.GRADES[g].data
    if not S.firstHarvest.has(c.id):
        S.firstHarvest[c.id] = 1
        d_gain += 5
    S.data += d_gain
    S.harvested += 1
    t.fert = maxf(0.0, t.fert - C.drain * (1.6 if t.last == c.id else 1.0))
    t.last = c.id
    if C.regrow:
        c.g = C.hours - C.regrow
        c.wet = 0
        c.tot = 0
    else:
        t.crop = null
    float_text((x + 0.5) * T, y * T, "%s [%s] +%d데이터" % [C.n, D.GRADES[g].k, d_gain], D.GRADES[g].col)
    burst((x + 0.5) * T, (y + 0.4) * T, 26 if g >= 2 else 12, D.GRADES[g].col, 1, 70)

func act(x: int, y: int) -> void:
    var t = tile_at(x, y)
    if t == null:
        return
    var pi = D.plot_at(x, y)
    if pi >= 0 and not plot_open(pi):
        ui.plot_sel = pi
        ui.open_panel("plot")
        return
    var TL = cur_tool()
    var tool: String = TL.id
    if TL.req != null and not has(TL.req):
        toast("'%s' 연구가 필요합니다" % D.RES[TL.req].n)
        return
    player_anim = 0.28
    if t.st != null:
        interact(t.st)
        return
    if tool == "blast":
        var ap = aim_point()
        player_blast(ap.x, ap.y)
        return
    if t.crop and not t.crop.dead and not t.crop.pest and t.crop.g >= D.CROPS[t.crop.id].hours:
        harvest(t, x, y)
        return
    var cx = (x + 0.5) * T
    var cy = (y + 0.5) * T
    match tool:
        "hoe":
            if t.t == "g" and not t.spr and not in_farm(x, y):
                toast("재배 구역(울타리 안)에서만 밭을 일굴 수 있어요")
            elif t.t == "g" and not t.spr:
                t.t = "s"
                t.d = null
                burst(cx, cy, 8, "#5a6f96", 0, 40)
            elif t.t == "s" and t.crop and t.crop.dead:
                t.crop = null
                if has("compost"):
                    t.fert = minf(100.0, t.fert + 12)
                    float_text(cx, y * T, "퇴비 지력 +12", "#ffd27a")
                burst(cx, cy, 8, "#7d6a5a", 0, 40)
            elif t.t == "w":
                toast("황무지는 개간 드릴로 먼저 개간하세요")
        "can":
            if t.t != "s":
                return
            if S.water <= 0:
                toast("물이 없습니다. 급수탱크에서 보충하세요", "#7ff0ff")
                return
            S.water -= 1
            t.moist = 1.0
            burst(cx, cy, 10, "#5fe8ff", 1, 45)
            if has("tools"):
                for ddx in [-1, 1]:
                    var n = tile_at(x + ddx, y)
                    if n and n.t == "s":
                        n.moist = 1.0
                        burst(cx + ddx * T, cy, 6, "#5fe8ff", 1, 40)
        "seed":
            if t.t != "s":
                if t.t == "g":
                    toast("먼저 괭이로 땅을 일구세요")
                return
            if t.crop:
                return
            if not (int(S.seeds.get(S.seed, 0)) > 0):
                toast("%s 씨앗이 없습니다 (교역 터미널에서 구매)" % D.CROPS[S.seed].n)
                return
            S.seeds[S.seed] = int(S.seeds[S.seed]) - 1
            t.crop = {"id": S.seed, "g": 0.0, "wet": 0, "tot": 0, "pest": 0, "dead": false}
            if t.last == S.seed:
                toast("같은 작물 연작: 수확 시 지력이 더 많이 감소합니다", "#ffb070")
            burst(cx, cy, 6, "#6dffb0", 0, 30)
        "pest":
            if not (S.items.pest > 0):
                toast("농약이 없습니다 (교역 터미널에서 구매)")
                return
            var targets = []
            var r = 1 if has("eco") else 0
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    var n = tile_at(x + dx, y + dy)
                    if n and n.crop and n.crop.pest:
                        targets.append(n)
            if targets.is_empty():
                toast("이 곳에는 해충이 없습니다")
                return
            S.items.pest -= 1
            for n in targets:
                n.crop.pest = 0
                if not has("eco"):
                    n.fert = maxf(0.0, n.fert - 4)
            burst(cx, cy, 20, "#c6ff5a", 1, 60)
            float_text(cx, y * T, "해충 퇴치!", "#c6ff5a")
        "fert":
            if t.t != "s":
                return
            if not (S.items.fert > 0):
                toast("비료가 없습니다 (교역 터미널에서 구매)")
                return
            S.items.fert -= 1
            t.fert = minf(100.0, t.fert + 25)
            float_text(cx, y * T, "지력 +25", "#ffd27a")
            burst(cx, cy, 10, "#c9a36a", 0, 40)
        "drill":
            if t.t == "w":
                var cost = clear_cost()
                if S.credits < cost:
                    toast("개간 비용 %d 크레딧이 필요합니다" % cost, "#ff7a9a")
                    return
                S.credits -= cost
                t.t = "g"
                farm().clears += 1
                float_text(cx, y * T, "개간 -%dcr" % cost, "#7ff0ff")
                burst(cx, cy, 22, "#b48cff", 1, 70)
                var key = "" if t.o == null else "%d,%d" % [int(t.o[0]), int(t.o[1])]
                for mid in D.MINERALS:
                    var M = D.MINERALS[mid]
                    if M.from == key:
                        var n: int = M.amt[0] + randi() % (M.amt[1] - M.amt[0] + 1)
                        S.res[mid] = int(S.res.get(mid, 0)) + n
                        float_text(cx, y * T - 14, "%s +%d" % [M.n, n], "#e8d6b0")
                t.o = null
            elif t.spr:
                t.spr = false
                S.items.sprinkler += 1
                toast("스프링클러를 회수했습니다")
            elif t.fence:
                t.fence = null
                S.items.fence += 1
                toast("울타리를 회수했습니다")
            elif t.tur:
                t.tur = null
                S.items.turret += 1
                toast("포탑을 회수했습니다")
            elif t.crop:
                t.crop = null
                burst(cx, cy, 8, "#7d6a5a", 0, 40)
        "spr", "fence", "tur":
            var key: String = D.MACHINE[tool]
            if (t.t == "g" or t.t == "s" or t.t == "p") and not t.crop and not t.spr and not t.fence and not t.tur:
                if tool == "spr" and not in_farm(x, y):
                    toast("스프링클러는 재배 구역에만 설치할 수 있어요")
                    return
                if not (S.items[key] > 0):
                    toast("%s가 없습니다 (교역 터미널에서 구매)" % TL.n)
                    return
                S.items[key] -= 1
                t.d = null
                if tool == "spr":
                    t.spr = true
                elif tool == "fence":
                    t.fence = {"hp": 6.0}
                else:
                    t.tur = {"cd": 0.0}
                burst(cx, cy, 10, "#f2c66d", 1, 40)

func interact(id: String) -> void:
    if id == "tank":
        var mx = 40 if has("bigcan") else 15
        S.water = mx
        toast("물을 가득 채웠습니다 (%d/%d)" % [mx, mx], "#7ff0ff")
        var st = D.STRUCTS[3]
        burst((st.x + 0.5) * T, (st.y + 0.5) * T, 16, "#5fe8ff", 1, 50)
    elif id in ["home", "shop", "lab", "pad"]:
        ui.open_panel(id)

func sell_mineral(id: String, n: int) -> void:
    var k = mini(n, int(S.res.get(id, 0)))
    if k <= 0:
        return
    var gain = k * mineral_price(id)
    S.res[id] -= k
    S.credits += gain
    S.earned += gain
    toast("%s %d개 판매 +%s 크레딧" % [D.MINERALS[id].n, k, fmt(gain)], "#ffe066")

func sell_crop(id: String, n: int) -> void:
    var gain = 0
    var sold = 0
    for g in range(3, -1, -1):
        if sold >= n:
            break
        var k = id + "_" + str(g)
        while int(S.inv.get(k, 0)) > 0 and sold < n:
            gain += price_of(id, g)
            S.inv[k] = int(S.inv[k]) - 1
            sold += 1
            S.market[id].m = maxf(0.4, S.market[id].m - (0.009 if has("cryo") else 0.018))
        if S.inv.has(k) and int(S.inv[k]) <= 0:
            S.inv.erase(k)
    if sold:
        S.credits += gain
        S.earned += gain
        toast("%s %d개 판매 +%s 크레딧" % [D.CROPS[id].n, sold, fmt(gain)], "#ffe066")

func do_research(v: String) -> void:
    var r = D.RES[v]
    if has(v):
        return
    var missing = []
    for q in r.req:
        if not has(q):
            missing.append(D.RES[q].n)
    if missing.size():
        toast("먼저 필요: " + ", ".join(missing), "#ff9a7a")
        return
    if S.credits < r.cost or S.data < r.d:
        toast("크레딧 또는 연구 데이터가 부족합니다", "#ff9a7a")
        return
    S.credits -= r.cost
    S.data -= r.d
    S.research[v] = 1
    toast("연구 완료: " + r.n, "#3fe0a0", 4500)
    for id in D.CROP_IDS:
        if D.CROPS[id].req == v:
            S.seeds[id] = int(S.seeds.get(id, 0)) + 3
            toast("%s 씨앗 3개를 받았습니다" % D.CROPS[id].n, "#6dffb0")
    if v == "bigcan":
        S.water = 40
    if v == "federation":
        S.won = true
        save()
        ui.open_panel("win")
        return
    save()

func unlock_plot() -> void:
    var cost = next_plot_cost()
    var i: int = ui.plot_sel
    if i < 0 or plot_open(i) or S.credits < cost:
        return
    S.credits -= cost
    farm().plots[i] = true
    _fr_key = ""
    ui.close_modal()
    var pl = D.PLOTS[i]
    burst((pl.x + 3) * T, (pl.y + 3) * T, 40, "#f2c66d", 1, 120)
    toast("새 밭 구역을 해금했습니다! (-%s 크레딧)" % fmt(cost), "#ffe066")
    save()

# ============================================================ ALIEN RAIDS
func raid_size() -> int:
    return maxi(2, int(round(mini(16, 3 + day() / 2) * (0.6 if has("shield") else 1.0))))

func schedule_raid() -> void:
    S.nextRaid = S.time + 26 + randf() * 22

func start_raid_warning() -> void:
    raid = {"phase": "warn", "at": S.nextRaid, "queue": [], "spawnT": 0.0, "kills": 0, "lost": 0, "escaped": 0}
    toast("[경보] 외계생명체 침입 경보! %02d:00 도착 예상" % int(fmod(S.nextRaid, 24.0)), "#ff8a6a", 6000)

func begin_raid() -> void:
    var n = raid_size()
    var d = day()
    for i in n:
        var r = randf()
        raid.queue.append("brute" if d >= 6 and r < 0.18 else ("crawler" if d >= 3 and r < 0.5 else "jelly"))
    raid.phase = "active"
    raid.spawnT = 0.0
    toast("외계생명체 %d마리가 농장에 침입했습니다! 퇴치기로 막으세요" % n, "#ff8a6a", 6000)

func spawn_alien(type: String) -> void:
    var side = randi() % 3
    var x: float
    var y: float
    var F = D.FARM
    if side == 0:
        x = 1.5 * T
        y = (F.y0 + randf() * (F.y1 - F.y0 + 1)) * T
    elif side == 1:
        x = (MW - 1.5) * T
        y = (F.y0 + randf() * (F.y1 - F.y0 + 1)) * T
    else:
        x = (F.x0 + randf() * (F.x1 - F.x0 + 1)) * T
        y = (MH - 1.2) * T
    var A_ = D.ALIENS[type]
    aliens.append({"type": type, "x": x, "y": y, "hp": float(A_.hp), "max": float(A_.hp), "state": "move", "tgt": -1,
        "eatT": 0.0, "hurt": 0.0, "zap": 0.0, "life": 0.0, "ph": randf() * 6.0, "ate": 0})
    burst(x, y - 10, 14, "#e8a0c8", 1, 50)

func nearest_crop(a) -> int:
    var f = farm()
    var best = -1
    var bd = 1e9
    for i in f.tiles.size():
        var t = f.tiles[i]
        if not t.crop or t.crop.dead:
            continue
        var taken = false
        for o in aliens:
            if o != a and o.tgt == i and o.state == "eat":
                taken = true
                break
        if taken:
            continue
        var tx = (i % MW + 0.5) * T
        var ty = (i / MW + 0.62) * T
        var d = Vector2(tx - a.x, ty - a.y).length()
        if d < bd:
            bd = d
            best = i
    return best

func hurt_alien(a, dmg: float, dx: float, dy: float) -> void:
    a.hp -= dmg
    a.hurt = 0.25
    a.x += dx * 5
    a.y += dy * 5
    float_text(a.x, a.y - 26, "-" + str(int(dmg)), "#ffd27a")
    if a.hp <= 0:
        var A_ = D.ALIENS[a.type]
        S.data += A_.data
        S.credits += A_.cr
        if raid:
            raid.kills += 1
        burst(a.x, a.y - 10, 26, "#9ce8c8", 1, 80)
        float_text(a.x, a.y - 34, "+%dcr +%d데이터" % [A_.cr, A_.data], "#9ce8c8")
        aliens.erase(a)

func fire_shot(x: float, y: float, dx: float, dy: float, dmg: float, col: String) -> void:
    var l = Vector2(dx, dy).length()
    if l == 0:
        l = 1
    shots.append({"x": x, "y": y, "vx": dx / l * 260, "vy": dy / l * 260, "life": 0.75, "dmg": dmg, "col": col})

func player_blast(tx: float, ty: float) -> void:
    if blast_cd > 0:
        return
    blast_cd = 0.2 if has("overcharge") else 0.4
    var p = S.player
    fire_shot(p.x, p.y - 14, tx - p.x, ty - (p.y - 14), 2.0 if has("blaster2") else 1.0, "#ffb45c")
    player_anim = 0.2

func update_raid(dt: float) -> void:
    blast_cd = maxf(0.0, blast_cd - dt)
    if S.nextRaid == null:
        schedule_raid()
    var warn_h = 3 if has("beacon") else 1
    if raid == null:
        if S.time > S.nextRaid + 0.5:
            S.nextRaid = S.time + 1.5      # slept through it: comes soon after waking
        elif S.time >= S.nextRaid - warn_h and day() >= 2:
            start_raid_warning()
    elif raid.phase == "warn" and S.time >= raid.at:
        begin_raid()
    if raid and raid.phase == "active":
        raid.spawnT -= dt
        if raid.queue.size() and raid.spawnT <= 0:
            spawn_alien(raid.queue.pop_front())
            raid.spawnT = 1.2 + randf() * 1.6
        if raid.queue.is_empty() and aliens.is_empty():
            var bonus: int = 30 + day() * 5 if raid.lost == 0 else 0
            S.credits += bonus
            var msg = "%s 처치 %d · 작물 피해 %d" % ["침입 격퇴!" if raid.kills else "침입이 끝났습니다.", raid.kills, raid.lost]
            if bonus:
                msg += " · 완벽 방어 보너스 +%dcr" % bonus
            toast(msg, "#9ce8c8", 6000)
            raid = null
            schedule_raid()
            save()
    var slow = 0.75 if has("beacon") else 1.0
    var f = farm()
    for a in aliens.duplicate():
        var A_ = D.ALIENS[a.type]
        a.life += dt
        a.hurt = maxf(0.0, a.hurt - dt)
        a.zap = maxf(0.0, a.zap - dt)
        if a.life > 60 and a.state != "leave":
            a.state = "leave"
        var gx: float
        var gy: float
        if a.state == "leave":
            gx = -20.0 if a.x < MW * T / 2.0 else MW * T + 20.0
            gy = a.y
            if a.x < -10 or a.x > MW * T + 10:
                aliens.erase(a)
                if raid:
                    raid.escaped += 1
                continue
        else:
            var tt = f.tiles[a.tgt] if a.tgt >= 0 else null
            if tt == null or not tt.crop or tt.crop.dead:
                a.tgt = nearest_crop(a)
                a.state = "move"
                a.eatT = 0.0
            if a.tgt < 0:
                a.state = "leave"
                continue
            gx = (a.tgt % MW + 0.5) * T
            gy = (a.tgt / MW + 0.62) * T
        var dx: float = gx - a.x
        var dy: float = gy - a.y
        var dist = Vector2(dx, dy).length()
        if a.state != "leave" and dist < 5:
            a.state = "eat"
            a.eatT += dt
            if randf() < dt * 6:
                burst(a.x, a.y - 6, 2, "#9fd86a", 0, 30)
            if a.eatT >= A_.eat:
                var t = f.tiles[a.tgt]
                t.crop = null
                if A_.trample:
                    t.fert = maxf(0.0, t.fert - 10)
                if raid:
                    raid.lost += 1
                float_text(gx, gy - 20, "작물을 먹어치웠다!", "#ff8a6a")
                a.tgt = -1
                a.state = "move"
                a.eatT = 0.0
                a.ate += 1
                if a.ate >= A_.full:
                    a.state = "leave"
                    float_text(a.x, a.y - 30, "배부르다~", "#e8a0c8")
            continue
        if a.hurt > 0.12 or dist == 0:
            continue
        var sp: float = A_.spd * slow * dt
        var nx: float = a.x + dx / dist * sp
        var ny: float = a.y + dy / dist * sp
        var ft = tile_at(int(floor(nx / T)), int(floor((ny - 2) / T)))
        if ft and (ft.fence or ft.tur):
            var obj = ft.fence if ft.fence else ft.tur
            obj.hp = (10.0 if not obj.has("hp") else obj.hp) - A_.dps * dt
            if ft.fence and a.zap <= 0:
                a.zap = 0.9
                burst(a.x, a.y - 10, 8, "#f2c66d", 1, 60)
                hurt_alien(a, 1, -dx / dist, -dy / dist)
            if obj.hp <= 0:
                if ft.fence:
                    ft.fence = null
                else:
                    ft.tur = null
                burst(nx, ny, 16, "#c9b38a", 0, 50)
                toast("설치물이 파괴되었습니다", "#ff8a6a")
            continue
        a.x = nx
        a.y = ny
    # turrets
    for i in f.tiles.size():
        var t = f.tiles[i]
        if not t.tur:
            continue
        t.tur.cd = maxf(0.0, t.tur.get("cd", 0.0) - dt)
        if t.tur.cd > 0 or aliens.is_empty():
            continue
        var tx = (i % MW + 0.5) * T
        var ty = (i / MW + 0.3) * T
        var best = null
        var bd = 150.0 if has("turret2") else 110.0
        for a in aliens:
            var d = Vector2(a.x - tx, a.y - 12 - ty).length()
            if d < bd:
                bd = d
                best = a
        if best:
            t.tur.cd = 0.55 if has("turret2") else 1.1
            fire_shot(tx, ty, best.x - tx, best.y - 12 - ty, 2.0 if has("turret2") else 1.0, "#8fe0c0")
    # shots
    for i in range(shots.size() - 1, -1, -1):
        var s = shots[i]
        s.life -= dt
        s.x += s.vx * dt
        s.y += s.vy * dt
        var hit = false
        for a in aliens:
            if Vector2(a.x - s.x, a.y - 12 - s.y).length() < 13:
                var l = Vector2(s.vx, s.vy).length()
                hurt_alien(a, s.dmg, s.vx / l, s.vy / l)
                hit = true
                break
        if not hit:
            var t = tile_at(int(floor(s.x / T)), int(floor(s.y / T)))
            if t == null or t.t == "x" or t.t == "b":
                hit = true
        if hit or s.life <= 0:
            if hit:
                burst(s.x, s.y, 6, s.col, 1, 40)
            shots.remove_at(i)

# ============================================================ PARTICLES
func burst(x: float, y: float, n: int, col: String, glow: int, spd: float) -> void:
    var c = Color(col)
    for i in n:
        var a = randf() * TAU
        var s = spd * (0.3 + randf() * 0.7)
        particles.append({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - spd * 0.4, "life": 0.5 + randf() * 0.5, "col": c, "glow": glow, "g": 120.0})

# ============================================================ PLAYER
func fence_rects() -> Array:
    var f = farm()
    var key = str(S.planet) + str(f.plots)
    if key == _fr_key:
        return _fr
    _fr = []
    for i in D.PLOTS.size():
        if not f.plots[i]:
            continue
        var p = D.PLOTS[i]
        var L: float = p.x * T
        var Tp: float = p.y * T
        var Rr: float = (p.x + D.PLOT_N) * T
        var B: float = (p.y + D.PLOT_N) * T
        _fr.append(Rect2(L - 2, Tp - 3, D.GATE[0] * T + 2, 5))
        _fr.append(Rect2(L + (D.GATE[1] + 1) * T, Tp - 3, (D.PLOT_N - D.GATE[1] - 1) * T + 2, 5))
        _fr.append(Rect2(L - 2, B - 3, Rr - L + 4, 5))
        _fr.append(Rect2(L - 3, Tp - 3, 5, B - Tp + 3))
        _fr.append(Rect2(Rr - 2, Tp - 3, 5, B - Tp + 3))
    _fr_key = key
    return _fr

func hit_fence(x: float, y: float, hw: float, hh: float) -> bool:
    for r in fence_rects():
        if x + hw > r.position.x and x - hw < r.end.x and y > r.position.y and y - hh < r.end.y:
            return true
    return false

func solid(tx: int, ty: int) -> bool:
    var t = tile_at(tx, ty)
    if t == null:
        return true
    return t.t == "b" or (t.t == "w" and t.o != null) or t.t == "x" or t.spr or t.fence != null or t.tur != null

func blocked_at(x: float, y: float) -> bool:
    var hw = 6.0
    var hh = 4.0
    if hit_fence(x, y, hw, hh):
        return true
    return solid(int(floor((x - hw) / T)), int(floor((y - hh) / T))) or solid(int(floor((x + hw) / T)), int(floor((y - hh) / T))) \
        or solid(int(floor((x - hw) / T)), int(floor(y / T))) or solid(int(floor((x + hw) / T)), int(floor(y / T)))

func update_player(dt: float) -> void:
    var p = S.player
    var dx = 0.0
    var dy = 0.0
    if not modal_open and not busy and started:
        if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
            dx -= 1
        if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
            dx += 1
        if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
            dy -= 1
        if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
            dy += 1
    moving = dx != 0 or dy != 0
    if moving:
        if dx != 0 and dy != 0:
            dx *= 0.7071
            dy *= 0.7071
        if absf(dx) > absf(dy):
            p.dir = 2 if dx < 0 else 3
        elif dy != 0:
            p.dir = 1 if dy < 0 else 0
        var sp = 82.0 * dt * (1.35 if has("boots") else 1.0)
        var stuck = blocked_at(p.x, p.y)
        if stuck or not blocked_at(p.x + dx * sp, p.y):
            p.x += dx * sp
        if stuck or not blocked_at(p.x, p.y + dy * sp):
            p.y += dy * sp
        walk_t += dt
        mouse.moved = 0
    player_anim = maxf(0.0, player_anim - dt)

func aim_point() -> Vector2:
    var p = S.player
    if mouse.over:   # free aim: always follows the cursor
        return Vector2(mouse.x / SCALE + cam.x, mouse.y / SCALE + cam.y)
    var d = D.DIRS[int(p.dir)]
    return Vector2(p.x + d[0] * 56, p.y - 14 + d[1] * 56)

func target_tile() -> Vector2i:
    var p = S.player
    var tx = int(floor(p.x / T))
    var ty = int(floor((p.y - 4) / T))
    if mouse.tile != null and mouse.moved > 0:
        var m: Vector2i = mouse.tile
        if absi(m.x - tx) <= 1 and absi(m.y - ty) <= 1:
            var mt = tile_at(m.x, m.y)
            if not (m.x == tx and m.y == ty and not (mt and mt.crop)):
                return m
    var d = D.DIRS[int(p.dir)]
    return Vector2i(tx + d[0], ty + d[1])

func update_camera() -> void:
    var p = S.player
    cam.x = round(clampf(p.x - W / 2.0, 0.0, maxf(0.0, MW * T - W)))
    cam.y = round(clampf(p.y - 16 - H / 2.0, 0.0, maxf(0.0, MH * T - H)))
    if MW * T < W:
        cam.x = round((MW * T - W) / 2.0)
    if MH * T < H:
        cam.y = round((MH * T - H) / 2.0)

# ============================================================ WEATHER / LOOP STEP
func update_weather(dt: float) -> void:
    var kind: String = D.PLANETS[S.planet].weather
    var want = 70 if kind == "snow" else (40 if kind == "spore" else 30)
    while weather.size() < want:
        var w = {"x": randf() * W, "y": randf() * H, "s": 1, "glow": 0, "ph": -1.0}
        if kind == "snow":
            w.vx = -6 - randf() * 6
            w.vy = 12 + randf() * 14
            w.col = Color("#e6f4ff")
            w.s = 2 if randf() < 0.3 else 1
        elif kind == "spore":
            w.vx = (randf() - 0.5) * 6
            w.vy = -3 - randf() * 5
            w.col = Color("#8dffcf")
            w.glow = 1
            w.ph = randf() * 6
        else:
            w.vx = 30 + randf() * 30
            w.vy = (randf() - 0.5) * 8
            w.col = Color("#c9a8ff")
            w.glow = 1 if randf() < 0.5 else 0
        weather.append(w)
    for w in weather:
        w.x += w.vx * dt + (sin(world_time + w.ph) * 0.2 if w.ph >= 0 else 0.0)
        w.y += w.vy * dt
        if w.x < -4: w.x += W + 8
        if w.x > W + 4: w.x -= W + 8
        if w.y < -4: w.y += H + 8
        if w.y > H + 4: w.y -= H + 8
    if weather.size() > want:
        weather.resize(want)
    flash = maxf(0.0, flash - dt * 3)
    if S.planet == "volta" and started:   # volta lightning storms
        bolt_t -= dt * (2.0 if season() == 3 else 1.0)
        if bolt_t <= 0:
            bolt_t = 18 + randf() * 30
            flash = 0.9
            var f = farm()
            var soil = []
            for i in f.tiles.size():
                if f.tiles[i].t == "s":
                    soil.append(i)
            if soil.size():
                var i: int = soil[randi() % soil.size()]
                var t = f.tiles[i]
                t.fert = minf(100.0, t.fert + 12)
                burst((i % MW + 0.5) * T, (i / MW + 0.5) * T, 24, "#e0c8ff", 1, 90)
                float_text((i % MW + 0.5) * T, (i / MW) * T, "번개! 지력 +12", "#e0c8ff")

func step(dt: float) -> void:
    world_time += dt
    if started and not modal_open and not busy:
        var before = floor(S.time)
        S.time += dt / D.SEC_PER_HOUR
        if floor(S.time) > before:
            var end: float = S.time
            S.time = before
            advance_hours(end - before)
        var h = hour_of_day()
        if h >= 2 and h < 6:
            sleep(true)
    if started and not modal_open and not busy:
        update_raid(dt)
    update_player(dt)
    for i in range(particles.size() - 1, -1, -1):
        var q = particles[i]
        q.life -= dt
        q.x += q.vx * dt
        q.y += q.vy * dt
        q.vy += q.g * dt
        q.vx *= 0.96
        if q.life <= 0:
            particles.remove_at(i)
    update_weather(dt)
    update_camera()
