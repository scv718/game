"""개발자용 캐릭터·몬스터 도감 페이지 생성기 (2026-11-20).

게임 코드의 상수(이름·직업·등급·몬스터 역할)와 스프라이트 시트를 읽어
D:/game-art/dev_catalog/ 에 index.html + sprites/*.png 를 만든다.
그림이나 상수가 바뀌면 다시 돌리면 된다:  python tools/dev_character_catalog.py
"""
import json
import os
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = sys.argv[1] if len(sys.argv) > 1 else "D:/game-art/dev_catalog"
SPR = os.path.join(OUT, "sprites")
P = lambda *a: os.path.join(ROOT, *a)


def src(rel):
    return open(P(rel), encoding="utf-8").read()


def const_block(text, name):
    """const NAME := { ... } 또는 [ ... ] 블록 원문."""
    m = re.search(r"const %s\s*:?=\s*([\[{])" % re.escape(name), text)
    if not m:
        return ""
    open_c = m.group(1)
    close_c = "]" if open_c == "[" else "}"
    i, depth = m.end() - 1, 0
    for j in range(i, len(text)):
        if text[j] == open_c:
            depth += 1
        elif text[j] == close_c:
            depth -= 1
            if depth == 0:
                return text[i:j + 1]
    return ""


def str_list(block):
    return re.findall(r'"([a-z0-9_]+)"', block)


def str_map(block):
    return dict(re.findall(r'"([a-z0-9_]+)"\s*:\s*"([^"]*)"', block))


merc_src = src("scripts/merc_sprite_3d.gd")
cand_src = src("scripts/merc_candidates.gd")
squad_src = src("scripts/squad_roster_3d.gd")
life_src = src("scripts/villager_life_3d.gd")
mon_src = src("scripts/monster_sprite_3d.gd")
role_src = src("scripts/monster_roles_3d.gd")
hover_src = src("scripts/building_hover_info.gd")

LOOKS = str_list(const_block(merc_src, "LOOKS"))
LOOK_NAMES = str_map(const_block(cand_src, "LOOK_NAMES"))
cls_block = const_block(cand_src, "CLASS_LOOKS")
CLASS_OF = {}
for cls, body in re.findall(r"MercClass\.([A-Z]+):\s*\[([^\]]*)\]", cls_block):
    for look in re.findall(r'"([a-z_]+)"', body):
        CLASS_OF[look] = cls
CLASS_KO = dict(re.findall(r'MercClass\.([A-Z]+):\s*"([^"]+)"', const_block(src("scripts/mercenary_data.gd"), "CLASS_NAMES_KO")))
GRADE_NAMES = str_map(const_block(cand_src, "GRADE_NAMES"))
GRADE_COLORS = str_map(const_block(cand_src, "GRADE_COLORS"))
GRADE_STATS = {k: [int(x) for x in v.split(",")] for k, v in re.findall(r'"([a-z]+)"\s*:\s*\[([\d,\s]+)\]', const_block(cand_src, "GRADE_STATS"))}
RANGED_HP = float(re.search(r"const RANGED_HP\s*:=\s*([\d.]+)", cand_src).group(1))
RESIDENTS = str_list(const_block(life_src, "RESIDENT_LOOKS"))
STARTER = re.search(r'const STARTER_LOOK\s*:=\s*"([a-z_]+)"', merc_src).group(1)
MILITIA = [re.search(r'const %s\s*:=\s*"([a-z_]+)"' % n, squad_src).group(1) for n in ("MILITIA_SPEAR_LOOK", "MILITIA_ARCHER_LOOK")]

