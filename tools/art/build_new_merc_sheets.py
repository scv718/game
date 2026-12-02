"""2026-12-01 새 용병 8명 시트. PixelLab 작업 폴더의 서 있는 8방향·걷기·공격을 게임 시트(8행 × 13열: 대기 1 + 공격 6 + 걷기 6)로 묶는다.
칸은 128px(공격 때 무기가 88칸 밖으로 나간다). 그림은 칸 가로 가운데, 발은 칸 아래에서 20px(MercSprite3D.FEET_OFFSET).

사용: python tools/art/build_new_merc_sheets.py   → assets/production/ai_mercs/sheets/<look>.png
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
P = Path("D:/game-art/mercs_ai/pixellab")
OUT = ROOT / "assets/production/ai_mercs/sheets"
DIRS = ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
CELL, FEET = 128, 20
# 외형: (작업 폴더, 평소 공격으로 쓸 동작)
LOOKS = {
    "m1_bastard": ("sword_mercs_20261130", "side"), "m2_veteran": ("sword_mercs_20261130", "side"),
    "m3_knight": ("sword_mercs_20261130", "side"), "f2_wanderer": ("sword_mercs_20261130", "side"),
    "w2_spark_girl": ("elec_mages_20261130", "point"), "s2_tempest_witch": ("elec_mages_20261130", "thrust"),
    "f1_tsundere": ("fire_mages_20261130", "sideswing"), "m1_lighter": ("fire_mages_20261130", "lighter"),
}


def place(sheet, im, col, row, cx, foot):
    """im의 (cx, foot) 지점이 칸의 (가운데, 아래-FEET)에 오도록 붙인다. 칸 밖은 잘린다."""
    tmp = Image.new("RGBA", (CELL, CELL))
    tmp.paste(im, (round(CELL / 2 - cx), CELL - FEET - foot), im)
    sheet.alpha_composite(tmp, (col * CELL, row * CELL))


def bottom(im):
    a = im.getchannel("A")
    return max(y for y in range(im.height) if any(a.getpixel((x, y)) for x in range(im.width)))


for look, (folder, attack) in LOOKS.items():
    root = P / folder
    sheet = Image.new("RGBA", (CELL * 13, CELL * 8))
    for r, d in enumerate(DIRS):
        idle = Image.open(root / look / f"{d}.png").convert("RGBA")
        place(sheet, idle, 0, r, idle.width / 2, bottom(idle) + 1)
        for k in range(6):
            a = Image.open(root / f"attack_{attack}" / f"{look}_norm" / d / f"frame_{k:03d}.png").convert("RGBA")
            place(sheet, a, 1 + k, r, 64, 88)      # 공격 맞춤 캔버스 128x96: 머리 가운데 x=64, 발 y=88
            w = Image.open(root / "walk" / f"{look}_norm" / d / f"frame_{k:03d}.png").convert("RGBA")
            place(sheet, w, 7 + k, r, 48, 74)      # 걷기 맞춤 캔버스 96x80: 머리 가운데 x=48, 발 y=74
    sheet.save(OUT / f"{look}.png")
    print(look, sheet.size)
