extends Node
## Static game data (ported 1:1 from the web version's DATA section).

const T := 32
const MW := 26
const MH := 22
const SEC_PER_HOUR := 6.0

const SEASONS := [
    {"n": "결빙기", "icon": ["icons", 3, 2]}, {"n": "해빙기", "icon": ["icons", 1, 2]},
    {"n": "개화기", "icon": ["icons", 2, 2]}, {"n": "폭풍기", "icon": ["icons", 0, 2]}]

const GRADES := [
    {"n": "일반", "k": "C", "mul": 1.0, "data": 1, "col": "#a9b8d8"},
    {"n": "우수", "k": "B", "mul": 1.5, "data": 2, "col": "#5ff2c8"},
    {"n": "희귀", "k": "A", "mul": 2.2, "data": 4, "col": "#c79bff"},
    {"n": "전설", "k": "S", "mul": 4.0, "data": 8, "col": "#ffe066"}]

const CROPS := {
    "tuber":   {"n": "별감자", "sheet": "crops_a", "row": 0, "hours": 30, "price": 22, "seed": 10, "drain": 8, "seasons": [0, 1], "spec": "frigia", "req": null, "regrow": 0},
    "berry":   {"n": "루미베리", "sheet": "crops_a", "row": 1, "hours": 44, "price": 30, "seed": 25, "drain": 6, "seasons": [1, 2], "spec": "nebula", "req": "berry", "regrow": 20},
    "crystal": {"n": "크리스탈 잎", "sheet": "crops_a", "row": 2, "hours": 56, "price": 72, "seed": 30, "drain": 14, "seasons": [0, 3], "spec": "volta", "req": "crystal", "regrow": 0},
    "shroom":  {"n": "네뷸라 버섯", "sheet": "crops_a", "row": 3, "hours": 36, "price": 48, "seed": 22, "drain": 5, "seasons": [1, 3], "spec": "nebula", "req": "shroom", "regrow": 0},
    "gourd":   {"n": "보이드 호박", "sheet": "crops_b", "row": 0, "hours": 96, "price": 190, "seed": 70, "drain": 22, "seasons": [0, 2], "spec": "frigia", "req": "gourd", "regrow": 0},
    "comet":   {"n": "코멧 덩굴", "sheet": "crops_b", "row": 1, "hours": 70, "price": 62, "seed": 80, "drain": 12, "seasons": [2, 3], "spec": "volta", "req": "comet", "regrow": 30},
    "plasma":  {"n": "플라즈마 꽃", "sheet": "crops_b", "row": 2, "hours": 80, "price": 215, "seed": 90, "drain": 18, "seasons": [1, 3], "spec": "volta", "req": "plasma", "regrow": 0},
    "aurora":  {"n": "오로라 난초", "sheet": "crops_b", "row": 3, "hours": 120, "price": 430, "seed": 160, "drain": 24, "seasons": [0, 2], "spec": "nebula", "req": "aurora", "regrow": 0},
}
const CROP_IDS := ["tuber", "berry", "crystal", "shroom", "gourd", "comet", "plasma", "aurora"]

const PLANETS := {
    "frigia": {"n": "프리지아", "sub": "얼음 행성", "ground": "ground_frigia", "moistH": 20.0, "grow": 0.9, "pest": 0.6, "fert": 55.0,
        "tint": [1.0, 1.0, 1.0], "wild": [[0, 0], [0, 0], [1, 0], [2, 0]], "border": [[3, 0], [0, 0], [2, 0], [3, 0]], "weather": "snow", "route": null,
        "desc": "수분 증발 느림(20시간) · 성장 -10% · 해충 적음", "specs": "별감자, 보이드 호박"},
    "nebula": {"n": "네뷸라", "sub": "성운 습지", "ground": "ground_nebula", "moistH": 15.0, "grow": 1.25, "pest": 1.8, "fert": 68.0,
        "tint": [0.97, 1.04, 0.93], "wild": [[1, 0], [1, 0], [0, 0], [1, 0]], "border": [[3, 0], [3, 0], [1, 0], [0, 0]], "weather": "spore", "route": "route_nebula",
        "desc": "성장 +25% · 해충 매우 많음 · 수분 15시간", "specs": "루미베리, 네뷸라 버섯, 오로라 난초"},
    "volta": {"n": "볼타", "sub": "자기폭풍 행성", "ground": "ground_volta", "moistH": 9.0, "grow": 1.0, "pest": 1.0, "fert": 88.0,
        "tint": [1.06, 0.94, 1.0], "wild": [[2, 0], [2, 0], [0, 0], [1, 0]], "border": [[2, 0], [3, 0], [2, 0], [0, 0]], "weather": "spark", "route": "route_volta",
        "desc": "지력 매우 높음 · 수분 증발 빠름(9시간) · 번개 폭풍", "specs": "크리스탈 잎, 코멧 덩굴, 플라즈마 꽃"},
}
const PLANET_IDS := ["frigia", "nebula", "volta"]