MON = {k: (g, int(b)) for k, g, b in re.findall(r'"([a-z_]+)"\s*:\s*\["([a-z]+)",\s*(\d+)\]', const_block(mon_src, "LOOKS"))}
LOOK_ROLE = dict(re.findall(r'"([a-z_]+)"\s*:\s*Role\.([A-Z]+)', const_block(role_src, "LOOK_ROLE")))
ROLE_KO = dict(re.findall(r"Role\.([A-Z]+)\s*:\s*\"([^\"]+)\"", const_block(role_src, "NAMES_KO")))
ROLE_STATS = {}
for role, body in re.findall(r"Role\.([A-Z]+)\s*:\s*\{([^}]*)\}", const_block(role_src, "STATS")):
    ROLE_STATS[role] = {k: float(v) for k, v in re.findall(r'"([a-z]+)"\s*:\s*([\d.]+)', body)}
UNLOCK = {k: int(v) for k, v in re.findall(r"Role\.([A-Z]+)\s*:\s*(\d+)", const_block(role_src, "UNLOCK_WAVE"))}
ROLE_NOTE = {}
for line in role_src.splitlines():
    m = re.match(r"##\s*\|\s*([^|]+)\|\s*([^|]+)\|\s*([^|]+)\|", line)
    if m and m.group(2).strip() in ROLE_KO.values():
        ROLE_NOTE[m.group(2).strip()] = m.group(3).strip()
FACILITY = {k: v for k, v in re.findall(r'"(svc_[a-z_]+)"\s*:\s*\{"ko":\s*\["([^"]+)"', hover_src)}

SHEETS = P("assets/production/ai_mercs/sheets")
os.makedirs(SPR, exist_ok=True)
DIRS = ["남", "남동", "동", "북동", "북", "북서", "서", "남서"]


def save(img, name):
    img.save(os.path.join(SPR, name))
    return "sprites/" + name


def export_sheet(look, sheet_path, cell, walk_cols, attack_cols=None):
    sh = Image.open(sheet_path).convert("RGBA")
    dirs = Image.new("RGBA", (cell * 8, cell))
    for r in range(8):
        dirs.paste(sh.crop((0, r * cell, cell, r * cell + cell)), (r * cell, 0))
    walk = Image.new("RGBA", (cell * len(walk_cols), cell))
    for i, c in enumerate(walk_cols):
        walk.paste(sh.crop((c * cell, 0, c * cell + cell, cell)), (i * cell, 0))
    out = {"cell": cell, "dirs": save(dirs, look + "_dirs.png"), "walk": save(walk, look + "_walk.png"), "walkFrames": len(walk_cols)}
    if attack_cols:
        atk = Image.new("RGBA", (cell * len(attack_cols), cell))
        for i, c in enumerate(attack_cols):
            atk.paste(sh.crop((c * cell, 0, c * cell + cell, cell)), (i * cell, 0))
        out["attack"] = save(atk, look + "_attack.png")
        out["attackFrames"] = len(attack_cols)
    return out


def merc_extras(look):
    ex = []
    if os.path.exists(P("assets/production/ai_mercs/sit", look + ".png")):
        ex.append("주점 앉은 그림")
    poses = [p for p in ("back", "drink", "eat", "talk", "chin") if os.path.exists(P("assets/production/ai_mercs/tavern", "%s_%s.png" % (look, p)))]
    if poses:
        ex.append("주점 자세 %d종" % len(poses))
    if os.path.exists(P("assets/production/ai_mercs/ghost", look + ".png")):
        ex.append("유령")
    return ex


def merc_class(look):
    return CLASS_KO.get(CLASS_OF.get(look, "SWORDSMAN"), "검사")


entries = []
for look in LOOKS:
    path = os.path.join(SHEETS, look + ".png")
    if not os.path.exists(path):
        continue
    e = {"id": look, "group": "merc", "name": LOOK_NAMES.get(look, look), "kind": merc_class(look),
         "sheet": "assets/production/ai_mercs/sheets/%s.png" % look, "tags": merc_extras(look)}
    if look == STARTER:
        e["tags"].insert(0, "새 게임 기본 병사 외형")
    e.update(export_sheet(look, path, 88, list(range(7, 13)), list(range(1, 7))))
    entries.append(e)

