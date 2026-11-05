"""PixelLab 일꾼(벌목꾼·광부) 결과물 → 게임용 시트.
python build_worker_sheets.py <PixelLab 결과 폴더> <출력 폴더(assets/production/ai_workers)>
시트: 8행(south, south-east, east, north-east, north, north-west, west, south-west) × [대기 1 + 걷기 N + 작업 M].
서쪽 3방향은 동쪽 3방향을 좌우 반전한다. 모든 프레임은 칸 아래 가운데에 발을 맞춘다."""
import json
import os
import sys
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
DIRS = ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
MIRROR = {"north-west": "north-east", "west": "east", "south-west": "south-east"}
WORK = {"lumberjack": "chop", "miner": "mine"}


def strip_frames(path):
    if not os.path.exists(path):
        return []
    im = Image.open(path).convert("RGBA")
    h = im.height
    n = max(1, im.width // h)
    return [im.crop((i * h, 0, (i + 1) * h, h)) for i in range(n)]


def bottom(im):
    bbox = im.getbbox()
    return bbox[3] if bbox else im.height


def frames_for(char, kind, d):
    if d in MIRROR:
        return [f.transpose(Image.FLIP_LEFT_RIGHT) for f in frames_for(char, kind, MIRROR[d])]
    if kind == "idle":
        p = os.path.join(SRC, char, d + ".png")
        return [Image.open(p).convert("RGBA")] if os.path.exists(p) else []
    return strip_frames(os.path.join(SRC, char, "%s_%s_strip.png" % (kind, d)))


os.makedirs(OUT, exist_ok=True)
for char, work in WORK.items():
    if not os.path.isdir(os.path.join(SRC, char)):
        continue
    rows = {d: {"idle": frames_for(char, "idle", d), "walk": frames_for(char, "walk", d), "work": frames_for(char, work, d)} for d in DIRS}
    walk_n = max(len(r["walk"]) for r in rows.values())
    work_n = max(len(r["work"]) for r in rows.values())
    cell = max(f.width for r in rows.values() for k in r.values() for f in k)
    # 발 높이: 대기 그림의 가장 아래 불투명 줄(칸 아래 가운데 정렬 후 기준)
    sheet = Image.new("RGBA", (cell * (1 + walk_n + work_n), cell * 8), (0, 0, 0, 0))
    feet = 0
    for r, d in enumerate(DIRS):
        row = rows[d]
        idle = row["idle"][0] if row["idle"] else (row["walk"][0] if row["walk"] else None)
        cols = [idle] + [row["walk"][i % len(row["walk"])] if row["walk"] else idle for i in range(walk_n)] \
            + [row["work"][i % len(row["work"])] if row["work"] else idle for i in range(work_n)]
        for c, f in enumerate(cols):
            if f is None:
                continue
            x = c * cell + (cell - f.width) // 2
            y = r * cell + (cell - f.height)
            sheet.paste(f, (x, y), f)
        if d == "south" and idle is not None:
            feet = cell - (cell - idle.height + bottom(idle))
    sheet.save(os.path.join(OUT, char + ".png"))
    with open(os.path.join(OUT, char + ".json"), "w", encoding="utf-8") as fh:
        json.dump({"cell": cell, "walk_frames": walk_n, "work_frames": work_n, "feet": feet,
                   "source": os.path.join(SRC, char)}, fh, ensure_ascii=False)
    print(char, "cell", cell, "walk", walk_n, "work", work_n, "feet", feet)
