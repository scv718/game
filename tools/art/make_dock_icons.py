"""하단 기능 버튼 줄 픽셀 아이콘 9종. 16x16 손그림 격자 → 외곽선 → 2배(32x32) 확대.
python make_dock_icons.py <출력 폴더> [미리보기.png]"""
import sys
from PIL import Image

OUT = sys.argv[1]
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
OUTLINE = (26, 18, 12, 255)

P = {
    "s": (226, 230, 236), "S": (160, 168, 180), "d": (96, 104, 118),
    "w": (196, 140, 82), "W": (128, 84, 46),
    "y": (250, 214, 92), "Y": (214, 160, 40), "o": (170, 112, 24),
    "b": (178, 122, 72), "B": (132, 86, 48), "k": (90, 58, 32),
    "r": (222, 84, 72), "R": (160, 50, 46),
    "p": (240, 222, 178), "P": (204, 176, 124),
    "g": (130, 176, 84), "G": (84, 128, 52),
    "t": (172, 170, 160), "T": (124, 122, 114), "u": (84, 82, 78),
    "q": (110, 160, 220), "Q": (64, 104, 170),
}

ICONS = {
    "build": [  # 망치
        "................",
        "..dSSSSSSSSd....",
        ".dSssssssssSd...",
        ".dSssssssssSd...",
        ".dSSSSSSSSSSd...",
        "..dddwWWdddd....",
        "......wW........",
        "......wW........",
        "......wW........",
        "......wW........",
        "......wW........",
        "......wW........",
        "......wW........",
        ".....kwWk.......",
        ".....kkkk.......",
        "................",
    ],
    "recruit": [  # 금화 주머니
        "................",
        "......k..k......",
        ".....kbkkbk.....",
        "......kBBk......",
        ".......yy.......",
        ".....bbbbbb.....",
        "....bbBBBBbb....",
        "...bbBByyBBbb...",
        "...bBByYYyBBb...",
        "..bbBByYoyBBbb..",
        "..bBBByYYyBBBb..",
        "..bBBBByyBBBBb..",
        "..bBBBBBBBBBBb..",
        "...bBBBBBBBBb...",
        "....bbbbbbbb....",
        "................",
    ],
    "inn": [  # 침대
        "................",
        "................",
        "................",
        "Ww..............",
        "Ww..............",
        "Ww.pppP.........",
        "Wwpppppqqqqqqq..",
        "WwPPPPPqQQQQQQqw",
        "WwqqqqqqQQQQQQqW",
        "WwQQQQQQQQQQQQQW",
        "WwwwwwwwwwwwwwwW",
        "WWWWWWWWWWWWWWWW",
        "Ww............Ww",
        "Ww............Ww",
        "................",
        "................",
    ],
    "production": [  # 모루와 망치질 불꽃
        "...........y....",
        ".........y.Y.y..",
        "..........yYy...",
        "................",
        "..dSSSSSSSSSSd..",
        ".dSsssssssssSSd.",
        "dSSSSSSSSSSSSSd.",
        ".ddddSSSSSSddd..",
        ".....dSSSSd.....",
        ".....dSSSSd.....",
        "....dSSSSSSd....",
        "...dSSSSSSSSd...",
        "..ddddddddddd...",
        "................",
        "................",
        "................",
    ],
    "expedition": [  # 깃발
        "..k.............",
        "..wrrrrrr.......",
        "..wrrrrrrrrr....",
        "..wRrrrrrrrrrr..",
        "..wRRrrryrrrr...",
        "..wRRrryyyrr....",
        "..wRRRrrrrrrr...",
        "..wRRRRRRRRRRR..",
        "..wW............",
        "..wW............",
        "..wW............",
        "..wW............",
        "..wW............",
        ".gwWgg..........",
        "GGGGGGG.........",
        "................",
    ],
    "map": [  # 지도
        "................",
        "................",
        ".pppPpppPppppP..",
        ".ppgPppqPppppP..",
        ".pggPpqqPpprpP..",
        ".pgGPpqqPprprP..",
        ".pggPppqPpprpP..",
        ".ppgPppPPppppP..",
        ".pppPpRpPpppgP..",
        ".pppPRpRPppggP..",
        ".pppPpRpPppgGP..",
        ".pppPppppppggP..",
        ".PPPPPPPPPPPPP..",
        "................",
        "................",
        "................",
    ],
    "ledger": [  # 묘비
        "................",
        "......tttt......",
        "....ttttttTT....",
        "...tttttttTTT...",
        "...ttttuutTTT...",
        "...ttuuuuuuTT...",
        "...ttttuutTTT...",
        "...ttttuutTTT...",
        "...ttttuutTTT...",
        "...tttttttTTT...",
        "...tttttttTTT...",
        "...tttttttTTT...",
        "..TTTTTTTTTTTT..",
        ".gGgGGgGGgGGgGg.",
        "................",
        "................",
    ],
    "mercenary": [  # 검
        "............ss..",
        "...........sSs..",
        "..........sSs...",
        ".........sSs....",
        "........sSs.....",
        ".......sSs......",
        "......sSs.......",
        "..Y..sSs........",
        "..YY.Ss.........",
        "...YYs..........",
        "...WYY..........",
        "..WW.YY.........",
        ".WW...Y.........",
        "yW..............",
        "yy..............",
        "................",
    ],
    "house": [  # 민가(병력 상한 표시)
        "................",
        ".......k........",
        "......kRk.......",
        ".....kRrRk......",
        "....kRrrrRk.....",
        "...kRrrrrrRk....",
        "..kRRRRRRRRRk...",
        "...pppppppp.....",
        "...pPPpppPp.....",
        "...pqQpwWpp.....",
        "...pQQpwWpp.....",
        "...ppppwWpp.....",
        "...PPPPWWPP.....",
        "................",
        "................",
        "................",
    ],
    "move": [  # 네 방향 화살표(건물 옮기기)
        ".......y........",
        "......yYy.......",
        ".....yYYYy......",
        ".......Y........",
        ".......Y........",
        "..y....Y....y...",
        ".yY....Y....Yy..",
        "yYYYYYYYYYYYYYy.",
        ".yY....Y....Yy..",
        "..y....Y....y...",
        ".......Y........",
        ".......Y........",
        ".....yYYYy......",
        "......yYy.......",
        ".......y........",
        "................",
    ],
    "squad": [  # 방패와 깃발(부대)
        "..k.............",
        "..wrrrr.........",
        "..wrrrrr........",
        "..wrrrr.........",
        "..w..qqqqqqqq...",
        "..w.qQQQyyQQQq..",
        "..w.qQQQyyQQQq..",
        "..w.qQyyyyyyQq..",
        "..w.qQyyyyyyQq..",
        "..w.qQQQyyQQQq..",
        "..w..qQQyyQQq...",
        "..w..qQQQQQQq...",
        "..w...qQQQQq....",
        "..w....qQQq.....",
        ".kwk....qq......",
        "................",
    ],
    "menu": [  # 톱니바퀴
        "................",
        "......SS........",
        "...S.SSSS.S.....",
        "..SSSSSSSSSS....",
        "...SSSddSSS.....",
        "..SSSd..dSSS....",
        ".SSSd....dSSS...",
        ".SSSd....dSSS...",
        "..SSSd..dSSS....",
        "...SSSddSSS.....",
        "..SSSSSSSSSS....",
        "...S.SSSS.S.....",
        "......SS........",
        "................",
        "................",
        "................",
    ],
}


def render(rows):
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        assert len(row) == 16, (row, len(row))
        for x, ch in enumerate(row):
            if ch != ".":
                im.putpixel((x, y), P[ch] + (255,))
    # 1px 외곽선(상하좌우)
    out = im.copy()
    for y in range(16):
        for x in range(16):
            if im.getpixel((x, y))[3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < 16 and 0 <= ny < 16 and im.getpixel((nx, ny))[3]:
                    out.putpixel((x, y), OUTLINE)
                    break
    return out.resize((32, 32), Image.NEAREST)


images = {}
for name, rows in ICONS.items():
    images[name] = render(rows)
    images[name].save(f"{OUT}/dock_{name}.png")
if PREVIEW:
    sheet = Image.new("RGBA", (len(images) * 136, 136), (42, 33, 25, 255))
    for i, im in enumerate(images.values()):
        big = im.resize((128, 128), Image.NEAREST)
        sheet.paste(big, (i * 136 + 4, 4), big)
    sheet.save(PREVIEW)
print("icons", len(images))
