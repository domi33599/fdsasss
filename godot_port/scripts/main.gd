extends Node
## Boot, render pipeline (albedo/emissive SubViewports -> blur chain -> lighting composite), input and main loop.

const WorldDraw := preload("res://scripts/world_draw.gd")
const UI := preload("res://scripts/ui.gd")
const BLUR := preload("res://shaders/blur.gdshader")
const FINAL := preload("res://shaders/final.gdshader")
const T := 32

var vp_a: SubViewport
var vp_e: SubViewport
var blur_vps: Array = []      # [SubViewport, ColorRect]
var final_rect: ColorRect
var final_mat: ShaderMaterial
var ui: Control
var save_t = 0.0

func _ready() -> void:
    get_window().title = "외계행성 농장"
    get_window().min_size = Vector2i(800, 480)
    vp_a = _mk_vp(true)
    vp_e = _mk_vp(true)
    var wa = WorldDraw.new()
    vp_a.add_child(wa)
    var we = WorldDraw.new()
    we.emi = true
    vp_e.add_child(we)
    # blur chain: bloom (half res) and wide light spill (quarter res)
    var src: Texture2D = vp_e.get_texture()
    for i in 6:
        var v = _mk_vp(false)
        var r = ColorRect.new()
        var m = ShaderMaterial.new()
        m.shader = BLUR
        m.set_shader_parameter("t", src)
        r.material = m
        v.add_child(r)
        blur_vps.append([v, r])
        src = v.get_texture()
    var layer = CanvasLayer.new()
    layer.layer = 0
    add_child(layer)
    final_rect = ColorRect.new()
    final_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    final_mat = ShaderMaterial.new()
    final_mat.shader = FINAL
    final_mat.set_shader_parameter("uA", vp_a.get_texture())
    final_mat.set_shader_parameter("uE", vp_e.get_texture())
    final_mat.set_shader_parameter("uB", blur_vps[1][0].get_texture())
    final_mat.set_shader_parameter("uS", blur_vps[5][0].get_texture())
    final_rect.material = final_mat
    layer.add_child(final_rect)
    var ui_layer = CanvasLayer.new()
    ui_layer.layer = 1
    add_child(ui_layer)
    ui = UI.new()
    ui_layer.add_child(ui)
    G.ui = ui
    var saved = G.load_state()
    G.S = saved if saved != null else G.new_state()
    G.fix_items()
    ui.setup(saved != null)
    get_viewport().size_changed.connect(_on_resize)
    _on_resize()
    _test_setup()

# ---- test hooks: godot --path . -- --test=<scenario> --shot=<png>
var _test := ""
var _shot := ""
var _test_frames := 0
func _test_setup() -> void:
    for a in OS.get_cmdline_user_args():
        if a.begins_with("--test="):
            _test = a.substr(7)
        elif a.begins_with("--shot="):
            _shot = a.substr(7)
    if _test == "" or _test == "title":
        return
    ui._start(true)
    var S = G.S
    S.credits = 2000
    S.time = 11.0
    for x in range(4, 8):
        for y in range(8, 10):
            var t = G.tile_at(x, y)
            t.t = "s"
            t.moist = 1.0 if x < 6 else 0.0
            if y == 9:
                t.crop = {"id": "tuber", "g": 10.0 + x * 5, "wet": 0, "tot": 0, "pest": 0, "dead": false}
    S.player.x = 6.0 * T + 16
    S.player.y = 11.0 * T + 8
    S.player.dir = 1
    match _test:
        "night":
            S.time = 22.5
        "shop":
            ui.shop_tab = "buy"
            ui.open_panel("shop")
        "lab":
            S.research["analyzer"] = 1
            S.research["berry"] = 1
            ui.open_panel("lab")
        "inv":
            S.research["fence"] = 1
            S.items.fence = 3
            ui.open_panel("inv")
        "raid":
            S.time = 30.0
            S.tool = 4
            G.raid = {"phase": "active", "at": 30.0, "queue": [], "spawnT": 9.0, "kills": 0, "lost": 0, "escaped": 0}
            G.spawn_alien("jelly")
            G.spawn_alien("crawler")
            G.aliens[0].x = 8.0 * T
            G.aliens[0].y = 10.0 * T
            G.aliens[1].x = 3.0 * T
            G.aliens[1].y = 11.0 * T
            G.mouse.over = true
            G.mouse.x = 8.0 * T * G.SCALE
            G.mouse.y = 300.0
        "plot":
            G.act(11, 9)
    ui.render_hotbar()

