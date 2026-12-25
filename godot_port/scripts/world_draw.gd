extends Node2D
## Draws the world at internal pixel resolution. Two instances exist:
## emi = false renders the albedo buffer, emi = true renders the emissive (glow) buffer.
## Every draw call mirrors the web version, which drew to an albedo canvas (X) and an emissive canvas (E).

var emi = false
const T := 32

func _process(_dt: float) -> void:
    queue_redraw()

# ---- helpers: X = albedo only, E = emissive only, spr = both (matching atlas layer)
func xr(x: float, y: float, w: float, h: float, c: Color) -> void:
    if not emi:
        draw_rect(Rect2(x, y, w, h), c)

func er(x: float, y: float, w: float, h: float, c: Color) -> void:
    if emi:
        draw_rect(Rect2(x, y, w, h), c)

func br(x: float, y: float, w: float, h: float, cx: Color, ce: Color) -> void:
    draw_rect(Rect2(x, y, w, h), ce if emi else cx)

func xt(tex: Texture2D, x: float, y: float) -> void:
    if not emi:
        draw_texture(tex, Vector2(x, y))

func spr(ref, dx: float, dy: float, size: int = 0, no_emi: bool = false) -> void:
    var a = AS.at[ref[0]]
    var s: int = a.cell
    var d = size if size > 0 else s
    var src = Rect2(int(ref[1]) * s, int(ref[2]) * s, s, s)
    if emi:
        if not no_emi:
            draw_texture_rect_region(a.emi, Rect2(dx, dy, d, d), src)
    else:
        draw_texture_rect_region(a.alb, Rect2(dx, dy, d, d), src)

func shadow(cx: float, by: float, w: float = 26) -> void:
    if not emi:
        draw_texture_rect(AS.shadow, Rect2(round(cx - w / 2.0), round(by - 5), w, 8), false)

func crop_stage(c) -> int:
    var r: float = c.g / D.CROPS[c.id].hours
    return 3 if r >= 1 else (2 if r >= 0.6 else (1 if r >= 0.25 else 0))

