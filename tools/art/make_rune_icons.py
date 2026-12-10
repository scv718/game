"""룬 아이콘 7종(32x32). 단계는 재질과 실루엣으로 구분한다(작은 크기에서도 모양만으로 읽히게).
  1단계(불·물·바람·대지): 룬 문자를 새긴 거친 강돌 — 둥글고 울퉁불퉁, 무광 회색.
  2단계(수증기·모래폭풍): 잘 깎은 돌 — 팔각 판, 속성색 돌감, 비스듬한 깎은 면.
  3단계(폭풍): 보석 — 위가 평평하고 아래가 뾰족한 컷 보석, 반사광·반짝임.
1단계 아이콘 4종은 기존 그림을 그대로 쓴다(이 스크립트는 2·3단계만 그린다).
python make_rune_icons.py <출력 폴더> [2단계 재질: cut|cabochon]"""
import sys
from PIL import Image

OUT = sys.argv[1]
TIER2 = sys.argv[2] if len(sys.argv) > 2 else "cut"
S = 32
OUTLINE = (24, 18, 22, 255)

# 2·3단계 돌감: (어두운 면, 기본 면, 밝은 면, 문자색)
MATERIAL = {
    "steam": ((58, 74, 92), (92, 112, 134), (140, 162, 184), (246, 250, 255)),
    "sandstorm": ((96, 64, 34), (142, 100, 54), (190, 146, 86), (255, 236, 168)),
    "tempest": ((62, 32, 118), (118, 74, 200), (178, 140, 255), (255, 255, 255)),
}


# 새긴 문자: 2026-12-10 기존 아이콘에서 뽑은 모양 그대로(문자 디자인은 바꾸지 않음).
GLYPHS = {
    "steam": [
        ".##..##..##", ".##..##..##", ".##...#...#", "..##..#...#", "..#...#...#", ".##..##..##", ".#...#...#.",
        "##..##..##.", "##..##..##.", "##..##..##.", ".#...#...#.", ".##..##..##", ".#...#...#.",
    ],
    "sandstorm": [
        "..........##.", ".......#####.", ".....####....", "..####.......", "####......###", ".#.....#####.", "....#####..#.",
        "..####......#", "####......###", "........####.", "......####...", "....####.....", "..####.......", "..#..#.......",
    ],
    "tempest": [
        "..##....##....", "###.....#.....", "##.....#......", "#.....##......", "#....##.......", "#....#........", "....##........",
        "........#.....", "........#.....", ".......#.....#", "......##.....#", "......#......#", ".....##.....##", "....##....###.", "..........#...",
    ],
}


def glyph(rune_id):
    return {(x, y) for y, row in enumerate(GLYPHS[rune_id]) for x, ch in enumerate(row) if ch == "#"}


def centered(mask, cx, cy):
    xs = [p[0] for p in mask]
    ys = [p[1] for p in mask]
    dx = cx - (min(xs) + max(xs)) // 2
    dy = cy - (min(ys) + max(ys)) // 2
    return {(x + dx, y + dy) for x, y in mask}


def octagon(x, y):  # 잘 깎은 돌: 3..28 정사각에서 모서리 6칸을 깎는다
    if not (3 <= x <= 28 and 4 <= y <= 27):
        return False
    return min(x - 3, 28 - x) + min(y - 4, 27 - y) >= 6


def oval(x, y):  # 둥근 연마석(카보숑) 비교안
    return ((x - 15.5) / 12.5) ** 2 + ((y - 15.5) / 11.5) ** 2 <= 1.0


def gem(x, y):  # 보석: 윗면(y 6..13)은 사다리꼴, 아래(14..28)는 뾰족하게
    if 6 <= y <= 13:
        half = 8 + (y - 6) * 0.95
    elif 14 <= y <= 28:
        half = 15 * (28.5 - y) / 14.5
    else:
        return False
    return abs(x - 15.5) <= half