func _test_tick() -> void:
    if _test == "":
        return
    _test_frames += 1
    if _test == "logic" and _test_frames == 5:
        var r := []
        G.S.tool = 0
        G.act(5, 11)
        r.append("hoe:" + G.tile_at(5, 11).t)
        G.S.tool = 2
        G.act(5, 11)
        r.append("seed:" + str(G.tile_at(5, 11).crop != null))
        G.S.tool = 1
        G.act(5, 11)
        r.append("water:" + str(G.tile_at(5, 11).moist))
        G.advance_hours(40)
        r.append("grown:" + str(G.tile_at(5, 11).crop.g))
        G.act(5, 11)
        r.append("harvested:" + str(G.S.harvested) + " inv:" + str(G.S.inv))
        for id in D.CROP_IDS:
            G.sell_crop(id, 99)
        r.append("credits:" + str(G.S.credits))
        ui._buy_seed("tuber", 5)
        r.append("seeds:" + str(G.S.seeds.tuber))
        ui.plot_sel = 1
        G.unlock_plot()
        r.append("plots:" + str(G.farm().plots))
        G.S.research["analyzer"] = 1
        G.do_research("fert")
        r.append("research:" + str(G.S.research.keys()))
        G.save()
        r.append("saved:" + str(G.load_state() != null))
        print("LOGIC ", " | ".join(r))
        get_tree().quit()
    if _shot != "" and _test_frames == 40:
        get_viewport().get_texture().get_image().save_png(_shot)
        get_tree().quit()

func _mk_vp(world: bool) -> SubViewport:
    var v = SubViewport.new()
    v.disable_3d = true
    v.transparent_bg = false
    v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    if world:
        v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
        v.snap_2d_transforms_to_pixel = true
    add_child(v)
    return v

func _on_resize() -> void:
    var ws = get_viewport().get_visible_rect().size
    G.SCALE = maxi(1, int(round(ws.y / 340.0)))
    G.W = int(ceil(ws.x / G.SCALE))
    G.H = int(ceil(ws.y / G.SCALE))
    var W = G.W
    var H = G.H
    vp_a.size = Vector2i(W, H)
    vp_e.size = Vector2i(W, H)
    var hw = maxi(1, W >> 1)
    var hh = maxi(1, H >> 1)
    var qw = maxi(1, W >> 2)
    var qh = maxi(1, H >> 2)
    var sizes = [Vector2i(hw, hh), Vector2i(hw, hh), Vector2i(qw, qh), Vector2i(qw, qh), Vector2i(qw, qh), Vector2i(qw, qh)]
    var dirs = [Vector2(1.5 / W, 0), Vector2(0, 1.5 / H), Vector2(4.0 / W, 0), Vector2(0, 4.0 / H), Vector2(9.0 / W, 0), Vector2(0, 9.0 / H)]
    for i in 6:
        blur_vps[i][0].size = sizes[i]
        blur_vps[i][1].size = Vector2(sizes[i])
        blur_vps[i][1].material.set_shader_parameter("d", dirs[i])
    final_rect.position = Vector2.ZERO
    final_rect.size = Vector2(W * G.SCALE, H * G.SCALE)
    final_mat.set_shader_parameter("uR", Vector2(W, H))
    G.weather.clear()