func _draw() -> void:
    if G.S.is_empty():
        return
    var S = G.S
    var P = D.PLANETS[S.planet]
    var f = G.farm()
    var p = S.player
    var W = G.W
    var H = G.H
    var cam = G.cam
    draw_set_transform(Vector2.ZERO)
    draw_rect(Rect2(0, 0, W, H), Color.BLACK if emi else Color("#070b1c"))
    draw_set_transform(-cam)
    var x0 = maxi(0, int(floor(cam.x / T)))
    var y0 = maxi(0, int(floor(cam.y / T)))
    var x1 = mini(G.MW - 1, int(floor((cam.x + W) / T)))
    var y1 = mini(G.MH - 1, int(floor((cam.y + H) / T)))
    var GT: Texture2D = AS.at[P.ground].alb
    var PA: Texture2D = AS.at.ground_path.alb
    var wt = G.world_time
    # ground pass
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            var t = f.tiles[y * G.MW + x]
            var dx = x * T
            var dy = y * T
            if not emi:
                draw_texture_rect_region(PA if t.t == "p" else GT, Rect2(dx, dy, T, T), Rect2((x % 4) * T, (y % 4) * T, T, T))
            if t.t == "s":
                if t.moist > 0:
                    # wet: dark soaked soil, cool sheen, twinkling water glints
                    xt(AS.at.soil_wet.alb, dx, dy)
                    xr(dx, dy, T, T, Color(30 / 255.0, 55 / 255.0, 110 / 255.0, 0.16 + 0.22 * t.moist))
                    xr(dx, dy, T, 1, Color(140 / 255.0, 200 / 255.0, 1.0, 0.55))
                    xr(dx, dy + T - 1, T, 1, Color(140 / 255.0, 200 / 255.0, 1.0, 0.55))
                    var gl = int(ceil(t.moist * 4))
                    var hs = x * 7 + y * 13
                    for k in gl:
                        var gx = dx + 3 + ((hs * (k + 3) * 5) % 26)
                        var gy = dy + 3 + ((hs * (k + 5) * 11) % 26)
                        var on = sin(wt * 3 + k * 1.7 + hs) > -0.2
                        var c = Color("#d8f4ff") if on else Color("#7fb8e8")
                        xr(gx, gy, 2, 1, c)
                        xr(gx + 1, gy - 1, 1, 1, c)
                        if on:
                            er(gx, gy, 2, 1, Color(90 / 255.0, 150 / 255.0, 200 / 255.0, 0.6))
                else:
                    xt(AS.at.soil_dry.alb, dx, dy)
                    xr(dx, dy, T, T, Color(1.0, 225 / 255.0, 170 / 255.0, 0.16))   # dusty, pale = dry
            if t.t == "w" and t.o == null:
                # rough uncleared ground: darker with scattered pebbles
                xr(dx, dy, T, T, Color(40 / 255.0, 28 / 255.0, 36 / 255.0, 0.22))
                var hs2 = x * 31 + y * 17
                for k in 5:
                    var px = dx + 2 + ((hs2 * (k + 2) * 7) % 27)
                    var py = dy + 2 + ((hs2 * (k + 4) * 13) % 27)
                    xr(px, py, 2 + (k % 2), 2, Color("#6a5a5e") if k % 2 else Color("#9a8a80"))
            if t.d != null:
                spr([AS.obj_var(x, y), t.d[0], t.d[1]], dx, dy)
    if G.overlay:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                var t = f.tiles[y * G.MW + x]
                if t.t != "s" and t.t != "g":
                    continue
                var v: float = t.fert / 100.0
                var c = Color(lerpf(255, 60, v) / 255.0, lerpf(70, 230, v) / 255.0, lerpf(90, 255, v) / 255.0)
                br(x * T + 1, y * T + 1, T - 2, T - 2, Color(c, 0.38), Color(c, 0.18))
    # locked plots: dimmed
    for i in D.PLOTS.size():
        if not f.plots[i]:
            var pl = D.PLOTS[i]
            xr(pl.x * T, pl.y * T, D.PLOT_N * T, D.PLOT_N * T, Color(30 / 255.0, 18 / 255.0, 30 / 255.0, 0.28))
    # sortable entities
    var ents = []
    for y in range(y0, mini(G.MH - 1, y1 + 2) + 1):
        for x in range(x0, x1 + 1):
            var t = f.tiles[y * G.MW + x]
            if t.o != null:
                ents.append([(y + 1) * T - 1, func():
                    shadow((x + 0.5) * T, (y + 1) * T - 2, 28)
                    spr([AS.obj_var(x, y), t.o[0], t.o[1]], x * T, y * T)])
            if t.spr:
                ents.append([(y + 1) * T - 2, func():
                    shadow((x + 0.5) * T, (y + 1) * T - 3, 18)
                    spr(["objects", 0, 1], x * T, y * T)])
            if t.fence != null:
                ents.append([(y + 1) * T - 2, func():
                    shadow((x + 0.5) * T, (y + 1) * T - 3, 14)
                    spr(["alien_items", 0, 3], x * T, y * T - 2)])
            if t.tur != null:
                ents.append([(y + 1) * T - 2, func():
                    shadow((x + 0.5) * T, (y + 1) * T - 3, 22)
                    spr(["alien_items", 1, 3], x * T, y * T - 2)])
            if t.st == "lamp":
                ents.append([(y + 1) * T - 2, func():
                    shadow((x + 0.5) * T, (y + 1) * T - 3, 16)
                    spr(["objects", 0, 2], x * T, y * T - 6)])
            if t.crop:
                ents.append([(y + 1) * T - 3, func(): draw_crop(t, x, y)])
    for st in D.STRUCTS:
        if st.x * T > cam.x + W or (st.x + st.w) * T < cam.x or st.y * T > cam.y + H + 64 or (st.y + st.h) * T < cam.y:
            continue
        ents.append([(st.y + st.h) * T - 1, func():
            if st.w == 2:
                shadow((st.x + 1) * T, (st.y + 2) * T - 2, 60)
                spr(st.spr, st.x * T, (st.y + 2) * T - 64)
            else:
                shadow((st.x + 0.5) * T, (st.y + 1) * T - 2, 26)
                spr(st.spr, st.x * T, st.y * T)])
    # plot fences (open plots) and lock signs (locked plots)
    for i in D.PLOTS.size():
        var pl = D.PLOTS[i]
        var L: int = pl.x * T
        var Tp: int = pl.y * T
        var Rr: int = (pl.x + D.PLOT_N) * T
        var B: int = (pl.y + D.PLOT_N) * T
        if not f.plots[i]:
            var sx = L + 3 * T - 16
            var sy = Tp + 3 * T - 16
            ents.append([sy + 30, func():
                shadow(sx + 16, sy + 30, 18)
                xt(AS.at.plot_sign.alb, sx, sy)
                er(sx + 13, sy + 12, 6, 6, Color(200 / 255.0, 130 / 255.0, 40 / 255.0, 0.5))])
            continue
        for k in D.PLOT_N:
            if not D.GATE.has(k):
                ents.append([Tp - 1, func(): xt(AS.at.fence_rail_h.alb, L + k * T, Tp - 11)])
            ents.append([B, func(): xt(AS.at.fence_rail_h.alb, L + k * T, B - 11)])
            ents.append([Tp + (k + 1) * T, func():
                xt(AS.at.fence_rail_v.alb, L - 3, Tp + k * T - 4)
                xt(AS.at.fence_rail_v.alb, Rr - 2, Tp + k * T - 4)])
        for k in D.PLOT_N + 1:
            ents.append([Tp + 1, func(): xt(AS.at.fence_post.alb, L + k * T - 4, Tp + 1 - 15)])
            ents.append([B + 1, func(): xt(AS.at.fence_post.alb, L + k * T - 4, B + 1 - 15)])
        for k in range(1, D.PLOT_N):
            ents.append([Tp + k * T + 1, func(): xt(AS.at.fence_post.alb, L - 4, Tp + k * T + 1 - 15)])
            ents.append([Tp + k * T + 1, func(): xt(AS.at.fence_post.alb, Rr - 4, Tp + k * T + 1 - 15)])
    ents.append([p.y, draw_player])
    for a in G.aliens:
        ents.append([a.y, func(): draw_alien(a)])
    ents.sort_custom(func(a, b): return a[0] < b[0])
    for e in ents:
        e[1].call()
    # aim reticle while holding the blaster
    var aiming: bool = G.started and not G.modal_open and G.cur_tool().id == "blast"
    if aiming:
        var ap = G.aim_point()
        var ax = round(ap.x)
        var ay = round(ap.y)
        var sp = 6.0 if G.blast_cd > 0 else 4.0
        var c = Color("#e08a3a") if emi else Color("#ffd08a")
        draw_rect(Rect2(ax - sp - 5, ay - 1, 5, 2), c)
        draw_rect(Rect2(ax + sp + 1, ay - 1, 5, 2), c)
        draw_rect(Rect2(ax - 1, ay - sp - 5, 2, 5), c)
        draw_rect(Rect2(ax - 1, ay + sp + 1, 2, 5), c)
        draw_rect(Rect2(ax - 1, ay - 1, 2, 2), c)
        var sx: float = p.x
        var sy: float = p.y - 14
        var dl = Vector2(ax - sx, ay - sy).length()
        var k = 10.0
        while k < minf(dl - 8, 160):
            xr(round(sx + (ax - sx) * k / dl), round(sy + (ay - sy) * k / dl), 1, 1, Color(1.0, 208 / 255.0, 138 / 255.0, 0.45))
            k += 7
    # target cursor
    if G.started and not G.modal_open and not aiming:
        var tt = G.target_tile()
        var cx = tt.x * T
        var cy = tt.y * T
        var o = 1 if sin(wt * 6) > 0 else 0
        var Ln = 6
        var c = Color("#3fb8e0") if emi else Color("#bff6ff")
        draw_rect(Rect2(cx - o, cy - o, Ln, 2), c); draw_rect(Rect2(cx - o, cy - o, 2, Ln), c)
        draw_rect(Rect2(cx + T - Ln + o, cy - o, Ln, 2), c); draw_rect(Rect2(cx + T - 2 + o, cy - o, 2, Ln), c)
        draw_rect(Rect2(cx - o, cy + T - 2 + o, Ln, 2), c); draw_rect(Rect2(cx - o, cy + T - Ln + o, 2, Ln), c)
        draw_rect(Rect2(cx + T - Ln + o, cy + T - 2 + o, Ln, 2), c); draw_rect(Rect2(cx + T - 2 + o, cy + T - Ln + o, 2, Ln), c)
    # plasma shots
    for s in G.shots:
        var c = Color(s.col)
        draw_rect(Rect2(round(s.x) - 2, round(s.y) - 2, 4, 4), c)
        draw_rect(Rect2(round(s.x - s.vx * 0.02) - 1, round(s.y - s.vy * 0.02) - 1, 2, 2), c)
    # particles
    for q in G.particles:
        if not emi or q.glow:
            draw_rect(Rect2(round(q.x), round(q.y), 2, 2), q.col)
    # weather (screen space)
    draw_set_transform(Vector2.ZERO)
    for w in G.weather:
        if not emi or w.glow:
            draw_rect(Rect2(round(w.x), round(w.y), w.s, w.s), w.col)