# research tree: c = column (tier), r = row, ic = icon ref
const RESEARCH := [
    {"id": "analyzer", "c": 0, "r": 0, "ic": ["research_icons", 0, 0], "n": "토양 분석기", "cost": 50, "d": 2, "req": [], "desc": "정확한 지력 수치와 수확 등급 확률을 표시합니다."},
    {"id": "berry", "c": 0, "r": 2, "ic": ["crops_a", 4, 1], "n": "루미베리 재배", "cost": 60, "d": 3, "req": [], "desc": "빛나는 베리. 수확 후 다시 열매를 맺습니다."},
    {"id": "bigcan", "c": 0, "r": 4, "ic": ["research_icons", 1, 0], "n": "대용량 물탱크", "cost": 100, "d": 4, "req": [], "desc": "물뿌리개 용량 15 → 40"},
    {"id": "fence", "c": 0, "r": 6, "ic": ["research_icons", 1, 1], "n": "전기 울타리", "cost": 80, "d": 3, "req": [], "desc": "외계생명체를 막고 감전시키는 울타리 (상점 구매)"},
    {"id": "fert", "c": 1, "r": 0, "ic": ["research_icons", 3, 0], "n": "비료 합성", "cost": 140, "d": 8, "req": ["analyzer"], "desc": "비료로 지력 +25 (상점 구매)"},
    {"id": "seedbank", "c": 1, "r": 1, "ic": ["research_icons", 4, 4], "n": "종자 은행", "cost": 160, "d": 8, "req": ["analyzer"], "desc": "모든 씨앗 가격 25% 할인"},
    {"id": "crystal", "c": 1, "r": 2, "ic": ["crops_a", 4, 2], "n": "크리스탈 잎 재배", "cost": 180, "d": 10, "req": ["berry"], "desc": "결정질 잎. 결빙기·폭풍기에 잘 자랍니다."},
    {"id": "shroom", "c": 1, "r": 3, "ic": ["crops_a", 4, 3], "n": "네뷸라 버섯 재배", "cost": 160, "d": 8, "req": ["berry"], "desc": "지력 소모가 매우 적은 버섯"},
    {"id": "drone", "c": 1, "r": 4, "ic": ["research_icons", 4, 0], "n": "개간 드론", "cost": 220, "d": 10, "req": ["bigcan"], "desc": "황무지 개간 비용 50% 감소"},
    {"id": "boots", "c": 1, "r": 5, "ic": ["research_icons", 2, 1], "n": "로켓 부츠", "cost": 200, "d": 9, "req": ["bigcan"], "desc": "이동 속도 +35%"},
    {"id": "blaster2", "c": 1, "r": 6, "ic": ["research_icons", 2, 0], "n": "고출력 퇴치기", "cost": 240, "d": 10, "req": ["fence"], "desc": "퇴치기 피해량 2배"},
    {"id": "eco", "c": 2, "r": 0, "ic": ["research_icons", 4, 1], "n": "친환경 농약", "cost": 300, "d": 16, "req": ["fert"], "desc": "농약이 3x3 범위에 작용하고 지력을 해치지 않습니다."},
    {"id": "compost", "c": 2, "r": 1, "ic": ["research_icons", 3, 2], "n": "퇴비화", "cost": 280, "d": 14, "req": ["fert"], "desc": "시든 작물을 치우면 그 밭의 지력 +12"},
    {"id": "gourd", "c": 2, "r": 2, "ic": ["crops_b", 4, 0], "n": "보이드 호박 재배", "cost": 450, "d": 22, "req": ["crystal"], "desc": "오래 걸리지만 비싼 호박"},
    {"id": "route_nebula", "c": 2, "r": 3, "ic": ["research_icons", 0, 1], "n": "네뷸라 항로", "cost": 400, "d": 15, "req": ["shroom", "bigcan"], "desc": "성운 습지 행성 네뷸라로 이동할 수 있습니다."},
    {"id": "sprinkler", "c": 2, "r": 4, "ic": ["research_icons", 3, 1], "n": "자동 스프링클러", "cost": 380, "d": 18, "req": ["drone"], "desc": "주변 8칸에 하루 2번 자동 급수 (상점 구매)"},
    {"id": "tools", "c": 2, "r": 5, "ic": ["research_icons", 2, 4], "n": "황금 물뿌리개", "cost": 350, "d": 16, "req": ["boots"], "desc": "물주기가 가로 3칸에 한 번에 적용됩니다."},
    {"id": "turret", "c": 2, "r": 6, "ic": ["research_icons", 1, 2], "n": "자동 포탑", "cost": 450, "d": 20, "req": ["blaster2"], "desc": "근처 외계생명체를 자동으로 쏘는 포탑 (상점 구매)"},
    {"id": "nitro", "c": 3, "r": 0, "ic": ["research_icons", 4, 2], "n": "질소 고정균", "cost": 700, "d": 32, "req": ["eco"], "desc": "빈 밭의 지력 회복 속도 2배"},
    {"id": "market", "c": 3, "r": 1, "ic": ["research_icons", 2, 3], "n": "시장 분석", "cost": 600, "d": 28, "req": ["seedbank", "compost"], "desc": "모든 작물 판매가 +12%"},
    {"id": "comet", "c": 3, "r": 2, "ic": ["crops_b", 4, 1], "n": "코멧 덩굴 재배", "cost": 520, "d": 24, "req": ["route_nebula"], "desc": "다시 열리는 혜성 꼬투리"},
    {"id": "route_volta", "c": 3, "r": 3, "ic": ["research_icons", 0, 2], "n": "볼타 항로", "cost": 900, "d": 35, "req": ["route_nebula"], "desc": "자기폭풍 행성 볼타로 이동할 수 있습니다."},
    {"id": "sprinkler2", "c": 3, "r": 4, "ic": ["research_icons", 0, 3], "n": "고급 스프링클러", "cost": 750, "d": 30, "req": ["sprinkler"], "desc": "스프링클러 급수 범위 5x5"},
    {"id": "overcharge", "c": 3, "r": 5, "ic": ["research_icons", 2, 2], "n": "과충전 셀", "cost": 650, "d": 28, "req": ["tools", "blaster2"], "desc": "퇴치기 연사 속도 2배"},
    {"id": "turret2", "c": 3, "r": 6, "ic": ["research_icons", 1, 3], "n": "테슬라 포탑", "cost": 900, "d": 36, "req": ["turret"], "desc": "포탑 사거리 증가, 피해 2배, 연사 강화"},
    {"id": "gene", "c": 4, "r": 0, "ic": ["research_icons", 4, 3], "n": "유전자 개량", "cost": 1300, "d": 55, "req": ["nitro"], "desc": "높은 등급이 나올 확률 증가"},
    {"id": "cryo", "c": 4, "r": 1, "ic": ["research_icons", 3, 3], "n": "냉동 저장고", "cost": 1100, "d": 45, "req": ["market"], "desc": "판매해도 시세가 절반만 떨어집니다."},
    {"id": "plasma", "c": 4, "r": 2, "ic": ["crops_b", 4, 2], "n": "플라즈마 꽃 재배", "cost": 1000, "d": 45, "req": ["comet", "route_volta"], "desc": "전기를 머금은 고가의 꽃"},
    {"id": "aurora", "c": 4, "r": 3, "ic": ["crops_b", 4, 3], "n": "오로라 난초 재배", "cost": 1600, "d": 65, "req": ["gourd", "route_nebula"], "desc": "은하에서 가장 귀한 난초"},
    {"id": "beacon", "c": 4, "r": 5, "ic": ["research_icons", 3, 4], "n": "경보 비컨", "cost": 800, "d": 34, "req": ["overcharge"], "desc": "침입 경보가 3시간 일찍 울리고 침입자가 25% 느려집니다."},
    {"id": "shield", "c": 4, "r": 6, "ic": ["research_icons", 0, 4], "n": "행성 방어막", "cost": 1400, "d": 58, "req": ["turret2"], "desc": "침입하는 외계생명체 수 40% 감소"},
    {"id": "federation", "c": 5, "r": 3, "ic": ["research_icons", 1, 4], "n": "은하 농업 연맹 인증", "cost": 5000, "d": 150, "req": ["plasma", "aurora", "gene"], "desc": "최종 목표! 은하 최고의 농부로 인정받습니다."},
]
var RES = {}

