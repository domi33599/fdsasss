extends Control
## HUD, hotbar + inventory drag-and-drop, modal panels (home / shop / lab / bag / pad / help / plot / win),
## toasts, floating texts, fade and the title screen. Skinned with the generated pixel 9-slice UI images.

const T := 32
const C_TEXT := Color("#dff6ff")
const C_SUB := Color("#9aa6c8")
const C_CYAN := Color("#7ff0ff")
const C_GOLD := Color("#f2c66d")

var panel_kind = ""
var plot_sel = -1
var shop_tab = "sell"
var th: Theme
var sb_slot: StyleBoxTexture
var sb_slot_sel: StyleBoxTexture
var sb_gold: StyleBoxTexture
var sb_frame: StyleBoxTexture
var gray_mat: ShaderMaterial
var hud_t = 0.0
var _meter_cache = {}
var _re_tok = RegEx.new()

var hud_tl_box: PanelContainer
var hud_tl: RichTextLabel
var hint_box: PanelContainer
var hint_lbl: Label
var hud_tr_box: PanelContainer
var cr_lbl: Label
var data_lbl: Label
var menu: HBoxContainer
var info_box: PanelContainer
var info_lbl: RichTextLabel
var hotbar_box: PanelContainer
var hot_slots: Array = []
var toolname: Label
var toasts: VBoxContainer
var floats_layer: Control
var floats: Array = []
var modal: ColorRect
var panel: PanelContainer
var panel_vb: VBoxContainer
var scroll: ScrollContainer
var content: VBoxContainer
var fade_rect: ColorRect
var title: Control
var lab_nodes: Array = []
var rtip: PanelContainer
var rtip_lbl: RichTextLabel

# ============================================================ SLOT
class Slot extends Control:
    var ui
    var kind = ""        # hot | inv | seedsel | static
    var value = null      # hotbar index, tool id or crop id
    var sel = false
    var eq = false
    var bar_frac = -1.0
    var drop_frame = -100
    var tex: TextureRect
    var lbl_k: Label
    var lbl_n: Label
    var _pressed = false

    func _init(u, k: String, v) -> void:
        ui = u
        kind = k
        value = v
        custom_minimum_size = Vector2(64, 64)
        mouse_filter = Control.MOUSE_FILTER_STOP
        tex = TextureRect.new()
        tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        tex.position = Vector2(10, 10)
        tex.size = Vector2(44, 44)
        tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(tex)
        lbl_k = Label.new()
        lbl_k.position = Vector2(4, -3)
        lbl_k.add_theme_color_override("font_color", Color("#9aa6c8"))
        lbl_k.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(lbl_k)
        lbl_n = Label.new()
        lbl_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        lbl_n.position = Vector2(0, 42)
        lbl_n.size = Vector2(61, 20)
        lbl_n.add_theme_constant_override("outline_size", 4)
        lbl_n.add_theme_color_override("font_outline_color", Color(0, 0, 0))
        lbl_n.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(lbl_n)

    func _process(_d: float) -> void:
        if Engine.get_process_frames() - drop_frame <= 3:
            queue_redraw()

    func _draw() -> void:
        var sb: StyleBox = ui.sb_slot_sel if sel else ui.sb_slot
        if Engine.get_process_frames() - drop_frame <= 1:
            sb = ui.sb_gold
        draw_style_box(sb, Rect2(Vector2.ZERO, size))
        if eq:
            draw_rect(Rect2(size.x - 8, 2, 6, 6), Color("#f2c66d"))
        if bar_frac >= 0:
            draw_rect(Rect2(5, size.y - 7, size.x - 10, 4), Color("#0a1028"))
            draw_rect(Rect2(5, size.y - 7, (size.x - 10) * clampf(bar_frac, 0, 1), 4), Color("#4fe0ff"))

    func _gui_input(e: InputEvent) -> void:
        if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
            if e.pressed:
                _pressed = true
            elif _pressed:
                _pressed = false
                ui.slot_click(self)
            accept_event()

    func _get_drag_data(_p: Vector2):
        return ui.slot_drag_data(self)

    func _can_drop_data(_p: Vector2, data) -> bool:
        var ok: bool = ui.slot_can_drop(self, data)
        if ok and kind == "hot":
            drop_frame = Engine.get_process_frames()
            queue_redraw()
        return ok

    func _drop_data(_p: Vector2, data) -> void:
        ui.slot_drop(self, data)

# ============================================================ THEME
func sbt(name: String, slice: int, pad_v: int, pad_h: int) -> StyleBoxTexture:
    var s = StyleBoxTexture.new()
    s.texture = AS.skins[name]
    s.set_texture_margin_all(slice * 2)
    s.content_margin_left = slice * 2 + pad_h
    s.content_margin_right = slice * 2 + pad_h
    s.content_margin_top = slice * 2 + pad_v
    s.content_margin_bottom = slice * 2 + pad_v
    return s

func make_theme() -> void:
    th = Theme.new()
    th.default_font = AS.font
    th.default_font_size = 16
    th.set_color("font_color", "Label", C_TEXT)
    th.set_color("default_color", "RichTextLabel", C_TEXT)
    th.set_stylebox("panel", "PanelContainer", sbt("ui_panel", 8, 6, 14))
    sb_frame = sbt("ui_frame", 6, 4, 8)
    th.set_type_variation("Frame", "PanelContainer")
    th.set_stylebox("panel", "Frame", sb_frame)
    var bn = sbt("ui_button", 5, 2, 10)
    var bh = sbt("ui_button_hot", 5, 2, 10)
    var bg = sbt("ui_button_gold", 5, 2, 10)
    th.set_stylebox("normal", "Button", bn)
    th.set_stylebox("hover", "Button", bh)
    th.set_stylebox("pressed", "Button", bh)
    th.set_stylebox("hover_pressed", "Button", bh)
    th.set_stylebox("disabled", "Button", bn)
    th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
    th.set_color("font_color", "Button", Color("#eaf8ff"))
    th.set_color("font_hover_color", "Button", Color("#05202a"))
    th.set_color("font_pressed_color", "Button", Color("#05202a"))
    th.set_color("font_hover_pressed_color", "Button", Color("#05202a"))
    th.set_color("font_disabled_color", "Button", Color(0.92, 0.97, 1.0, 0.45))
    th.set_type_variation("GoldButton", "Button")
    th.set_stylebox("normal", "GoldButton", bg)
    th.set_stylebox("disabled", "GoldButton", bg)
    th.set_color("font_color", "GoldButton", Color("#2a1a02"))
    th.set_color("font_disabled_color", "GoldButton", Color(0.16, 0.1, 0.0, 0.5))
    var empty = StyleBoxEmpty.new()
    th.set_stylebox("panel", "ScrollContainer", empty)
    th.set_constant("separation", "HBoxContainer", 4)
    th.set_constant("separation", "VBoxContainer", 4)
    sb_slot = sbt("ui_slot", 6, 0, 0)
    sb_slot_sel = sbt("ui_slot_sel", 6, 0, 0)
    sb_gold = sbt("ui_button_gold", 5, 0, 0)
    gray_mat = ShaderMaterial.new()
    var sh = Shader.new()
    sh.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV) * COLOR; float l = dot(c.rgb, vec3(0.3, 0.59, 0.11)); COLOR = vec4(vec3(l) * 0.45, c.a); }"
    gray_mat.shader = sh
    theme = th

# ============================================================ HELPERS
func lbl(text: String, col: Color = C_TEXT, fs: int = 16) -> Label:
    var l = Label.new()
    l.text = text
    l.add_theme_color_override("font_color", col)
    if fs != 16:
        l.add_theme_font_size_override("font_size", fs)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return l