# ============================================================ LIGHTING
func ambient() -> Vector3:
    var h = G.hour_of_day()
    var K = [[0.0, [0.26, 0.22, 0.36]], [4.5, [0.27, 0.23, 0.38]], [6.0, [0.72, 0.52, 0.56]], [7.5, [1.0, 0.86, 0.74]], [9.0, [1.04, 1.0, 0.92]],
        [16.0, [1.04, 1.0, 0.92]], [17.6, [1.06, 0.82, 0.62]], [19.0, [0.82, 0.5, 0.52]], [20.5, [0.4, 0.3, 0.46]], [21.5, [0.26, 0.22, 0.36]], [24.0, [0.26, 0.22, 0.36]]]
    var i = 0
    while i < K.size() - 2 and h >= K[i + 1][0]:
        i += 1
    var a = K[i]
    var b = K[i + 1]
    var t = clampf((h - a[0]) / (b[0] - a[0]), 0.0, 1.0)
    var tint = D.PLANETS[G.S.planet].tint
    var out = []
    for k in 3:
        out.append(lerpf(a[1][k], b[1][k], t) * tint[k] + G.flash)
    return Vector3(out[0], out[1], out[2])

func collect_lights(amb: Vector3) -> Array:
    var L = []
    var lum = amb.x * 0.3 + amb.y * 0.59 + amb.z * 0.11
    var night = clampf((0.8 - lum) / 0.5, 0.0, 1.0)
    var add = func(wx: float, wy: float, r: float, inten: float, col: Vector3):
        var sx = wx - G.cam.x
        var sy = wy - G.cam.y
        if sx < -r or sy < -r or sx > G.W + r or sy > G.H + r:
            return
        L.append([Vector4(sx, G.H - sy, r, inten), col])
    if night > 0.02:
        var p = G.S.player
        add.call(p.x, p.y - 14, 96.0, 0.95 * night, Vector3(1.0, 0.86, 0.66))
        for l in D.LAMPS:
            add.call((l[0] + 0.5) * T, l[1] * T - 2, 130.0, 1.0 * night, Vector3(1.0, 0.72, 0.42))
        var sh = D.STRUCTS[2]
        add.call((sh.x + 0.8) * T, (sh.y + 1.4) * T, 70.0, 0.7 * night, Vector3(0.3, 0.9, 1.0))
        var hm = D.STRUCTS[0]
        add.call((hm.x + 0.6) * T, (hm.y + 1.6) * T, 70.0, 0.8 * night, Vector3(1.0, 0.78, 0.5))
        var lb = D.STRUCTS[1]
        add.call((lb.x + 1) * T, (lb.y + 1.5) * T, 60.0, 0.6 * night, Vector3(0.85, 0.62, 1.0))
    var tk = D.STRUCTS[3]
    add.call((tk.x + 0.5) * T, (tk.y + 0.5) * T, 48.0, 0.25 + 0.4 * night, Vector3(0.3, 0.85, 1.0))
    return L.slice(0, 24)

func present() -> void:
    var amb = ambient()
    var lights = collect_lights(amb)
    var LA = []
    var LC = PackedVector3Array()
    for i in 24:
        if i < lights.size():
            LA.append(lights[i][0])
            LC.append(lights[i][1])
        else:
            LA.append(Vector4.ZERO)
            LC.append(Vector3.ZERO)
    final_mat.set_shader_parameter("uAmb", amb)
    final_mat.set_shader_parameter("uN", lights.size())
    final_mat.set_shader_parameter("uL", LA)
    final_mat.set_shader_parameter("uC", LC)
    final_mat.set_shader_parameter("uFlash", G.flash)
    final_mat.set_shader_parameter("uTime", G.world_time)
    var alert = 0.0
    if G.raid:
        alert = (0.12 if G.raid.phase == "warn" else 0.22) * (0.6 + 0.4 * sin(G.world_time * 5))
    final_mat.set_shader_parameter("uAlert", alert)

