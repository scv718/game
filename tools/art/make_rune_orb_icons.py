"""룬 아이콘(32x32, 2026-12-23 재기획): 모든 룬이 같은 강돌이고, 든 원소만큼 색 구슬이 박힌다.
구슬 안의 작은 무늬(불꽃·물방울·소용돌이·모난 돌)로 색을 못 가려도 읽힌다.
돌은 기존 rune_earth.png에서 문자를 지워 쓴다. 이름표 = 원소 글자를 정렬한 것(scripts/runes_3d.gd의 DEFS).
python tools/art/make_rune_orb_icons.py [미리보기.png]"""
import os
import sys
from PIL import Image

DIR = os.path.join(os.path.dirname(__file__), "..", "..", "ui", "icons", "items")
IDS = ["f", "w", "a", "e", "ff", "ww", "aa", "ee", "fw", "af", "ef", "aw", "ew", "ae"]
# 공방 2레벨: 든 원소만큼 구슬. 3레벨: 가운데 큰 보석에 저마다의 무늬, 둘레에 든 원소의 작은 점.
MORE = {"spring": "fwwf", "volt": "aaf", "cloud": "wwa", "mirage": "fae", "avalanche": "wae"}
GEM = {
    "eruption": ("efw", ("3a100a", "8c2412", "ff6a24", "ffd27a", "fff2b8"), ["...#...", ".#...#.", "...#...", "..###..", "..#.#..", ".##.##.", "##...##"]),
    "storm": ("afw", ("181233", "3a2f78", "6f5fc8", "b9a8ff", "fff6b0"), ["...##..", "..##...", ".####..", "...##..", "..##...", "..#....", ".#....."]),
    "glass": ("aefw", ("2c5a60", "5fb0b4", "a9ecea", "ffffff", "ffffff"), ["...#...", "..#.#..", ".#...#.", "#..#..#", ".#...#.", "..#.#..", "...#..."]),
    "blackbolt": ("efw", ("5c0a14", "120a10", "2a141c", "ff4a3a", "ff5a44"), ["....##.", "...##..", "..##...", ".#####.", "...##..", "..##...", ".##...."]),
    "typhoon": ("afw", ("123a44", "2f7480", "6fbcc2", "dff6f4", "ffffff"), [".####..", "#....#.", "#.##..#", "#.#.#.#", "#..##.#", ".#....#", "..####."]),
}
# 테두리, 어두운 곳, 바탕, 밝은 곳, 무늬
ORB = {
    "f": ("5a1408", "c23c14", "f67530", "ffc27a", "fff0b0"),
    "w": ("10285e", "2566c8", "56aaff", "b4deff", "f2fbff"),
    "a": ("0f4a2c", "2fa35c", "74e496", "c9ffd6", "f6fff4"),
    "e": ("4e3208", "a97418", "e2ae47", "ffe19a", "5a3a0c"),
}
MARK = {
    "f": ["..#..", ".##..", ".###.", "#####", ".###."],
    "w": ["..#..", ".#.#.", "#...#", "#...#", ".###."],
    "a": [".###.", "#...#", "#.##.", "#....", ".####"],
    "e": ["#####", "#...#", "#.#.#", "#...#", "#####"],
}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def stone():
    im = Image.open(os.path.join(DIR, "rune_earth.png")).convert("RGBA")
    px = im.load()
    gray = {(x, y): px[x, y] for x in range(32) for y in range(32)
            if px[x, y][3] > 0 and max(px[x, y][:3]) - min(px[x, y][:3]) < 26 and max(px[x, y][:3]) > 60}
    for x in range(32):
        for y in range(32):
            if px[x, y][3] > 0 and (x, y) not in gray and 6 <= x <= 25 and 6 <= y <= 25:
                near = min(gray, key=lambda p: (p[0] - x) ** 2 + (p[1] - y) ** 2)
                px[x, y] = gray[near]
    return im


def orb(im, cx, cy, r, letter):
    edge, dark, base, light, mark = map(rgb, ORB[letter])
    px = im.load()
    for x in range(32):
        for y in range(32):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d > r + 0.6:
                continue
            lit = (x - cx) + (y - cy)
            px[x, y] = edge if d > r - 0.5 else (light if lit < -r * 0.75 else (dark if lit > r * 0.7 else base))
    ox, oy = round(cx - 2), round(cy - 2)
    for j, row in enumerate(MARK[letter]):
        for i, ch in enumerate(row):
            if ch == "#":
                px[ox + i, oy + j] = mark


def gem(rune):
    im = stone()
    inside, tones, mark = GEM[rune]
    edge, dark, base, light, ink = map(rgb, tones)
    px = im.load()
    c, rad = 15.5, 8.6
    for x in range(32):
        for y in range(32):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d <= rad + 0.5:
                lit = (x - c) + (y - c)
                px[x, y] = edge if d > rad - 0.7 else (light if lit < -rad * 0.95 else (dark if lit > rad * 0.7 else base))
    for j, row in enumerate(mark):
        for i, ch in enumerate(row):
            if ch == "#":
                px[12 + i, 12 + j] = ink
    for n, letter in enumerate(inside):   # 든 원소: 아래쪽 둘레의 점
        x = round(16 + (n - (len(inside) - 1) / 2) * 5) - 1
        for dx in range(3):
            for dy in range(3):
                px[x + dx, 25 + dy] = rgb(ORB[letter][0 if dx == 2 or dy == 2 else 2])
    return im


def draw(rune):
    if rune in GEM:
        return gem(rune)
    rune = MORE.get(rune, rune)
    im = stone()
    spots = {1: [(15.5, 15.5, 7.2)], 2: [(11, 11, 5.6), (20, 21, 5.6)], 3: [(15.5, 10, 4.9), (10, 19.5, 4.9), (21, 19.5, 4.9)],
             4: [(10.5, 10.5, 4.6), (20.5, 10.5, 4.6), (10.5, 20.5, 4.6), (20.5, 20.5, 4.6)]}[len(rune)]
    for (cx, cy, r), letter in zip(spots, rune):
        orb(im, cx, cy, r, letter)
    return im


if __name__ == "__main__":
    IDS += [*MORE, *GEM]
    icons = [draw(i) for i in IDS]
    for name, im in zip(IDS, icons):
        im.save(os.path.join(DIR, "rune_%s.png" % name))
    if len(sys.argv) > 1:
        sheet = Image.new("RGBA", (7 * 136, 4 * 176), (47, 35, 28, 255))
        for n, im in enumerate(icons):
            big = im.resize((128, 128), 0)
            at = (n % 7 * 136 + 4, n // 7 * 176 + 4)
            sheet.paste(big, at, big)
            sheet.paste(im, (at[0] + 48, at[1] + 136), im)
        sheet.save(sys.argv[1])