func btn(text: String, cb: Callable, gold: bool = false, disabled: bool = false, fs: int = 16) -> Button:
    var b = Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    if gold:
        b.theme_type_variation = "GoldButton"
    if fs != 16:
        b.add_theme_font_size_override("font_size", fs)
    b.disabled = disabled
    if disabled:
        b.modulate = Color(0.7, 0.7, 0.7, 0.6)
    b.pressed.connect(cb)
    return b

func icon_rect(ref, sz: int = 32) -> TextureRect:
    var r = TextureRect.new()
    r.texture = AS.icon(ref) if not (ref is Texture2D) else ref
    r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    r.custom_minimum_size = Vector2(sz, sz)
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return r

## icon token for rich text
func I(ref, sz: int = 20) -> String:
    return "{i:%s:%d:%d:%d}" % [ref[0], int(ref[1]), int(ref[2]), sz]

func M(v: float, col: String) -> String:
    return "{m:%d:%s}" % [int(round(clampf(v, 0, 1) * 80)), col.substr(1)]

func meter_tex(w: int, col: String) -> Texture2D:
    var key = "%d:%s" % [w, col]
    if _meter_cache.has(key):
        return _meter_cache[key]
    var img = Image.create(84, 11, false, Image.FORMAT_RGBA8)
    img.fill(Color("#24345f"))
    img.fill_rect(Rect2i(2, 2, 80, 7), Color("#0a1028"))
    if w > 0:
        img.fill_rect(Rect2i(2, 2, w, 7), Color("#" + col))
    var t = ImageTexture.create_from_image(img)
    _meter_cache[key] = t
    return t

func rich(markup: String, min_w: int = 0, wrap: bool = false) -> RichTextLabel:
    var r = RichTextLabel.new()
    r.bbcode_enabled = true
    r.fit_content = true
    r.scroll_active = false
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
    r.custom_minimum_size.x = min_w
    set_rich(r, markup)
    return r

func set_rich(r: RichTextLabel, markup: String) -> void:
    r.set_meta("markup", markup)
    r.clear()
    var pos = 0
    for m in _re_tok.search_all(markup):
        if m.get_start() > pos:
            r.append_text(markup.substr(pos, m.get_start() - pos))
        var parts = m.get_string(1).split(":")
        if parts[0] == "i":
            var sz = int(parts[4])
            r.add_image(AS.icon([parts[1], int(parts[2]), int(parts[3])]), sz, sz, Color.WHITE, INLINE_ALIGNMENT_CENTER)
        elif parts[0] == "m":
            r.add_image(meter_tex(int(parts[1]), parts[2]), 84, 11, Color.WHITE, INLINE_ALIGNMENT_CENTER)
        pos = m.get_end()
    if pos < markup.length():
        r.append_text(markup.substr(pos))

## measured width of a non-wrapping rich label (icons count as their size + gap)
var _re_tag := RegEx.create_from_string("\\[[^\\]]*\\]")
func rich_width(r: RichTextLabel) -> float:
    var mk: String = r.get_meta("markup", "")
    var best := 0.0
    for line in mk.split("\n"):
        var extra := 0.0
        for m in _re_tok.search_all(line):
            var parts := m.get_string(1).split(":")
            extra += (int(parts[4]) if parts[0] == "i" else 84) + 2
        var plain := _re_tag.sub(_re_tok.sub(line, "", true), "", true)
        best = maxf(best, AS.font.get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + extra)
    return ceil(best) + 6

func col_text(t: String, c: String) -> String:
    return "[color=%s]%s[/color]" % [c, t]

# ============================================================ SETUP
func setup(has_save: bool) -> void:
    _re_tok.compile("\\{((?:i|m):[^}]+)\\}")
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    make_theme()
    floats_layer = Control.new()
    floats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    floats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(floats_layer)
    hud_tl_box = _frame()
    hud_tl = rich("")
    hud_tl.custom_minimum_size.x = 250
    hud_tl_box.add_child(hud_tl)
    hint_box = _frame()
    hint_lbl = lbl("", Color("#ffe9a8"))
    hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint_box.add_child(hint_lbl)
    hud_tr_box = _frame()
    var trh = HBoxContainer.new()
    trh.add_theme_constant_override("separation", 6)
    hud_tr_box.add_child(trh)
    trh.add_child(icon_rect(["icons", 2, 1], 24))
    cr_lbl = lbl("0")
    trh.add_child(cr_lbl)
    var sp = Control.new()
    sp.custom_minimum_size.x = 8
    trh.add_child(sp)
    trh.add_child(icon_rect(["icons", 3, 1], 24))
    data_lbl = lbl("0")
    trh.add_child(data_lbl)
    menu = HBoxContainer.new()
    add_child(menu)
    menu.add_child(btn("가방 I", func(): if G.started and not G.busy: open_panel("inv"), true))
    menu.add_child(btn("도움말 H", func(): if G.started and not G.busy: open_panel("help")))
    menu.add_child(btn("지력 F", func(): if G.started and not G.busy: toggle_overlay()))
    menu.add_child(btn("저장", func():
        if G.started and not G.busy:
            G.save()
            G.toast("저장되었습니다")))
    info_box = _frame()
    info_lbl = rich("")
    info_box.add_child(info_lbl)
    hotbar_box = PanelContainer.new()
    var hsb = sbt("ui_panel", 8, 6, 8)
    hotbar_box.add_theme_stylebox_override("panel", hsb)
    add_child(hotbar_box)
    var hb = HBoxContainer.new()
    hb.add_theme_constant_override("separation", 2)
    hotbar_box.add_child(hb)
    for i in 10:
        var s = Slot.new(self, "hot", i)
        hb.add_child(s)
        hot_slots.append(s)
    toolname = lbl("", Color("#bfe6ff"))
    toolname.add_theme_constant_override("outline_size", 4)
    toolname.add_theme_color_override("font_outline_color", Color(0, 0, 0))
    add_child(toolname)
    toasts = VBoxContainer.new()
    toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
    toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(toasts)
    # modal
    modal = ColorRect.new()
    modal.color = Color(3 / 255.0, 5 / 255.0, 14 / 255.0, 0.45)
    modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    modal.visible = false
    modal.gui_input.connect(func(e):
        if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
            close_modal())
    modal.set_drag_forwarding(Callable(), _bag_can_drop, _bag_drop)
    add_child(modal)
    panel = PanelContainer.new()
    panel.mouse_filter = Control.MOUSE_FILTER_STOP
    panel.set_drag_forwarding(Callable(), _bag_can_drop, _bag_drop)
    modal.add_child(panel)
    panel_vb = VBoxContainer.new()
    panel.add_child(panel_vb)
    scroll = ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    content = VBoxContainer.new()
    content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation", 6)
    scroll.add_child(content)
    fade_rect = ColorRect.new()
    fade_rect.color = Color("#02030a")
    fade_rect.modulate.a = 0.0
    fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(fade_rect)
    _build_title(has_save)
    _set_playing(false)

func _frame() -> PanelContainer:
    var p = PanelContainer.new()
    p.theme_type_variation = "Frame"
    p.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(p)
    return p

func _set_playing(on: bool) -> void:
    for n in [hud_tl_box, hud_tr_box, hint_box, hotbar_box, toolname, info_box, menu]:
        n.visible = on

