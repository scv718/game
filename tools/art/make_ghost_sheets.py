"""망령 시트 생성(2026-11-17). 아군 용병·일반병 시트(assets/production/ai_mercs/sheets/<look>.png)에서
망령 버전(assets/production/ai_mercs/ghost/<look>.png)을 만든다. PixelLab 없이 기존 그림을 가공한다.

- 몸 색: 채도를 빼고 차가운 회보라로 어둡게.
- 외곽선: 검은 외곽선을 짙은 보라로.
- 균열: 칸(88px)마다 같은 자리에 갈라지는 보라 균열(밝은 심 + 어두운 테). 실루엣 안쪽에만 그린다.
  모든 칸이 같은 칸 좌표의 균열을 쓰므로 동작이 바뀌어도 균열이 튀지 않는다.

사용: python tools/art/make_ghost_sheets.py [look ...]   (인자가 없으면 시트 전부)
"""
import sys
import random
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/production/ai_mercs/sheets"
DST = ROOT / "assets/production/ai_mercs/ghost"
CELL = 88

CRACK_CORE = np.array([214, 140, 255], np.float32)   # 밝은 보라 심
CRACK_EDGE = np.array([92, 34, 140], np.float32)     # 어두운 보라 테
OUTLINE = np.array([46, 14, 66], np.float32)         # 외곽선
TINT = np.array([0.78, 0.74, 0.98], np.float32)      # 몸 색 회보라


def crack_mask(seed: int) -> tuple[np.ndarray, np.ndarray]:
    """칸 크기의 균열 심(core)·테(edge) 마스크. 몸이 있는 중앙 영역에서 갈라져 나간다."""
    rng = random.Random(seed)
    core = np.zeros((CELL, CELL), bool)

    def walk(x: float, y: float, ang: float, length: int, depth: int) -> None:
        for _ in range(length):
            ang += rng.uniform(-0.55, 0.55)
            x += np.cos(ang)
            y += np.sin(ang)
            ix, iy = int(round(x)), int(round(y))
            if not (0 <= ix < CELL and 0 <= iy < CELL):
                return
            core[iy, ix] = True
            if depth < 2 and rng.random() < 0.09:
                walk(x, y, ang + rng.choice([-1, 1]) * rng.uniform(0.6, 1.2), length // 2, depth + 1)

    # 얼굴·몸통·다리 높이에 균열 시작점(칸 기준, 발은 아래쪽).
    for cx, cy in [(46, 40), (40, 55), (47, 68)]:
        walk(cx + rng.uniform(-3, 3), cy + rng.uniform(-3, 3), rng.uniform(0, 2 * np.pi), rng.randint(8, 12), 0)
    edge = np.zeros_like(core)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            edge |= np.roll(np.roll(core, dy, 0), dx, 1)
    return core, edge & ~core


def ghostify(sheet: Image.Image, seed: int) -> Image.Image:
    a = np.array(sheet.convert("RGBA")).astype(np.float32)
    rgb, alpha = a[..., :3], a[..., 3]
    solid = alpha > 0
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    dark = lum < 40
    # 외곽선 = 투명 픽셀과 맞닿은 어두운 픽셀
    trans = ~solid
    near_trans = np.zeros_like(trans)
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        near_trans |= np.roll(np.roll(trans, dy, 0), dx, 1)
    outline = solid & dark & near_trans
    body = solid & ~outline
    gray = (lum * 0.62 + rgb.mean(-1) * 0.12)[..., None]
    rgb = np.where(body[..., None], np.clip(gray * TINT * 1.1 + 34, 0, 255), rgb)
    rgb = np.where(outline[..., None], OUTLINE, rgb)
    h, w = alpha.shape
    core, edge = crack_mask(seed)
    tile_core = np.tile(core, (h // CELL, w // CELL))
    tile_edge = np.tile(edge, (h // CELL, w // CELL))
    # 균열은 실루엣 안쪽(외곽선 제외)에만
    rgb = np.where((tile_edge & body)[..., None], CRACK_EDGE, rgb)
    rgb = np.where((tile_core & body)[..., None], CRACK_CORE, rgb)
    out = np.dstack([rgb, alpha]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main() -> None:
    DST.mkdir(parents=True, exist_ok=True)
    looks = sys.argv[1:] or [p.stem for p in sorted(SRC.glob("*.png"))]
    for i, look in enumerate(looks):
        src = SRC / f"{look}.png"
        if not src.exists():
            print("skip", look)
            continue
        img = Image.open(src)
        global CELL
        CELL = img.height // 8   # 2026-12-01: 새 용병 시트는 128칸
        ghostify(img, seed=sum(map(ord, look))).save(DST / f"{look}.png")
        print("ghost", look)


if __name__ == "__main__":
    main()