# ============================================================ LOOP
func _process(delta: float) -> void:
    var dt = minf(0.05, delta)
    G.step(dt)
    present()
    _test_tick()
    save_t += dt
    if save_t > 20 and G.started:
        save_t = 0
        G.save()
    # hide the OS cursor while aiming the blaster over the world
    var want_hidden: bool = G.started and not G.modal_open and G.mouse.over and G.cur_tool().id == "blast"
    var mode = Input.MOUSE_MODE_HIDDEN if want_hidden else Input.MOUSE_MODE_VISIBLE
    if Input.mouse_mode != mode:
        Input.mouse_mode = mode

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_MOUSE_EXIT:
        G.mouse.over = false
    elif what == NOTIFICATION_WM_CLOSE_REQUEST and G.started:
        G.save()

func _world_pos(sp: Vector2) -> Vector2:
    return Vector2(sp.x / G.SCALE + G.cam.x, sp.y / G.SCALE + G.cam.y)

func _input(event: InputEvent) -> void:
    if event is InputEventMouseMotion:
        var hov = get_viewport().gui_get_hovered_control()
        G.mouse.over = hov == null
        G.mouse.x = event.position.x
        G.mouse.y = event.position.y
        G.mouse.moved = 1
        var wp = _world_pos(event.position)
        G.mouse.tile = Vector2i(int(floor(wp.x / T)), int(floor(wp.y / T)))
        return
    if not (event is InputEventKey) or not event.pressed:
        return
    var k: int = event.physical_keycode
    if event.echo:
        return
    if not G.started:
        return
    if k == KEY_ESCAPE:
        if G.modal_open:
            ui.close_modal()
        get_viewport().set_input_as_handled()
        return
    if G.modal_open:
        if k == KEY_H or ((k == KEY_I or k == KEY_TAB) and ui.panel_kind == "inv"):
            ui.close_modal()
            get_viewport().set_input_as_handled()
        return
    if k == KEY_E or k == KEY_SPACE:
        var tt = G.target_tile()
        if not G.busy:
            G.act(tt.x, tt.y)
    elif k >= KEY_1 and k <= KEY_9:
        ui.select_tool(k - KEY_1)
    elif k == KEY_0:
        ui.select_tool(9)
    elif k == KEY_Q:
        ui.cycle_seed()
    elif k == KEY_F:
        ui.toggle_overlay()
    elif k == KEY_H:
        ui.open_panel("help")
    elif k == KEY_I or k == KEY_TAB:
        ui.open_panel("inv")
    get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventMouseButton) or not event.pressed:
        return
    if not G.started or G.modal_open or G.busy:
        return
    if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_UP:
        G.S.tool = (int(G.S.tool) + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 9)) % 10
        ui.render_hotbar()
        return
    if event.button_index != MOUSE_BUTTON_LEFT:
        return
    G.mouse.moved = 1
    var wp = _world_pos(event.position)
    var m = Vector2i(int(floor(wp.x / T)), int(floor(wp.y / T)))
    G.mouse.tile = m
    var p = G.S.player
    var tx = int(floor(p.x / T))
    var ty = int(floor((p.y - 4) / T))
    var mt = G.tile_at(m.x, m.y)
    if G.cur_tool().id == "blast" and not (mt and mt.st != null):
        var ddx: float = wp.x - p.x
        var ddy: float = wp.y - p.y + 14
        p.dir = (2 if ddx < 0 else 3) if absf(ddx) > absf(ddy) else (1 if ddy < 0 else 0)
        G.player_blast(wp.x, wp.y)
        return
    if absi(m.x - tx) <= 1 and absi(m.y - ty) <= 1:
        if m.x != tx or m.y != ty:
            p.dir = (2 if m.x < tx else 3) if absi(m.x - tx) >= absi(m.y - ty) else (1 if m.y < ty else 0)
        G.act(m.x, m.y)
    else:
        G.toast("가까이 다가가서 상호작용하세요" if (mt and mt.st != null) else "너무 멉니다 — 가까이 다가가세요")