func draw_crop(t, x: int, y: int) -> void:
    var c = t.crop
    var C = D.CROPS[c.id]
    var dx = x * T
    var dy = y * T
    var dyC = dy - 9   # sprite base sits at the middle of the plot
    if c.dead:
        shadow(dx + 16, dy + 22, 14)
        spr(["objects", 2, 1], dx, dyC)
        return
    var st = crop_stage(c)
    var bob = 0
    if st == 3:
        bob = int(round(sin(G.world_time * 2 + x * 1.7 + y) * 0.6))
        if not emi and randf() < 0.01:
            G.particles.append({"x": dx + 6 + randf() * 20, "y": dy + 6 + randf() * 14, "vx": 0.0, "vy": -8.0, "life": 0.8, "col": Color("#e9fbff"), "glow": 1, "g": 0.0})
    shadow(dx + 16, dy + 22, 10 + st * 4)
    spr([C.sheet, st, C.row], dx, dyC + bob)
    if c.pest:
        var j = int(round(sin(G.world_time * 14 + x)))
        spr(["objects", 1, 1], dx + 15 + j, dyC + 4, 16)

func draw_alien(a) -> void:
    var A_ = D.ALIENS[a.type]
    var col = 3 if a.hurt > 0 else (2 if a.state == "eat" else int(floor(a.life * 6 + a.ph)) % 2)
    var hop = int(round(sin(a.life * 18))) if a.state == "eat" else 0
    shadow(a.x, a.y, 24 if a.type == "brute" else 16)
    spr(["aliens", col, A_.row], round(a.x) - 16, round(a.y) - 30 + hop)
    if a.hp < a.max:
        var w = 16.0
        var bx = round(a.x) - 8
        var by = round(a.y) - 34
        xr(bx, by, w, 3, Color("#2a1420"))
        draw_rect(Rect2(bx, by, round(w * a.hp / a.max), 2), Color("#e8707a"))

func draw_player() -> void:
    var p = G.S.player
    var col = 0
    if G.player_anim > 0:
        col = 3
    elif G.moving:
        col = int(floor(G.walk_t * 7)) % 2 + 1
    var bob = -1 if (G.moving and col != 0) else 0
    shadow(p.x, p.y, 18)
    spr(["character", col, int(p.dir)], round(p.x) - 16, round(p.y) - 31 + bob)