func _build_title(has_save: bool) -> void:
    title = Control.new()
    title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(title)
    var bg = TextureRect.new()
    var gt = GradientTexture2D.new()
    var gr = Gradient.new()
    gr.set_color(0, Color(5 / 255.0, 8 / 255.0, 25 / 255.0, 0.55))
    gr.set_color(1, Color(2 / 255.0, 3 / 255.0, 10 / 255.0, 0.92))
    gt.gradient = gr
    gt.fill = GradientTexture2D.FILL_RADIAL
    gt.fill_from = Vector2(0.5, 0.5)
    gt.fill_to = Vector2(1.1, 1.1)
    bg.texture = gt
    bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    title.add_child(bg)
    var cc = CenterContainer.new()
    cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    title.add_child(cc)
    var box = PanelContainer.new()
    var bsb = sbt("ui_panel", 8, 10, 30)
    box.add_theme_stylebox_override("panel", bsb)
    cc.add_child(box)
    var vb = VBoxContainer.new()
    vb.alignment = BoxContainer.ALIGNMENT_CENTER
    vb.add_theme_constant_override("separation", 10)
    box.add_child(vb)
    var h1 = lbl("외계행성 농장", C_CYAN, 64)
    h1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    h1.add_theme_color_override("font_shadow_color", Color("#0a1a50"))
    h1.add_theme_constant_override("shadow_offset_y", 4)
    h1.add_theme_constant_override("shadow_offset_x", 0)
    vb.add_child(h1)
    var p = lbl("차가운 외계 행성에 정착한 우주 농부가 되어 외계 식물을 키우세요.\n수확물을 팔아 연구하고, 땅을 개간하고, 새로운 행성으로 나아가세요.", Color("#a9c4ee"))
    p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    vb.add_child(p)
    var hb = HBoxContainer.new()
    hb.alignment = BoxContainer.ALIGNMENT_CENTER
    hb.add_theme_constant_override("separation", 12)
    vb.add_child(hb)
    hb.add_child(btn("새 게임", func(): _start(true), false, false, 32))
    if has_save:
        hb.add_child(btn("이어하기", func(): _start(false), true, false, 32))
    var grid = GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 16)
    grid.add_theme_constant_override("v_separation", 3)
    var gc = CenterContainer.new()
    gc.add_child(grid)
    vb.add_child(gc)
    for kv in [["WASD / 방향키", "이동"], ["E / Space / 클릭", "도구 사용 · 상호작용 · 수확"], ["1 ~ 0 / 휠", "도구 선택"],
            ["Q", "씨앗 종류 바꾸기"], ["I / Tab", "가방"], ["F", "지력 오버레이"], ["H", "도움말"]]:
        grid.add_child(lbl(kv[0], C_CYAN))
        grid.add_child(lbl(kv[1], Color("#bcd2f5")))

func _start(fresh: bool) -> void:
    if fresh:
        G.S = G.new_state()
        G.delete_save()
    G.fix_items()
    G.aliens.clear()
    G.shots.clear()
    G.raid = null
    G.farm()
    G.started = true
    title.visible = false
    _set_playing(true)
    render_hotbar()
    toast("%s에 정착했습니다. 첫 농사를 시작해볼까요?" % D.PLANETS[G.S.planet].n, "#7ff0ff", 5000)

# ============================================================ PER-FRAME
func _process(dt: float) -> void:
    var vs = get_viewport_rect().size
    _layout(vs)
    for i in range(floats.size() - 1, -1, -1):
        var f = floats[i]
        f.life -= dt
        f.y -= 14 * dt
        var l: Label = f.el
        l.position = Vector2((f.x - G.cam.x) * G.SCALE - l.size.x / 2.0, (f.y - G.cam.y) * G.SCALE - l.size.y)
        l.modulate.a = minf(1.0, f.life * 1.5)
        if f.life <= 0:
            l.queue_free()
            floats.remove_at(i)
    if panel_kind == "lab":
        var on = fmod(G.world_time, 1.2) > 0.6
        for n in lab_nodes:
            if n.get_meta("state") == "ready":
                n.modulate = Color(1.35, 1.35, 1.35) if on else Color.WHITE
    hud_t -= dt
    if hud_t <= 0 and G.started:
        hud_t = 0.15
        render_hud()
        render_info()
        render_hint()
        if not G.modal_open:
            render_hotbar()