const TOOLS := [
    {"id": "hoe", "n": "괭이", "icon": ["icons", 0, 0], "desc": "개간된 땅을 일궈 밭으로 · 시든 작물 제거", "req": null},
    {"id": "can", "n": "물뿌리개", "icon": ["icons", 1, 0], "desc": "밭에 물주기 · 급수탱크에서 보충", "req": null},
    {"id": "seed", "n": "씨앗", "icon": null, "desc": "밭에 씨앗 심기 (Q로 종류 변경)", "req": null},
    {"id": "pest", "n": "농약", "icon": ["icons", 3, 0], "desc": "해충 제거 (지력 -4)", "req": null},
    {"id": "blast", "n": "퇴치기", "icon": ["alien_items", 2, 3], "desc": "외계생명체에게 플라즈마탄 발사 (클릭하면 마우스 방향)", "req": null},
    {"id": "drill", "n": "개간 드릴", "icon": ["icons", 1, 1], "desc": "황무지 개간 · 작물/설치물 회수", "req": null},
    {"id": "fert", "n": "비료", "icon": ["icons", 0, 1], "desc": "밭의 지력 +25", "req": "fert"},
    {"id": "spr", "n": "스프링클러", "icon": ["objects", 0, 1], "desc": "설치하면 주변 자동 급수", "req": "sprinkler"},
    {"id": "fence", "n": "전기 울타리", "icon": ["alien_items", 0, 3], "desc": "설치하면 외계생명체를 막고 감전", "req": "fence"},
    {"id": "tur", "n": "자동 포탑", "icon": ["alien_items", 1, 3], "desc": "설치하면 근처 외계생명체를 자동 사격", "req": "turret"},
]
var TOOL_BY = {}
const HAND := {"id": "hand", "n": "빈 손", "icon": null, "desc": "수확 · 상호작용만 가능 (가방에서 도구를 꺼내 배치하세요)", "req": null}
const MACHINE := {"spr": "sprinkler", "fence": "fence", "tur": "turret"}
const DEFAULT_HOTBAR := ["hoe", "can", "seed", "pest", "blast", "drill", "fert", null, null, null]