for look, kind in [(MILITIA[0], "민병 창병"), (MILITIA[1], "민병 궁병")] + [(r, "주민") for r in RESIDENTS]:
    path = os.path.join(SHEETS, look + ".png")
    if not os.path.exists(path):
        continue
    e = {"id": look, "group": "people", "name": kind, "kind": "부대 일반병" if "민병" in kind else "마을 주민",
         "sheet": "assets/production/ai_mercs/sheets/%s.png" % look, "tags": ["부대·훈련장·성문 경비"] if "민병" in kind else ["마을을 걸어 다님"]}
    e.update(export_sheet(look, path, 88, list(range(7, 13)), list(range(1, 7)) if "민병" in kind else None))
    entries.append(e)

for f in sorted(os.listdir(P("assets/production/npcs/shop"))):
    if not f.endswith(".png"):
        continue
    k = f[:-4]
    im = Image.open(P("assets/production/npcs/shop", f)).convert("RGBA")
    e = {"id": "npc_" + k, "group": "npc", "name": FACILITY.get(k, k), "kind": "건물 앞 NPC", "cell": im.width,
         "still": save(im, "npc_" + f), "sheet": "assets/production/npcs/shop/" + f, "tags": ["정면 한 장", "움직임 없음"]}
    entries.append(e)
for f in sorted(os.listdir(P("assets/production/npcs/shop_front"))):
    if not f.endswith(".png"):
        continue
    k = f[:-4]
    im = Image.open(P("assets/production/npcs/shop_front", f)).convert("RGBA")
    shop = "식료품점" if k == "svc_farm" else FACILITY.get(k, k)
    entries.append({"id": "clerk_" + k, "group": "npc", "name": shop + " 점원", "kind": "가게 안 점원", "cell": im.width,
                    "still": save(im, "clerk_" + f), "sheet": "assets/production/npcs/shop_front/" + f, "tags": ["가게 내부 카운터 뒤"]})
bk = Image.open(P("assets/production/tavern_interior/barkeeper.png")).convert("RGBA")
entries.append({"id": "barkeeper", "group": "npc", "name": "주점 바텐더", "kind": "가게 안 점원", "cell": bk.width,
                "still": save(bk, "barkeeper.png"), "sheet": "assets/production/tavern_interior/barkeeper.png", "tags": ["주점 바 뒤"]})

GRADE_KO = {"common": "일반", "elite": "정예", "boss": "보스"}
for look, (grade, _foot) in MON.items():
    path = P("assets/production/ai_monsters/sprites", look + ".png")
    if not os.path.exists(path):
        continue
    sh = Image.open(path)
    cell = sh.height // 8
    role = LOOK_ROLE.get(look, "CHARGER")
    e = {"id": look, "group": "monster", "name": look.replace("_", " "), "kind": GRADE_KO.get(grade, grade), "grade": grade,
         "role": ROLE_KO.get(role, role), "roleNote": ROLE_NOTE.get(ROLE_KO.get(role, ""), ""), "stats": ROLE_STATS.get(role, {}),
         "unlock": UNLOCK.get(role), "sheet": "assets/production/ai_monsters/sprites/%s.png" % look,
         "tags": ["공격 동작 있음"] if os.path.isdir(P("assets/production/ai_monsters/attacks", look)) else ["공격 동작 없음"]}
    e.update(export_sheet(look, path, cell, list(range(1, 7))))
    entries.append(e)

meta = {"grades": [{"id": g, "name": GRADE_NAMES.get(g, g), "color": "#" + GRADE_COLORS.get(g, "999999"), "hp": GRADE_STATS[g][0],
                    "atk": GRADE_STATS[g][1], "cost": GRADE_STATS[g][2]} for g in GRADE_STATS],
        "rangedHp": RANGED_HP, "dirs": DIRS}
data = json.dumps({"entries": entries, "meta": meta}, ensure_ascii=False)
tpl = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "dev_character_catalog.html"), encoding="utf-8").read()
open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(tpl.replace("/*__DATA__*/null", data))
print("catalog:", os.path.join(OUT, "index.html"), len(entries), "entries")