func _layout(vs: Vector2) -> void:
    hud_tl_box.position = Vector2(14, 14)
    hud_tl.custom_minimum_size.x = maxf(250, rich_width(hud_tl))
    hud_tl_box.reset_size()
    info_lbl.custom_minimum_size.x = rich_width(info_lbl)
    hud_tr_box.reset_size()
    hud_tr_box.position = Vector2(vs.x - 14 - hud_tr_box.size.x, 14)
    menu.reset_size()
    menu.position = Vector2(vs.x - 14 - menu.size.x, hud_tr_box.position.y + hud_tr_box.size.y + 6)
    toasts.reset_size()
    toasts.position = Vector2(vs.x - 14 - toasts.size.x, menu.position.y + menu.size.y + 8)
    for c in toasts.get_children():
        c.size_flags_horizontal = Control.SIZE_SHRINK_END
    # hint: centered at the top, squeezed between the left and right HUD blocks when they would overlap
    var left = hud_tl_box.position.x + hud_tl_box.size.x + 8
    var right = minf(hud_tr_box.position.x, menu.position.x) - 8
    var maxw = minf(vs.x * 0.46, right - left - 40)
    var tw = AS.font.get_string_size(hint_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 4
    hint_lbl.custom_minimum_size.x = maxf(120, minf(tw, maxw))
    hint_box.reset_size()
    var hx = (vs.x - hint_box.size.x) / 2.0
    hx = clampf(hx, left, maxf(left, right - hint_box.size.x))
    hint_box.position = Vector2(hx, 12)
    hotbar_box.reset_size()
    hotbar_box.position = Vector2((vs.x - hotbar_box.size.x) / 2.0, vs.y - 10 - hotbar_box.size.y)
    toolname.reset_size()
    toolname.position = Vector2((vs.x - toolname.size.x) / 2.0, hotbar_box.position.y - 6 - toolname.size.y)
    info_box.reset_size()
    info_box.position = Vector2(14, vs.y - 12 - info_box.size.y)
    if modal.visible:
        var pw = minf(860.0, vs.x * 0.94)
        panel.custom_minimum_size.x = pw
        var maxh = vs.y * 0.86
        var hdr_h = 0.0
        for c in panel_vb.get_children():
            if c != scroll:
                hdr_h += c.get_combined_minimum_size().y + 4
        var ch = content.get_combined_minimum_size().y
        scroll.custom_minimum_size.y = minf(ch, maxh - hdr_h - 44)
        panel.reset_size()
        panel.position = ((vs - panel.size) / 2.0).round()

# ============================================================ TOAST / FLOAT / FADE
func toast(msg: String, col: String = "#dff6ff", ms: int = 3200) -> void:
    var p = PanelContainer.new()
    p.theme_type_variation = "Frame"
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    p.add_child(lbl(msg, Color(col)))
    toasts.add_child(p)
    while toasts.get_child_count() > 5:
        var c = toasts.get_child(0)
        toasts.remove_child(c)
        c.queue_free()
    get_tree().create_timer(ms / 1000.0).timeout.connect(func():
        if is_instance_valid(p):
            p.queue_free())

func float_text(x: float, y: float, txt: String, col: String) -> void:
    var l = lbl(txt, Color(col))
    l.add_theme_constant_override("outline_size", 4)
    l.add_theme_color_override("font_outline_color", Color("#05070f"))
    floats_layer.add_child(l)
    floats.append({"x": x, "y": y, "el": l, "life": 1.6})

func fade(on: bool, cb: Callable) -> void:
    var tw = create_tween()
    tw.tween_property(fade_rect, "modulate:a", 1.0 if on else 0.0, 0.45)
    get_tree().create_timer(0.48).timeout.connect(cb)

# ============================================================ HUD
func render_hud() -> void:
    var S = G.S
    var P = D.PLANETS[S.planet]
    var h = G.hour_of_day()
    var hh = int(floor(h))
    var mm = int(floor((h - hh) * 6)) * 10
    var is_day = h >= 6 and h < 19
    var s = col_text(P.n, "#7ff0ff") + " " + col_text(P.sub, "#8aa4d6") + "\n"
    s += I(D.SEASONS[G.season()].icon) + " %s %d일 · %d일차\n" % [D.SEASONS[G.season()].n, G.day_in_season(), G.day()]
    s += I(["icons", 2, 2] if is_day else ["icons", 0, 2]) + " %02d:%02d" % [hh, mm]
    if h >= 22:
        s += " " + col_text("· 늦었어요! 집에서 잠을 자세요", "#ff9ab0")
    if G.raid and G.raid.phase == "warn":
        s += "\n" + col_text("[경보] 침입 경보 · %02d:00 도착" % int(fmod(G.raid.at, 24.0)), "#ff8a6a")
    elif G.raid:
        s += "\n" + col_text("[경보] 침입 중! 남은 적 %d" % (G.aliens.size() + G.raid.queue.size()), "#ff8a6a")
    set_rich(hud_tl, s)
    cr_lbl.text = G.fmt(S.credits)
    data_lbl.text = G.fmt(S.data)

func fert_label(v: float) -> String:
    return "비옥" if v >= 75 else ("양호" if v >= 50 else ("척박" if v >= 25 else "고갈"))

func render_info() -> void:
    if not G.started or G.modal_open:
        info_box.visible = false
        return
    var tt = G.target_tile()
    var t = G.tile_at(tt.x, tt.y)
    var h = ""
    if t != null:
        var lp = D.plot_at(tt.x, tt.y)
        if lp >= 0 and not G.plot_open(lp):
            h = col_text("잠긴 구역", "#7ff0ff") + "\n[E] 해금: %s 크레딧" % G.fmt(G.next_plot_cost())
        elif t.st != null:
            var st = null
            for s in D.STRUCTS:
                if s.id == t.st:
                    st = s
            if st:
                var what = {"tank": "물 보충", "home": "잠자기 · 저장", "shop": "사고 팔기", "lab": "연구하기", "pad": "행성 이동"}
                h = col_text(st.n, "#7ff0ff") + "\n[E] " + what[st.id]
            else:
                h = col_text("가로등", "#7ff0ff")
        elif t.t == "w":
            h = col_text("황무지" if t.o != null else "거친 땅", "#7ff0ff") + "\n개간 드릴로 개간: %d 크레딧" % G.clear_cost()
            if t.o != null and ((int(t.o[0]) == 0 and int(t.o[1]) == 0) or (int(t.o[0]) == 2 and int(t.o[1]) == 0)):
                h += " · 광물 채굴"
        elif t.t == "b":
            h = col_text("행성 경계", "#7ff0ff")
        elif t.t == "g" or t.t == "s":
            var exact = G.has("analyzer")
            h = col_text("밭" if t.t == "s" else "개간된 땅", "#7ff0ff") + (" · 스프링클러" if t.spr else "") + "\n"
            h += "지력 " + M(t.fert / 100.0, "#5ff2c8" if t.fert >= 50 else "#ff9a7a") + " " + (str(int(round(t.fert))) if exact else fert_label(t.fert))
            if t.t == "s":
                h += "\n수분 " + M(t.moist, "#4fe0ff") + " " + ("촉촉" if t.moist > 0 else "건조")
            if t.crop == null and t.t == "s" and t.fert < 100:
                h += "\n" + col_text("휴경 중: 지력 회복 +%d/일" % int(G.regen_rate() * 24), "#8aa4d6")
            if t.last != null:
                h += "\n" + col_text("이전 작물: " + D.CROPS[t.last].n, "#8aa4d6")
            var c = t.crop
            if c:
                var C = D.CROPS[c.id]
                h += "\n" + col_text(C.n, "#7ff0ff") + " "
                if c.dead:
                    h += col_text("시듦 (괭이로 제거)", "#ff7a9a")
                elif c.pest:
                    h += col_text("해충! %d시간 후 시듦" % (30 - int(c.pest)), "#c6ff5a")
                elif c.g >= C.hours:
                    h += col_text("수확 가능! [E]", "#ffe066")
                else:
                    h += "%d%% · 약 %d시간" % [int(floor(c.g / C.hours * 100)), int(ceil((C.hours - c.g) / G.grow_mult(c.id, G.S.planet)))]
                    if t.moist <= 0:
                        h += " " + col_text("(물 필요)", "#ff9a7a")
                if exact and not c.dead:
                    var o = G.grade_odds(G.grade_q(t, c, G.S.planet))
                    h += "\n"
                    for i in 4:
                        h += "[bgcolor=#0b1430][color=%s] %s %d%% [/color][/bgcolor] " % [D.GRADES[i].col, D.GRADES[i].k, int(round(o[i] * 100))]
    info_box.visible = h != ""
    if h != "":
        set_rich(info_lbl, h)

var HINTS = [
    ["괭이(1)를 들고 울타리 안 땅을 바라본 채 [E]를 눌러 밭을 일구세요", func(): return G.farm().tiles.any(func(t): return t.t == "s")],
    ["씨앗(3)을 골라 밭에 심으세요", func(): return G.S.farms.values().any(func(f): return f.tiles.any(func(t): return t.crop != null))],
    ["물뿌리개(2)로 물을 주세요 — 물이 떨어지면 급수탱크에서 보충", func(): return G.S.farms.values().any(func(f): return f.tiles.any(func(t): return t.crop != null and t.moist > 0))],
    ["작물이 자라면 [E]로 수확하세요 — 밤에는 거주 돔에서 잠을 자면 시간이 흘러요", func(): return G.S.harvested > 0],
    ["교역 터미널에서 수확물을 판매하세요 (시세는 계속 변해요)", func(): return G.S.earned > 0],
    ["연구소에서 새로운 작물이나 장비를 연구하세요", func(): return G.S.research.size() > 0],
    ["잠긴 구역을 바라보고 [E]를 눌러 크레딧으로 새 밭 구역을 해금하세요", func(): return G.S.farms.values().any(func(f): return f.plots.count(true) > 1)],
    ["네뷸라 항로를 연구해 새로운 행성으로 가보세요 (발사대)", func(): return G.S.planets.size() > 1],
    ["최종 목표: 은하 농업 연맹 인증을 연구하세요", func(): return G.S.won],
]

func render_hint() -> void:
    while int(G.S.hint) < HINTS.size() and HINTS[int(G.S.hint)][1].call():
        G.S.hint = int(G.S.hint) + 1
    if int(G.S.hint) >= HINTS.size() or G.modal_open:
        hint_box.visible = false
        return
    hint_box.visible = true
    hint_lbl.text = "▶ " + HINTS[int(G.S.hint)][0]

# ============================================================ HOTBAR / SLOTS
func slot_info(id):
    if id == null or not D.TOOL_BY.has(id):
        return null
    var tl = D.TOOL_BY[id]
    var S = G.S
    var ic = [D.CROPS[S.seed].sheet, 4, D.CROPS[S.seed].row] if id == "seed" else tl.icon
    var n = ""
    if id == "seed":
        n = str(int(S.seeds.get(S.seed, 0)))
    elif id == "pest":
        n = str(int(S.items.pest))
    elif id == "fert":
        n = str(int(S.items.fert))
    elif D.MACHINE.has(id):
        n = str(int(S.items[D.MACHINE[id]]))
    return {"tl": tl, "ic": ic, "n": n, "locked": tl.req != null and not G.has(tl.req)}

func fill_slot(s: Slot, id, key_label: String = "") -> void:
    var si = slot_info(id)
    s.lbl_k.text = key_label
    s.bar_frac = -1.0
    s.tex.material = null
    if si == null:
        s.tex.texture = null
        s.lbl_n.text = ""
        s.modulate = Color(1, 1, 1, 0.55)
        s.tooltip_text = ""
    else:
        s.tex.texture = AS.icon(si.ic)
        s.lbl_n.text = si.n
        s.modulate = Color(1, 1, 1, 0.3) if si.locked else Color.WHITE
        s.tooltip_text = si.tl.n
        if D.MACHINE.has(id) and si.n == "0":
            s.tex.material = gray_mat
        if id == "can":
            s.bar_frac = float(G.S.water) / (40.0 if G.has("bigcan") else 15.0)
    s.queue_redraw()

func render_hotbar() -> void:
    if get_viewport().gui_is_dragging():
        return
    for i in 10:
        var s: Slot = hot_slots[i]
        s.sel = int(G.S.tool) == i
        fill_slot(s, G.S.hotbar[i], str((i + 1) % 10))
    var tl = G.cur_tool()
    toolname.text = ("씨앗: %s — %s" % [D.CROPS[G.S.seed].n, tl.desc]) if tl.id == "seed" else ("%s — %s" % [tl.n, tl.desc])

func select_tool(i: int) -> void:
    G.S.tool = i
    render_hotbar()

func cycle_seed() -> void:
    var pool = []
    for id in D.CROP_IDS:
        if G.unlocked(id):
            pool.append(id)
    var i = pool.find(G.S.seed)
    G.S.seed = pool[(i + 1) % pool.size()]
    var si: int = G.S.hotbar.find("seed")
    if si >= 0:
        G.S.tool = si
    render_hotbar()
    G.toast("씨앗: %s (%d개)" % [D.CROPS[G.S.seed].n, int(G.S.seeds.get(G.S.seed, 0))])

func toggle_overlay() -> void:
    G.overlay = not G.overlay
    G.toast("지력 오버레이 켜짐" if G.overlay else "지력 오버레이 꺼짐")

func place_in_hotbar(id: String, idx: int) -> void:
    var old: int = G.S.hotbar.find(id)
    if old >= 0:
        G.S.hotbar[old] = G.S.hotbar[idx]   # moving an equipped item swaps places
    G.S.hotbar[idx] = id

func slot_click(s: Slot) -> void:
    if s.kind == "hot":
        select_tool(int(s.value))
    elif s.kind == "seedsel":
        G.S.seed = s.value
        var si: int = G.S.hotbar.find("seed")
        if si >= 0:
            G.S.tool = si
    elif s.kind == "inv":
        place_in_hotbar(s.value, int(G.S.tool))
        G.toast("%s을(를) %d번 칸에 꺼냈습니다" % [D.TOOL_BY[s.value].n, (int(G.S.tool) + 1) % 10])
    _refresh_after_slot()

func _refresh_after_slot() -> void:
    render_hotbar()
    if panel_kind == "inv":
        render_panel()

func slot_drag_data(s: Slot):
    var id = null
    if s.kind == "hot":
        id = G.S.hotbar[int(s.value)]
    elif s.kind == "inv":
        id = s.value
    var si = slot_info(id)
    if si == null:
        return null
    var wrap = Control.new()
    var r = icon_rect(si.ic, 48)
    r.position = Vector2(-24, -24)
    r.modulate.a = 0.9
    wrap.add_child(r)
    s.set_drag_preview(wrap)
    return {"kind": s.kind, "v": s.value}

func slot_can_drop(s: Slot, data) -> bool:
    if not (data is Dictionary) or not data.has("kind"):
        return false
    if s.kind == "hot":
        return data.kind == "hot" or data.kind == "inv"
    return data.kind == "hot" and panel_kind == "inv"   # dropping a hotbar item onto the bag puts it away

func slot_drop(s: Slot, data) -> void:
    if s.kind == "hot":
        var idx = int(s.value)
        if data.kind == "hot":
            var a = int(data.v)
            var tmp = G.S.hotbar[a]
            G.S.hotbar[a] = G.S.hotbar[idx]
            G.S.hotbar[idx] = tmp
            if int(G.S.tool) == a:
                G.S.tool = idx
        else:
            place_in_hotbar(data.v, idx)
    else:
        G.S.hotbar[int(data.v)] = null
    call_deferred("_refresh_after_slot")

func _bag_can_drop(_p: Vector2, data) -> bool:
    return data is Dictionary and data.get("kind") == "hot" and panel_kind == "inv"

func _bag_drop(_p: Vector2, data) -> void:
    G.S.hotbar[int(data.v)] = null
    call_deferred("_refresh_after_slot")

# ============================================================ PANELS
func open_panel(kind: String) -> void:
    panel_kind = kind
    G.modal_open = true
    modal.visible = true
    render_panel()

func close_modal() -> void:
    G.modal_open = false
    panel_kind = ""
    modal.visible = false

func _clear(n: Node) -> void:
    for c in n.get_children():
        n.remove_child(c)
        c.queue_free()

func _header(ic, text: String, extra: Control = null) -> void:
    var hb = HBoxContainer.new()
    hb.add_theme_constant_override("separation", 10)
    if ic != null:
        hb.add_child(icon_rect(ic, 32))
    hb.add_child(lbl(text, C_CYAN, 32))
    var sp = Control.new()
    sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    hb.add_child(sp)
    if extra:
        hb.add_child(extra)
    hb.add_child(btn("닫기 [Esc]", close_modal))
    panel_vb.add_child(hb)
    var line = Control.new()
    line.custom_minimum_size.y = 10
    line.draw.connect(func():
        var w = line.size.x
        var x = 0.0
        while x < w:
            line.draw_rect(Rect2(x, 4, minf(6, w - x), 2), Color("#2c4f8f"))
            x += 10)
    panel_vb.add_child(line)

func render_panel() -> void:
    _clear(panel_vb)
    scroll = ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    content = VBoxContainer.new()
    content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation", 6)
    scroll.add_child(content)
    lab_nodes.clear()
    var S = G.S
    match panel_kind:
        "home":
            _header(["icons", 0, 3], "거주 돔")
            content.add_child(rich("편안한 캡슐 침대가 있습니다. 잠을 자면 다음 날 아침 6시가 되고 게임이 저장됩니다.\n밤사이에도 작물은 수분이 남아있는 동안 계속 자랍니다.", 780, true))
            var hb = HBoxContainer.new()
            hb.add_child(btn("잠자기", func(): G.sleep(false), true))
            hb.add_child(btn("저장만 하기", func():
                G.save()
                G.toast("저장되었습니다")))
            hb.add_child(btn("도움말", func(): open_panel("help")))
            content.add_child(hb)
        "shop":
            _build_shop()
        "lab":
            _build_lab()
        "inv":
            _build_inv()
        "pad":
            _header(["icons", 1, 3], "발사대 — 행성 이동")
            content.add_child(rich("이동 시 연료비 40 크레딧, 3시간 소요. 각 행성의 농장은 따로 관리되며, 떠나 있어도 작물은 계속 자랍니다.", 780, true))
            for pid in D.PLANET_IDS:
                var Pl = D.PLANETS[pid]
                var here: bool = pid == S.planet
                var open: bool = Pl.route == null or G.has(Pl.route)
                var row = PanelContainer.new()
                row.theme_type_variation = "Frame"
                var hb = HBoxContainer.new()
                hb.add_theme_constant_override("separation", 14)
                row.add_child(hb)
                var sw = TextureRect.new()
                sw.texture = AS.at[Pl.ground].alb
                sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
                sw.custom_minimum_size = Vector2(60, 60)
                hb.add_child(sw)
                var tx = rich(col_text(Pl.n, "#7ff0ff") + " " + col_text(Pl.sub, "#8aa4d6") + "\n" + Pl.desc + "\n특산 작물(등급↑): " + Pl.specs, 0, true)
                tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                hb.add_child(tx)
                if here:
                    hb.add_child(lbl("현재 위치", Color("#3fe0a0")))
                elif open:
                    var p2: String = pid
                    hb.add_child(btn("이동", func(): G.travel(p2), false, S.credits < 40))
                else:
                    hb.add_child(lbl("필요: " + D.RES[Pl.route].n, Color("#8aa4d6")))
                content.add_child(row)
        "help":
            _header(null, "도움말")
            var c = "#7ff0ff"
            var txt = col_text("조작", c) + " — WASD 이동 · E/Space/클릭 사용 · 1~0 도구 · Q 씨앗 변경 · F 지력 오버레이 · Esc 닫기\n"
            txt += col_text("가방", c) + " — I 키로 열어 도구·자동 기계를 도구 칸으로 드래그해 꺼내고, 도구 칸끼리도 드래그로 위치를 바꿀 수 있어요.\n"
            txt += col_text("농사", c) + " — 괭이로 밭을 일구고 씨앗을 심은 뒤 물을 주세요. 작물은 [u]흙이 촉촉한 동안만[/u] 자랍니다. 다 자라면 아무 도구로나 [E] 수확.\n"
            txt += col_text("지력", c) + " — 지력이 높을수록 높은 등급(C/B/A/S)이 나옵니다. 수확하면 지력이 줄고, [u]같은 작물을 연달아 심으면 더 많이[/u] 줄어요. 빈 밭은 시간이 지나면 회복됩니다. 비료로 즉시 회복.\n"
            txt += col_text("등급", c) + " — 지력 · 물을 꾸준히 준 비율 · 제철 여부 · 행성 특산 여부로 결정됩니다.\n"
            txt += col_text("병충해", c) + " — 해충이 붙으면 성장이 멈추고 30시간 뒤 시듭니다. 옆 작물로 번지니 농약으로 빨리 퇴치하세요. 가끔 해충 떼가 습격합니다.\n"
            txt += col_text("계절", c) + " — 7일마다 결빙기→해빙기→개화기→폭풍기. 제철 작물은 25% 빨리 자랍니다. 폭풍기엔 해충이 늘고 흙이 빨리 마릅니다.\n"
            txt += col_text("시장", c) + " — 시세는 매시간 변하고 많이 팔면 떨어집니다. 수요 급증 소식을 노리세요.\n"
            txt += col_text("구역", c) + " — 잠긴 6x6 구역을 바라보고 [E]로 크레딧을 내 해금하세요. 구역 안의 황무지는 개간 드릴로 개간합니다(비용 점점 증가). 바위·수정을 개간하면 광물이 나와요.\n"
            txt += col_text("침입", c) + " — 둘째 날부터 주기적으로 외계생명체가 침입해 작물을 먹어치웁니다. 경보가 울리면 퇴치기로 쏘거나(클릭하면 마우스 방향), 전기 울타리·자동 포탑을 연구해 설치하세요. 처치하면 크레딧과 데이터를 얻고, 피해 없이 막으면 보너스!\n"
            txt += col_text("시간", c) + " — 하루는 약 2분. 새벽 2시가 넘으면 쓰러집니다. 자동 저장됩니다."
            var r = rich(txt, 790, true)
            r.add_theme_constant_override("line_separation", 6)
            content.add_child(r)
        "plot":
            var cost = G.next_plot_cost()
            var n = G.open_plot_count()
            _header(["icons", 2, 1], "밭 구역 해금")
            var r = rich("6×6 크기의 새 밭 구역을 해금합니다. 해금하면 울타리가 세워지고 그 안에서 밭을 일굴 수 있어요.\n구역 안의 황무지는 개간 드릴로 따로 개간해야 합니다.\n보유 구역 %d / %d · 해금 비용 %s (보유 %s)" % [n, D.PLOTS.size(), col_text(G.fmt(cost) + " 크레딧", "#f2c66d"), G.fmt(S.credits)], 780, true)
            r.add_theme_constant_override("line_separation", 12)
            content.add_child(r)
            var hb = HBoxContainer.new()
            hb.add_child(btn("해금하기", func(): G.unlock_plot(), true, S.credits < cost))
            content.add_child(hb)
        "win":
            _header(["icons", 0, 2], "은하 농업 연맹 인증 획득!")
            content.add_child(rich("축하합니다! %d일 만에 세 행성을 일군 전설의 우주 농부가 되었습니다.\n총 판매액 %s 크레딧 · 총 수확 %d회\n계속해서 농장을 키워보세요." % [G.day(), G.fmt(S.earned), int(S.harvested)], 780, true))
    panel_vb.add_child(scroll)

func _cell(c: Control, grid: GridContainer) -> void:
    c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    grid.add_child(c)

func _row_sep(grid: GridContainer) -> void:
    for i in grid.columns:
        var s = ColorRect.new()
        s.color = Color("#1c2a55")
        s.custom_minimum_size = Vector2(0, 1)
        grid.add_child(s)

func _spark(hist: Array) -> Control:
    var c = Control.new()
    c.custom_minimum_size = Vector2(70, 20)
    var h = hist.slice(maxi(0, hist.size() - 24))
    var mn: float = h.min()
    var mx: float = h.max()
    var r = mx - mn
    if r == 0:
        r = 1
    var pts = PackedVector2Array()
    for i in h.size():
        pts.append(Vector2(i * 3, 18 - (h[i] - mn) / r * 16))
    c.draw.connect(func(): c.draw_polyline(pts, Color("#4fe0ff"), 1.5))
    return c

func _build_shop() -> void:
    var S = G.S
    _header(["icons", 3, 3], "교역 터미널 — 은하 시장")
    var tabs = HBoxContainer.new()
    tabs.add_theme_constant_override("separation", 2)
    var t1 = btn("판매", func():
        shop_tab = "sell"
        render_panel())
    var t2 = btn("구매", func():
        shop_tab = "buy"
        render_panel())
    for pair in [[t1, "sell"], [t2, "buy"]]:
        var b: Button = pair[0]
        if shop_tab == pair[1]:
            b.add_theme_stylebox_override("normal", th.get_stylebox("hover", "Button"))
            b.add_theme_color_override("font_color", Color("#05202a"))
        else:
            b.modulate = Color(0.55, 0.55, 0.62)
        b.custom_minimum_size.x = 80
        tabs.add_child(b)
    var sp = Control.new()
    sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tabs.add_child(sp)
    tabs.add_child(rich(I(["icons", 2, 1]) + " " + G.fmt(S.credits) + " 크레딧"))
    content.add_child(tabs)
    var under = ColorRect.new()
    under.color = Color("#3f7fd0")
    under.custom_minimum_size.y = 2
    content.add_child(under)
    var grid = GridContainer.new()
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 4)
    content.add_child(grid)
    if shop_tab == "sell":
        grid.columns = 6
        for hd in ["", "작물", "시세 (일반 등급)", "24시간 추이", "보유 (등급별)", ""]:
            grid.add_child(lbl(hd, Color("#8aa4d6")))
        _row_sep(grid)
        var any = false
        for id in D.CROP_IDS:
            var cnt = 0
            for g in 4:
                cnt += int(S.inv.get(id + "_" + str(g), 0))
            if not G.unlocked(id) and cnt == 0:
                continue
            var m = S.market[id]
            var prev: float = m.hist[maxi(0, m.hist.size() - 7)]
            var tr = col_text("▲", "#6dffb0") if m.m > prev * 1.02 else (col_text("▼", "#ff7a9a") if m.m < prev * 0.98 else col_text("■", "#8aa4d6"))
            var own = ""
            for g in 4:
                var k = id + "_" + str(g)
                if int(S.inv.get(k, 0)) > 0:
                    own += "[bgcolor=#0b1430][color=%s]%s×%d · %d[/color][/bgcolor] " % [D.GRADES[g].col, D.GRADES[g].k, int(S.inv[k]), G.price_of(id, g)]
            if cnt:
                any = true
            var in_s: bool = D.CROPS[id].seasons.has(G.season())
            _cell(icon_rect(AS.crop_icon(id), 32), grid)
            _cell(rich(D.CROPS[id].n + ("\n" + col_text("제철 (공급↑)", "#8aa4d6") if in_s else "")), grid)
            _cell(rich("%d %s" % [G.price_of(id), tr]), grid)
            _cell(_spark(m.hist), grid)
            _cell(rich(own if own != "" else col_text("-", "#56688f")), grid)
            var bh = HBoxContainer.new()
            if cnt:
                var i2: String = id
                bh.add_child(btn("1개", func():
                    G.sell_crop(i2, 1)
                    render_panel()))
                bh.add_child(btn("모두", func():
                    G.sell_crop(i2, 1 << 30)
                    render_panel()))
            _cell(bh, grid)
            _row_sep(grid)
        content.add_child(rich(col_text("많이 팔수록 시세가 떨어집니다. 제철 작물은 공급이 많아 조금 저렴합니다. 높은 등급일수록 비싸게 팔립니다.", "#8aa4d6"), 780, true))
        var mins = []
        for id in D.MINERALS:
            if int(S.res.get(id, 0)) > 0:
                mins.append(id)
        if mins.size():
            any = true
            var g2 = GridContainer.new()
            g2.columns = 5
            g2.add_theme_constant_override("h_separation", 12)
            for hd in ["", "광물 (개간 시 채굴)", "단가", "보유", ""]:
                g2.add_child(lbl(hd, Color("#8aa4d6")))
            _row_sep(g2)
            for id in mins:
                var i3: String = id
                _cell(icon_rect(D.MINERALS[id].icon, 32), g2)
                _cell(lbl(D.MINERALS[id].n), g2)
                _cell(lbl(str(G.mineral_price(id))), g2)
                _cell(lbl(str(int(S.res[id]))), g2)
                var bh = HBoxContainer.new()
                bh.add_child(btn("1개", func():
                    G.sell_mineral(i3, 1)
                    render_panel()))
                bh.add_child(btn("모두", func():
                    G.sell_mineral(i3, 1 << 30)
                    render_panel()))
                _cell(bh, g2)
            content.add_child(g2)
        if any:
            var hb = HBoxContainer.new()
            hb.add_child(btn("전부 판매", func():
                for id in D.CROP_IDS:
                    G.sell_crop(id, 1 << 30)
                for id in D.MINERALS:
                    G.sell_mineral(id, 1 << 30)
                render_panel(), true))
            content.add_child(hb)
    else:
        grid.columns = 6
        for hd in ["", "품목", "가격", "보유", "제철", ""]:
            grid.add_child(lbl(hd, Color("#8aa4d6")))
        _row_sep(grid)
        for id in D.CROP_IDS:
            if not G.unlocked(id):
                continue
            var C = D.CROPS[id]
            var i2: String = id
            _cell(icon_rect(AS.crop_icon(id), 32), grid)
            var sub = "%d시간 · 지력 -%d%s · 특산지 %s" % [C.hours, C.drain, " · 재수확" if C.regrow else "", D.PLANETS[C.spec].n]
            _cell(rich(C.n + " 씨앗\n" + col_text(sub, "#8aa4d6")), grid)
            _cell(lbl(str(G.seed_price(id))), grid)
            _cell(lbl(str(int(S.seeds.get(id, 0)))), grid)
            var ss = []
            for s in C.seasons:
                ss.append(D.SEASONS[s].n)
            _cell(lbl(", ".join(ss)), grid)
            var bh = HBoxContainer.new()
            for q in [1, 5, 10]:
                var qq: int = q
                bh.add_child(btn("+%d" % q, func(): _buy_seed(i2, qq)))
            _cell(bh, grid)
            _row_sep(grid)
        for it in D.SHOP_ITEMS:
            if it.req != null and not G.has(it.req):
                continue
            var iid: String = it.id
            _cell(icon_rect(it.icon, 32), grid)
            _cell(lbl(it.n), grid)
            _cell(lbl(str(it.price)), grid)
            _cell(lbl(str(int(S.items[it.id]))), grid)
            _cell(lbl(""), grid)
            var bh = HBoxContainer.new()
            for q in [1, 5]:
                var qq: int = q
                bh.add_child(btn("+%d" % q, func(): _buy_item(iid, qq)))
            _cell(bh, grid)
            _row_sep(grid)