const STRUCTS := [
    {"id": "home", "x": 3, "y": 2, "w": 2, "h": 2, "spr": ["buildings", 0, 0], "n": "거주 돔"},
    {"id": "lab", "x": 8, "y": 2, "w": 2, "h": 2, "spr": ["buildings", 1, 0], "n": "연구소"},
    {"id": "shop", "x": 13, "y": 2, "w": 2, "h": 2, "spr": ["buildings", 0, 1], "n": "교역 터미널"},
    {"id": "tank", "x": 17, "y": 3, "w": 1, "h": 1, "spr": ["objects", 3, 1], "n": "급수탱크"},
    {"id": "pad", "x": 20, "y": 2, "w": 2, "h": 2, "spr": ["buildings", 1, 1], "n": "발사대"},
]
const LAMPS := [[2, 6], [8, 6], [17, 6], [23, 6]]
# farm = 3x2 grid of 6x6 plots, separated by 1-tile walking paths
const PLOT_N := 6
var PLOTS = []
const PLOT_COST := [0, 180, 360, 600, 950, 1400]
const FARM := {"x0": 3, "y0": 7, "x1": 22, "y1": 19}
const GATE := [2, 3]

const SHOP_ITEMS := [
    {"id": "pest", "n": "농약", "price": 12, "icon": ["objects", 2, 3], "req": null},
    {"id": "fert", "n": "비료", "price": 25, "icon": ["objects", 1, 3], "req": "fert"},
    {"id": "fence", "n": "전기 울타리", "price": 18, "icon": ["alien_items", 0, 3], "req": "fence"},
    {"id": "sprinkler", "n": "스프링클러", "price": 150, "icon": ["objects", 0, 1], "req": "sprinkler"},
    {"id": "turret", "n": "자동 포탑", "price": 220, "icon": ["alien_items", 1, 3], "req": "turret"},
]
const ALIENS := {
    "jelly":   {"n": "젤리 침입자", "row": 0, "hp": 2, "spd": 20.0, "eat": 6.0, "full": 3, "data": 2, "cr": 6, "dps": 1.0, "trample": false},
    "crawler": {"n": "가시 크롤러", "row": 1, "hp": 3, "spd": 40.0, "eat": 4.5, "full": 3, "data": 3, "cr": 9, "dps": 1.5, "trample": false},
    "brute":   {"n": "거대 브루트", "row": 2, "hp": 9, "spd": 15.0, "eat": 4.0, "full": 4, "data": 7, "cr": 24, "dps": 3.0, "trample": true},
}
const MINERALS := {
    "stone": {"n": "외계 돌", "price": 6, "icon": ["objects", 0, 0], "from": "0,0", "amt": [1, 3]},
    "crystal": {"n": "수정 조각", "price": 16, "icon": ["objects", 2, 0], "from": "2,0", "amt": [1, 2]},
}
# glow strength per atlas cell: emissive map is derived from saturated bright pixels
const GLOW := {
    "crops_a": [[0, 0, 0, 0.35, 0.35], [0, 0, 0.4, 1, 1], [0, 0.3, 0.6, 0.9, 0.9], [0, 0.3, 0.7, 1, 1]],
    "crops_b": [[0, 0, 0, 0.5, 0.5], [0, 0.1, 0.4, 1, 1], [0, 0.2, 0.6, 1, 1], [0, 0.3, 0.7, 1, 1]],
    "objects": [[0, 0, 0.6, 0.9], [0.8, 0.6, 0, 0.8], [1, 0.2, 0.9, 0.4], [0.3, 0, 0.3, 0.2]],
    "buildings": [[0.45, 0.45], [0.7, 0.45]],
    "character": [[0.18, 0.18, 0.18, 0.18], [0.18, 0.18, 0.18, 0.18], [0.18, 0.18, 0.18, 0.18], [0.18, 0.18, 0.18, 0.18]],
    "aliens": [[0.55, 0.55, 0.6, 0.8], [0.5, 0.5, 0.55, 0.8], [0.45, 0.45, 0.5, 0.8], [0.8, 0.4, 0.3, 1]],
    "alien_items": [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0.8, 0.4, 0.3, 1]],
}
const WHITE_GLOW := {"objects:0,2": 1}
const DIRS := [[0, 1], [0, -1], [-1, 0], [1, 0]]  # down up left right (sheet rows)

func _init() -> void:
    for r in RESEARCH:
        RES[r.id] = r
    for t in TOOLS:
        TOOL_BY[t.id] = t
    for r in 2:
        for c in 3:
            PLOTS.append({"x": 3 + c * 7, "y": 7 + r * 7})

func is_path_tile(x: int, y: int) -> bool:
    if x < 3 or x > 22 or y < 6 or y > 20:
        return false
    if x == 9 or x == 16 or y == 13 or y == 20:
        return y >= 6
    if y == 6:
        for p in PLOTS:
            if p.y == 7 and (x == p.x + GATE[0] or x == p.x + GATE[1]):
                return true
    return false

func plot_at(x: int, y: int) -> int:
    for i in PLOTS.size():
        var p = PLOTS[i]
        if x >= p.x and x < p.x + PLOT_N and y >= p.y and y < p.y + PLOT_N:
            return i
    return -1