def outlined(img, inside):
    for y in range(S):
        for x in range(S):
            if inside(x, y):
                continue
            if any(inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                img.putpixel((x, y), OUTLINE)


def cut_stone(rune_id):
    dark, base, light, ink = MATERIAL[rune_id]
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    inner = lambda x, y: octagon(x - 3, y) and octagon(x + 3, y) and octagon(x, y - 3) and octagon(x, y + 3)
    for y in range(S):
        for x in range(S):
            if not octagon(x, y):
                continue
            if inner(x, y):
                c = base
            elif x + y < 31:  # 왼쪽 위 깎은 면은 빛을 받는다
                c = light
            else:
                c = dark
            img.putpixel((x, y), c + (255,))
    for x, y in centered(glyph(rune_id), 15, 15):
        img.putpixel((x, y), ink + (255,))
        if octagon(x + 1, y + 1) and img.getpixel((x + 1, y + 1))[:3] == base:
            img.putpixel((x + 1, y + 1), dark + (255,))  # 새긴 홈의 그림자
    outlined(img, octagon)
    return img


def cabochon(rune_id):
    dark, base, light, ink = MATERIAL[rune_id]
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for y in range(S):
        for x in range(S):
            if not oval(x, y):
                continue
            d = ((x - 11) / 12.0) ** 2 + ((y - 10) / 11.0) ** 2
            c = light if d < 0.12 else base if d < 0.9 else dark
            img.putpixel((x, y), c + (255,))
    for x, y in centered(glyph(rune_id), 15, 16):
        img.putpixel((x, y), ink + (255,))
    for p in ((9, 8), (10, 8), (9, 9)):
        img.putpixel(p, (255, 255, 255, 255))
    outlined(img, oval)
    return img


def gem_stone(rune_id):
    dark, base, light, ink = MATERIAL[rune_id]
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for y in range(S):
        for x in range(S):
            if not gem(x, y):
                continue
            if y <= 13:  # 윗면(테이블)은 밝고 가장자리 면은 한 단계 어둡게
                c = base if abs(x - 15.5) <= 6 + (y - 6) * 0.5 else light
            else:  # 아랫면: 가운데 V 경계로 왼쪽 밝게, 오른쪽 어둡게
                c = base if x < 15.5 - (28 - y) * 0.15 else dark
            img.putpixel((x, y), c + (255,))
    marks = {p for p in centered(glyph(rune_id), 15, 16) if gem(*p)}
    for x, y in marks:  # 흰 문자가 밝은 면에 묻히지 않게 오른쪽 아래로 어두운 그림자
        if (x + 1, y + 1) not in marks and gem(x + 1, y + 1):
            img.putpixel((x + 1, y + 1), dark + (255,))
    for x, y in marks:
        img.putpixel((x, y), ink + (255,))
    outlined(img, gem)
    # 반짝임(오른쪽 위 십자)
    for p in ((26, 3), (26, 4), (26, 5), (25, 4), (27, 4), (26, 2), (26, 6), (24, 4), (28, 4)):
        img.putpixel(p, (255, 255, 230, 255) if p == (26, 4) else (255, 240, 170, 255))
    return img


# 룬 재료(2026-12-11): 16칸 손그림 → 2배 → 1px 외곽선. 원재료라 다듬은 룬(깎은 돌·컷 보석)과 달리 거친 자연물 모양.
MAT_PAL = {
    "g": (92, 150, 70), "G": (56, 100, 48),  # 줄기·잎
    "p": (150, 236, 226), "P": (70, 176, 190), "q": (40, 110, 140),  # 룬꽃 꽃잎(청록 빛)
    "y": (255, 248, 190),  # 꽃술 빛
    "c": (190, 240, 255), "C": (100, 190, 240), "k": (50, 110, 190), "K": (30, 64, 128),  # 마력 결정
    "w": (255, 255, 255),
    "r": (120, 104, 92), "R": (84, 72, 64),  # 바위 받침
}
MAT_ART = {
    "runebloom": [
        "................",
        "......pp........",
        "....ppPPpp......",
        "...pPPyyPPp.....",
        "...pPyyyyPp.....",
        "...qPPyyPPq.....",
        "....qqPPqq......",
        "......gG....pp..",
        "......gG...pPPp.",
        "..GG..gG...qPyq.",
        "..GgG.gG....qq..",
        "...GgggG..gG....",
        "......gGggG.....",
        "......gG........",
        ".....GgGG.......",
        "................",
    ],
    "mana_crystal": [
        "................",
        ".......cc.......",
        "......cCk.......",
        "......cCk.......",
        "..cc..cCk.......",
        ".cCk..cwCk..cc..",
        ".cCk..cCCk.cCk..",
        ".cwCk.cCCk.cCk..",
        ".cCCk.cCCK.cCCk.",
        "..cCK.cCKK.cCK..",
        "..cCKrcCKKrcKK..",
        "..rrRrrrRRrrRr..",
        ".rrrrRRrrrRRrrr.",
        "..RRRRRRRRRRRR..",
        "................",
        "................",
    ],
}


def material(mat_id):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for y, row in enumerate(MAT_ART[mat_id]):
        for x, ch in enumerate(row):
            if ch != ".":
                for dy in (0, 1):
                    for dx in (0, 1):
                        img.putpixel((x * 2 + dx, y * 2 + dy), MAT_PAL[ch] + (255,))
    mask = {(x, y) for y in range(S) for x in range(S) if img.getpixel((x, y))[3] > 0}  # 외곽선을 칠하기 전 모양
    outlined(img, lambda x, y: (x, y) in mask)
    return img


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)
    tier2 = cut_stone if TIER2 == "cut" else cabochon
    for rid in ("steam", "sandstorm"):
        tier2(rid).save(os.path.join(OUT, "rune_%s.png" % rid))
    gem_stone("tempest").save(os.path.join(OUT, "rune_tempest.png"))
    for mid in MAT_ART:
        material(mid).save(os.path.join(OUT, "%s.png" % mid))