func _buy_seed(id: String, q: int) -> void:
    var c = G.seed_price(id) * q
    if G.S.credits < c:
        G.toast("크레딧이 부족합니다", "#ff7a9a")
    else:
        G.S.credits -= c
        G.S.seeds[id] = int(G.S.seeds.get(id, 0)) + q
    render_panel()
    render_hotbar()

func _buy_item(id: String, q: int) -> void:
    var it = null
    for x in D.SHOP_ITEMS:
        if x.id == id:
            it = x
    var c: int = it.price * q
    if G.S.credits < c:
        G.toast("크레딧이 부족합니다", "#ff7a9a")
    else:
        G.S.credits -= c
        G.S.items[id] += q
    render_panel()
    render_hotbar()

func _build_lab() -> void:
    var S = G.S
    var bar = rich(I(["icons", 2, 1]) + " " + G.fmt(S.credits) + "   " + I(["icons", 3, 1]) + " " + G.fmt(S.data))
    _header(["icons", 2, 3], "연구소", bar)
    var CW = 104
    var RH = 60
    var NS = 52
    var OX = 8
    var OY = 24
    var cols = 6
    var rows = 7
    var TW = OX * 2 + (cols - 1) * CW + NS
    var TH = OY + (rows - 1) * RH + NS + 6
    var cc = CenterContainer.new()
    content.add_child(cc)
    var tree = Control.new()
    tree.custom_minimum_size = Vector2(TW, TH)
    cc.add_child(tree)
    tree.draw.connect(func():
        for r in D.RESEARCH:
            for q in r.req:
                var a = D.RES[q]
                var x1: float = OX + a.c * CW + NS
                var y1: float = OY + a.r * RH + NS / 2.0
                var x2: float = OX + r.c * CW
                var y2: float = OY + r.r * RH + NS / 2.0
                var mx = x2 - 14
                var col = Color("#6fd39a") if G.has(r.id) else (Color("#e8b65c") if G.has(q) else Color("#3a4566"))
                var pts = [Vector2(x1, y1), Vector2(mx, y1), Vector2(mx, y2), Vector2(x2, y2)]
                for i in 3:
                    if G.has(q):
                        tree.draw_line(pts[i], pts[i + 1], col, 3.0)
                    else:
                        tree.draw_dashed_line(pts[i], pts[i + 1], col, 3.0, 4.0))
    var heads = ["기초", "발전", "응용", "고급", "첨단", "최종"]
    for i in heads.size():
        var h = lbl(heads[i], C_SUB)
        h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        h.position = Vector2(OX + i * CW - 20, 0)
        h.size = Vector2(NS + 40, 20)
        tree.add_child(h)
    for r in D.RESEARCH:
        var state = "done" if G.has(r.id) else ("lock" if not r.req.all(func(q): return G.has(q)) else ("ready" if S.credits >= r.cost and S.data >= r.d else "avail"))
        var n = Control.new()
        n.set_meta("state", state)
        n.position = Vector2(OX + r.c * CW, OY + r.r * RH)
        n.size = Vector2(NS, NS)
        n.mouse_filter = Control.MOUSE_FILTER_STOP
        n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        var sb: StyleBox = sb_gold if state == "done" else (sb_slot_sel if state == "ready" else sb_slot)
        n.draw.connect(func(): n.draw_style_box(sb, Rect2(Vector2.ZERO, n.size)))
        var ic = icon_rect(r.ic, 40)
        ic.position = Vector2(6, 6)
        ic.size = Vector2(40, 40)
        ic.use_parent_material = true
        n.add_child(ic)
        if state == "lock":
            n.material = gray_mat
        elif state == "avail":
            n.modulate = Color(0.8, 0.8, 0.8)
        var rid: String = r.id
        var base_y: float = n.position.y
        n.mouse_entered.connect(func():
            n.position.y = base_y - 2
            _show_tip(rid, n))
        n.mouse_exited.connect(func():
            n.position.y = base_y
            rtip.visible = false)
        n.gui_input.connect(func(e):
            if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
                G.do_research(rid)
                if panel_kind == "lab":
                    render_panel()
                render_hotbar())
        tree.add_child(n)
        lab_nodes.append(n)
    rtip = PanelContainer.new()
    rtip.theme_type_variation = "Frame"
    rtip.mouse_filter = Control.MOUSE_FILTER_IGNORE
    rtip.visible = false
    rtip.z_index = 5
    rtip_lbl = rich("", 260, true)
    rtip.add_child(rtip_lbl)
    tree.add_child(rtip)

