extends Node
## Loads the 32x32 pixel atlases, derives emissive maps / hue-shifted variants,
## the pixel font and the 2x nine-slice UI skins.

const NAMES := ["crops_a", "crops_b", "character", "objects", "icons", "buildings", "ground_frigia", "ground_nebula",
    "ground_volta", "ground_path", "soil_dry", "soil_wet", "research_icons", "aliens", "alien_items",
    "fence_post", "fence_rail_h", "fence_rail_v", "plot_sign",
    "ui_panel", "ui_frame", "ui_slot", "ui_slot_sel", "ui_button", "ui_button_hot", "ui_button_gold"]
const CELLS := {"crops_a": 32, "crops_b": 32, "character": 32, "objects": 32, "icons": 32, "buildings": 64,
    "research_icons": 32, "aliens": 32, "alien_items": 32}

var at = {}          # name -> {alb, emi, cell, img}
var skins = {}       # ui name -> ImageTexture (2x nearest)
var shadow: ImageTexture
var font: FontFile
var _icon_cache = {}

func _ready() -> void:
    for n in NAMES:
        var tex: Texture2D = load("res://assets/%s.png" % n)
        var img: Image = tex.get_image()
        if img.is_compressed():
            img.decompress()
        img.convert(Image.FORMAT_RGBA8)
        if n.begins_with("ui_"):
            var big = img.duplicate() as Image
            big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
            skins[n] = ImageTexture.create_from_image(big)
            continue
        build_atlas(n, img, CELLS.get(n, img.get_width()))
    # hue-shifted variants of world objects for color variety (same saturation band)
    build_atlas("objects_w", hue_shift(at.objects.img, 140.0, 0.9), 32, "objects")
    build_atlas("objects_g", hue_shift(at.objects.img, -75.0, 0.85), 32, "objects")
    # hard-edged drop shadow sprite
    var sh = Image.create(26, 8, false, Image.FORMAT_RGBA8)
    for y in 8:
        var dy = (y - 3.5) / 4.0
        var hw = int(round(13.0 * sqrt(max(0.0, 1.0 - dy * dy))))
        for x in range(13 - hw, 13 + hw):
            sh.set_pixel(x, y, Color(4 / 255.0, 8 / 255.0, 30 / 255.0, 0.42))
    shadow = ImageTexture.create_from_image(sh)
    font = load("res://assets/neodgm.woff2")
    font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
    font.hinting = TextServer.HINTING_NONE
    font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
    font.generate_mipmaps = false

func build_atlas(name: String, img: Image, cell: int, gkey: String = "") -> void:
    if gkey == "":
        gkey = name
    var w = img.get_width()
    var h = img.get_height()
    var emi = Image.create(w, h, false, Image.FORMAT_RGBA8)
    var g = D.GLOW.get(gkey, null)
    for y in h:
        for x in w:
            var c = img.get_pixel(x, y)
            if c.a < 0.5:
                continue
            var cc = x / cell
            var rr = y / cell
            var gs = 0.0
            if g != null and rr < g.size() and cc < g[rr].size():
                gs = float(g[rr][cc])
            var em = 0.0
            if gs > 0.0:
                var mx = maxf(c.r, maxf(c.g, c.b))
                var mn = minf(c.r, minf(c.g, c.b))
                var s = (mx - mn) / mx if mx > 0.0 else 0.0
                em = clampf((s * mx - 0.32) / 0.4, 0.0, 1.0)
                if D.WHITE_GLOW.has("%s:%d,%d" % [gkey, cc, rr]):
                    em = maxf(em, clampf((mx - 0.72) / 0.2, 0.0, 1.0))
                em *= gs
            emi.set_pixel(x, y, Color(c.r * em, c.g * em, c.b * em, 1.0))
    at[name] = {"alb": ImageTexture.create_from_image(img), "emi": ImageTexture.create_from_image(emi), "cell": cell, "img": img}

func hue_shift(src: Image, deg: float, sat_mul: float) -> Image:
    var img = src.duplicate() as Image
    for y in img.get_height():
        for x in img.get_width():
            var c = img.get_pixel(x, y)
            if c.a < 0.5:
                continue
            var mx = maxf(c.r, maxf(c.g, c.b))
            var mn = minf(c.r, minf(c.g, c.b))
            if mx - mn < 0.06:
                continue
            var l = (mx + mn) / 2.0
            var d = mx - mn
            var s = d / (2.0 - mx - mn) if l > 0.5 else d / (mx + mn)
            var hh: float
            if mx == c.r:
                hh = (c.g - c.b) / d + (6.0 if c.g < c.b else 0.0)
            elif mx == c.g:
                hh = (c.b - c.r) / d + 2.0
            else:
                hh = (c.r - c.g) / d + 4.0
            hh = fposmod(hh * 60.0 + deg, 360.0) / 360.0
            var s2 = minf(1.0, s * sat_mul)
            var q = l * (1.0 + s2) if l < 0.5 else l + s2 - l * s2
            var p = 2.0 * l - q
            img.set_pixel(x, y, Color(_hf(p, q, hh + 1.0 / 3.0), _hf(p, q, hh), _hf(p, q, hh - 1.0 / 3.0), c.a))
    return img

func _hf(p: float, q: float, t: float) -> float:
    t = fposmod(t, 1.0)
    if t < 1.0 / 6.0:
        return p + (q - p) * 6.0 * t
    if t < 0.5:
        return q
    if t < 2.0 / 3.0:
        return p + (q - p) * (2.0 / 3.0 - t) * 6.0
    return p

## AtlasTexture for an atlas cell reference [sheet, col, row]
func icon(ref) -> Texture2D:
    if ref == null:
        return null
    var key = "%s,%d,%d" % [ref[0], int(ref[1]), int(ref[2])]
    if _icon_cache.has(key):
        return _icon_cache[key]
    var a = at[ref[0]]
    var s: int = a.cell
    var t = AtlasTexture.new()
    t.atlas = a.alb
    t.region = Rect2(int(ref[1]) * s, int(ref[2]) * s, s, s)
    _icon_cache[key] = t
    return t

func crop_icon(id: String) -> Texture2D:
    return icon([D.CROPS[id].sheet, 4, D.CROPS[id].row])

func obj_var(x: int, y: int) -> String:
    var hsh = ((x * 73856093) ^ (y * 19349663) ^ (str(G.S.planet).length() * 83492791)) & 0xFFFFFFFF
    var v = hsh % 20
    return "objects" if v < 9 else ("objects_w" if v < 16 else "objects_g")
