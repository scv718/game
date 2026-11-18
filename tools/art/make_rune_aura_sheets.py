"""룬 오오라 도트 시트(2026-11-18).
사용자 피드백: 연기 → "마력 느낌이 없다", 마력 불꽃 → "너무 과하다" → 시안 A "마력 입자" 채택.
몸 둘레에서 작은 별가루(4방향 반짝임)와 작은 룬 문자가 천천히 떠오르며 반짝이다 사라진다. 불꽃·연기 없음.
룬마다 색 시트 하나(가로 16프레임, 끊김 없이 반복). 가운데(몸이 서는 곳)는 비워 캐릭터를 가리지 않는다.
출력: assets/vfx/rune_aura/rune_aura_<id>.png (프레임 48 x 72, PIXEL_SIZE 0.125 → 6 x 9 유닛, 바닥 가운데 기준)
python tools/art/make_rune_aura_sheets.py
"""
import math
import os
import random
from PIL import Image

W, H, N = 48, 72, 16
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "vfx", "rune_aura")
PAL = {
    "fire": [(140, 30, 10), (240, 90, 25), (255, 170, 60), (255, 236, 170)],
    "water": [(20, 55, 150), (45, 130, 245), (120, 200, 255), (225, 248, 255)],
    "wind": [(15, 100, 45), (55, 205, 100), (150, 250, 165), (235, 255, 235)],
    "earth": [(105, 65, 20), (200, 140, 45), (245, 205, 110), (255, 244, 205)],
    "steam": [(95, 105, 125), (175, 188, 208), (225, 232, 245), (255, 255, 255)],
    "sandstorm": [(125, 90, 35), (215, 172, 90), (245, 222, 150), (255, 250, 220)],
    "tempest": [(65, 35, 150), (150, 100, 250), (205, 180, 255), (248, 240, 255)],
}
# 작은 룬 문자(3 x 4)
GLYPHS = [
    ["010", "111", "010", "010"],
    ["101", "010", "101"],
    ["110", "101", "110", "100"],
    ["111", "010", "010", "111"],
    ["100", "110", "101", "100"],
]
BODY_HALF = 9  # 몸이 서는 가운데(±9px)는 입자를 덜 둔다
LOOP = 56  # 한 바퀴에 오르는 높이(px)


def _put(px, x, y, c):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = c + (255,)


def _sparkle(px, x, y, size, pal):
    _put(px, x, y, pal[3])
    if size >= 1:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            _put(px, x + dx, y + dy, pal[2])
    if size >= 2:
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
            _put(px, x + dx, y + dy, pal[1])


def frame(pal, t, seed):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = img.load()
    rng = random.Random(seed)
    # 별가루 7개: 몸 양옆에서 떠오른다. 각자 다른 시작 높이·흔들림, 수명 동안 커졌다 작아진다.
    for k in range(7):
        side = -1 if k % 2 == 0 else 1
        x0 = W // 2 + side * rng.randint(BODY_HALF, 20)
        start = rng.uniform(0, 1)
        sway = rng.uniform(0.8, 2.0)
        life = (start + t / float(N)) % 1.0  # 0 → 1 한 바퀴
        y = int(H - 4 - life * LOOP)
        x = int(round(x0 + math.sin((life * 2 + k * 0.37) * math.pi) * sway))
        # 수명 앞뒤는 점만, 가운데쯤 크게 반짝(엇박자)
        tw = math.sin(life * math.pi)
        size = 2 if tw > 0.85 and (t + k) % 3 == 0 else (1 if tw > 0.45 else 0)
        if life > 0.92:
            continue
        _sparkle(px, x, y, size, pal)
    # 룬 문자 2개: 더 천천히 오르며 가끔 깜빡인다
    for k in range(2):
        g = GLYPHS[(seed + k * 2) % len(GLYPHS)]
        side = -1 if k == 0 else 1
        gx = W // 2 + side * (BODY_HALF + 6) - 1
        life = (k * 0.5 + t / float(N)) % 1.0
        gy = int(H - 14 - life * (LOOP - 12))
        if life > 0.85 or (t + k * 5) % 8 == 7:
            continue
        col = pal[3] if life < 0.6 else pal[2]
        for j, row in enumerate(g):
            for i, ch in enumerate(row):
                if ch == "1":
                    _put(px, gx + i, gy + j, col)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, (rid, pal) in enumerate(PAL.items()):
        sheet = Image.new("RGBA", (W * N, H), (0, 0, 0, 0))
        for t in range(N):
            sheet.paste(frame(pal, t, 11 + i * 7), (t * W, 0))
        path = os.path.join(OUT, "rune_aura_%s.png" % rid)
        sheet.save(path)
        print("wrote", os.path.normpath(path))


if __name__ == "__main__":
    main()