func _show_tip(id: String, n: Control) -> void:
    var r = D.RES[id]
    var S = G.S
    var done = G.has(id)
    var req_ok: bool = r.req.all(func(q): return G.has(q))
    var ok_c: bool = S.credits >= r.cost
    var ok_d: bool = S.data >= r.d
    var h = col_text(r.n, "#f2c66d") + "\n" + r.desc
    if done:
        h += "\n" + col_text("✔ 연구 완료", "#6fd39a")
    else:
        h += "\n" + col_text(G.fmt(r.cost) + " 크레딧", "#f2c66d" if ok_c else "#e8707a") + " · " + col_text("%d 데이터" % r.d, "#c99bf0" if ok_d else "#e8707a")
        if r.req.size():
            var parts = []
            for q in r.req:
                parts.append(col_text(D.RES[q].n, "#6fd39a" if G.has(q) else "#e8707a"))
            h += "\n" + col_text("필요: ", "#9aa6c8") + ", ".join(parts)
        if req_ok:
            h += "\n" + (col_text("▶ 클릭하여 연구", "#f2c66d") if ok_c and ok_d else col_text("자원이 부족합니다", "#9aa6c8"))
    set_rich(rtip_lbl, h)
    rtip.visible = true
    rtip.reset_size()
    var tw: float = rtip.get_parent().size.x
    var x = n.position.x + 60
    if x + 270 > tw:
        x = n.position.x - 274
    rtip.position = Vector2(x, n.position.y - 4)

func _build_inv() -> void:
    var S = G.S
    _header(["icons", 3, 3], "가방")
    content.add_child(rich(col_text("드래그해서 도구 칸에 배치 · 도구 칸 아이템을 이곳으로 끌어오면 집어넣기 · 클릭하면 선택된 칸(%d번)에 꺼내기" % ((int(S.tool) + 1) % 10), "#9aa6c8"), 780, true))
    var rowbg = PanelContainer.new()
    var rsb = StyleBoxFlat.new()
    rsb.bg_color = Color(0, 0, 0, 0.25)
    rsb.set_content_margin_all(6)
    rowbg.add_theme_stylebox_override("panel", rsb)
    var row = HBoxContainer.new()
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_theme_constant_override("separation", 2)
    rowbg.add_child(row)
    content.add_child(rowbg)
    for i in 10:
        var s = Slot.new(self, "hot", i)
        s.sel = int(S.tool) == i
        fill_slot(s, S.hotbar[i], str((i + 1) % 10))
        row.add_child(s)
    var area = VBoxContainer.new()
    area.add_theme_constant_override("separation", 4)
    area.mouse_filter = Control.MOUSE_FILTER_STOP
    area.set_drag_forwarding(Callable(), _bag_can_drop, _bag_drop)
    content.add_child(area)
    var head = func(t: String, sub: String = ""):
        var r = rich(col_text(t, "#f2c66d") + ("    " + col_text(sub, "#9aa6c8") if sub != "" else ""), 780, true)
        area.add_child(r)
    var grid_of = func() -> HFlowContainer:
        var g = HFlowContainer.new()
        g.add_theme_constant_override("h_separation", 2)
        g.add_theme_constant_override("v_separation", 2)
        area.add_child(g)
        return g
    head.call("도구")
    var g1: HFlowContainer = grid_of.call()
    for id in ["hoe", "can", "seed", "pest", "blast", "drill", "fert"]:
        var s = Slot.new(self, "inv", id)
        fill_slot(s, id)
        s.eq = S.hotbar.has(id)
        g1.add_child(s)
    head.call("자동 기계", "교역 터미널에서 구매 · 개간 드릴로 회수하면 가방으로")
    var machines = []
    for id in ["spr", "fence", "tur"]:
        if G.has(D.TOOL_BY[id].req) or int(S.items[D.MACHINE[id]]) > 0:
            machines.append(id)
    if machines.is_empty():
        area.add_child(lbl("연구 후 구매할 수 있어요 (전기 울타리 · 스프링클러 · 자동 포탑)", Color("#6a7598")))
    else:
        var g2: HFlowContainer = grid_of.call()
        for id in machines:
            var s = Slot.new(self, "inv", id)
            fill_slot(s, id)
            s.eq = S.hotbar.has(id)
            g2.add_child(s)
    head.call("씨앗", "클릭해서 심을 씨앗 선택")
    var g3: HFlowContainer = grid_of.call()
    for id in D.CROP_IDS:
        if not G.unlocked(id) and int(S.seeds.get(id, 0)) <= 0:
            continue
        var s = Slot.new(self, "seedsel", id)
        s.sel = S.seed == id
        s.tex.texture = AS.crop_icon(id)
        s.lbl_n.text = str(int(S.seeds.get(id, 0)))
        s.tooltip_text = D.CROPS[id].n
        g3.add_child(s)
    head.call("광물", "개간할 때 바위·수정에서 채굴 · 교역 터미널에서 판매")
    var any_min = false
    var g4: HFlowContainer = grid_of.call()
    for id in D.MINERALS:
        if int(S.res.get(id, 0)) > 0:
            any_min = true
            var s = Slot.new(self, "static", id)
            s.tex.texture = AS.icon(D.MINERALS[id].icon)
            s.lbl_n.text = str(int(S.res[id]))
            s.tooltip_text = D.MINERALS[id].n
            g4.add_child(s)
    if not any_min:
        g4.add_child(lbl("없음", Color("#6a7598")))
    head.call("수확물")
    var g5: HFlowContainer = grid_of.call()
    var any_crop = false
    for id in D.CROP_IDS:
        for g in 4:
            var k = id + "_" + str(g)
            if int(S.inv.get(k, 0)) > 0:
                any_crop = true
                var s = Slot.new(self, "static", id)
                s.tex.texture = AS.crop_icon(id)
                s.lbl_n.text = D.GRADES[g].k + str(int(S.inv[k]))
                s.lbl_n.add_theme_color_override("font_color", Color(D.GRADES[g].col))
                s.tooltip_text = D.CROPS[id].n + " " + D.GRADES[g].n
                g5.add_child(s)
    if not any_crop:
        g5.add_child(lbl("없음", Color("#6a7598")))
